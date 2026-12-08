// Kernlogik der Web-App: reine Funktionen ohne Browser-Abhängigkeiten.
// Gleiche Formeln wie im Swift-Kern (Core/Live, Core/Metrics), damit iPhone-
// und Web-App dieselben Zahlen zeigen. Getestet mit `node --test web/test`.

// ---------- Hilfen ----------

export const clamp = (v, lo, hi) => Math.min(Math.max(v, lo), hi);
export const logistic = (x) => 1 / (1 + Math.exp(-x));

export function percentile(values, p) {
  if (!values.length) return null;
  const sorted = [...values].sort((a, b) => a - b);
  const pos = clamp(p, 0, 1) * (sorted.length - 1);
  const lo = Math.floor(pos);
  const hi = Math.ceil(pos);
  if (lo === hi) return sorted[lo];
  return sorted[lo] + (sorted[hi] - sorted[lo]) * (pos - lo);
}

export const mean = (values) => (values.length ? values.reduce((a, b) => a + b, 0) / values.length : null);

/** Dezimalzahl auf Deutsch („1,5“). */
export const dec = (v, digits = 1) => v.toFixed(digits).replace('.', ',');

/** Tagesschlüssel „2026-12-08“ in lokaler Zeit. */
export function dayKey(date) {
  const d = new Date(date);
  const m = String(d.getMonth() + 1).padStart(2, '0');
  const day = String(d.getDate()).padStart(2, '0');
  return `${d.getFullYear()}-${m}-${day}`;
}

export function clock(date) {
  const d = new Date(date);
  return `${String(d.getHours()).padStart(2, '0')}:${String(d.getMinutes()).padStart(2, '0')}`;
}

/** Minuten als „1:05“. */
export function hm(minutes) {
  const total = Math.round(minutes);
  const h = Math.floor(total / 60);
  const m = total % 60;
  return `${h}:${String(m).padStart(2, '0')}`;
}

// ---------- Bluetooth: Heart Rate Measurement (0x2A37) ----------

/**
 * Parst die Rohbytes der Standard-Charakteristik „Heart Rate Measurement“.
 * Byte 0 = Flags. Bit 0: Puls als UInt16 (sonst UInt8). Bit 1–2: Hautkontakt
 * (Bit 2 = unterstützt, Bit 1 = erkannt). Bit 3: Energie (UInt16, kJ).
 * Bit 4: RR-Intervalle (UInt16, 1/1024 s). Alles Little-Endian.
 * @param {Uint8Array|number[]} bytes
 * @returns {{bpm:number, sensorContact:boolean|null, energyKJ:number|null, rrMs:number[]}|null}
 */
export function parseHeartRate(bytes) {
  if (!bytes || bytes.length === 0) return null;
  const flags = bytes[0];
  let i = 1;
  const u16 = () => {
    if (i + 1 >= bytes.length) return null;
    const v = bytes[i] | (bytes[i + 1] << 8);
    i += 2;
    return v;
  };
  let bpm;
  if (flags & 0x01) {
    bpm = u16();
    if (bpm === null) return null;
  } else {
    if (i >= bytes.length) return null;
    bpm = bytes[i];
    i += 1;
  }
  const sensorContact = flags & 0x04 ? Boolean(flags & 0x02) : null;
  let energyKJ = null;
  if (flags & 0x08) {
    energyKJ = u16();
    if (energyKJ === null) return null;
  }
  const rrMs = [];
  if (flags & 0x10) {
    while (i + 1 < bytes.length) {
      const raw = u16();
      if (raw === null) break;
      rrMs.push((raw * 1000) / 1024);
    }
  }
  return { bpm, sensorContact, energyKJ, rrMs };
}

/** 0 bpm senden manche Geräte ohne Hautkontakt. */
export const isPlausible = (m) => m && m.bpm >= 25 && m.bpm <= 240 && m.sensorContact !== false;

// ---------- HRV aus RR-Intervallen (nur Brustgurte, nicht Fitbit Air) ----------

