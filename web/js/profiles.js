// Profile (Ich, Vater, Mutter, …) und Laborwerte mit Verlauf – reine Logik ohne Oberfläche.
// Speicher: vc.profiles (Liste), vc.labs (Liste, je Wert mit profileId), vc.profile.active (je Gerät).
// Feldnamen und Profil-Datei: siehe docs/PROFIL-FORMAT.md (von der iPhone-App festgelegt).

const PREFIX = 'vc.';
const isObj = (v) => v !== null && typeof v === 'object' && !Array.isArray(v);
const fin = Number.isFinite;

export const RELATIONS = { self: 'Ich', father: 'Vater', mother: 'Mutter', other: 'Andere' };
export const SEXES = { male: 'männlich', female: 'weiblich', unspecified: 'keine Angabe' };

// ---------- Speicher ----------

function read(storage, key, fallback) {
  try {
    const raw = storage.getItem(PREFIX + key);
    return raw === null ? fallback : JSON.parse(raw);
  } catch {
    return fallback;
  }
}
function write(storage, key, value) {
  try {
    storage.setItem(PREFIX + key, JSON.stringify(value));
    if (typeof window !== 'undefined' && typeof CustomEvent === 'function') window.dispatchEvent(new CustomEvent('vc-changed', { detail: key }));
    return true;
  } catch {
    return false;
  }
}

export function uid(prefix = 'p') {
  const r = globalThis.crypto?.getRandomValues ? Array.from(globalThis.crypto.getRandomValues(new Uint8Array(8)), (b) => b.toString(16).padStart(2, '0')).join('') : Math.random().toString(16).slice(2, 18);
  return `${prefix}-${r}`;
}

export function newProfile(patch = {}) {
  return {
    id: uid('p'),
    name: '',
    relation: 'other',
    birthDate: '',
    sex: 'unspecified',
    heightCm: null,
    weightKg: null,
    goals: '',
    diagnoses: '',
    medications: '',
    allergies: '',
    foodPrefs: '',
    notes: '',
    thisDevice: false,
    aiShare: false,
    createdAt: new Date().toISOString(),
    ...patch,
  };
}

/** Alter in ganzen Jahren aus yyyy-mm-dd, sonst null. */
export function ageOf(birthDate, today = new Date()) {
  const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(birthDate || '');
  if (!m) return null;
  const t = today instanceof Date ? today : new Date(today);
  let a = t.getFullYear() - Number(m[1]);
  if (t.getMonth() + 1 < Number(m[2]) || (t.getMonth() + 1 === Number(m[2]) && t.getDate() < Number(m[3]))) a -= 1;
  return a >= 0 && a < 130 ? a : null;
}

/**
 * Profile lesen. Gibt es noch keins, entsteht „Ich“ aus den bisherigen Einstellungen
 * (Migration ohne Datenverlust; alte Blutwerte aus vc.health.labs werden übernommen).
 */
export function profiles(storage) {
  let list = read(storage, 'profiles', null);
  if (Array.isArray(list) && list.length) return list;
  const s = read(storage, 'settings', {}) || {};
  const me = newProfile({
    id: 'p-ich',
    name: 'Ich',
    relation: 'self',
    sex: s.sex || 'unspecified',
    heightCm: Number(s.heightCm) || null,
    weightKg: Number(s.weightKg) || null,
    thisDevice: true,
    ageYears: Number(s.age) || null,
  });
  list = [me];
  write(storage, 'profiles', list);
  const old = read(storage, 'health.labs', []);
  if (Array.isArray(old) && old.length && !read(storage, 'labs', null)) {
    write(storage, 'labs', old.filter((e) => e && fin(Number(e.value))).map((e) => ({ id: `m-${e.id || uid('l')}`, profileId: me.id, date: e.date, key: e.key, name: e.key, value: Number(e.value) })));
  }
  return list;
}

