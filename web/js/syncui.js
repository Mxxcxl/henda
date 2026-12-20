// Sync & Backup über Google Drive: Anmeldung, automatischer Abgleich, Anzeige unter „Mehr“.
// Logik: sync.js (Zusammenführen, Verschlüsselung), drive.js (Drive-Zugriff). Protokoll: docs/SYNC.md.

import * as Y from './sync.js';
import * as D from './drive.js';
import { loadGIS } from './google.js';

const esc = (s) => String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]);
const DEBOUNCE_MS = 6000;
const PERIOD_MS = 10 * 60000;

// ---------- Gerätegebundener Zustand (nie synchronisiert, nie in Sicherungsdateien) ----------

function rd(key, fallback) {
  try {
    const raw = localStorage.getItem(`vc.${key}`);
    return raw === null ? fallback : JSON.parse(raw);
  } catch {
    return fallback;
  }
}
function wr(key, value) {
  try {
    if (value === null || value === undefined) localStorage.removeItem(`vc.${key}`);
    else localStorage.setItem(`vc.${key}`, JSON.stringify(value));
  } catch {
    // Speicher voll – Sync-Zustand ist verzichtbar
  }
}

const cfg = () => ({ enabled: false, encrypt: true, ...rd('sync.config', {}) });
const setCfg = (patch) => wr('sync.config', { ...cfg(), ...patch });
const meta = () => rd('sync.meta', {});
const setMeta = (patch) => wr('sync.meta', { ...meta(), ...patch });

function deviceId() {
  let id = rd('sync.device', null);
  if (!id) {
    id = `web-${Array.from(crypto.getRandomValues(new Uint8Array(4)), (b) => b.toString(16).padStart(2, '0')).join('')}`;
    wr('sync.device', id);
  }
  return id;
}

// ---------- Google-Anmeldung nur für Drive (drive.appdata) ----------

let token = rd('drive.token', null);
const tokenValid = () => Boolean(token && token.expires > Date.now() + 60000);
let tokenClient = null;
let preparedFor = '';
let pending = null;

function prepare(clientId) {
  const id = (clientId || '').trim();
  if (!id || (tokenClient && preparedFor === id)) return Promise.resolve(Boolean(tokenClient));
  return loadGIS()
    .then(() => {
      tokenClient = window.google.accounts.oauth2.initTokenClient({
        client_id: id,
        scope: D.DRIVE_SCOPE,
        callback: (resp) => {
          const p = pending;
          pending = null;
          if (resp.error) return p?.reject(new Error(`Google: ${resp.error_description || resp.error}`));
          if (window.google.accounts.oauth2.hasGrantedAllScopes && !window.google.accounts.oauth2.hasGrantedAllScopes(resp, D.DRIVE_SCOPE)) {
            return p?.reject(new Error('Der Haken für Google Drive wurde nicht gesetzt – ohne ihn kann Henda nicht sichern.'));
          }
          token = { value: resp.access_token, expires: Date.now() + Number(resp.expires_in || 3600) * 1000 };
          wr('drive.token', token);
          p?.resolve();
        },
        error_callback: (err) => {
          const p = pending;
          pending = null;
          const type = err?.type || 'unbekannt';
          p?.reject(new Error(type === 'popup_failed_to_open' ? 'Der Browser hat das Google-Fenster blockiert. Pop-ups für diese Seite erlauben und erneut tippen.' : `Google-Anmeldung abgebrochen (${type}).`));
        },
      });
      preparedFor = id;
      return true;
    })
    .catch(() => false);
}

/** Direkt aus einem Tippen aufrufen (Pop-up-Regel), kein await davor. */
function signIn() {
  if (!tokenClient) {
    prepare(APP.clientId());
    return Promise.reject(new Error('Google-Anmeldung wird vorbereitet – in ein bis zwei Sekunden noch einmal tippen.'));
  }
  return new Promise((resolve, reject) => {
    pending = { resolve, reject };
    try {
      tokenClient.requestAccessToken({ prompt: '' });
    } catch (e) {
      pending = null;
      reject(e);
    }
  });
}

