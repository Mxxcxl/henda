// Henda-Sync: Zusammenführen, Verschlüsselung und Abgleich mit dem localStorage.
// Reine Logik ohne Netz – das Google-Drive-Gespräch steht in drive.js.
// Das genaue Protokoll (für die iPhone-App) steht in docs/SYNC.md. Wer hier etwas
// ändert, muss docs/SYNC.md mitziehen, sonst laufen Web und App auseinander.

export const FORMAT = 'henda-sync';
export const VERSION = 1;
export const SYNC_FILE = 'henda-sync.json';
export const BACKUP_PREFIX = 'henda-backup-';
export const BACKUP_KEEP = 10;
export const BACKUP_EVERY_MS = 20 * 3600 * 1000;
export const TOMBSTONE_DAYS = 180;
export const PBKDF2_ITERATIONS = 310000;
export const MIN_ITERATIONS = 300000;
/** Zeitstempel für Felder, deren Änderungszeit unbekannt ist (erster Abgleich eines Geräts). */
export const UNKNOWN_TIME = 1;

const PREFIX = 'vc.';
const DAY = 86400000;

// ---------- Hilfen ----------

const isObj = (v) => v !== null && typeof v === 'object' && !Array.isArray(v);

/** JSON mit sortierten Schlüsseln (für Vergleich und Prüfsumme). */
export function canonical(v) {
  if (Array.isArray(v)) return `[${v.map((x) => (x === undefined ? 'null' : canonical(x))).join(',')}]`;
  if (isObj(v)) {
    return `{${Object.keys(v)
      .filter((k) => v[k] !== undefined)
      .sort()
      .map((k) => `${JSON.stringify(k)}:${canonical(v[k])}`)
      .join(',')}}`;
  }
  return JSON.stringify(v === undefined ? null : v);
}

/** FNV-1a (32 bit) als Hex – nur lokal zum Erkennen von Änderungen. */
export function hash(str) {
  let h = 0x811c9dc5;
  for (let i = 0; i < str.length; i++) {
    h ^= str.charCodeAt(i);
    h = Math.imul(h, 0x01000193) >>> 0;
  }
  return h.toString(16).padStart(8, '0');
}

const enc = new TextEncoder();
/** Byteweiser Vergleich der UTF-8-Form (Gleichstand-Regel, siehe docs/SYNC.md). */
export function compareUtf8(a, b) {
  const x = enc.encode(a);
  const y = enc.encode(b);
  const n = Math.min(x.length, y.length);
  for (let i = 0; i < n; i++) if (x[i] !== y[i]) return x[i] - y[i];
  return x.length - y.length;
}

// ---------- Datensätze und Zusammenführen ----------
// Datensatz: { v: {feld: wert}, t: {feld: ms}, d?: ms }
//   v/t – Werte und letzte Änderungszeit je Feld. Wert null = Feld entfernt.
//   d   – Löschzeit (Tombstone). Ein Datensatz lebt, wenn ein Feld jünger als d ist.

const maxT = (rec) => Math.max(0, ...Object.values(rec?.t || {}));

export function isLive(rec) {
  if (!rec) return false;
  const live = Object.keys(rec.v || {}).some((k) => rec.v[k] !== null);
  return live && (!rec.d || maxT(rec) > rec.d);
}

/** Lebende Felder eines Datensatzes ohne null-Werte. */
export function fieldsOf(rec) {
  const out = {};
  for (const [k, v] of Object.entries(rec?.v || {})) if (v !== null) out[k] = v;
  return out;
}

/** Führt zwei Fassungen eines Datensatzes zusammen: je Feld gewinnt die jüngere Zeit. */
export function mergeRecord(a, b) {
  if (!a) return normalize(b);
  if (!b) return normalize(a);
  const v = {};
  const t = {};
  for (const k of new Set([...Object.keys(a.t || {}), ...Object.keys(b.t || {})])) {
    const ta = a.t?.[k];
    const tb = b.t?.[k];
    let pick;
    if (ta === undefined) pick = b;
    else if (tb === undefined) pick = a;
    else if (ta !== tb) pick = ta > tb ? a : b;
    else pick = compareUtf8(canonical(a.v?.[k] ?? null), canonical(b.v?.[k] ?? null)) >= 0 ? a : b;
    v[k] = pick.v?.[k] ?? null;
    t[k] = pick.t[k];
  }
  const d = Math.max(a.d || 0, b.d || 0);
  return normalize({ v, t, ...(d ? { d } : {}) });
}