export function saveProfile(storage, p) {
  const list = profiles(storage);
  const i = list.findIndex((x) => x.id === p.id);
  const next = { ...p, updatedAt: new Date().toISOString() };
  if (i >= 0) list[i] = next;
  else list.push(next);
  return write(storage, 'profiles', list);
}

export function removeProfile(storage, id) {
  const list = profiles(storage).filter((p) => p.id !== id);
  if (!list.length) return false;
  write(storage, 'profiles', list);
  write(storage, 'labs', labs(storage).filter((l) => l.profileId !== id));
  if (activeId(storage) === id) setActive(storage, list[0].id);
  return true;
}

export const labs = (storage) => read(storage, 'labs', []) || [];
export const labsOf = (storage, profileId) => labs(storage).filter((l) => l.profileId === profileId);
export function saveLabs(storage, list) {
  return write(storage, 'labs', list);
}

export function activeId(storage) {
  const list = profiles(storage);
  const id = read(storage, 'profile.active', null);
  return list.some((p) => p.id === id) ? id : (list.find((p) => p.thisDevice) || list[0]).id;
}
export function setActive(storage, id) {
  try {
    storage.setItem(`${PREFIX}profile.active`, JSON.stringify(id));
  } catch {
    // egal
  }
}
export const active = (storage) => profiles(storage).find((p) => p.id === activeId(storage));

// ---------- CSV-Import ----------

export const CSV_COLUMNS = ['id', 'datum', 'key', 'name', 'gruppe', 'wert', 'anzeige', 'einheit', 'ref_min', 'ref_max', 'referenz', 'bewertung', 'labor', 'hinweis'];

/** CSV mit , oder ; (automatisch), Anführungszeichen, Zeilenumbrüche in Feldern. */
export function parseCSV(text) {
  const src = String(text || '').replace(/^\uFEFF/, '');
  const first = src.split(/\r?\n/, 1)[0] || '';
  const sep = (first.match(/;/g) || []).length > (first.match(/,/g) || []).length ? ';' : first.includes('\t') && !first.includes(',') ? '\t' : ',';
  const rows = [];
  let row = [];
  let cell = '';
  let q = false;
  for (let i = 0; i < src.length; i++) {
    const c = src[i];
    if (q) {
      if (c === '"' && src[i + 1] === '"') {
        cell += '"';
        i++;
      } else if (c === '"') q = false;
      else cell += c;
    } else if (c === '"') q = true;
    else if (c === sep) {
      row.push(cell);
      cell = '';
    } else if (c === '\n' || c === '\r') {
      if (c === '\r' && src[i + 1] === '\n') i++;
      row.push(cell);
      if (row.some((x) => x.trim() !== '')) rows.push(row);
      row = [];
      cell = '';
    } else cell += c;
  }
  row.push(cell);
  if (row.some((x) => x.trim() !== '')) rows.push(row);
  return rows;
}

/** Zahl aus „5,4“, „5.4“, „1.234,5“, „< 0,5“ (→ 0.5, Vergleich in flag). */
export function parseNumber(s) {
  if (typeof s === 'number') return fin(s) ? s : null;
  let t = String(s ?? '').trim().replace(/^[<>≤≥]=?\s*/, '');
  if (!t) return null;
  if (/^-?\d{1,3}(\.\d{3})+(,\d+)?$/.test(t)) t = t.replace(/\./g, '').replace(',', '.');
  else t = t.replace(',', '.');
  const n = Number(t);
  return fin(n) ? n : null;
}

/** yyyy-mm-dd aus „2024-03-05“, „05.03.2024“, „5.3.24“. */
export function parseDate(s) {
  const t = String(s || '').trim();
  let m = /^(\d{4})-(\d{1,2})-(\d{1,2})/.exec(t);
  if (m) return `${m[1]}-${m[2].padStart(2, '0')}-${m[3].padStart(2, '0')}`;
  m = /^(\d{1,2})\.(\d{1,2})\.(\d{2,4})$/.exec(t);
  if (m) {
    const y = m[3].length === 2 ? `20${m[3]}` : m[3];
    return `${y}-${m[2].padStart(2, '0')}-${m[1].padStart(2, '0')}`;
  }
  return null;
}

