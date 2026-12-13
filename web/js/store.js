// Speicher der Web-App: alles bleibt im Browser dieses Geräts (localStorage).
// Nichts wird an einen eigenen Server geschickt.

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

function write(key, value) {
  try {
    localStorage.setItem(PREFIX + key, JSON.stringify(value));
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
  pulsoidToken: '',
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
    return read('notes', '');
  },
  set(text) {
    write('notes', String(text || '').slice(0, 4000));
  },
};

export function exportAll() {
  const out = {};
  for (let i = 0; i < localStorage.length; i++) {
    const k = localStorage.key(i);
    if (k && k.startsWith(PREFIX) && k !== PREFIX + 'settings') out[k] = read(k.slice(PREFIX.length), null);
  }
  const s = settings.get();
  out[PREFIX + 'settings'] = { ...s, claudeKey: s.claudeKey ? '(entfernt)' : '' };
  return out;
}

export function wipeAll() {
  const keys = [];
  for (let i = 0; i < localStorage.length; i++) {
    const k = localStorage.key(i);
    if (k && k.startsWith(PREFIX)) keys.push(k);
  }
  keys.forEach((k) => localStorage.removeItem(k));
}