/** Felder, die nicht jünger als die Löschung sind, fallen weg (kleinere Datei, gleiches Ergebnis). */
function normalize(rec) {
  if (!rec) return rec;
  const out = { v: {}, t: {} };
  for (const [k, ts] of Object.entries(rec.t || {})) {
    if (rec.d && ts <= rec.d) continue;
    out.v[k] = rec.v?.[k] ?? null;
    out.t[k] = ts;
  }
  if (rec.d) out.d = rec.d;
  return out;
}

export const emptyDoc = () => ({ schema: 1, collections: {} });

/**
 * Führt zwei Datenstände zusammen. Kommutativ, assoziativ, idempotent.
 * Unbekannte Sammlungen (z. B. nur von der iPhone-App) bleiben unverändert erhalten.
 * Tombstones älter als TOMBSTONE_DAYS fallen weg, wenn `now` angegeben ist.
 */
export function mergeDocs(a, b, { now = null } = {}) {
  const out = emptyDoc();
  const ca = a?.collections || {};
  const cb = b?.collections || {};
  for (const col of new Set([...Object.keys(ca), ...Object.keys(cb)])) {
    const ra = ca[col] || {};
    const rb = cb[col] || {};
    const merged = {};
    for (const id of new Set([...Object.keys(ra), ...Object.keys(rb)])) {
      const rec = mergeRecord(ra[id], rb[id]);
      if (!rec) continue;
      const dead = !isLive(rec);
      if (dead && now !== null && rec.d && now - rec.d > TOMBSTONE_DAYS * DAY) continue;
      if (dead && !rec.d) continue; // nur null-Felder ohne Löschzeit: nichts zu merken
      merged[id] = rec;
    }
    out.collections[col] = merged;
  }
  return out;
}

/** Lebende Datensätze einer Sammlung: {id: felder}. */
export function liveRecords(doc, col) {
  const out = {};
  for (const [id, rec] of Object.entries(doc?.collections?.[col] || {})) if (isLive(rec)) out[id] = fieldsOf(rec);
  return out;
}

export const countLive = (doc) =>
  Object.values(doc?.collections || {}).reduce((s, recs) => s + Object.values(recs).filter(isLive).length, 0);

// ---------- Abbildung localStorage ↔ Sammlungen (Web-Seite) ----------
// shape: object = ein Datensatz „main“, Felder = oberste Schlüssel
//        map    = Objekt id → Eintrag (item 'object': Felder des Eintrags, 'value': {v})
//        list   = Array von Einträgen mit id
//        blob   = ein Datensatz „main“ mit {v}

/** Zugangsdaten, die nie synchronisiert werden (bleiben nur auf dem Gerät). */
export const SECRET_FIELDS = ['claudeKey', 'geminiKey', 'pulsoidToken'];

