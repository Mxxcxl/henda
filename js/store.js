// Speicher der Web-App: alles bleibt im Browser dieses Geräts (localStorage).
// Nichts wird an einen eigenen Server geschickt.

import * as PR from './profiles.js';

const PREFIX = 'vc.';
const KEEP_DAYS = 62;

function read(key, fallback) {
  try {
    const raw = localStorage.getItem(PREFIX + key);
    return raw === null ? fallback : JSON.parse(raw);
  } catch {
    return fallback;
  }
}

/** Meldet Änderungen (für den automatischen Sync, entprellt in syncui.js). */
function changed(key) {
  if (typeof window !== 'undefined' && typeof CustomEvent === 'function') window.dispatchEvent(new CustomEvent('vc-changed', { detail: key }));
}

function write(key, value) {
  try {
    localStorage.setItem(PREFIX + key, JSON.stringify(value));
    changed(key);
    return true;
  } catch {
    return false; // Speicher voll oder privat-Modus
  }
}

export const DEFAULT_SETTINGS = {
  age: 30,
  sex: 'unspecified',
  weightKg: 75,
  heightCm: 175,
  restingHR: 60,
  maxHR: '',
  highHRAlert: false,
  highHRThreshold: 160,
  keepScreenOn: true,
  googleClientId: '',
  claudeKey: '',
  geminiKey: '',
  geminiModel: '',
  pulsoidToken: '',
  pulsoidClientId: '',
  pal: 1.55,
  sleepGoalH: '',
  treadKmh: 8,
  treadIncline: 1,
};

export const settings = {
  get() {
    return { ...DEFAULT_SETTINGS, ...read('settings', {}) };
  },
  set(patch) {
    const next = { ...this.get(), ...patch };
    write('settings', next);
    return next;
  },
};

/** Minutenwerte je Tag: {"2026-12-08": [[minuteEpoch, bpm], …]}. */
export const minutes = {
  all() {
    return read('minutes', {});
  },
  day(key) {
    return (this.all()[key] || []).map(([m, bpm]) => ({ t: m * 60000, bpm }));
  },
  /** Fügt Minutenwerte hinzu; gleiche Minute wird überschrieben. */
  add(key, list) {
    const all = this.all();
    const map = new Map((all[key] || []).map(([m, bpm]) => [m, bpm]));
    for (const s of list) map.set(Math.floor(s.t / 60000), s.bpm);
    all[key] = [...map.entries()].sort((a, b) => a[0] - b[0]);
    const keys = Object.keys(all).sort();
    while (keys.length > KEEP_DAYS) delete all[keys.shift()];
    return write('minutes', all);
  },
  keys() {
    return Object.keys(this.all()).sort();
  },
};

export const sessions = {
  all() {
    return read('sessions', []);
  },
  add(session) {
    const list = this.all();
    list.unshift(session);
    write('sessions', list.slice(0, 300));
  },
  remove(id) {
    write('sessions', this.all().filter((s) => s.id !== id));
  },
};

export const coach = {
  all() {
    return read('coach', []);
  },
  save(list) {
    write('coach', list.slice(-200));
  },
};

/** Von Google Health geladene Tageswerte: {"2026-12-08": {restingHR, hrv, steps, sleepMinutes, sleep:[{start,end}]}}. */
export const google = {
  days() {
    return read('google.days', {});
  },
  saveDays(days) {
    write('google.days', days);
  },
  meta() {
    return read('google.meta', {});
  },
  saveMeta(meta) {
    write('google.meta', { ...this.meta(), ...meta });
  },
};