export function cleanRR(rr, previous = null) {
  let last = previous;
  let rejected = 0;
  const out = [];
  for (const v of rr) {
    if (v < 300 || v > 2000) continue;
    if (last !== null && Math.abs(v - last) / last > 0.2) {
      rejected += 1;
      if (rejected >= 3) {
        last = v;
        rejected = 0;
      }
      continue;
    }
    rejected = 0;
    out.push(v);
    last = v;
  }
  return out;
}

export function rmssd(rr) {
  if (rr.length < 8) return null;
  let sum = 0;
  for (let i = 1; i < rr.length; i++) sum += (rr[i] - rr[i - 1]) ** 2;
  return Math.sqrt(sum / (rr.length - 1));
}

// ---------- Profil, Zonen, Energie ----------

export const ZONE_BOUNDS = [0.2, 0.3, 0.45, 0.6, 0.72, 0.85];
export const ZONE_WEIGHTS = [0.5, 1, 2.5, 5, 8, 11];
export const ZONE_LABELS = ['Sehr leicht', 'Leicht', 'Moderat', 'Fordernd', 'Hart', 'Maximal'];
export const ZONE_COLORS = ['#35D0BA', '#35D0BA', '#2FD673', '#F5C542', '#FF9F4A', '#EF5350'];

/** Maxpuls nach Tanaka (208 − 0,7 × Alter), wenn keiner eingetragen ist. */
export const defaultMaxHR = (age) => Math.round(208 - 0.7 * age);

export function profileFrom(settings) {
  const age = Number(settings.age) || 30;
  return {
    age,
    sex: settings.sex || 'unspecified',
    weightKg: Number(settings.weightKg) || 75,
    heightCm: Number(settings.heightCm) || 175,
    restingHR: Number(settings.restingHR) || 60,
    maxHR: Number(settings.maxHR) || defaultMaxHR(age),
  };
}

export const reserve = (p) => Math.max(20, p.maxHR - p.restingHR);
export const fraction = (bpm, p) => (bpm - p.restingHR) / reserve(p);

/** Zone 0–5 (Karvonen); null = unterhalb (Ruhe/Alltag). */
export function zone(bpm, p) {
  const f = fraction(bpm, p);
  let z = null;
  ZONE_BOUNDS.forEach((b, i) => {
    if (f >= b) z = i;
  });
  return z;
}

export function zoneRange(z, p) {
  const lo = p.restingHR + ZONE_BOUNDS[z] * reserve(p);
  const hiF = z + 1 < ZONE_BOUNDS.length ? ZONE_BOUNDS[z + 1] : 1;
  const hi = p.restingHR + hiF * reserve(p);
  return [Math.round(lo), Math.round(Math.max(lo, hi))];
}

export const zoneLabel = (z) => (z === null ? 'Ruhe' : ZONE_LABELS[z]);

/** Grundumsatz kcal/Tag (Mifflin-St Jeor). */
export function basalKcalPerDay(p) {
  const base = 10 * p.weightKg + 6.25 * p.heightCm - 5 * p.age;
  if (p.sex === 'male') return base + 5;
  if (p.sex === 'female') return base - 161;
  return base - 78;
}

/** kcal/min aus dem Puls (Keytel 2005), mindestens Grundumsatz. Schätzung. */
export function kcalPerMinute(bpm, p) {
  const male = (-55.0969 + 0.6309 * bpm + 0.1988 * p.weightKg + 0.2017 * p.age) / 4.184;
  const female = (-20.4022 + 0.4472 * bpm - 0.1263 * p.weightKg + 0.074 * p.age) / 4.184;
  const active = p.sex === 'male' ? male : p.sex === 'female' ? female : (male + female) / 2;
  return Math.max(basalKcalPerDay(p) / 1440, active);
}

/** Belastung 0–21 aus gewichteten Zonenminuten. */
export const strainFromRaw = (raw, tau = 450) => (raw > 0 ? 21 * (1 - Math.exp(-raw / tau)) : 0);

// ---------- Laufende Sitzung ----------

export const MAX_GAP_SECONDS = 10;