export const ADAPTERS = [
  { key: 'settings', col: 'web.settings', shape: 'object', omit: SECRET_FIELDS },
  { key: 'minutes', col: 'web.minutes', shape: 'map', item: 'value' },
  { key: 'sessions', col: 'web.sessions', shape: 'list', id: (s) => s.id, sort: (a, b) => (b.start || 0) - (a.start || 0) },
  { key: 'coach', col: 'web.coach', shape: 'list', id: (m) => `${m.role}-${m.t}`, sort: (a, b) => (a.t || 0) - (b.t || 0) },
  { key: 'checkins', col: 'web.checkins', shape: 'map', item: 'object' },
  { key: 'google.days', col: 'web.google.days', shape: 'map', item: 'object' },
  { key: 'apple.days', col: 'web.apple.days', shape: 'map', item: 'object' },
  { key: 'apple.minutes', col: 'web.apple.minutes', shape: 'map', item: 'value' },
  { key: 'health.data', col: 'web.health.data', shape: 'object' },
  { key: 'health.labs', col: 'web.health.labs', shape: 'list', id: (e) => e.id },
  { key: 'health.body', col: 'web.health.body', shape: 'list', id: (e) => e.id },
  { key: 'treadmill', col: 'web.treadmill', shape: 'list', id: (e) => e.id, sort: (a, b) => (b.start || 0) - (a.start || 0) },
  { key: 'nutrition', col: 'web.nutrition', shape: 'list', id: (e) => e.id, sort: (a, b) => (a.time || 0) - (b.time || 0) },
  { key: 'beschwerden', col: 'web.beschwerden', shape: 'list', id: (e) => e.id, sort: (a, b) => (a.time || 0) - (b.time || 0) },
  { key: 'weglasstests', col: 'web.weglasstests', shape: 'list', id: (e) => e.id },
  { key: 'training', col: 'web.training', shape: 'object' },
  { key: 'profiles', col: 'profiles', shape: 'list', id: (p) => p.id },
  { key: 'labs', col: 'labs', shape: 'list', id: (l) => `${l.profileId}/${l.id}` },
];
/** Alles andere mit „vc.“ landet als ganzer Wert in dieser Sammlung. */
export const KV_COL = 'web.kv';
/** Nie synchronisiert: Sync-Zustand, Anmelde-Tokens, Zwischenspeicher. */
export const EXCLUDED = [/^sync\./, /^drive\./, /^pulsoid\./, /^google\.token$/, /^weather$/, /^profile\./];
const excluded = (key) => EXCLUDED.some((re) => re.test(key));

function readKey(storage, key) {
  try {
    const raw = storage.getItem(PREFIX + key);
    return raw === null ? undefined : JSON.parse(raw);
  } catch {
    return undefined;
  }
}

const listId = (ad, item) => {
  const id = isObj(item) ? ad.id(item) : undefined;
  return id === undefined || id === null || id === '' ? `h${hash(canonical(item))}` : String(id);
};

/** Liest die synchronisierbaren Daten aus dem Speicher: {sammlung: {id: felder}}. */
export function readLocal(storage) {
  const out = {};
  const known = new Set();
  for (const ad of ADAPTERS) {
    known.add(ad.key);
    if (ad.localOnly) continue;
    const val = readKey(storage, ad.key);
    const recs = {};
    if (val !== undefined && val !== null) {
      if (ad.shape === 'object' && isObj(val)) {
        const f = { ...val };
        for (const k of ad.omit || []) delete f[k];
        recs.main = f;
      } else if (ad.shape === 'map' && isObj(val)) {
        for (const [id, item] of Object.entries(val)) recs[id] = ad.item === 'object' && isObj(item) ? { ...item } : { v: item };
      } else if (ad.shape === 'list' && Array.isArray(val)) {
        for (const item of val) recs[listId(ad, item)] = isObj(item) ? { ...item } : { v: item };
      } else {
        recs.main = { v: val };
      }
    }
    out[ad.col] = recs;
  }
  const kv = {};
  for (let i = 0; i < storage.length; i++) {
    const full = storage.key(i);
    if (!full || !full.startsWith(PREFIX)) continue;
    const key = full.slice(PREFIX.length);
    if (known.has(key) || excluded(key)) continue;
    const val = readKey(storage, key);
    if (val !== undefined) kv[key] = { v: val };
  }
  out[KV_COL] = kv;
  return out;
}

/**
 * Vergleicht den Speicher mit dem zuletzt bekannten Stand (index) und vergibt
 * Zeitstempel: geänderte Felder bekommen `now`, unveränderte behalten ihre Zeit,
 * verschwundene Felder werden null, verschwundene Datensätze bekommen eine Löschzeit.
 * Ohne index (erster Abgleich) bekommen alle Felder UNKNOWN_TIME – dann gewinnt bei
 * Widerspruch der Stand aus der Cloud, aber nichts Lokales geht verloren.
 */