function dropToken() {
  if (token && window.google?.accounts?.oauth2) window.google.accounts.oauth2.revoke(token.value, () => {});
  token = null;
  wr('drive.token', null);
}

// ---------- Abgleich ----------

const UI = { busy: false, error: '', needPassword: null, backups: null, msg: null, open: false, changePw: false };
let APP = { render: () => {}, onData: () => {}, clientId: () => '' };
let timer = null;
let dirty = false;
let queued = false;

const drive = () => D.driveClient(() => (tokenValid() ? token.value : null));
const syncState = () => ({ index: rd('sync.index', null), key: rd('sync.key', null), device: deviceId(), encrypt: cfg().encrypt });

/** Ein Abgleich, wenn eingeschaltet und angemeldet. Mehrfachaufrufe werden zusammengelegt. */
export async function syncNow({ reason = '' } = {}) {
  const c = cfg();
  if (!c.enabled) return;
  if (!tokenValid()) {
    UI.error = '';
    APP.render();
    return;
  }
  if (UI.busy) {
    queued = true;
    return;
  }
  UI.busy = true;
  dirty = false;
  APP.render();
  try {
    const r = await D.syncOnce({ storage: localStorage, drive: drive(), state: syncState() });
    wr('sync.index', r.index);
    setMeta({ last: Date.now(), records: r.records, error: '', reason, lastUpload: r.uploaded ? Date.now() : meta().lastUpload, failed: r.failed });
    UI.error = r.failed.length ? `Nicht gespeichert (Speicher voll?): ${r.failed.join(', ')}` : '';
    UI.needPassword = null;
    if (r.changed.length) APP.onData(r.changed);
  } catch (e) {
    if (e instanceof Y.NeedsPassword) UI.needPassword = { kdf: e.kdf, text: e.message };
    if (e.auth) dropToken();
    UI.error = e.message;
    setMeta({ error: e.message, errorAt: Date.now() });
  } finally {
    UI.busy = false;
    APP.render();
  }
  if (queued) {
    queued = false;
    schedule(1000);
  }
}

function schedule(ms = DEBOUNCE_MS) {
  if (!cfg().enabled) return;
  dirty = true;
  clearTimeout(timer);
  timer = setTimeout(() => syncNow({ reason: 'Änderung' }), ms);
}

export function setup(app) {
  APP = { ...APP, ...app };
  prepare(APP.clientId());
  window.addEventListener('vc-changed', (e) => {
    if (!/^(sync|drive)\./.test(e.detail || '')) schedule();
  });
  document.addEventListener('visibilitychange', () => {
    if (!cfg().enabled) return;
    if (document.visibilityState === 'visible') {
      if (Date.now() - (meta().last || 0) > 30000) syncNow({ reason: 'zurück im Tab' });
    } else if (dirty) {
      clearTimeout(timer);
      syncNow({ reason: 'Tab verlassen' });
    }
  });
  setInterval(() => {
    if (document.visibilityState === 'visible') syncNow({ reason: 'regelmäßig' });
  }, PERIOD_MS);
  syncNow({ reason: 'Start' });
}

// ---------- Anzeige ----------

function ago(ms) {
  const s = Math.round((Date.now() - ms) / 1000);
  if (s < 60) return 'gerade eben';
  if (s < 3600) return `vor ${Math.round(s / 60)} min`;
  if (s < 86400) return `vor ${Math.round(s / 3600)} h`;
  return `am ${new Date(ms).toLocaleDateString('de-DE')}`;
}