/** Apple-Health-Tage aus dem Kurzbefehl: {"2026-12-08": {rhr, hrvSdnn, sleepMin, steps, vo2max, …}}. */
export const apple = {
  days() {
    return read('apple.days', {});
  },
  saveDays(days) {
    return write('apple.days', days);
  },
  meta() {
    return read('apple.meta', {});
  },
  saveMeta(meta) {
    write('apple.meta', { ...this.meta(), ...meta });
  },
  /** Puls-Minuten aus Apple Health je Tag (nur die letzten 14 Tage). */
  minutes() {
    return read('apple.minutes', {});
  },
  addMinutes(byDay) {
    const all = { ...this.minutes() };
    for (const [k, list] of Object.entries(byDay || {})) {
      const map = new Map((all[k] || []).map(([m, b]) => [m, b]));
      for (const [m, b] of list) map.set(m, b);
      all[k] = [...map.entries()].sort((a, b) => a[0] - b[0]);
    }
    const keys = Object.keys(all).sort();
    while (keys.length > 14) delete all[keys.shift()];
    return write('apple.minutes', all);
  },
  clear() {
    ['apple.days', 'apple.meta', 'apple.minutes'].forEach((k) => localStorage.removeItem(PREFIX + k));
    changed('apple');
  },
};

/** Gesundheitsprofil: WHOOP-Importe, DNA-Panel (nur ausgewählte Varianten), Blutwerte, Körperwerte. */
export const health = {
  data() {
    return read('health.data', { days: {}, workouts: [], journal: [] });
  },
  saveData(d) {
    return write('health.data', d);
  },
  dna() {
    return read('health.dna', null);
  },
  saveDna(d) {
    return write('health.dna', d);
  },
  labs() {
    return read('health.labs', []);
  },
  saveLabs(list) {
    return write('health.labs', list);
  },
  body() {
    return read('health.body', []);
  },
  saveBody(list) {
    return write('health.body', list);
  },
  clear() {
    ['health.data', 'health.dna', 'health.labs', 'health.body'].forEach((k) => localStorage.removeItem(PREFIX + k));
    changed('health');
  },
};

/** Tages-Check-in: {"2026-12-08": {habits: {koffein: true, …}, mood: 1–5, energy: 1–5, t}}. */
export const checkins = {
  all() {
    return read('checkins', {});
  },
  set(date, patch) {
    const all = this.all();
    const next = { ...(all[date] || { habits: {} }), ...patch, t: Date.now() };
    all[date] = next;
    const keys = Object.keys(all).sort();
    while (keys.length > 400) delete all[keys.shift()];
    write('checkins', all);
    return next;
  },
};

/** Laufband-Läufe (Zusammenfassung + Tempo-Abschnitte für den Form-Check), neueste zuerst. */
export const treadmill = {
  all() {
    return read('treadmill', []);
  },
  add(entry) {
    write('treadmill', [entry, ...this.all().filter((e) => e.id !== entry.id)].slice(0, 120));
  },
  remove(id) {
    write('treadmill', this.all().filter((e) => e.id !== id));
  },
};

/** Eigene Notizen für den Arztbericht. */
export const notes = {
  get() {
    return read(personalKey('notes'), '');
  },
  set(text) {
    write(personalKey('notes'), String(text || '').slice(0, 4000));
  },
};

/** Zugangsdaten, die nie in eine Sicherungsdatei geschrieben werden. */
export const SECRET_KEYS = ['claudeKey', 'geminiKey', 'pulsoidToken'];

/** Gerätegebunden (Sync-Schlüssel, Drive-Token, Sync-Zustand): nie in eine Sicherungsdatei. */
const deviceOnly = (k) => /^vc\.(sync|drive)\./.test(k) || k === 'vc.pulsoid.state';

export function exportAll() {
  const out = { _app: 'Henda', _exported: new Date().toISOString() };
  for (let i = 0; i < localStorage.length; i++) {
    const k = localStorage.key(i);
    if (k && k.startsWith(PREFIX) && k !== PREFIX + 'settings' && !deviceOnly(k)) out[k] = read(k.slice(PREFIX.length), null);
  }
  const s = settings.get();
  const clean = { ...s };
  for (const k of SECRET_KEYS) clean[k] = s[k] ? '(entfernt)' : '';
  out[PREFIX + 'settings'] = clean;
  return out;
}