export function snapshot(storage, index, now = Date.now()) {
  const first = !index;
  const idx = index || {};
  const local = readLocal(storage);
  const doc = emptyDoc();
  for (const col of new Set([...Object.keys(local), ...Object.keys(idx)])) {
    const recs = local[col] || {};
    const known = idx[col] || {};
    const outCol = {};
    for (const id of new Set([...Object.keys(recs), ...Object.keys(known)])) {
      const fields = recs[id];
      const prev = known[id];
      if (!fields) {
        if (prev && !prev.d) outCol[id] = { v: {}, t: {}, d: now };
        else if (prev?.d) outCol[id] = { v: {}, t: {}, d: prev.d };
        continue;
      }
      const v = {};
      const t = {};
      for (const k of new Set([...Object.keys(fields), ...Object.keys(prev?.h || {})])) {
        const value = fields[k] === undefined ? null : fields[k];
        if (value === null && prev?.h?.[k] === undefined) continue;
        const h = hash(canonical(value));
        v[k] = value;
        t[k] = prev?.h?.[k] === h && prev.t?.[k] ? prev.t[k] : first ? UNKNOWN_TIME : now;
      }
      const rec = { v, t };
      if (prev?.d) rec.d = prev.d;
      outCol[id] = normalize(rec);
    }
    doc.collections[col] = outCol;
  }
  return doc;
}

/** Index (Prüfsummen + Zeiten) aus einem Datenstand – Grundlage für den nächsten snapshot. */
export function indexFrom(doc, cols = null) {
  const idx = {};
  for (const [col, recs] of Object.entries(doc?.collections || {})) {
    if (cols && !cols.has(col)) continue;
    const out = {};
    for (const [id, rec] of Object.entries(recs)) {
      const h = {};
      for (const [k, v] of Object.entries(rec.v || {})) h[k] = hash(canonical(v));
      out[id] = { h, t: { ...rec.t }, ...(rec.d ? { d: rec.d } : {}) };
    }
    idx[col] = out;
  }
  return idx;
}

/** Sammlungen, die die Web-App selbst schreibt und liest. */
export const webCollections = () => new Set([...ADAPTERS.filter((a) => !a.localOnly).map((a) => a.col), KV_COL]);

/**
 * Schreibt einen zusammengeführten Stand zurück in den Speicher (nur was sich ändert).
 * Geheime Felder in den Einstellungen bleiben unangetastet. Ergebnis: {changed:[keys], failed:[keys]}.
 */
export function applyDoc(storage, doc) {
  const changed = [];
  const failed = [];
  const put = (key, value) => {
    const cur = storage.getItem(PREFIX + key);
    if (value === undefined) {
      if (cur !== null) {
        storage.removeItem(PREFIX + key);
        changed.push(key);
      }
      return;
    }
    const next = JSON.stringify(value);
    if (cur === next) return;
    let old;
    try {
      old = cur === null ? undefined : JSON.parse(cur);
    } catch {
      old = undefined;
    }
    if (old !== undefined && canonical(old) === canonical(value)) return;
    try {
      storage.setItem(PREFIX + key, next);
      changed.push(key);
    } catch {
      failed.push(key);
    }
  };
  for (const ad of ADAPTERS) {
    if (ad.localOnly) continue;
    if (!doc.collections?.[ad.col]) continue;
    const live = liveRecords(doc, ad.col);
    const cur = readKey(storage, ad.key);
    if (ad.shape === 'object') {
      if (!live.main && cur === undefined) continue;
      const keep = {};
      for (const k of ad.omit || []) if (isObj(cur) && cur[k] !== undefined) keep[k] = cur[k];
      put(ad.key, live.main ? { ...live.main, ...keep } : Object.keys(keep).length ? keep : undefined);
    } else if (ad.shape === 'map') {
      const out = {};
      for (const id of Object.keys(live).sort()) out[id] = ad.item === 'object' ? live[id] : live[id].v;
      if (!Object.keys(out).length && cur === undefined) continue;
      put(ad.key, out);
    } else if (ad.shape === 'list') {
      const order = Array.isArray(cur) ? cur.map((item) => listId(ad, item)) : [];
      const ids = [...order.filter((id) => live[id]), ...Object.keys(live).filter((id) => !order.includes(id)).sort()];
      let out = ids.map((id) => (Object.keys(live[id]).length === 1 && 'v' in live[id] && !isObj(live[id].v) ? live[id].v : live[id]));
      if (ad.sort) out = out.slice().sort(ad.sort);
      if (!out.length && cur === undefined) continue;
      put(ad.key, out);
    } else {
      put(ad.key, live.main ? live.main.v : undefined);
    }
  }
  if (doc.collections?.[KV_COL]) {
    const live = liveRecords(doc, KV_COL);
    const dead = Object.keys(doc.collections[KV_COL]).filter((id) => !live[id]);
    for (const [key, f] of Object.entries(live)) if (!excluded(key) && !ADAPTERS.some((a) => a.key === key)) put(key, f.v);
    for (const key of dead) if (!excluded(key) && !ADAPTERS.some((a) => a.key === key)) put(key, undefined);
  }
  return { changed, failed };
}

