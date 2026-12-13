// Auswertungen für „Heute“, „Trends“ und den Arztbericht: Bereitschaft (Readiness),
// Schlafbedarf, Tagesempfehlung, Wochenbericht, Fitness (VO₂max, Fitnessalter,
// Form/Frische), Energiebedarf und Tages-Check-in.
// Reine Rechenfunktionen ohne Browser-Zugriff – testbar mit node --test.
// Wichtig: Das sind eigene, offen beschriebene Formeln – nicht die von WHOOP oder Fitbit.

import { median, welchT, edwardsTrimp } from './health.js';

const fin = Number.isFinite;
const clamp = (v, lo, hi) => Math.min(hi, Math.max(lo, v));
const mean = (xs) => (xs.length ? xs.reduce((s, x) => s + x, 0) / xs.length : null);
const DAY = 86400000;

export const dayNum = (k) => Math.floor(Date.parse(`${k}T12:00:00Z`) / DAY);
export function addDays(key, n) {
  const d = new Date(`${key}T12:00:00Z`);
  d.setUTCDate(d.getUTCDate() + n);
  return d.toISOString().slice(0, 10);
}
const minutesOfDay = (ms) => {
  const d = new Date(ms);
  return d.getHours() * 60 + d.getMinutes();
};

// ---------- Tage zusammenführen ----------

/**
 * WHOOP-Nächte, Apple-Health-Tage und Google-Tage zu einem Objekt {Datum: {rhr, hrv, sleepMin, …}}.
 * WHOOP hat Vorrang; Google ergänzt fehlende Werte. Datum = Tag des Aufwachens.
 */
export function mergeDays(whoop = {}, google = {}, apple = {}) {
  const out = {};
  for (const [k, d] of Object.entries(whoop || {})) out[k] = { ...d };
  // Apple Health (Kurzbefehl) füllt Lücken nach WHOOP; HRV bleibt als SDNN getrennt (nicht mit RMSSD mischen).
  for (const [k, a] of Object.entries(apple || {})) {
    const d = out[k] || {};
    const merged = { ...d };
    for (const [f, v] of Object.entries(a)) if (f !== 'src' && (merged[f] === undefined || merged[f] === null)) merged[f] = v;
    out[k] = merged;
  }
  for (const [k, g] of Object.entries(google || {})) {
    const d = out[k] || {};
    const episodes = (g.sleep || []).filter((s) => fin(s.start) && fin(s.end) && s.end > s.start);
    const main = episodes.sort((a, b) => b.end - b.start - (a.end - a.start))[0];
    const merged = {
      ...d,
      rhr: d.rhr ?? g.restingHR ?? null,
      hrv: d.hrv ?? g.hrv ?? null,
      sleepMin: d.sleepMin ?? g.mainSleepMinutes ?? null,
      steps: d.steps ?? g.steps ?? null,
      onsetMin: d.onsetMin ?? (main ? minutesOfDay(main.start) : null),
      wakeMin: d.wakeMin ?? (main ? minutesOfDay(main.end) : null),
    };
    if ([merged.rhr, merged.hrv, merged.sleepMin, merged.steps].some(fin) || out[k]) out[k] = merged;
  }
  return out;
}

// ---------- Bereitschaft ----------

export const READINESS_WEIGHTS = { hrv: 0.45, rhr: 0.25, sleep: 0.3 };
export const bandOf = (score) => (score >= 67 ? 'gruen' : score >= 34 ? 'gelb' : 'rot');
export const BAND_TEXT = { gruen: 'Bereit', gelb: 'Mittel', rot: 'Erholung nötig' };
export const BAND_COLOR = { gruen: '#2FD673', gelb: '#F5C542', rot: '#EF5350' };

/** Empfohlener Schlaf in Minuten: Mitte der Empfehlung (18–64 J.: 7–9 h). */
export const baseSleepNeed = (age) => (age < 18 ? 540 : age < 65 ? 480 : 450);

/** Punkte für Schlaf im Verhältnis zum Bedarf: 100 % → 90, 85 % → 68, 70 % → 45. */
export function sleepScore(sleepMin, needMin) {
  const r = sleepMin / needMin;
  return r >= 1 ? clamp(90 + (r - 1) * 50, 0, 100) : clamp(90 - (1 - r) * 150, 0, 100);
}