export function newAccumulator() {
  return { start: null, last: null, count: 0, sum: 0, peak: 0, min: 0, zoneSeconds: [0, 0, 0, 0, 0, 0], restSeconds: 0, rawLoad: 0, kcal: 0 };
}

/** Fügt eine Probe hinzu (t in ms). Lücken > 10 s werden nicht aufintegriert. */
export function accumulate(acc, bpm, t, p) {
  let dt = 1;
  if (acc.last !== null) {
    const gap = (t - acc.last) / 1000;
    if (gap <= 0) return acc;
    dt = gap > MAX_GAP_SECONDS ? 1 : gap;
  } else {
    acc.start = t;
    acc.min = bpm;
  }
  acc.last = t;
  acc.count += 1;
  acc.sum += bpm;
  acc.peak = Math.max(acc.peak, bpm);
  acc.min = Math.min(acc.min, bpm);
  acc.kcal += (kcalPerMinute(bpm, p) * dt) / 60;
  const z = zone(bpm, p);
  if (z === null) acc.restSeconds += dt;
  else {
    acc.zoneSeconds[z] += dt;
    acc.rawLoad += (ZONE_WEIGHTS[z] * dt) / 60;
  }
  return acc;
}

export const accAverage = (acc) => (acc.count ? acc.sum / acc.count : null);
export const accStrain = (acc) => strainFromRaw(acc.rawLoad);
export const accTrackedSeconds = (acc) => acc.restSeconds + acc.zoneSeconds.reduce((a, b) => a + b, 0);

// ---------- Stress ----------

export const POPULATION_REFERENCE = { meanElevation: 18, sdElevation: 8, dayCount: 0, isPersonal: false };
export const ACTIVITY_FRACTION = 0.4;

/** Stress 0–3 aus der Puls-Erhöhung über dem Ruhepuls, relativ zur Referenz. */
export function stressValue(elevation, ref = POPULATION_REFERENCE) {
  const z = (elevation - ref.meanElevation) / Math.max(ref.sdElevation, 4);
  return clamp(3 * logistic(1.3 * z - 0.85), 0, 3);
}

export const stressBand = (v) => (v < 1 ? 'low' : v < 2 ? 'medium' : 'high');
export const BAND_LABEL = { low: 'Niedrig', medium: 'Mittel', high: 'Hoch' };
export const BAND_DATIVE = { low: 'niedrigem', medium: 'mittlerem', high: 'hohem' };
export const stressColor = (v) => (v < 1 ? '#2FD673' : v < 2 ? '#F5C542' : '#EF5350');
export const isActivity = (bpm, p) => fraction(bpm, p) >= ACTIVITY_FRACTION;

/**
 * Live-Stress aus den letzten zwei Minuten (Median über Ruhepuls).
 * samples: [{t, bpm}] chronologisch. Ergebnis: {kind:'measuring', secondsLeft} |
 * {kind:'moving'} | {kind:'value', value}.
 */
export function liveStress(samples, now, p, ref, { windowSeconds = 120, minimumSeconds = 60 } = {}) {
  const recent = samples.filter((s) => s.t >= now - windowSeconds * 1000);
  if (!recent.length) return { kind: 'measuring', secondsLeft: minimumSeconds };
  const span = (now - recent[0].t) / 1000;
  if (span < minimumSeconds) return { kind: 'measuring', secondsLeft: Math.max(1, Math.round(minimumSeconds - span)) };
  const median = percentile(recent.map((s) => s.bpm), 0.5);
  if (isActivity(median, p)) return { kind: 'moving' };
  return { kind: 'value', value: stressValue(median - p.restingHR, ref) };
}

export const WINDOW_MINUTES = 5;

/** 5-Minuten-Fenster aus Minutenwerten [{t, bpm}] (mindestens 2 Werte je Fenster). */
export function windows(minutes) {
  const buckets = new Map();
  const size = WINDOW_MINUTES * 60000;
  for (const s of minutes) {
    const idx = Math.floor(s.t / size);
    if (!buckets.has(idx)) buckets.set(idx, []);
    buckets.get(idx).push(s.bpm);
  }
  return [...buckets.keys()]
    .sort((a, b) => a - b)
    .map((idx) => ({ start: idx * size, values: buckets.get(idx) }))
    .filter((w) => w.values.length >= 2)
    .map((w) => ({ start: w.start, median: percentile(w.values, 0.5), count: w.values.length }));
}