const hashStr = (str) => {
  let h = 0x811c9dc5;
  for (let i = 0; i < str.length; i++) h = Math.imul(h ^ str.charCodeAt(i), 0x01000193) >>> 0;
  return h.toString(16).padStart(8, '0');
};

/**
 * Laborwerte aus CSV (Spalten wie CSV_COLUMNS, Reihenfolge egal, Kopfzeile nötig).
 * Ergebnis: {labs:[…], skipped:[{line, reason}], columns}.
 */
export function labsFromCSV(text, profileId) {
  const rows = parseCSV(text);
  if (!rows.length) return { labs: [], skipped: [{ line: 0, reason: 'Datei ist leer.' }], columns: [] };
  const head = rows[0].map((h) => h.trim().toLowerCase().replace(/\s+/g, '_'));
  const col = (name) => head.indexOf(name);
  const missing = ['datum', 'key', 'wert'].filter((c) => col(c) < 0);
  if (missing.length) return { labs: [], skipped: [{ line: 1, reason: `Spalten fehlen: ${missing.join(', ')}. Erwartet: ${CSV_COLUMNS.join(',')}` }], columns: head };
  const out = [];
  const skipped = [];
  rows.slice(1).forEach((r, i) => {
    const get = (c) => (col(c) >= 0 ? String(r[col(c)] ?? '').trim() : '');
    const date = parseDate(get('datum'));
    const key = get('key');
    const value = parseNumber(get('wert'));
    if (!date) return skipped.push({ line: i + 2, reason: `Datum „${get('datum')}“ unlesbar` });
    if (!key) return skipped.push({ line: i + 2, reason: 'key fehlt' });
    if (value === null) return skipped.push({ line: i + 2, reason: `Wert „${get('wert')}“ ist keine Zahl` });
    const ownId = get('id');
    out.push(cleanLab({
      id: ownId ? `${profileId}:${ownId}` : `${profileId}:h${hashStr(`${date}|${key}|${value}`)}`,
      profileId,
      date,
      key,
      name: get('name') || key,
      group: get('gruppe') || 'Sonstiges',
      value,
      display: get('anzeige') || null,
      unit: get('einheit') || '',
      refMin: parseNumber(get('ref_min')),
      refMax: parseNumber(get('ref_max')),
      reference: get('referenz') || null,
      rating: get('bewertung') || null,
      lab: get('labor') || null,
      note: get('hinweis') || null,
    }));
  });
  return { labs: out, skipped, columns: head };
}

function cleanLab(l) {
  const o = {};
  for (const [k, v] of Object.entries(l)) if (v !== null && v !== undefined && v !== '') o[k] = v;
  return o;
}

/** Neue Werte einfügen; gleiche id wird ersetzt. Ergebnis: {list, added, replaced}. */
export function mergeLabs(existing, incoming) {
  const map = new Map(existing.map((l) => [l.id, l]));
  let added = 0;
  let replaced = 0;
  for (const l of incoming) {
    if (map.has(l.id)) replaced++;
    else added++;
    map.set(l.id, l);
  }
  return { list: [...map.values()], added, replaced };
}

// ---------- Profil-Datei (JSON) ----------

export const PROFILE_FILE_FORMAT = 'henda-profile';