/**
 * Bereitschaft 0–100 für die Nacht `key` gegen die eigenen Werte der 28 Nächte davor.
 * HRV (log, 45 %), Ruhepuls (25 %) und Schlaf gegen Bedarf (30 %); fehlende Teile werden
 * herausgerechnet. Erhöhte Atemfrequenz zieht 10 Punkte ab. null = zu wenig Daten.
 */
export function readinessFor(days, key, { sleepNeed = 480, lookback = 28, minBaseline = 3 } = {}) {
  const d = days?.[key];
  if (!d) return null;
  const prior = Object.keys(days).filter((k) => k < key && dayNum(key) - dayNum(k) <= lookback).map((k) => days[k]);
  const parts = [];
  // HRV: RMSSD (WHOOP/Google) bevorzugt; sonst SDNN aus Apple Health gegen die eigene SDNN-Basis.
  const hrvField = fin(d.hrv) && d.hrv > 0 ? 'hrv' : fin(d.hrvSdnn) && d.hrvSdnn > 0 ? 'hrvSdnn' : null;
  if (hrvField) {
    const hist = prior.map((p) => p[hrvField]).filter((v) => fin(v) && v > 0).map(Math.log);
    if (hist.length >= minBaseline) {
      const m = median(hist);
      const sd = Math.max(median(hist.map((x) => Math.abs(x - m))) * 1.4826, 0.08);
      const z = (Math.log(d[hrvField]) - m) / sd;
      parts.push({ key: 'hrv', label: hrvField === 'hrv' ? 'HRV' : 'HRV (SDNN)', unit: 'ms', value: d[hrvField], baseline: Math.exp(m), z, score: clamp(72 + 18 * z, 0, 100), n: hist.length });
    }
  }
  if (fin(d.rhr)) {
    const hist = prior.map((p) => p.rhr).filter(fin);
    if (hist.length >= minBaseline) {
      const m = median(hist);
      const sd = Math.max(median(hist.map((x) => Math.abs(x - m))) * 1.4826, 2);
      const z = (d.rhr - m) / sd;
      parts.push({ key: 'rhr', label: 'Ruhepuls', unit: 'bpm', value: d.rhr, baseline: m, z, score: clamp(72 - 18 * z, 0, 100), n: hist.length });
    }
  }
  const heart = parts.length;
  if (fin(d.sleepMin) && d.sleepMin > 0) parts.push({ key: 'sleep', label: 'Schlaf', unit: 'min', value: d.sleepMin, baseline: sleepNeed, score: sleepScore(d.sleepMin, sleepNeed) });
  if (!heart) return null;
  let penalty = 0;
  if (fin(d.resp)) {
    const hist = prior.map((p) => p.resp).filter(fin);
    if (hist.length >= minBaseline && d.resp - median(hist) >= 1) penalty = 10;
  }
  const wsum = parts.reduce((s, p) => s + READINESS_WEIGHTS[p.key], 0);
  const raw = parts.reduce((s, p) => s + READINESS_WEIGHTS[p.key] * p.score, 0) / wsum;
  const score = Math.round(clamp(raw - penalty, 0, 100));
  const n = Math.min(...parts.filter((p) => p.n).map((p) => p.n));
  return { key, score, band: bandOf(score), parts, penalty, baselineN: n, provisional: n < 14 };
}

/** Bereitschaft für heute (letzte Nacht); stale = neueste Nacht ist älter als gestern. */
export function readiness(days, todayKey, opts) {
  const keys = Object.keys(days || {}).filter((k) => k <= todayKey).sort().reverse();
  for (const k of keys.slice(0, 3)) {
    const r = readinessFor(days, k, opts);
    if (r) return { ...r, stale: dayNum(todayKey) - dayNum(k) > 1, isToday: k === todayKey };
  }
  return null;
}

export function readinessSeries(days, opts) {
  return Object.keys(days || {}).sort().map((k) => readinessFor(days, k, opts)).filter(Boolean).map((r) => ({ key: r.key, v: r.score }));
}

// ---------- Schlafbedarf ----------

/**
 * Schlafbedarf heute Nacht = Grundbedarf + ¼ der Schlafschuld der letzten 7 Nächte (max. 1 h)
 * + Zuschlag nach hartem Training. Faustregel, kein Messwert.
 */