/** Zustand eines Fensters: Workout (+20 min) oder Schlaf haben Vorrang. */
export function windowState(start, median, p, { sessions = [], sleep = [] } = {}) {
  const mid = start + (WINDOW_MINUTES * 60000) / 2;
  if (sessions.some((s) => s.kind === 'workout' && mid >= s.start && mid <= s.end + 20 * 60000)) return 'activity';
  if (sleep.some((s) => mid >= s.start && mid <= s.end)) return 'sleep';
  if (isActivity(median, p)) return 'activity';
  return 'stress';
}

/**
 * Persönliche Referenz aus früheren Tagen: Median und robuste Streuung der
 * ruhigen Wachfenster. Erst ab 3 Tagen mit je ≥ 2 h und ≥ 100 Fenstern.
 * days: [{minutes:[{t,bpm}], restingHR, sessions, sleep}]
 */
export function personalReference(days, p) {
  const elevations = [];
  let good = 0;
  for (const d of days.slice(-14)) {
    const rhr = d.restingHR ?? p.restingHR;
    const prof = { ...p, restingHR: rhr };
    let count = 0;
    for (const w of windows(d.minutes)) {
      if (windowState(w.start, w.median, prof, d) === 'stress') {
        elevations.push(w.median - rhr);
        count += 1;
      }
    }
    if (count >= 24) good += 1;
  }
  if (good < 3 || elevations.length < 100) return POPULATION_REFERENCE;
  const med = percentile(elevations, 0.5);
  const sd = Math.max(4, (percentile(elevations, 0.75) - percentile(elevations, 0.25)) / 1.349);
  return { meanElevation: med, sdElevation: sd, dayCount: good, isPersonal: true };
}

/**
 * Stresskurve eines Tages aus Minutenwerten.
 * Ergebnis null, wenn weniger als 30 Minutenwerte vorliegen.
 */
export function analyzeDay(minutes, p, ref, extra = {}) {
  if (minutes.length < 30) return null;
  const points = [];
  const bandMinutes = { low: 0, medium: 0, high: 0 };
  let sleepMinutes = 0;
  let activityMinutes = 0;
  for (const w of windows(minutes)) {
    const state = windowState(w.start, w.median, p, extra);
    if (state === 'activity') {
      points.push({ t: w.start, value: null, state, bpm: w.median });
      activityMinutes += WINDOW_MINUTES;
    } else {
      const value = stressValue(w.median - p.restingHR, ref);
      points.push({ t: w.start, value, state, bpm: w.median });
      if (state === 'sleep') sleepMinutes += WINDOW_MINUTES;
      else bandMinutes[stressBand(value)] += WINDOW_MINUTES;
    }
  }
  // Längste zusammenhängende Phase mit hohem Stress (Lücken ≤ 1 Fenster).
  let longest = null;
  let run = null;
  for (const pt of points) {
    const high = pt.state === 'stress' && pt.value !== null && pt.value >= 2;
    if (high) {
      const end = pt.t + WINDOW_MINUTES * 60000;
      if (run && pt.t - run.end <= WINDOW_MINUTES * 60000) run = { start: run.start, end, peak: Math.max(run.peak, pt.value) };
      else run = { start: pt.t, end, peak: pt.value };
      if (!longest || run.end - run.start > longest.end - longest.start) longest = { ...run };
    } else if (pt.state === 'stress') {
      run = null;
    }
  }
  const stressPts = points.filter((x) => x.state === 'stress' && x.value !== null);
  return {
    points,
    bandMinutes,
    sleepMinutes,
    activityMinutes,
    longestHigh: longest,
    current: stressPts.length ? stressPts[stressPts.length - 1] : null,
    average: stressPts.length ? mean(stressPts.map((x) => x.value)) : null,
    reference: ref,
  };
}