/** Kurzer Status (auch oben auf „Heute“): {text, tone}. */
export function status() {
  const c = cfg();
  const m = meta();
  if (!c.enabled) return null;
  if (UI.busy) return { text: 'Synchronisiere …', tone: 'muted' };
  if (UI.needPassword) return { text: 'Sync: Passwort nötig', tone: 'warn' };
  if (!tokenValid()) return { text: `Sync pausiert – Google-Anmeldung abgelaufen${m.last ? ` · zuletzt ${ago(m.last)}` : ''}`, tone: 'warn', act: 'sync-signin' };
  if (UI.error) return { text: `Sync-Fehler: ${UI.error}`, tone: 'err' };
  return m.last ? { text: `Zuletzt synchronisiert ${ago(m.last)}`, tone: 'ok' } : { text: 'Noch nicht synchronisiert', tone: 'muted' };
}

export function statusChip() {
  const s = status();
  if (!s) return '';
  const color = { ok: 'var(--muted)', muted: 'var(--muted)', warn: 'var(--yellow)', err: 'var(--red)' }[s.tone];
  return `<button class="sync-chip" data-act="${s.act || 'go'}" data-view="mehr" style="color:${color}" aria-label="Sync-Status: ${esc(s.text)}">${dot(s.tone)}${esc(s.text)}</button>`;
}
const dot = (tone) => `<span class="sync-dot" style="background:${{ ok: 'var(--green)', muted: 'var(--muted)', warn: 'var(--yellow)', err: 'var(--red)' }[tone]}"></span>`;