export function sleepPlan(days, todayKey, { age = 30, goalMin = null, loadToday = 0 } = {}) {
  const base = goalMin || baseSleepNeed(age);
  const keys = Object.keys(days || {}).filter((k) => k <= todayKey && dayNum(todayKey) - dayNum(k) < 7 && fin(days[k].sleepMin)).sort();
  const last = keys.length ? days[keys.at(-1)] : null;
  if (keys.length < 3) return { base, nights: keys.length, debt: null, tonight: base, last: last?.sleepMin ?? null, lastKey: keys.at(-1) || null, bedtime: null, wakeMedian: null };
  const net = keys.reduce((s, k) => s + (base - days[k].sleepMin), 0);
  const debt = Math.max(0, Math.round(net));
  const extraLoad = loadToday >= 150 ? 20 : loadToday >= 80 ? 10 : 0;
  const tonight = base + Math.min(60, Math.round(debt / 4)) + extraLoad;
  const wakes = Object.keys(days).filter((k) => k <= todayKey && dayNum(todayKey) - dayNum(k) < 14).map((k) => days[k].wakeMin).filter(fin);
  const wakeMedian = wakes.length >= 3 ? median(wakes) : null;
  const bedtime = wakeMedian === null ? null : (((wakeMedian - tonight - 15) % 1440) + 1440) % 1440;
  return { base, nights: keys.length, debt, avg: mean(keys.map((k) => days[k].sleepMin)), tonight, extraLoad, last: last.sleepMin, lastKey: keys.at(-1), bedtime, wakeMedian };
}

// ---------- Trainingslast ----------

/** TRIMP einer Web-Sitzung aus Zonenminuten (Näherung an Edwards: Gewichte 0,5–5). */
export const SESSION_WEIGHTS = [0.5, 1, 2, 3, 4, 5];
export const sessionTrimp = (s) => (s.zoneMinutes || []).reduce((sum, m, i) => sum + (m || 0) * SESSION_WEIGHTS[i], 0);

const whoopStart = (w) => (w.start ? Date.parse(String(w.start).replace(' ', 'T')) : NaN);

/**
 * Alle Trainings als [{date, load, title, source}] – WHOOP-Trainings und eigene Workouts.
 * Eine Web-Sitzung, die höchstens 15 min neben einem WHOOP-Training startet, zählt nicht doppelt.
 */
export function trainingItems(workouts = [], sessions = [], dayKeyOf) {
  const items = workouts.map((w) => ({ date: w.date, t: whoopStart(w), load: edwardsTrimp(w), title: w.name || 'Training', source: 'WHOOP' }));
  for (const s of sessions) {
    if (s.kind !== 'workout') continue;
    const date = dayKeyOf ? dayKeyOf(s.start) : new Date(s.start).toISOString().slice(0, 10);
    if (items.some((w) => w.source === 'WHOOP' && w.date === date && fin(w.t) && Math.abs(w.t - s.start) < 15 * 60000)) continue;
    items.push({ date, t: s.start, load: sessionTrimp(s), title: s.title || 'Workout', source: 'App' });
  }
  return items.filter((x) => x.date && fin(x.load));
}

/**
 * Fitness (CTL, 42 Tage), Ermüdung (ATL, 7 Tage) und Form (TSB = CTL − ATL) als
 * exponentiell gleitende Mittel der Tageslast, beide gestartet beim Mittel der ersten 4 Wochen. Form bezieht sich auf heute früh (vor heutigem Training).
 * tsbPct = Form in % der Fitness, weil TRIMP-Zahlen nicht mit TSS-Grenzen vergleichbar sind.
 */