/** Zusammenfassung wie in der iPhone-App. */
export function stressSummary(day) {
  const total = day.bandMinutes.low + day.bandMinutes.medium + day.bandMinutes.high;
  if (total === 0) return 'Heute gibt es noch keine ruhigen Wachphasen mit Puls – daher noch kein Stresswert.';
  const dominant = ['low', 'medium', 'high'].reduce((a, b) => (day.bandMinutes[b] > day.bandMinutes[a] ? b : a), 'low');
  let text = `Du warst die meiste Zeit im Bereich mit ${BAND_DATIVE[dominant]} Stress.`;
  if (day.longestHigh) {
    const minutes = Math.round((day.longestHigh.end - day.longestHigh.start) / 60000);
    text += ` Dein längster Zeitraum mit hohem Stress begann um ${clock(day.longestHigh.start)} und dauerte ${minutes} Minuten.`;
  } else {
    text += ' Es gab keinen Zeitraum mit hohem Stress.';
  }
  return text;
}

/**
 * Typische Minuten je Stressbereich für einen Wochentag: Median der gleichen
 * Wochentage (1–8 Wochen zurück) mit ≥ 4 h ruhiger Wachzeit; sonst null.
 */
export function typicalBandMinutes(pastDays) {
  const usable = pastDays.filter((d) => d && d.bandMinutes.low + d.bandMinutes.medium + d.bandMinutes.high >= 240);
  if (!usable.length) return null;
  const out = {};
  for (const b of ['low', 'medium', 'high']) out[b] = percentile(usable.map((d) => d.bandMinutes[b]), 0.5);
  return out;
}

// ---------- Minuten-Aggregation ----------

/** Fasst Rohproben [{t,bpm}] zu Minutenmedianen zusammen. */
export function toMinutes(samples) {
  const buckets = new Map();
  for (const s of samples) {
    const m = Math.floor(s.t / 60000);
    if (!buckets.has(m)) buckets.set(m, []);
    buckets.get(m).push(s.bpm);
  }
  return [...buckets.keys()].sort((a, b) => a - b).map((m) => ({ t: m * 60000, bpm: Math.round(percentile(buckets.get(m), 0.5)) }));
}

// ---------- Atemmuster ----------

export const BREATHING_PATTERNS = [
  { id: 'resonance', title: 'Resonanz (5,5/min)', detail: '5,5 s ein, 5,5 s aus · 5,5 Atemzüge/min – maximale Pulsschwankung', phases: [['Einatmen', 5.5], ['Ausatmen', 5.5]] },
  { id: 'calm', title: 'Runterfahren (4–6)', detail: '4 s ein, 6 s aus · lange Ausatmung zum Runterkommen', phases: [['Einatmen', 4], ['Ausatmen', 6]] },
  { id: 'box', title: 'Box (4-4-4-4)', detail: '4 s ein, 4 halten, 4 aus, 4 halten · Fokus', phases: [['Einatmen', 4], ['Halten', 4], ['Ausatmen', 4], ['Halten', 4]] },
];

/** Wo im Atemzyklus man nach `elapsed` Sekunden ist. */
export function breathingPhase(pattern, elapsed) {
  const cycle = pattern.phases.reduce((a, [, s]) => a + s, 0);
  let t = elapsed % cycle;
  for (let i = 0; i < pattern.phases.length; i++) {
    const [name, len] = pattern.phases[i];
    if (t < len) return { name, index: i, left: len - t, frac: t / len, cycle: Math.floor(elapsed / cycle) };
    t -= len;
  }
  return { name: pattern.phases[0][0], index: 0, left: pattern.phases[0][1], frac: 0, cycle: 0 };
}

// ---------- Coach-Verlauf ----------

/** Beginnt mit Nutzer-Nachricht, Rollen wechseln sich ab (wie Swift). */
export function alternating(messages) {
  const out = [];
  for (const m of messages) {
    if (!out.length && m.role !== 'user') continue;
    const last = out[out.length - 1];
    if (last && last.role === m.role) last.text += `\n\n${m.text}`;
    else out.push({ role: m.role, text: m.text });
  }
  return out;
}