export function card() {
  const c = cfg();
  const m = meta();
  const key = rd('sync.key', null);
  const s = status();
  const signed = tokenValid();
  const pw = UI.needPassword;
  return `<section class="card stack" id="sync-card" style="gap:10px">
    <h2 class="sec" style="margin:0">Sync & Backup (Google Drive)</h2>
    <div class="small muted">Gleicht alle Henda-Daten automatisch zwischen deinen Geräten ab und sichert sie – kostenlos in deinem eigenen Google Drive, in einem versteckten App-Ordner, den nur Henda sieht. Kein Henda-Server.</div>
    ${s ? `<div class="small" role="status" style="color:${{ ok: 'var(--green)', muted: 'var(--muted)', warn: 'var(--yellow)', err: 'var(--red)' }[s.tone]}">${dot(s.tone)} ${esc(s.text)}${m.records ? ` · ${m.records} Datensätze` : ''}${key && c.encrypt ? ' · verschlüsselt' : ''}</div>` : ''}
    ${!c.enabled
      ? `<button class="btn primary" data-act="sync-signin" ${APP.clientId() ? '' : 'disabled'}>Mit Google Drive verbinden</button>
         ${APP.clientId() ? '' : '<div class="tiny muted">Zuerst unter „Google Health“ die OAuth-Client-ID eintragen.</div>'}`
      : `<div class="grid2">
          ${signed ? `<button class="btn" data-act="sync-now" ${UI.busy ? 'disabled' : ''}>${UI.busy ? 'Läuft …' : 'Jetzt synchronisieren'}</button>` : '<button class="btn primary" data-act="sync-signin">Erneut anmelden</button>'}
          <button class="btn" data-act="sync-off">Sync ausschalten</button>
        </div>`}
    ${pw ? `<form class="stack" data-form="sync-unlock" style="gap:8px">
        <div class="small" style="color:var(--yellow)">${esc(pw.text)}</div>
        <label class="field">Sync-Passwort<input type="password" id="sync-pw-unlock" autocomplete="current-password" required></label>
        <button class="btn primary" type="submit">Entsperren</button>
      </form>` : ''}
    ${c.enabled ? `<details ${UI.open ? 'open' : ''} data-sync-details>
      <summary class="small muted">Verschlüsselung, Backups, Datei</summary>
      <div class="stack" style="gap:10px;margin-top:10px">
        ${key && c.encrypt && !UI.changePw
          ? `<div class="small">Ende-zu-Ende-verschlüsselt (AES-256-GCM, Schlüssel aus deinem Passwort mit PBKDF2-SHA256, ${Y.PBKDF2_ITERATIONS.toLocaleString('de-DE')} Runden). Google sieht nur Zeichensalat.</div>
             <div class="grid2"><button class="btn" data-act="sync-pw-change">Passwort ändern</button><button class="btn" data-act="sync-pw-off">Verschlüsselung aus</button></div>`
          : `<form class="stack" data-form="sync-encrypt" style="gap:8px">
              <div class="small">Optional: mit Passwort verschlüsseln. Dann kann auch Google die Daten nicht lesen.</div>
              <label class="field">Passwort (mind. 10 Zeichen)<input type="password" id="sync-pw-1" autocomplete="new-password" minlength="10" required></label>
              <label class="field">Passwort wiederholen<input type="password" id="sync-pw-2" autocomplete="new-password" minlength="10" required></label>
              <button class="btn" type="submit">Verschlüsselung einschalten</button>
              <div class="tiny muted">Ehrlich: Vergisst du das Passwort, sind die Daten in Google Drive verloren (auf den Geräten bleiben sie). Jedes weitere Gerät fragt einmal danach. Das Passwort wird nirgends gespeichert und nie synchronisiert – auf dem Gerät liegt nur der daraus abgeleitete Schlüssel.</div>
            </form>`}
        <div class="between"><b class="small">Backups in Drive</b><button class="btn" style="min-height:34px" data-act="sync-backups" ${signed ? '' : 'disabled'}>Anzeigen</button></div>
        <div class="tiny muted">Etwa einmal am Tag legt Henda vor dem Überschreiben eine Kopie ab; die letzten ${Y.BACKUP_KEEP} bleiben.</div>
        ${UI.backups ? (UI.backups.length ? UI.backups.map((b) => `<div class="between small"><span>${new Date(Y.backupTime(b.name)).toLocaleString('de-DE')} · ${Math.round((Number(b.size) || 0) / 1024)} KB</span><button class="btn" style="min-height:34px" data-act="sync-restore" data-id="${esc(b.id)}">Wiederherstellen</button></div>`).join('') : '<div class="small muted">Noch keine Backups.</div>') : ''}
        <button class="btn" data-act="sync-backup-now" ${signed && !UI.busy ? '' : 'disabled'}>Jetzt Backup anlegen</button>
        <div class="grid2"><button class="btn" data-act="sync-export">Sync-Datei exportieren</button><label class="btn" style="position:relative;text-align:center">Sync-Datei einlesen<input type="file" accept=".json,application/json" data-import="syncfile" style="position:absolute;inset:0;opacity:0"></label></div>
        <div class="tiny muted">Die Sync-Datei enthält dasselbe wie Google Drive (verschlüsselt, wenn eingeschaltet). Einlesen führt zusammen – es wird nichts überschrieben, was neuer ist.</div>
        <button class="btn danger" data-act="sync-wipe" ${signed ? '' : 'disabled'}>Henda-Daten in Google Drive löschen</button>
      </div>
    </details>` : ''}
    ${UI.msg ? `<div class="small" style="color:${UI.msg.ok ? 'var(--green)' : 'var(--red)'}">${esc(UI.msg.text)}</div>` : ''}
    <div class="tiny muted">Nie synchronisiert: Gemini-/Claude-Schlüssel, Pulsoid-Token, Google-Anmeldung, Sync-Passwort. Google gibt Webseiten nur etwa eine Stunde Zugang; danach pausiert der Sync, bis du einmal „Erneut anmelden“ tippst (solange das Google-Projekt im Testmodus ist, fragt Google gelegentlich ganz neu). Bei Widersprüchen gewinnt je Feld die jüngere Änderung – die Uhren deiner Geräte sollten stimmen.</div>
  </section>`;
}

// ---------- Aktionen ----------