export function fitnessFatigue(items, todayKey, { keep = 90 } = {}) {
  const loads = new Map();
  for (const x of items || []) loads.set(x.date, (loads.get(x.date) || 0) + x.load);
  if (!loads.size) return null;
  const first = Math.min(...[...loads.keys()].map(dayNum));
  const end = dayNum(todayKey);
  if (first > end) return null;
  const kC = 1 - Math.exp(-1 / 42);
  const kA = 1 - Math.exp(-1 / 7);
  // Startwert = mittlere Tageslast der ersten 4 Wochen. Ohne ihn startet die 42-Tage-Fitness bei 0
  // und jede kurze Historie sähe monatelang „ermüdet“ aus.
  const seedDays = Math.min(28, end - first + 1);
  let seed = 0;
  for (const [k, v] of loads) if (dayNum(k) - first < seedDays) seed += v;
  seed /= seedDays;
  let ctl = seed;
  let atl = seed;
  let morning = { ctl, atl };
  const series = [];
  for (let n = first; n <= end; n++) {
    const key = new Date(n * DAY + DAY / 2).toISOString().slice(0, 10);
    if (n === end) morning = { ctl, atl };
    const load = loads.get(key) || 0;
    ctl += (load - ctl) * kC;
    atl += (load - atl) * kA;
    series.push({ key, load, ctl, atl, tsb: ctl - atl });
  }
  const tsb = morning.ctl - morning.atl;
  const tsbPct = morning.ctl > 1 ? (tsb / morning.ctl) * 100 : null;
  const spanDays = end - first;
  const lastLoad = Math.max(...[...loads.entries()].filter(([, v]) => v > 0).map(([k]) => dayNum(k)));
  const daysSinceLoad = fin(lastLoad) ? end - lastLoad : null;
  let verdict = 'zu-wenig-daten';
  // Ohne Training in den letzten 10 Tagen sagt das Modell nichts über die Form (Pause oder fehlende Daten).
  if (daysSinceLoad === null || daysSinceLoad > 10) verdict = 'veraltet';
  else if (spanDays >= 28 && tsbPct !== null) verdict = tsbPct > 10 ? 'frisch' : tsbPct >= -10 ? 'ausgeglichen' : tsbPct >= -30 ? 'aufbau' : 'ermuedet';
  return { ctl: morning.ctl, atl: morning.atl, tsb, tsbPct, verdict, spanDays, daysSinceLoad, series: series.slice(-keep) };
}

/** Akut : chronisch (7 Tage gegen Wochenmittel der 28 Tage) aus allen Trainings; ratio erst ab 21 Tagen Verlauf. */
export function acwr(items, todayKey) {
  const age = (k) => dayNum(todayKey) - dayNum(k);
  const list = (items || []).filter((x) => age(x.date) >= 0);
  if (!list.length) return null;
  const acute = list.filter((x) => age(x.date) < 7).reduce((s, x) => s + x.load, 0);
  const chronic = list.filter((x) => age(x.date) < 28).reduce((s, x) => s + x.load, 0) / 4;
  const span = Math.max(...list.map((x) => age(x.date)));
  return { acute, chronic, ratio: span >= 21 && chronic > 0 ? acute / chronic : null, spanDays: span };
}

export const FORM_TEXT = {
  'zu-wenig-daten': 'Noch zu wenig Verlauf (braucht ≥ 4 Wochen Trainings).',
  veraltet: 'Seit über 10 Tagen keine Trainingsdaten – Form nicht bewertbar (Pause oder Trainings nicht erfasst).',
  frisch: 'Frisch – gute Zeit für eine harte Einheit oder einen Test.',
  ausgeglichen: 'Ausgeglichen – normales Training passt.',
  aufbau: 'Im Aufbau – müde, aber im üblichen Rahmen.',
  ermuedet: 'Stark ermüdet – Erholungstage einplanen.',
};

// ---------- Tagesempfehlung ----------

const hrr = (p, f) => Math.round(p.restingHR + f * Math.max(20, p.maxHR - p.restingHR));

/**
 * Trainingsempfehlung für heute aus Bereitschaft, Frühwarnung, ACWR und Form.
 * level: pause | locker | moderat | hart | offen.
 */