/**
 * Liest eine mit „Als Datei sichern“ erzeugte Sicherung wieder ein (auch ältere Dateien
 * von „Vital Cockpit“). Nur Schlüssel mit „vc.“ werden übernommen; vorhandene Einträge
 * mit gleichem Namen werden ersetzt, alle anderen bleiben. Schlüssel und Tokens stehen nie
 * in der Sicherung – hier gespeicherte bleiben erhalten.
 */
export function importAll(data) {
  if (!data || typeof data !== 'object' || Array.isArray(data)) throw new Error('Keine gültige Sicherungsdatei.');
  const entries = Object.entries(data).filter(([k]) => typeof k === 'string' && k.startsWith(PREFIX) && k.length > PREFIX.length && !deviceOnly(k));
  if (!entries.length) throw new Error('In der Datei stehen keine Daten dieser App.');
  const cur = settings.get();
  const keep = Object.fromEntries(SECRET_KEYS.map((k) => [k, cur[k] || '']));
  let written = 0;
  const failed = [];
  for (const [k, v] of entries) {
    let value = v;
    if (k === PREFIX + 'settings') {
      if (!value || typeof value !== 'object' || Array.isArray(value)) continue;
      value = { ...DEFAULT_SETTINGS, ...value, ...keep };
    }
    if (value === null || value === undefined) continue;
    if (write(k.slice(PREFIX.length), value)) written++;
    else failed.push(k.slice(PREFIX.length));
  }
  return { written, failed, total: entries.length };
}

export function wipeAll() {
  const keys = [];
  for (let i = 0; i < localStorage.length; i++) {
    const k = localStorage.key(i);
    if (k && k.startsWith(PREFIX)) keys.push(k);
  }
  keys.forEach((k) => localStorage.removeItem(k));
}

// ---------- Henda 0.4: Training, Ernährung, Wetter ----------

function personalKey(name) {
  const p = PR.active(localStorage);
  return p?.isThisDevice ? name : `${name}.${encodeURIComponent(p.id)}`;
}

export const training = {
  get() {
    const t = read(personalKey('training'), {});
    return { goal: 'health', daysPerWeek: 4, notes: {}, sessions: [], cardio: [], ...t };
  },
  save(t) {
    return write(personalKey('training'), t);
  },
};

export const nutrition = {
  all() {
    return read(personalKey('nutrition'), []);
  },
  save(list) {
    // Nur die letzten 400 Tage behalten.
    const cutoff = new Date(Date.now() - 400 * 86400000).toISOString().slice(0, 10);
    return write(personalKey('nutrition'), list.filter((e) => e.date >= cutoff));
  },
};

/** Beschwerden-Tagebuch je Person: [{id, kind, label?, date, time, level, around, note}]. */
export const complaints = {
  all() {
    const list = read(personalKey('beschwerden'), []);
    return Array.isArray(list) ? list : [];
  },
  save(list) {
    return write(personalKey('beschwerden'), [...list].sort((a, b) => a.time - b.time));
  },
};

/** Weglass-Tests je Person: [{id, trigger, kind, label?, start, stopped?}]. */
export const foodTests = {
  all() {
    const list = read(personalKey('weglasstests'), []);
    return Array.isArray(list) ? list : [];
  },
  save(list) {
    return write(personalKey('weglasstests'), list);
  },
};

/** Beschwerden-Zeile auf der Essen-Seite zeigen? Gute Tage zeigen? */
export const complaintView = {
  get() {
    return { onFood: true, good: true, ...read('beschwerdenansicht', {}) };
  },
  save(patch) {
    return write('beschwerdenansicht', { ...this.get(), ...patch });
  },
};

export const weather = {
  get() {
    return { place: null, report: null, ...read('weather', {}) };
  },
  save(w) {
    return write('weather', w);
  },
};