async function exportFile() {
  const state = syncState();
  const doc = Y.snapshot(localStorage, state.index);
  const env = await Y.makeEnvelope(doc, { device: state.device, key: state.encrypt === false ? null : state.key });
  const name = `henda-sync-${new Date().toISOString().slice(0, 10)}.json`;
  const blob = new Blob([JSON.stringify(env)], { type: 'application/json' });
  const file = typeof File === 'function' ? new File([blob], name, { type: 'application/json' }) : null;
  if (file && matchMedia('(pointer: coarse)').matches && navigator.canShare?.({ files: [file] })) {
    try {
      await navigator.share({ files: [file], title: 'Henda-Sync-Datei' });
      return;
    } catch (e) {
      if (e?.name === 'AbortError') return;
    }
  }
  const a = document.createElement('a');
  a.href = URL.createObjectURL(blob);
  a.download = name;
  a.click();
  setTimeout(() => URL.revokeObjectURL(a.href), 2000);
}

/** Eine exportierte Sync-Datei zusammenführen (nicht ersetzen). */
export async function importFile(file) {
  try {
    const env = JSON.parse(await file.text());
    let key = rd('sync.key', null);
    let doc;
    try {
      doc = await Y.openEnvelope(env, key);
    } catch (e) {
      if (!(e instanceof Y.NeedsPassword)) throw e;
      const pw = window.prompt('Die Datei ist verschlüsselt. Passwort:');
      if (!pw) return;
      key = await Y.deriveKey(pw, e.kdf.salt, e.kdf.iterations);
      doc = await Y.openEnvelope(env, key);
    }
    const state = syncState();
    const local = Y.snapshot(localStorage, state.index);
    const merged = Y.mergeDocs(local, doc, { now: Date.now() });
    const r = Y.applyDoc(localStorage, merged);
    wr('sync.index', Y.indexFrom(merged, Y.webCollections()));
    UI.msg = { ok: !r.failed.length, text: r.failed.length ? `Teilweise übernommen; nicht gespeichert: ${r.failed.join(', ')}` : `Sync-Datei zusammengeführt (${r.changed.length} Bereiche geändert).` };
    if (r.changed.length) APP.onData(r.changed);
    schedule(500);
  } catch (e) {
    UI.msg = { ok: false, text: e.message.includes('JSON') ? 'Die Datei ist keine lesbare Sync-Datei.' : e.message };
  }
  APP.render();
}

function readPw(id) {
  return document.getElementById(id)?.value || '';
}