export function dailyPlan({ readiness: r = null, warning = null, acwr = null, form = null, profile }) {
  const reasons = [];
  let level = 'offen';
  if (r && !r.stale) {
    level = r.band === 'gruen' ? 'hart' : r.band === 'gelb' ? 'moderat' : 'locker';
    reasons.push(`Bereitschaft ${r.score}`);
  }
  if (warning?.status === 'warnung') {
    level = 'pause';
    reasons.push('Frühwarnung: 2 Nächte mit auffälligen Werten');
  } else if (warning?.status === 'achtung' && (level === 'hart' || level === 'offen')) {
    level = 'moderat';
    reasons.push('letzte Nacht auffällige Werte');
  }
  if (fin(acwr) && acwr > 1.5 && (level === 'hart' || level === 'offen')) {
    level = 'moderat';
    reasons.push(`Belastung schnell gestiegen (ACWR ${acwr.toFixed(2).replace('.', ',')})`);
  }
  if (form?.verdict === 'ermuedet' && (level === 'hart' || level === 'offen')) {
    level = 'moderat';
    reasons.push('Form: stark ermüdet');
  }
  const p = profile;
  const plans = {
    pause: { title: 'Pause oder Spaziergang', text: 'Heute nur Bewegung im Alltag, Spaziergang, Dehnen. Früh schlafen, viel trinken. Werden die Werte morgen besser, langsam wieder einsteigen.', hr: null },
    locker: { title: 'Locker: Grundlage', text: '30–45 min sehr ruhig (Gehen, lockeres Rad, Laufband mit Steigung). Du solltest ganz normal sprechen können.', hr: [hrr(p, 0.3), hrr(p, 0.5)] },
    moderat: { title: 'Moderat: Zone 2 oder Technik', text: '40–60 min gleichmäßig (Zone 2) oder Krafttraining mit normalem Gewicht. Keine Intervalle bis zur Erschöpfung.', hr: [hrr(p, 0.5), hrr(p, 0.65)] },
    hart: { title: 'Hart möglich', text: 'Gute Voraussetzungen für Intervalle (z. B. 4 × 4 min hart, 3 min locker dazwischen) oder schweres Krafttraining. Gut aufwärmen.', hr: [hrr(p, 0.8), hrr(p, 0.92)] },
    offen: { title: 'Nach Gefühl', text: 'Für eine Empfehlung fehlen aktuelle Nachtwerte (Ruhepuls/HRV). Führe den Apple-Health-Kurzbefehl aus, verbinde Google oder importiere den WHOOP-Export unter „Körper“. Bis dahin: fühlst du dich frisch, ist eine fordernde Einheit okay.', hr: null },
  };
  return { level, ...plans[level], reasons };
}

// ---------- Wochenbericht ----------

const WEEK_METRICS = [
  { key: 'rhr', label: 'Ruhepuls', unit: 'bpm', better: -1, digits: 0 },
  { key: 'hrv', label: 'HRV', unit: 'ms', better: 1, digits: 0 },
  { key: 'sleepMin', label: 'Schlaf', unit: 'min', better: 1, digits: 0 },
  { key: 'recovery', label: 'WHOOP-Erholung', unit: '%', better: 1, digits: 0 },
  { key: 'steps', label: 'Schritte', unit: '', better: 1, digits: 0 },
];

/** Letzte 7 Tage gegen die 7 Tage davor. */
export function weeklyReport(days, todayKey, items = []) {
  const age = (k) => dayNum(todayKey) - dayNum(k);
  const rows = [];
  for (const m of WEEK_METRICS) {
    const now = Object.keys(days || {}).filter((k) => age(k) >= 0 && age(k) < 7).map((k) => days[k][m.key]).filter(fin);
    const prev = Object.keys(days || {}).filter((k) => age(k) >= 7 && age(k) < 14).map((k) => days[k][m.key]).filter(fin);
    if (!now.length) continue;
    const a = mean(now);
    const b = prev.length ? mean(prev) : null;
    const diff = b === null ? null : a - b;
    rows.push({ ...m, now: a, prev: b, diff, n: now.length, good: diff === null || Math.abs(diff) < 1e-9 ? null : Math.sign(diff) === m.better });
  }
  const wNow = items.filter((x) => age(x.date) >= 0 && age(x.date) < 7);
  const wPrev = items.filter((x) => age(x.date) >= 7 && age(x.date) < 14);
  const training = { count: wNow.length, load: wNow.reduce((s, x) => s + x.load, 0), prevCount: wPrev.length, prevLoad: wPrev.reduce((s, x) => s + x.load, 0) };
  return { rows, training };
}

// ---------- Fitness ----------

/** VO₂max nach Uth et al. 2004: 15,3 × Maxpuls / Ruhepuls (ml/kg/min). Grob, ±10–15 %. */
export const vo2maxUth = (maxHR, restHR) => (fin(maxHR) && fin(restHR) && restHR > 25 ? (15.3 * maxHR) / restHR : null);

/**
 * VO₂max aus einem gleichmäßigen Laufband-Abschnitt: ACSM-Formel für den Sauerstoffbedarf
 * und Herzfrequenz-Reserve ≈ VO₂-Reserve (Swain 1997). Nur 40–95 % HFR; Gehen < 6,5 km/h,
 * Laufen ≥ 7,5 km/h, dazwischen keine Schätzung.
 */
