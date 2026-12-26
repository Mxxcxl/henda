import { NATIVE_FILE, applyNativeHealth } from './native-health.js';
// Google Drive als kostenloser Sync-Speicher: nur der versteckte App-Ordner (appDataFolder),
// Berechtigung drive.appdata. Henda sieht damit keine anderen Dateien im Drive.
// Ablauf und Dateiformat: docs/SYNC.md. Die Zusammenführ-Logik steht in sync.js.

import * as Y from './sync.js';

export const DRIVE_SCOPE = 'https://www.googleapis.com/auth/drive.appdata';
const API = 'https://www.googleapis.com/drive/v3';
const UPLOAD = 'https://www.googleapis.com/upload/drive/v3';
const FIELDS = 'id,name,modifiedTime,size,version';

export class DriveError extends Error {
  constructor(message, status, { auth = false } = {}) {
    super(message);
    this.name = 'DriveError';
    this.status = status;
    this.auth = auth;
  }
}

function explain(status, text) {
  let reason = '';
  let message = text.slice(0, 200);
  try {
    const e = JSON.parse(text).error || {};
    message = e.message || message;
    reason = e.errors?.[0]?.reason || e.status || '';
  } catch {
    // Text bleibt
  }
  if (status === 401) return new DriveError('Google-Anmeldung abgelaufen – bitte erneut verbinden.', status, { auth: true });
  if (status === 403 && /accessNotConfigured|SERVICE_DISABLED|has not been used|is disabled/i.test(`${reason} ${message}`)) {
    return new DriveError('Die Google-Drive-API ist im Google-Cloud-Projekt nicht aktiviert (Cloud Console → APIs → „Google Drive API“ aktivieren).', status);
  }
  if (status === 403 && /insufficient|scope|PERMISSION/i.test(`${reason} ${message}`)) {
    return new DriveError('Google hat den Drive-Zugriff nicht erlaubt (Berechtigung „drive.appdata“ fehlt). Neu verbinden und den Haken bei Google Drive setzen.', status, { auth: true });
  }
  if (status === 403 && /storageQuota/i.test(reason)) return new DriveError('Google Drive ist voll.', status);
  if (status === 429 || /rateLimit/i.test(reason)) return new DriveError('Google bremst gerade (zu viele Anfragen) – später erneut.', status);
  if (status >= 500) return new DriveError(`Google Drive antwortet nicht richtig (HTTP ${status}) – später erneut.`, status);
  return new DriveError(`Google Drive: HTTP ${status} ${message}`, status);
}

/** Kleiner Drive-Client. getToken() liefert das Zugangstoken; fetchFn ist für Tests austauschbar. */
export function driveClient(getToken, fetchFn = (...a) => fetch(...a)) {
  async function call(method, url, { body, type, as = 'json' } = {}) {
    const token = getToken();
    if (!token) throw new DriveError('Nicht mit Google Drive verbunden.', 0, { auth: true });
    const headers = { Authorization: `Bearer ${token}` };
    if (type) headers['Content-Type'] = type;
    let res;
    try {
      res = await fetchFn(url, { method, headers, body });
    } catch {
      throw new DriveError('Keine Verbindung zu Google Drive (offline?).', 0);
    }
    const text = await res.text();
    if (!res.ok) throw explain(res.status, text);
    if (as === 'text') return text;
    return text ? JSON.parse(text) : {};
  }
  return {
    async list() {
      const q = new URLSearchParams({ spaces: 'appDataFolder', pageSize: '100', fields: `files(${FIELDS})`, orderBy: 'name' });
      return (await call('GET', `${API}/files?${q}`)).files || [];
    },
    meta: (id) => call('GET', `${API}/files/${encodeURIComponent(id)}?fields=${FIELDS}`),
    download: (id) => call('GET', `${API}/files/${encodeURIComponent(id)}?alt=media`, { as: 'text' }),
    create(name, text) {
      const boundary = `henda${Math.random().toString(36).slice(2)}`;
      const body =
        `--${boundary}\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n${JSON.stringify({ name, parents: ['appDataFolder'], mimeType: 'application/json' })}\r\n` +
        `--${boundary}\r\nContent-Type: application/json\r\n\r\n${text}\r\n--${boundary}--`;
      return call('POST', `${UPLOAD}/files?uploadType=multipart&fields=${FIELDS}`, { body, type: `multipart/related; boundary=${boundary}` });
    },
    update: (id, text) => call('PATCH', `${UPLOAD}/files/${encodeURIComponent(id)}?uploadType=media&fields=${FIELDS}`, { body: text, type: 'application/json' }),
    remove: (id) => call('DELETE', `${API}/files/${encodeURIComponent(id)}`, { as: 'text' }),
  };
}

// ---------- Ein Abgleich ----------

const sameDoc = (a, b) => Y.canonical(a) === Y.canonical(b);

/**
 * Ein vollständiger Abgleich: lokalen Stand erfassen, Cloud-Stand laden und entschlüsseln,
 * zusammenführen, lokal zurückschreiben, bei Bedarf Backup anlegen und hochladen.
 * state: {index, key, device, encrypt} – index wird hier fortgeschrieben (Rückgabe).
 */