export const actions = {
  'sync-signin': () => {
    const p = signIn();
    UI.msg = null;
    return p
      .then(() => {
        setCfg({ enabled: true });
        UI.error = '';
        return syncNow({ reason: 'Anmeldung' });
      })
      .catch((e) => {
        UI.error = e.message;
        UI.msg = { ok: false, text: e.message };
      });
  },
  'sync-now': () => syncNow({ reason: 'von Hand' }),
  'sync-off': () => {
    if (!confirm('Sync auf diesem Gerät ausschalten? Die Daten hier und in Google Drive bleiben erhalten.')) return;
    setCfg({ enabled: false });
    dropToken();
    UI.error = '';
    UI.needPassword = null;
    UI.backups = null;
  },
  'sync-pw-off': () => {
    if (!confirm('Verschlüsselung ausschalten? Danach liegen die Daten in Google Drive lesbar (für Google) im App-Ordner.')) return;
    setCfg({ encrypt: false });
    return syncNow({ reason: 'Verschlüsselung aus' });
  },
  'sync-pw-change': () => {
    if (!confirm('Neues Passwort festlegen? Andere Geräte fragen danach einmal nach dem neuen Passwort. Ältere Backups bleiben mit dem alten Passwort verschlüsselt.')) return;
    UI.changePw = true;
    UI.open = true;
    UI.msg = { ok: true, text: 'Neues Passwort unten eingeben und „Verschlüsselung einschalten“ tippen.' };
  },
  'sync-backups': async () => {
    UI.open = true;
    try {
      UI.backups = await D.listBackups(drive());
    } catch (e) {
      UI.msg = { ok: false, text: e.message };
    }
  },
  'sync-backup-now': async () => {
    UI.busy = true;
    APP.render();
    try {
      const r = await D.syncOnce({ storage: localStorage, drive: drive(), state: syncState(), forceBackup: true });
      wr('sync.index', r.index);
      setMeta({ last: Date.now(), records: r.records, error: '' });
      UI.backups = await D.listBackups(drive());
      UI.msg = { ok: true, text: r.backup ? 'Backup angelegt.' : 'Noch keine Sync-Datei zum Sichern – erst synchronisieren.' };
      if (r.changed.length) APP.onData(r.changed);
    } catch (e) {
      UI.msg = { ok: false, text: e.message };
    }
    UI.busy = false;
  },
  'sync-restore': async (el) => {
    if (!confirm('Diesen Stand wiederherstellen? Er ersetzt die aktuellen Daten auf allen Geräten (beim nächsten Abgleich). Der jetzige Stand wird vorher als Backup gesichert.')) return;
    UI.busy = true;
    APP.render();
    try {
      const r = await D.restoreBackup({ storage: localStorage, drive: drive(), state: syncState(), backupId: el.dataset.id });
      wr('sync.index', r.index);
      setMeta({ last: Date.now(), records: r.records, error: '' });
      UI.backups = await D.listBackups(drive());
      UI.msg = { ok: true, text: 'Backup wiederhergestellt.' };
      APP.onData(r.changed);
    } catch (e) {
      UI.msg = { ok: false, text: e instanceof Y.NeedsPassword ? 'Dieses Backup ist mit einem anderen Passwort verschlüsselt.' : e.message };
    }
    UI.busy = false;
  },
  'sync-export': () => exportFile().catch((e) => (UI.msg = { ok: false, text: e.message })),
  'sync-wipe': async () => {
    if (!confirm('Sync-Datei und alle Backups von Henda in deinem Google Drive endgültig löschen? Die Daten auf diesem Gerät bleiben.')) return;
    try {
      const n = await D.wipeDrive(drive());
      setCfg({ enabled: false });
      wr('sync.index', null);
      dropToken();
      UI.backups = null;
      UI.msg = { ok: true, text: `${n} Dateien in Google Drive gelöscht. Sync ist aus.` };
    } catch (e) {
      UI.msg = { ok: false, text: e.message };
    }
  },
};

/** Formulare (Passwort setzen/entsperren). Gibt true zurück, wenn erledigt. */
export async function submit(form) {
  if (form.dataset.form === 'sync-encrypt') {
    const a = readPw('sync-pw-1');
    const b = readPw('sync-pw-2');
    if (a.length < 10) UI.msg = { ok: false, text: 'Mindestens 10 Zeichen.' };
    else if (a !== b) UI.msg = { ok: false, text: 'Die Passwörter sind nicht gleich.' };
    else {
      UI.msg = { ok: true, text: 'Leite Schlüssel ab …' };
      APP.render();
      wr('sync.key', await Y.deriveKey(a));
      setCfg({ encrypt: true });
      UI.changePw = false;
      UI.msg = { ok: true, text: 'Verschlüsselung eingeschaltet. Merk dir das Passwort gut.' };
      await syncNow({ reason: 'Verschlüsselung an' });
    }
    APP.render();
    return true;
  }
  if (form.dataset.form === 'sync-unlock') {
    const pw = readPw('sync-pw-unlock');
    const kdf = UI.needPassword?.kdf;
    if (!pw || !kdf) return true;
    wr('sync.key', await Y.deriveKey(pw, kdf.salt, kdf.iterations));
    setCfg({ encrypt: true });
    UI.needPassword = null;
    await syncNow({ reason: 'entsperrt' });
    return true;
  }
  return false;
}

export function rememberOpen(el) {
  if (el.matches?.('[data-sync-details]')) UI.open = el.open;
}