/** Profil-Datei lesen → {profile, labs}. Unterstützt Format „henda-profile“ Version 1. */
export function parseProfileFile(json) {
  const d = typeof json === 'string' ? JSON.parse(json) : json;
  if (!isObj(d) || d.format !== PROFILE_FILE_FORMAT) throw new Error('Keine Henda-Profil-Datei (format „henda-profile“ fehlt).');
  if (!(d.version >= 1) || d.version > 1) throw new Error(`Profil-Datei Version ${d.version} ist unbekannt – Henda aktualisieren.`);
  const p = d.profile;
  if (!isObj(p) || !p.id) throw new Error('Profil-Datei ohne Profil oder ohne id.');
  const profile = newProfile({ ...p, thisDevice: false });
  const list = Array.isArray(d.labs) ? d.labs : [];
  const labsOut = list
    .map((l) => ({ ...l, value: parseNumber(l.value), date: parseDate(l.date) }))
    .filter((l) => l.key && l.date && l.value !== null)
    .map((l) => cleanLab({ ...l, id: String(l.id || `h${hashStr(`${l.date}|${l.key}|${l.value}`)}`), profileId: profile.id }));
  return { profile, labs: labsOut };
}

export function profileFile(profile, labList) {
  const { thisDevice, aiShare, ...p } = profile;
  return { format: PROFILE_FILE_FORMAT, version: 1, exportedAt: new Date().toISOString(), profile: p, labs: labList.map(({ profileId, ...l }) => l) };
}

// ---------- Verlauf und Bewertung ----------

const DAY = 86400000;
const t = (date) => Date.parse(`${date}T12:00:00Z`);

/** Alle Werte eines Markers, nach Datum sortiert. */
export function series(list, key) {
  return list.filter((l) => l.key === key && fin(l.value)).sort((a, b) => (a.date < b.date ? -1 : a.date > b.date ? 1 : 0));
}

/** Abstand zum Referenzbereich, relativ zur Bereichsbreite (0 = im Bereich). null ohne Bereich. */
export function distance(value, refMin, refMax) {
  const lo = fin(refMin) ? refMin : null;
  const hi = fin(refMax) ? refMax : null;
  if (lo === null && hi === null) return null;
  const width = lo !== null && hi !== null && hi > lo ? hi - lo : Math.abs(hi ?? lo) || 1;
  if (lo !== null && value < lo) return (lo - value) / width;
  if (hi !== null && value > hi) return (value - hi) / width;
  return 0;
}

const RATING_WORDS = [
  [/^(hoch|erhöht|zu hoch|high|h|\+)$/i, 'high'],
  [/^(niedrig|erniedrigt|zu niedrig|low|l|-)$/i, 'low'],
  [/^(grenz|grenzwertig|leicht)/i, 'borderline'],
  [/^(normal|ok|im bereich|unauffällig|gut|n)$/i, 'ok'],
];

/** Bewertung: aus der Spalte „bewertung“, sonst aus dem Referenzbereich. ok|borderline|high|low|unknown */
export function flag(l) {
  if (l.rating) {
    for (const [re, f] of RATING_WORDS) if (re.test(String(l.rating).trim())) return f;
  }
  const lo = fin(l.refMin) ? l.refMin : null;
  const hi = fin(l.refMax) ? l.refMax : null;
  if (lo === null && hi === null) return 'unknown';
  if (hi !== null && l.value > hi) return l.value > hi + (hi - (lo ?? 0)) * 0.1 || lo === null ? 'high' : 'borderline';
  if (lo !== null && l.value < lo) return 'low';
  return 'ok';
}
export const FLAG_LABEL = { ok: 'im Bereich', borderline: 'grenzwertig', high: 'hoch', low: 'niedrig', unknown: 'ohne Referenz' };
export const FLAG_COLOR = { ok: 'var(--green)', borderline: 'var(--yellow)', high: 'var(--red)', low: 'var(--yellow)', unknown: 'var(--muted)' };

/** Wert vor ~N Jahren: der letzte Wert, der mindestens N Jahre (minus 3 Monate) vor dem neuesten liegt. */
export function valueYearsBefore(s, years) {
  const last = s.at(-1);
  if (!last) return null;
  const limit = t(last.date) - years * 365.25 * DAY + 91 * DAY;
  const before = s.filter((x) => t(x.date) <= limit);
  const hit = before.at(-1);
  if (!hit) return null;
  // Nicht mehr als 1,5 Jahre neben dem Ziel, sonst ist „vor N Jahren“ geschönt.
  if (Math.abs(t(last.date) - years * 365.25 * DAY - t(hit.date)) > 1.5 * 365.25 * DAY) return null;
  return hit;
}