/**
 * Wiederherstellen eines Backups: Der Backup-Stand soll gewinnen. Alle seine Felder
 * bekommen die Zeit `now`, Datensätze, die es im Backup nicht gab, werden gelöscht.
 * Nur die angegebenen Sammlungen (Standard: alle aus dem Backup).
 */
export function rebase(backupDoc, currentDoc, now = Date.now(), cols = null) {
  const out = emptyDoc();
  const all = new Set([...Object.keys(backupDoc?.collections || {}), ...Object.keys(currentDoc?.collections || {})]);
  for (const col of all) {
    if (cols && !cols.has(col)) continue;
    const live = liveRecords(backupDoc, col);
    const recs = {};
    for (const [id, f] of Object.entries(live)) {
      const t = {};
      for (const k of Object.keys(f)) t[k] = now;
      // Felder, die es jetzt gibt, im Backup aber nicht: entfernen.
      const curRec = currentDoc?.collections?.[col]?.[id];
      const v = { ...f };
      for (const k of Object.keys(curRec?.v || {})) {
        if (!(k in v)) {
          v[k] = null;
          t[k] = now;
        }
      }
      recs[id] = { v, t };
    }
    for (const id of Object.keys(currentDoc?.collections?.[col] || {})) if (!recs[id]) recs[id] = { v: {}, t: {}, d: now };
    out.collections[col] = recs;
  }
  return out;
}

// ---------- Hülle und Verschlüsselung ----------

const b64 = (bytes) => {
  let s = '';
  const arr = new Uint8Array(bytes);
  for (let i = 0; i < arr.length; i += 0x8000) s += String.fromCharCode(...arr.subarray(i, i + 0x8000));
  return btoa(s);
};
const unb64 = (str) => Uint8Array.from(atob(str), (c) => c.charCodeAt(0));
const subtle = () => {
  const s = globalThis.crypto?.subtle;
  if (!s) throw new Error('Dieser Browser kann nicht verschlüsseln (WebCrypto fehlt – nur über https verfügbar).');
  return s;
};

export const randomBytes = (n) => globalThis.crypto.getRandomValues(new Uint8Array(n));
export const newSalt = () => b64(randomBytes(16));

/** Leitet aus Passwort und Salt den AES-256-Schlüssel ab. Ergebnis: {salt, iterations, raw(b64)}. */
export async function deriveKey(password, salt = newSalt(), iterations = PBKDF2_ITERATIONS) {
  if (!password) throw new Error('Kein Passwort.');
  if (iterations < MIN_ITERATIONS) throw new Error(`Zu wenige PBKDF2-Runden (${iterations}).`);
  const s = subtle();
  const base = await s.importKey('raw', enc.encode(password.normalize('NFC')), 'PBKDF2', false, ['deriveBits']);
  const bits = await s.deriveBits({ name: 'PBKDF2', hash: 'SHA-256', salt: unb64(salt), iterations }, base, 256);
  return { salt, iterations, raw: b64(bits) };
}

async function aesKey(keyInfo, usage) {
  return subtle().importKey('raw', unb64(keyInfo.raw), { name: 'AES-GCM' }, false, [usage]);
}

