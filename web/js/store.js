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

// Öffentliche OAuth-Client-ID (Typ „Webanwendung“) für die Google-Anmeldung auf
// https://mxxcxl.github.io. Client-IDs sind kein Geheimnis; das Client-Secret wird
// im Browser nicht gebraucht und steht nirgends im Code. Eigene ID unter „Mehr“ möglich.
export const DEFAULT_GOOGLE_CLIENT_ID = '100140682288-hm8oqlmuuusis0qe7p7lab1r80ees42l.apps.googleusercontent.com';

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
  googleClientId: DEFAULT_GOOGLE_CLIENT_ID,
  claudeKey: '',
  geminiKey: '',
  geminiModel: 'gemini-2.5-flash',
  coachEngine: 'auto',
  pulsoidToken: '',
  pulsoidExpires: 0,
  pal: 1.55,
  sleepGoalH: '',
  treadKmh: 8,
  treadIncline: 1,
};

export const settings = {
  get() {
    const s = { ...DEFAULT_SETTINGS, ...read('settings', {}) };
    // Früher gespeichertes leeres Feld → vorbelegte Client-ID verwenden.
    if (!String(s.googleClientId || '').trim()) s.googleClientId = DEFAULT_GOOGLE_CLIENT_ID;
    return s;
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
  const out = { _app: 'Henda', _exported: new Date().toISOString() };
  for (let i = 0; i < localStorage.length; i++) {
    const k = localStorage.key(i);
    if (k && k.startsWith(PREFIX) && k !== PREFIX + 'settings') out[k] = read(k.slice(PREFIX.length), null);
  }
  const s = settings.get();
  // Schlüssel und Zugangs-Token gehören nicht in eine Datei, die man herumschickt.
  out[PREFIX + 'settings'] = { ...s, claudeKey: s.claudeKey ? '(entfernt)' : '', geminiKey: s.geminiKey ? '(entfernt)' : '', pulsoidToken: '', pulsoidExpires: 0 };
  return out;
}

/**
 * Liest eine mit „Als Datei sichern“ erzeugte Sicherung wieder ein (auch ältere Dateien
 * von „Vital Cockpit“). Nur Schlüssel mit „vc.“ werden übernommen; vorhandene Einträge
 * mit gleichem Namen werden ersetzt, alle anderen bleiben. Claude-/Gemini-Schlüssel und
 * Pulsoid-Token stehen nie in der Sicherung – hier gespeicherte bleiben erhalten.
 */
export function importAll(data) {
  if (!data || typeof data !== 'object' || Array.isArray(data)) throw new Error('Keine gültige Sicherungsdatei.');
  const entries = Object.entries(data).filter(([k]) => typeof k === 'string' && k.startsWith(PREFIX) && k.length > PREFIX.length);
  if (!entries.length) throw new Error('In der Datei stehen keine Daten dieser App.');
  const cur = settings.get();
  const keep = { claudeKey: cur.claudeKey || '', geminiKey: cur.geminiKey || '', pulsoidToken: cur.pulsoidToken || '', pulsoidExpires: cur.pulsoidExpires || 0 };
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

export const training = {
  get() {
    const t = read('training', {});
    return { goal: 'health', daysPerWeek: 4, notes: {}, sessions: [], cardio: [], ...t };
  },
  save(t) {
    return write('training', t);
  },
};

export const nutrition = {
  all() {
    return read('nutrition', []);
  },
  save(list) {
    // Nur die letzten 400 Tage behalten.
    const cutoff = new Date(Date.now() - 400 * 86400000).toISOString().slice(0, 10);
    return write('nutrition', list.filter((e) => e.date >= cutoff));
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