export async function syncOnce({ storage, drive, state, now = Date.now(), forceBackup = false }) {
  const webCols = Y.webCollections();
  let local = Y.snapshot(storage, state.index, now);
  const nativeChanges = [];
  let index = Y.indexFrom(local, webCols);
  for (let attempt = 0; attempt < 3; attempt++) {
    const files = await drive.list();
    const mains = files.filter((f) => f.name === Y.SYNC_FILE).sort((a, b) => (a.modifiedTime < b.modifiedTime ? -1 : 1));
    const backups = files.filter((f) => Y.isBackupName(f.name));
    let remote = Y.emptyDoc();
    let remoteEncrypted = null;
    const raw = {};
    for (const f of mains) {
      raw[f.id] = await drive.download(f.id);
      let env;
      try {
        env = JSON.parse(raw[f.id]);
      } catch {
        throw new Error('Die Sync-Datei in Google Drive ist beschädigt (kein JSON). Unter „Backups“ einen älteren Stand wiederherstellen.');
      }
      remote = Y.mergeDocs(remote, await Y.openEnvelope(env, state.key));
      if (remoteEncrypted === null) remoteEncrypted = Boolean(env.encrypted);
    }
    for (const file of files.filter(f=>NATIVE_FILE.test(f.name))) {
      const nativeDoc = await Y.openEnvelope(JSON.parse(await drive.download(file.id)), state.key);
      nativeChanges.push(...applyNativeHealth(storage,nativeDoc));
    }
    if(nativeChanges.length) local=Y.snapshot(storage,state.index,now);
    const merged = Y.mergeDocs(remote, local, { now });
    const applied = Y.applyDoc(storage, merged);
    index = Y.indexFrom(merged, webCols);
    if (applied.failed.length) {
      // Was nicht geschrieben werden konnte, gilt lokal weiter als der alte Stand.
      const localIdx = Y.indexFrom(local, webCols);
      for (const ad of Y.ADAPTERS) if (applied.failed.includes(ad.key)) index[ad.col] = localIdx[ad.col] || {};
    }
    const writeKey = state.encrypt === false ? null : state.key;
    const wantEncrypted = Boolean(writeKey);
    const needUpload = !mains.length || mains.length > 1 || !sameDoc(merged, remote) || remoteEncrypted !== wantEncrypted;
    let backup = null;
    if (needUpload || forceBackup) {
      const main = mains[0];
      if (main) {
        const meta = await drive.meta(main.id);
        if (String(meta.version) !== String(main.version)) continue; // zwischendurch geändert → neu laden
        const newest = backups.map((b) => Y.backupTime(b.name)).reduce((a, b) => Math.max(a, b), 0);
        if (forceBackup || now - newest >= Y.BACKUP_EVERY_MS) {
          backup = await drive.create(Y.backupName(now), raw[main.id]);
          for (const old of Y.backupsToDelete([...backups, backup])) await drive.remove(old.id).catch(() => {});
        }
      }
      if (needUpload) {
        const text = JSON.stringify(await Y.makeEnvelope(merged, { device: state.device, now, key: writeKey }));
        if (main) await drive.update(main.id, text);
        else await drive.create(Y.SYNC_FILE, text);
        for (const extra of mains.slice(1)) await drive.remove(extra.id).catch(() => {});
      }
    }
    return { index, uploaded: needUpload, changed: [...new Set([...applied.changed, ...nativeChanges])], failed: applied.failed, backup: Boolean(backup), records: Y.countLive(merged), merged };
  }
  throw new Error('Die Sync-Datei wurde gleichzeitig von einem anderen Gerät geändert – gleich noch einmal versuchen.');
}

/** Backups auflisten (neueste zuerst). */
export async function listBackups(drive) {
  return (await drive.list()).filter((f) => Y.isBackupName(f.name)).sort((a, b) => (a.name < b.name ? 1 : -1));
}

/**
 * Ein Backup wiederherstellen: Sein Stand gewinnt gegen alles Aktuelle (auch auf anderen
 * Geräten nach deren nächstem Abgleich). Vorher wird der aktuelle Stand als Backup gesichert.
 */
export async function restoreBackup({ storage, drive, state, backupId, now = Date.now() }) {
  const env = JSON.parse(await drive.download(backupId));
  const backupDoc = await Y.openEnvelope(env, state.key);
  const first = await syncOnce({ storage, drive, state, now, forceBackup: true });
  const winner = Y.rebase(backupDoc, first.merged, now + 1);
  const merged = Y.mergeDocs(first.merged, winner, { now });
  const applied = Y.applyDoc(storage, merged);
  const files = await drive.list();
  const main = files.find((f) => f.name === Y.SYNC_FILE);
  const text = JSON.stringify(await Y.makeEnvelope(merged, { device: state.device, now: now + 1, key: state.encrypt === false ? null : state.key }));
  if (main) await drive.update(main.id, text);
  else await drive.create(Y.SYNC_FILE, text);
  return { index: Y.indexFrom(merged, Y.webCollections()), changed: applied.changed, records: Y.countLive(merged) };
}

/** Alle Henda-Dateien im App-Ordner löschen (Sync-Datei und Backups). */
export async function wipeDrive(drive) {
  const files = (await drive.list()).filter((f) => f.name === Y.SYNC_FILE || Y.isBackupName(f.name));
  for (const f of files) await drive.remove(f.id);
  return files.length;
}