/** Baut die Datei-Hülle. Mit keyInfo verschlüsselt (AES-256-GCM), sonst Klartext. */
export async function makeEnvelope(doc, { device = 'web', now = Date.now(), key = null } = {}) {
  const head = { format: FORMAT, version: VERSION, updatedAt: new Date(now).toISOString(), device };
  if (!key) return { ...head, encrypted: false, data: doc };
  const iv = randomBytes(12);
  const ct = await subtle().encrypt({ name: 'AES-GCM', iv }, await aesKey(key, 'encrypt'), enc.encode(JSON.stringify(doc)));
  return {
    ...head,
    encrypted: true,
    kdf: { name: 'PBKDF2', hash: 'SHA-256', iterations: key.iterations, salt: key.salt },
    cipher: { name: 'AES-GCM', iv: b64(iv) },
    ciphertext: b64(ct),
  };
}

export class NeedsPassword extends Error {
  constructor(message, kdf) {
    super(message);
    this.name = 'NeedsPassword';
    this.kdf = kdf;
  }
}

/** Prüft eine Hülle und gibt den Datenstand zurück. Verschlüsselt: braucht keyInfo mit passendem Salt. */
export async function openEnvelope(env, key = null) {
  if (!isObj(env) || env.format !== FORMAT) throw new Error('Keine Henda-Sync-Datei.');
  if (typeof env.version !== 'number' || env.version > VERSION) {
    throw new Error(`Die Sync-Datei hat Version ${env.version}; diese App kennt nur bis ${VERSION}. Bitte Henda aktualisieren.`);
  }
  if (!env.encrypted) {
    if (!isObj(env.data) || !isObj(env.data.collections)) throw new Error('Sync-Datei ohne Daten.');
    return env.data;
  }
  const kdf = env.kdf || {};
  if (kdf.name !== 'PBKDF2' || kdf.hash !== 'SHA-256' || !kdf.salt || !(kdf.iterations >= MIN_ITERATIONS)) throw new Error('Unbekannte Verschlüsselung in der Sync-Datei.');
  if (env.cipher?.name !== 'AES-GCM' || !env.cipher.iv || !env.ciphertext) throw new Error('Unbekannte Verschlüsselung in der Sync-Datei.');
  if (!key || key.salt !== kdf.salt || key.iterations !== kdf.iterations) {
    throw new NeedsPassword('Die Daten in Google Drive sind verschlüsselt – Passwort eingeben.', kdf);
  }
  let plain;
  try {
    plain = await subtle().decrypt({ name: 'AES-GCM', iv: unb64(env.cipher.iv) }, await aesKey(key, 'decrypt'), unb64(env.ciphertext));
  } catch {
    throw new NeedsPassword('Passwort falsch oder Datei beschädigt – entschlüsseln ging nicht.', kdf);
  }
  const doc = JSON.parse(new TextDecoder().decode(plain));
  if (!isObj(doc?.collections)) throw new Error('Entschlüsselte Sync-Datei ohne Daten.');
  return doc;
}

export const backupName = (now = Date.now()) => `${BACKUP_PREFIX}${new Date(now).toISOString().replace(/[-:]/g, '').replace(/\.\d{3}Z$/, 'Z')}.json`;
/** Zeitpunkt eines Backups aus seinem Namen (ms), sonst 0. */
export function backupTime(name) {
  const m = /^henda-backup-(\d{4})(\d{2})(\d{2})T(\d{2})(\d{2})(\d{2})Z\.json$/.exec(name || '');
  return m ? Date.UTC(+m[1], +m[2] - 1, +m[3], +m[4], +m[5], +m[6]) : 0;
}
export const isBackupName = (name) => typeof name === 'string' && name.startsWith(BACKUP_PREFIX) && name.endsWith('.json');

/** Welche Backups beim Behalten von `keep` Ständen wegfallen (älteste zuerst, nach Name sortiert). */
export function backupsToDelete(files, keep = BACKUP_KEEP) {
  const list = files.filter((f) => isBackupName(f.name)).sort((a, b) => (a.name < b.name ? 1 : -1));
  return list.slice(keep);
}