export function vo2FromTreadmill(kmh, incline, bpm, restHR, maxHR) {
  const v = (kmh * 1000) / 60;
  const g = Math.max(0, incline || 0) / 100;
  let vo2;
  if (kmh >= 7.5) vo2 = 0.2 * v + 0.9 * v * g + 3.5;
  else if (kmh >= 2.5 && kmh < 6.5) vo2 = 0.1 * v + 1.8 * v * g + 3.5;
  else return null;
  const f = (bpm - restHR) / (maxHR - restHR);
  if (!(f >= 0.4 && f <= 0.95)) return null;
  return 3.5 + (vo2 - 3.5) / f;
}

/**
 * Durchschnittliche VO₂max gesunder Norweger (HUNT, Loe et al. 2013, PLoS One,
 * doi:10.1371/journal.pone.0064319): 20–29 J. Männer 54,4, Frauen 43,0, danach etwa −3,5 je Jahrzehnt.
 */
export function vo2Norm(age, sex) {
  const base = sex === 'male' ? 54.4 : sex === 'female' ? 43.0 : 48.7;
  return base - 0.35 * (age - 25);
}

/** Alter, in dem der Durchschnitt deine VO₂max hat. Näherung, gerundet; < 20 als 19 gekappt. */
export function fitnessAge(vo2, sex) {
  if (!fin(vo2)) return null;
  const base = sex === 'male' ? 54.4 : sex === 'female' ? 43.0 : 48.7;
  return Math.round(clamp(25 + (base - vo2) / 0.35, 19, 90));
}

// ---------- Energie ----------

export const PAL = [
  { v: 1.4, label: 'Wenig Bewegung (Büro, kaum Sport)' },
  { v: 1.55, label: 'Mäßig (3× Sport/Woche)' },
  { v: 1.7, label: 'Aktiv (5× Sport oder Stehberuf)' },
  { v: 1.9, label: 'Sehr aktiv (täglich hart, körperliche Arbeit)' },
];

/** Grundumsatz (Mifflin-St Jeor), Gesamtbedarf (× Aktivitätsfaktor), Protein 1,6–2,2 g/kg. */
export function energy({ weightKg, heightCm, age, sex, pal = 1.55 }) {
  if (!fin(weightKg) || !fin(heightCm) || !fin(age)) return null;
  const base = 10 * weightKg + 6.25 * heightCm - 5 * age;
  const bmr = sex === 'male' ? base + 5 : sex === 'female' ? base - 161 : base - 78;
  const tdee = bmr * pal;
  return { bmr, tdee, pal, proteinLo: 1.6 * weightKg, proteinHi: 2.2 * weightKg, fatMin: 0.8 * weightKg, gain: tdee + 250, cut: tdee - 400 };
}

/**
 * Gewichtstrend der letzten Wochen (lineare Regression). kcalPerDay ≈ Energiebilanz
 * (7700 kcal je kg – grobe Näherung, Wasser verfälscht kurze Zeiträume).
 */
export function weightTrend(body, todayKey, { days = 28 } = {}) {
  const pts = (body || []).filter((b) => fin(b.weight) && b.date <= todayKey && dayNum(todayKey) - dayNum(b.date) <= days).map((b) => ({ x: dayNum(b.date), y: b.weight }));
  if (pts.length < 3) return null;
  const span = Math.max(...pts.map((p) => p.x)) - Math.min(...pts.map((p) => p.x));
  if (span < 10) return null;
  const mx = mean(pts.map((p) => p.x));
  const my = mean(pts.map((p) => p.y));
  const sxx = pts.reduce((s, p) => s + (p.x - mx) ** 2, 0);
  const slope = pts.reduce((s, p) => s + (p.x - mx) * (p.y - my), 0) / sxx;
  return { perWeek: slope * 7, kcalPerDay: slope * 7700, n: pts.length, spanDays: span };
}

// ---------- Tages-Check-in ----------

export const CHECKIN = [
  { key: 'koffein', q: 'Koffein nach 14 Uhr' },
  { key: 'alkohol', q: 'Alkohol' },
  { key: 'spaet', q: 'Spät gegessen (< 2 h vorm Schlafen)' },
  { key: 'handy', q: 'Handy im Bett' },
  { key: 'training', q: 'Training' },
  { key: 'spaettraining', q: 'Hartes Training nach 20 Uhr' },
  { key: 'stress', q: 'Stressiger Tag' },
  { key: 'licht', q: 'Morgens ≥ 10 min Tageslicht' },
  { key: 'kreatin', q: 'Kreatin' },
  { key: 'sauna', q: 'Sauna' },
];