/**
 * Vergleich zweier Werte desselben Markers: better | worse | same | up | down (ohne Referenz).
 * Besser = näher am Referenzbereich. Innerhalb des Bereichs zählt eine Änderung < 5 % der
 * Bereichsbreite als gleich.
 */
export function compare(now, before) {
  if (!now || !before) return null;
  const refMin = fin(now.refMin) ? now.refMin : before.refMin;
  const refMax = fin(now.refMax) ? now.refMax : before.refMax;
  const dn = distance(now.value, refMin, refMax);
  const db = distance(before.value, refMin, refMax);
  const rel = before.value !== 0 ? (now.value - before.value) / Math.abs(before.value) : now.value - before.value;
  if (dn === null || db === null) return Math.abs(rel) < 0.03 ? 'same' : now.value > before.value ? 'up' : 'down';
  if (Math.abs(dn - db) < 0.05) return 'same';
  return dn < db ? 'better' : 'worse';
}
export const CMP_LABEL = { better: 'verbessert', worse: 'verschlechtert', same: 'gleich', up: 'gestiegen', down: 'gefallen' };
export const CMP_COLOR = { better: 'var(--green)', worse: 'var(--red)', same: 'var(--muted)', up: 'var(--muted)', down: 'var(--muted)' };

/** Übersicht je Marker: neuester Wert, Bewertung, Vergleich mit vorher und vor 1/3/5 Jahren. */
export function overview(list) {
  const keys = [...new Set(list.map((l) => l.key))];
  const out = keys.map((key) => {
    const s = series(list, key);
    const last = s.at(-1);
    const prev = s.at(-2) || null;
    const ago = Object.fromEntries([1, 3, 5].map((y) => [y, valueYearsBefore(s, y)]));
    return {
      key,
      name: last.name || key,
      group: last.group || 'Sonstiges',
      unit: last.unit || '',
      last,
      prev,
      flag: flag(last),
      n: s.length,
      vsPrev: compare(last, prev),
      vsYears: Object.fromEntries(Object.entries(ago).map(([y, v]) => [y, v ? { entry: v, cmp: compare(last, v) } : null])),
    };
  });
  return out.sort((a, b) => (a.group === b.group ? a.name.localeCompare(b.name, 'de') : a.group.localeCompare(b.group, 'de')));
}

/** Gruppiert nach „gruppe“, mit Zählern für Bewertungen. */
export function groups(rows) {
  const by = new Map();
  for (const r of rows) {
    if (!by.has(r.group)) by.set(r.group, []);
    by.get(r.group).push(r);
  }
  return [...by.entries()].map(([name, items]) => ({ name, items, off: items.filter((i) => i.flag !== 'ok' && i.flag !== 'unknown').length }));
}

/** Was hat sich zuletzt verbessert/verschlechtert (gegen den vorherigen Wert). */
export function changes(rows) {
  return {
    better: rows.filter((r) => r.vsPrev === 'better'),
    worse: rows.filter((r) => r.vsPrev === 'worse'),
  };
}

/** Abnahmetage eines Profils (neueste zuerst) mit Anzahl Werte. */
export function drawDays(list) {
  const by = {};
  for (const l of list) (by[l.date] ||= []).push(l);
  return Object.entries(by)
    .sort((a, b) => (a[0] < b[0] ? 1 : -1))
    .map(([date, items]) => ({ date, n: items.length, labs: [...new Set(items.map((i) => i.lab).filter(Boolean))] }));
}

/** Anzeige-Text eines Werts: „anzeige“ aus der CSV, sonst Zahl in deutscher Schreibweise. */
export function shown(l) {
  if (l.display) return String(l.display);
  return l.value.toLocaleString('de-DE', { maximumFractionDigits: 2 });
}