const CHECKIN_OUTCOMES = [
  { key: 'hrv', label: 'HRV', unit: 'ms', better: 1, digits: 0 },
  { key: 'rhr', label: 'Ruhepuls', unit: 'bpm', better: -1, digits: 1 },
  { key: 'sleepMin', label: 'Schlaf', unit: 'min', better: 1, digits: 0 },
  { key: 'recovery', label: 'Erholung', unit: '%', better: 1, digits: 0 },
];

/**
 * Check-in eines Tages (Datum D) gegen die folgende Nacht (Aufwachtag D+1).
 * „Deutlich“ erst ab je minN Ja- und Nein-Tagen und |t| ≥ 2. Zusammenhang, kein Beweis.
 */
export function checkinEffects(checkins, days, { minN = 5 } = {}) {
  const out = [];
  for (const c of CHECKIN) {
    const yes = [];
    const no = [];
    for (const [date, entry] of Object.entries(checkins || {})) {
      const ans = entry?.habits?.[c.key];
      if (ans !== true && ans !== false) continue;
      const night = days?.[addDays(date, 1)];
      if (!night) continue;
      (ans ? yes : no).push(night);
    }
    if (!yes.length && !no.length) continue;
    const effects = CHECKIN_OUTCOMES.map((o) => {
      const a = yes.map((d) => d[o.key]).filter(fin);
      const b = no.map((d) => d[o.key]).filter(fin);
      if (!a.length || !b.length) return null;
      const t = welchT(a, b);
      const diff = mean(a) - mean(b);
      return { ...o, diff, t, nYes: a.length, nNo: b.length, clear: a.length >= minN && b.length >= minN && Math.abs(t) >= 2, good: Math.sign(diff) === o.better };
    }).filter(Boolean);
    out.push({ key: c.key, q: c.q, nYes: yes.length, nNo: no.length, effects });
  }
  return out;
}

/** Pearson-Korrelation; null bei < 3 Paaren oder ohne Streuung. */
export function pearson(xs, ys) {
  const n = Math.min(xs.length, ys.length);
  if (n < 3) return null;
  const mx = mean(xs.slice(0, n));
  const my = mean(ys.slice(0, n));
  let sxy = 0;
  let sxx = 0;
  let syy = 0;
  for (let i = 0; i < n; i++) {
    sxy += (xs[i] - mx) * (ys[i] - my);
    sxx += (xs[i] - mx) ** 2;
    syy += (ys[i] - my) ** 2;
  }
  return sxx > 0 && syy > 0 ? sxy / Math.sqrt(sxx * syy) : null;
}

/** Stimmung/Energie (1–5) eines Tages gegen den Schlaf der Nacht davor (Aufwachtag = gleicher Tag). */
export function moodLinks(checkins, days, { minN = 10 } = {}) {
  const out = [];
  for (const field of ['mood', 'energy']) {
    const pairs = Object.entries(checkins || {}).filter(([d, e]) => fin(e?.[field]) && fin(days?.[d]?.sleepMin)).map(([d, e]) => [days[d].sleepMin, e[field]]);
    const r = pearson(pairs.map((p) => p[0]), pairs.map((p) => p[1]));
    out.push({ field, n: pairs.length, r, clear: pairs.length >= minN && r !== null && Math.abs(r) >= 0.4 });
  }
  return out;
}

// ---------- Reihen für Trends ----------

/** Gleitendes Mittel über `window` Kalendertage (nicht Einträge). */
export function rolling(points, window = 7) {
  return points.map((p, i) => {
    const from = dayNum(p.key) - window + 1;
    const vals = points.slice(0, i + 1).filter((q) => dayNum(q.key) >= from).map((q) => q.v);
    return { key: p.key, v: mean(vals) };
  });
}

/** Werte eines Feldes als [{key, v}] im Zeitraum [fromKey, toKey]. */
export function seriesOf(days, field, fromKey, toKey) {
  return Object.keys(days || {}).filter((k) => k >= fromKey && k <= toKey && fin(days[k][field])).sort().map((k) => ({ key: k, v: days[k][field] }));
}
