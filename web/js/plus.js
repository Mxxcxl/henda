// Henda 0.4 im Browser: Rechenlogik ohne Oberfläche (in Node testbar).
// Trainingsplan + geführte Cardio-Routinen + Kraft-Log, Wetter (Open-Meteo),
// Ernährung (Open Food Facts), Serien/Abzeichen, Schlafwert, Gen-Profil und Gemini.
// Gleiche Regeln wie in der iPhone-App (Core/Training, Core/Weather, Core/Nutrition …).

const DAY = 86400000;
const fin = Number.isFinite;
const clamp = (v, lo, hi) => Math.min(Math.max(v, lo), hi);

/** "2026-12-13" + n Tage (Kalendertage, zeitzonenfest über 12:00 UTC). */
export function addDays(key, n) {
  const d = new Date(Date.parse(`${key}T12:00:00Z`) + n * DAY);
  return d.toISOString().slice(0, 10);
}

/** Montag = 0 … Sonntag = 6. */
export const weekdayIndex = (key) => (new Date(`${key}T12:00:00Z`).getUTCDay() + 6) % 7;

// ---------- Gen-Profil ----------

/** Aus interpretDNA()-Ergebnissen ein kleines Profil wie in der App (GeneProfile). */
export function geneProfile(findings) {
  const c = (rs) => {
    const f = (findings || []).find((x) => x.rs === rs);
    return f && fin(f.copies) ? f.copies : null;
  };
  const p = { hasData: (findings || []).some((f) => fin(f.copies)) };
  const caf = c('rs762551');
  p.caffeine = caf === null ? 'unknown' : caf === 0 ? 'fast' : caf === 1 ? 'medium' : 'slow';
  p.eveningTendency = (c('rs1801260') ?? 0) >= 1;
  const a = c('rs1815739');
  p.actn3 = a === null ? 'unknown' : a === 0 ? 'rr' : a === 1 ? 'rx' : 'xx';
  p.omega3Conversion = c('rs174537');
  const lct = c('rs4988235');
  p.lactose = lct === null ? 'unknown' : lct >= 1 ? 'tolerant' : 'maybeIntolerant';
  p.alcoholFlush = (c('rs671') ?? 0) >= 1;
  p.diabetesCopies = c('rs7903146');
  p.ftoCopies = c('rs9939609');
  const l1 = c('rs10455872');
  const l2 = c('rs3798220');
  p.lpaVariant = l1 === null && l2 === null ? null : (l1 ?? 0) + (l2 ?? 0) >= 1;
  p.heart9p21Copies = c('rs10757274');
  p.apoa5Copies = c('rs662799');
  p.heartGeneRisk = Boolean(p.lpaVariant) || p.heart9p21Copies === 2;
  p.metabolicRisk = (p.diabetesCopies ?? 0) >= 1 || p.ftoCopies === 2;
  p.caffeineHoursBeforeBed = p.caffeine === 'slow' ? 11 : p.caffeine === 'medium' ? 10 : 8;
  return p;
}

// ---------- Training ----------

export const GOALS = [
  { id: 'health', label: 'Herz & Gesundheit' },
  { id: 'endurance', label: 'Ausdauer' },
  { id: 'strength', label: 'Muskelaufbau' },
];

export const KIND = {
  zone2: { title: 'Grundlage (Zone 2)', icon: 'run', routine: 'zone2-40' },
  intervals: { title: 'Intervalle 4×4', icon: 'bolt', routine: 'norwegian-4x4', hard: true },
  tempo: { title: 'Tempo', icon: 'gauge', routine: 'tempo-3x8', hard: true },
  strengthA: { title: 'Kraft A (Ganzkörper)', icon: 'dumbbell', strength: true },
  strengthB: { title: 'Kraft B (Ganzkörper)', icon: 'dumbbell', strength: true },
  mobility: { title: 'Beweglichkeit', icon: 'stretch' },
  walk: { title: 'Spaziergang', icon: 'walk' },
  rest: { title: 'Ruhetag', icon: 'bed' },
};

export function hrRange(kind, maxHR) {
  const r = (a, b) => [Math.round(maxHR * a), Math.round(maxHR * b)];
  return { zone2: r(0.6, 0.7), intervals: r(0.85, 0.95), tempo: r(0.8, 0.87), walk: r(0.5, 0.6) }[kind] || null;
}

const TEMPLATES = {
  health: {
    2: { 1: 'strengthA', 4: 'intervals' },
    3: { 0: 'strengthA', 2: 'intervals', 4: 'zone2' },
    4: { 0: 'strengthA', 1: 'zone2', 3: 'strengthB', 5: 'intervals' },
    5: { 0: 'strengthA', 1: 'zone2', 2: 'intervals', 3: 'strengthB', 5: 'zone2' },
    6: { 0: 'strengthA', 1: 'zone2', 2: 'intervals', 3: 'strengthB', 4: 'zone2', 5: 'tempo' },
  },
  endurance: {
    2: { 1: 'intervals', 5: 'zone2' },
    3: { 1: 'intervals', 3: 'zone2', 5: 'zone2' },
    4: { 0: 'zone2', 1: 'intervals', 3: 'tempo', 5: 'zone2' },
    5: { 0: 'zone2', 1: 'intervals', 2: 'strengthA', 3: 'tempo', 5: 'zone2' },
    6: { 0: 'zone2', 1: 'intervals', 2: 'zone2', 3: 'tempo', 4: 'strengthA', 5: 'zone2' },
  },
  strength: {
    2: { 1: 'strengthA', 4: 'strengthB' },
    3: { 0: 'strengthA', 2: 'strengthB', 4: 'strengthA' },
    4: { 0: 'strengthA', 1: 'zone2', 3: 'strengthB', 4: 'strengthA' },
    5: { 0: 'strengthA', 1: 'zone2', 2: 'strengthB', 4: 'strengthA', 5: 'intervals' },
    6: { 0: 'strengthA', 1: 'zone2', 2: 'strengthB', 3: 'walk', 4: 'strengthA', 5: 'intervals' },
  },
};

function minutesFor(kind, goal, lean) {
  return { zone2: lean ? 35 : goal === 'endurance' ? 50 : 40, intervals: 38, tempo: 40, strengthA: 50, strengthB: 50, mobility: 15, walk: 30, rest: 0 }[kind] ?? 30;
}

/**
 * Plan für die 7 Tage ab Montag der aktuellen Woche.
 * x: {goal, daysPerWeek, todayKey, recoveryScore?, loadRatio?, vo2maxRatio?, bmi?, maxHR, genes?}
 */
export function weekPlan(x) {
  const goal = TEMPLATES[x.goal] ? x.goal : 'health';
  const d = clamp(Math.round(x.daysPerWeek || 4), 2, 6);
  const plan = { ...TEMPLATES[goal][d] };
  const genes = x.genes || {};
  const lean = (x.bmi ?? 22) < 20;
  const slots = () => Object.keys(plan).map(Number).sort((a, b) => a - b);
  const kinds = () => Object.values(plan);

  if ((genes.heartGeneRisk || (x.vo2maxRatio ?? 1) < 0.9) && !kinds().includes('intervals')) {
    const slot = slots().find((s) => plan[s] === 'zone2');
    if (slot !== undefined) plan[slot] = 'intervals';
  }
  if ((genes.metabolicRisk || lean) && kinds().filter((k) => KIND[k].strength).length < 2) {
    const slot = slots().find((s) => plan[s] === 'zone2' || plan[s] === 'tempo');
    if (slot !== undefined) plan[slot] = kinds().includes('strengthA') ? 'strengthB' : 'strengthA';
  }
  if (genes.actn3 === 'xx') {
    for (const day of slots()) {
      const next = plan[day + 1];
      if (KIND[plan[day]]?.strength && next && KIND[next].hard) {
        const free = [0, 1, 2, 3, 4, 5, 6].find((i) => plan[i] === undefined && plan[i - 1] === undefined && i !== day + 1);
        if (free !== undefined) {
          delete plan[day + 1];
          plan[free] = next;
        }
      }
    }
  }

  const monday = addDays(x.todayKey, -weekdayIndex(x.todayKey));
  const out = [];
  for (let i = 0; i < 7; i++) {
    const key = addDays(monday, i);
    let kind = plan[i] ?? (i === 6 ? 'rest' : 'walk');
    const notes = [];
    let adjusted = false;
    if (key === x.todayKey) {
      const red = (x.recoveryScore ?? 50) < 34;
      const overload = (x.loadRatio ?? 1) > 1.3;
      if (KIND[kind].hard && (red || overload)) {
        kind = 'zone2';
        adjusted = true;
        notes.push(red ? 'Heute getauscht: Erholung niedrig – locker statt hart.' : 'Heute getauscht: Belastung steigt zu schnell.');
      } else if (KIND[kind].strength && red) {
        kind = 'mobility';
        adjusted = true;
        notes.push('Heute getauscht: Erholung niedrig – Beweglichkeit statt Kraft.');
      }
    }
    if (kind === 'intervals') notes.push('10 min einlaufen, 4× 4 min hart mit 3 min locker, 5 min auslaufen. Die wirksamste Einheit für die VO₂max.');
    if (kind === 'zone2') notes.push('So locker, dass du noch ganze Sätze sprechen kannst.');
    if (KIND[kind].strength) {
      notes.push('3 Sätze à 6–10 Wiederholungen, 1–2 Wiederholungen Reserve. Gewicht steigern, wenn alle Sätze klappen.');
      if (lean) notes.push('Danach Protein und Kohlenhydrate essen – du willst zunehmen, nicht abnehmen.');
      if (genes.actn3 === 'xx') notes.push('ACTN3 XX: Negativ-Phase kontrolliert, aber nicht extra langsam.');
    }
    if (kind === 'walk') notes.push('Locker gehen, gern nach dem Essen – senkt den Blutzucker.');
    if (kind === 'rest') notes.push('Frei. Schlaf ist heute dein Training.');
    if (kind === 'mobility') notes.push('15 Minuten dehnen und mobilisieren, ruhig atmen.');
    out.push({ key, kind, minutes: minutesFor(kind, goal, lean), hr: hrRange(kind, x.maxHR), notes, adjusted });
  }
  return out;
}

// ---------- Geführte Cardio-Routinen ----------

export const STEP_LABEL = { warmup: 'Einlaufen', work: 'Belastung', recover: 'Erholung', cooldown: 'Auslaufen' };

const step = (kind, seconds, low, high) => ({ kind, seconds, low, high });
function intervals(n, work, rest, wl, wh) {
  const s = [];
  for (let i = 0; i < n; i++) {
    s.push(step('work', work, wl, wh));
    if (i < n - 1) s.push(step('recover', rest, 0.6, 0.7));
  }
  return s;
}

export const ROUTINES = [
  { id: 'norwegian-4x4', title: 'Norwegisches 4×4', subtitle: 'VO₂max-Booster · 40 min', steps: [step('warmup', 600, 0.6, 0.7), ...intervals(4, 240, 180, 0.85, 0.95), step('cooldown', 300, 0.5, 0.65)] },
  { id: 'zone2-40', title: 'Zone 2 · 40 min', subtitle: 'Grundlage, Fettstoffwechsel, Pulserholung', steps: [step('warmup', 300, 0.55, 0.62), step('work', 2100, 0.6, 0.7), step('cooldown', 300, 0.5, 0.6)] },
  { id: '30-30', title: '30/30 × 10', subtitle: 'Kurz und knackig · 25 min', steps: [step('warmup', 480, 0.6, 0.7), ...intervals(10, 30, 30, 0.88, 0.97), step('cooldown', 300, 0.5, 0.65)] },
  {
    id: 'pyramid', title: 'Pyramide 1-2-3-2-1', subtitle: 'Abwechslung · 30 min',
    steps: [step('warmup', 480, 0.6, 0.7), step('work', 60, 0.85, 0.95), step('recover', 60, 0.6, 0.7), step('work', 120, 0.85, 0.93), step('recover', 90, 0.6, 0.7), step('work', 180, 0.83, 0.92), step('recover', 120, 0.6, 0.7), step('work', 120, 0.85, 0.93), step('recover', 90, 0.6, 0.7), step('work', 60, 0.88, 0.97), step('cooldown', 360, 0.5, 0.65)],
  },
  { id: 'tempo-3x8', title: 'Tempo 3×8', subtitle: 'Schwelle · 40 min', steps: [step('warmup', 600, 0.6, 0.7), ...intervals(3, 480, 120, 0.8, 0.87), step('cooldown', 300, 0.5, 0.65)] },
  { id: 'quick-20', title: 'Herz-Kurz · 20 min', subtitle: 'Für volle Tage', steps: [step('warmup', 300, 0.6, 0.7), ...intervals(5, 60, 60, 0.85, 0.93), step('cooldown', 360, 0.5, 0.65)] },
];

export const routineById = (id) => ROUTINES.find((r) => r.id === id) || null;
export const totalSeconds = (r) => r.steps.reduce((a, s) => a + s.seconds, 0);
export const stepRange = (s, maxHR) => [Math.round(maxHR * s.low), Math.round(maxHR * s.high)];

/** Schritt und Restsekunden zu einer verstrichenen Zeit; null = fertig. */
export function position(routine, elapsed) {
  let t = Math.max(0, Math.floor(elapsed));
  for (let i = 0; i < routine.steps.length; i++) {
    if (t < routine.steps[i].seconds) return { index: i, remaining: routine.steps[i].seconds - t };
    t -= routine.steps[i].seconds;
  }
  return null;
}

/** Startsekunde eines Schritts (zum Vor-/Zurückspringen). */
export const stepStart = (routine, index) => routine.steps.slice(0, Math.max(0, index)).reduce((a, s) => a + s.seconds, 0);

/** Hinweis zum Live-Puls im aktuellen Schritt. */
export function zoneHint(bpm, range) {
  if (!fin(bpm) || !range) return null;
  if (bpm < range[0]) return { kind: 'push', text: 'Etwas mehr Tempo' };
  if (bpm > range[1]) return { kind: 'ease', text: 'Etwas langsamer' };
  return { kind: 'in', text: 'Genau richtig' };
}

// ---------- Krafttraining ----------

export const STRENGTH_DEFAULTS = [
  {
    id: 'full-a', name: 'Ganzkörper A', note: 'Grundübungen. Technik vor Gewicht.',
    exercises: [
      { id: 'squat', name: 'Kniebeuge', sets: 3, reps: 8, increment: 2.5, note: 'Knie über die Zehen, Rücken neutral.' },
      { id: 'bench', name: 'Bankdrücken', sets: 3, reps: 8, increment: 2.5, note: 'Schulterblätter zusammen.' },
      { id: 'row', name: 'Rudern (Kurzhantel)', sets: 3, reps: 10, increment: 2, note: '' },
      { id: 'rdl', name: 'Rumänisches Kreuzheben', sets: 3, reps: 8, increment: 2.5, note: 'Hüfte nach hinten, Stange nah am Bein.' },
      { id: 'plank', name: 'Unterarmstütz (Sekunden)', sets: 3, reps: 40, increment: 0, note: '' },
    ],
  },
  {
    id: 'full-b', name: 'Ganzkörper B', note: 'Zug und einbeinig.',
    exercises: [
      { id: 'deadlift', name: 'Kreuzheben', sets: 3, reps: 5, increment: 5, note: 'Erster Satz leicht zum Einstimmen.' },
      { id: 'ohp', name: 'Schulterdrücken', sets: 3, reps: 8, increment: 1, note: '' },
      { id: 'pullup', name: 'Klimmzug / Latzug', sets: 3, reps: 8, increment: 2.5, note: '' },
      { id: 'lunge', name: 'Ausfallschritte', sets: 3, reps: 10, increment: 2, note: 'Pro Bein.' },
      { id: 'sideplank', name: 'Seitstütz (Sekunden)', sets: 2, reps: 30, increment: 0, note: '' },
    ],
  },
];

/** Letzte Sätze einer Übung (neueste Einheit zuerst). */
export function lastLog(exerciseId, sessions) {
  for (const s of [...(sessions || [])].sort((a, b) => b.date - a.date)) {
    const log = s.exercises.find((e) => e.id === exerciseId);
    if (log && log.sets.length) return log;
  }
  return null;
}

/** Vorschlag fürs nächste Mal: alle Sätze geschafft → Gewicht + Schrittweite. */
export function suggestion(plan, sessions) {
  const last = lastLog(plan.id, sessions);
  if (!last) return null;
  const top = Math.max(...last.sets.map((s) => s.weight));
  const allDone = last.sets.length >= plan.sets && last.sets.every((s) => s.reps >= plan.reps);
  if (allDone && plan.increment > 0) return { weight: top + plan.increment, reason: `Letztes Mal alle ${plan.sets}×${plan.reps} geschafft → +${String(plan.increment).replace('.', ',')} kg` };
  return { weight: top, reason: allDone ? 'Gleiches Gewicht' : 'Gleiches Gewicht, bis alle Sätze klappen' };
}

export const volume = (session) => session.exercises.flatMap((e) => e.sets).reduce((a, s) => a + s.weight * s.reps, 0);

// ---------- Wetter (Open-Meteo, frei, ohne Schlüssel) ----------

const q = (o) => new URLSearchParams(o).toString();

export const forecastUrl = (p) => `https://api.open-meteo.com/v1/forecast?${q({
  latitude: p.lat.toFixed(4), longitude: p.lon.toFixed(4),
  current: 'temperature_2m,apparent_temperature,relative_humidity_2m,wind_speed_10m,uv_index,weather_code,is_day',
  hourly: 'temperature_2m,apparent_temperature,precipitation_probability,uv_index,weather_code,is_day',
  daily: 'temperature_2m_max,temperature_2m_min,weather_code,uv_index_max,precipitation_probability_max,sunrise,sunset',
  timezone: 'auto', forecast_days: '7',
})}`;

export const airUrl = (p) => `https://air-quality-api.open-meteo.com/v1/air-quality?${q({
  latitude: p.lat.toFixed(4), longitude: p.lon.toFixed(4),
  current: 'european_aqi,pm2_5,grass_pollen,birch_pollen,alder_pollen,ragweed_pollen', timezone: 'auto',
})}`;

export const geocodeUrl = (name) => `https://geocoding-api.open-meteo.com/v1/search?${q({ name, count: '8', language: 'de', format: 'json' })}`;

export function weatherText(code) {
  if (code === 0) return 'Klar';
  if (code === 1) return 'Überwiegend klar';
  if (code === 2) return 'Teils bewölkt';
  if (code === 3) return 'Bewölkt';
  if (code === 45 || code === 48) return 'Nebel';
  if (code >= 51 && code <= 57) return 'Niesel';
  if (code >= 61 && code <= 67) return 'Regen';
  if (code >= 71 && code <= 77) return 'Schnee';
  if (code >= 80 && code <= 82) return 'Schauer';
  if (code === 85 || code === 86) return 'Schneeschauer';
  if (code >= 95) return 'Gewitter';
  return '–';
}

/** Symbolgruppe für die Zeichnung: sun | moon | partly | cloud | fog | rain | snow | storm. */
export function weatherIcon(code, isDay = true) {
  if (code === 0) return isDay ? 'sun' : 'moon';
  if (code === 1 || code === 2) return isDay ? 'partly' : 'moon';
  if (code === 45 || code === 48) return 'fog';
  if ((code >= 51 && code <= 67) || (code >= 80 && code <= 82)) return 'rain';
  if ((code >= 71 && code <= 77) || code === 85 || code === 86) return 'snow';
  if (code >= 95) return 'storm';
  return 'cloud';
}

export const isWet = (code) => code >= 51;
const num = (v) => (typeof v === 'number' && fin(v) ? v : null);

/** Open-Meteo-Zeit „2026-12-13T14:00“ (Ortszeit des Orts) + Versatz → Epoch-ms. */
export function omTime(s, offsetSeconds) {
  const m = String(s || '').match(/^(\d{4})-(\d{2})-(\d{2})(?:T(\d{2}):(\d{2}))?/);
  if (!m) return null;
  return Date.UTC(+m[1], +m[2] - 1, +m[3], +(m[4] || 0), +(m[5] || 0)) - (offsetSeconds || 0) * 1000;
}

export function parseForecast(json, place, now = Date.now()) {
  const c = json?.current;
  if (!c || num(c.temperature_2m) === null) return null;
  const off = json.utc_offset_seconds || 0;
  const h = json.hourly || {};
  const hours = (h.time || []).map((t, i) => ({
    t: omTime(t, off), hour: Number(String(t).slice(11, 13)), date: String(t).slice(0, 10),
    temp: num(h.temperature_2m?.[i]), feels: num(h.apparent_temperature?.[i]), rain: num(h.precipitation_probability?.[i]),
    uv: num(h.uv_index?.[i]), code: num(h.weather_code?.[i]) ?? 0, isDay: (num(h.is_day?.[i]) ?? 1) > 0,
  })).filter((x) => x.t !== null && x.temp !== null);
  const dd = json.daily || {};
  const days = (dd.time || []).map((t, i) => ({
    date: t, high: num(dd.temperature_2m_max?.[i]), low: num(dd.temperature_2m_min?.[i]), code: num(dd.weather_code?.[i]) ?? 0,
    uvMax: num(dd.uv_index_max?.[i]), rain: num(dd.precipitation_probability_max?.[i]),
    sunrise: omTime(dd.sunrise?.[i], off), sunset: omTime(dd.sunset?.[i], off),
  })).filter((x) => x.high !== null && x.low !== null);
  return {
    place, fetchedAt: now, offset: off, temp: c.temperature_2m, feels: num(c.apparent_temperature), humidity: num(c.relative_humidity_2m),
    wind: num(c.wind_speed_10m), uv: num(c.uv_index), code: num(c.weather_code) ?? 0, isDay: (num(c.is_day) ?? 1) > 0, hours, days, air: null,
  };
}

export function parseAir(json) {
  const c = json?.current;
  if (!c) return null;
  const a = { aqi: num(c.european_aqi), pm25: num(c.pm2_5), grass: num(c.grass_pollen), birch: num(c.birch_pollen), alder: num(c.alder_pollen), ragweed: num(c.ragweed_pollen) };
  const pollen = [a.grass, a.birch, a.alder, a.ragweed].filter((v) => v !== null);
  a.maxPollen = pollen.length ? Math.max(...pollen) : null;
  return a;
}

export function parseGeocode(json) {
  return (json?.results || [])
    .filter((r) => r && typeof r.name === 'string' && num(r.latitude) !== null && num(r.longitude) !== null)
    .map((r) => ({ name: r.admin1 ? `${r.name}, ${r.admin1}` : r.name, lat: r.latitude, lon: r.longitude, country: r.country || '' }));
}

/** Bestes 1-Stunden-Fenster zum Draußen-Training: heute (Ortszeit des Orts), ab jetzt, 6–21 Uhr. */
export function bestTrainingHour(report, now = Date.now()) {
  if (!report) return null;
  const todayLocal = new Date(now + report.offset * 1000).toISOString().slice(0, 10);
  const cand = report.hours.filter((h) => h.t >= now - 1800000 && h.date === todayLocal && h.hour >= 6 && h.hour <= 21);
  const cost = (h) => Math.abs((h.feels ?? h.temp) - 14) + (h.rain ?? 0) / 8 + (h.isDay ? 0 : 6) + ((h.uv ?? 0) >= 6 ? 4 : 0);
  let best = null;
  for (const h of cand) if (!best || cost(h) < cost(best)) best = h;
  return best;
}

/** Hinweise passend zu Körper und Genen. */
export function weatherAdvice(r, { vitDLow = false, vitDGene = false, plannedHard = false } = {}) {
  if (!r) return [];
  const out = [];
  const feels = r.feels ?? r.temp;
  if (feels >= 27) out.push({ id: 'heat', title: 'Hitze', text: 'Dein Puls liegt bei Hitze 10–20 Schläge höher. Tempo nach Puls statt nach Uhr, früh morgens trainieren, vorher 500 ml trinken.' });
  else if (feels <= 0) out.push({ id: 'cold', title: 'Kälte', text: 'Länger einlaufen (10–15 min), Zwiebellook, harte Intervalle lieber drinnen – kalte Luft reizt die Atemwege.' });
  const uvMax = r.days[0]?.uvMax ?? r.uv ?? 0;
  if (uvMax >= 3) {
    if (vitDLow || vitDGene) {
      const why = vitDLow ? 'Dein Vitamin D ist niedrig' : 'Deine Gene senken Vitamin D eher';
      out.push({ id: 'vitd', title: 'Sonne für Vitamin D', text: `${why}. Heute UV ${Math.round(uvMax)}: 10–20 Minuten mittags mit freien Unterarmen reichen vielen – nicht rot werden.` });
    }
    if (uvMax >= 6) out.push({ id: 'uv', title: 'Hoher UV-Index', text: `UV ${Math.round(uvMax)}: 11–15 Uhr Sonnenschutz, draußen lieber morgens oder abends.` });
  } else if (vitDLow || vitDGene) {
    out.push({ id: 'vitd-winter', title: 'Kaum Vitamin-D-Sonne', text: 'UV unter 3: Die Haut bildet jetzt kaum Vitamin D. Ergänzung mit dem Arzt besprechen, im Spätwinter messen.' });
  }
  if ((r.air?.aqi ?? 0) > 60) out.push({ id: 'air', title: 'Luft schlecht', text: `Luftqualitätsindex ${Math.round(r.air.aqi)}: harte Einheiten heute drinnen.` });
  if ((r.air?.maxPollen ?? 0) >= 50) out.push({ id: 'pollen', title: 'Viel Pollen', text: 'Pollenflug hoch. Bei Heuschnupfen draußen eher nach Regen oder abends.' });
  if (plannedHard && isWet(r.code)) out.push({ id: 'wet', title: 'Nass', text: 'Intervalle auf nasser Strecke: Rutschgefahr – Laufband oder Rad drinnen ist heute die sichere Wahl.' });
  return out;
}

// ---------- Ernährung (Open Food Facts, frei, ohne Schlüssel) ----------

export const FOOD_TAGS = { dairy: 'Milch', fish: 'Fisch', alcohol: 'Alkohol', caffeine: 'Koffein', sugar: 'Zucker', wholegrain: 'Vollkorn', vegetables: 'Gemüse' };

const preset = (id, name, kcal, p, c, f, fiber, serving, tags = []) => ({ id, name, kcal100: kcal, protein100: p, carbs100: c, fat100: f, fiber100: fiber, serving, tags });
export const FOOD_PRESETS = [
  preset('p-coffee', 'Kaffee', 2, 0.1, 0, 0, null, 200, ['caffeine']),
  preset('p-latte', 'Milchkaffee', 40, 2.2, 3.2, 2, null, 250, ['caffeine', 'dairy']),
  preset('p-egg', 'Ei', 155, 13, 1.1, 11, null, 60),
  preset('p-oats', 'Haferflocken', 372, 13.5, 59, 7, 10, 60, ['wholegrain']),
  preset('p-skyr', 'Skyr', 63, 11, 4, 0.2, null, 150, ['dairy']),
  preset('p-banana', 'Banane', 89, 1.1, 23, 0.3, 2.6, 120),
  preset('p-salmon', 'Lachs', 208, 20, 0, 13, null, 125, ['fish']),
  preset('p-chicken', 'Hähnchenbrust', 165, 31, 0, 3.6, null, 150),
  preset('p-rice', 'Reis (gekocht)', 130, 2.7, 28, 0.3, null, 200),
  preset('p-lentils', 'Linsen (gekocht)', 116, 9, 20, 0.4, 8, 200),
  preset('p-salad', 'Gemüse / Salat', 25, 1.5, 4, 0.3, 2.5, 200, ['vegetables']),
  preset('p-nuts', 'Nüsse', 620, 18, 13, 54, 7, 30),
  preset('p-shake', 'Proteinshake (Milch)', 75, 9, 5, 1.5, null, 330, ['dairy']),
  preset('p-beer', 'Bier', 43, 0.5, 3.6, 0, null, 500, ['alcohol']),
  preset('p-wine', 'Wein', 83, 0.1, 2.6, 0, null, 200, ['alcohol']),
];

const FIELDS = 'code,product_name,product_name_de,brands,nutriments,serving_quantity,categories_tags';
export function offProductUrl(barcode) {
  const digits = String(barcode || '').replace(/\D/g, '');
  return digits.length >= 6 ? `https://world.openfoodfacts.org/api/v2/product/${digits}.json?fields=${FIELDS}` : null;
}
export const offSearchUrl = (query) => `https://world.openfoodfacts.org/cgi/search.pl?${q({ search_terms: query, search_simple: '1', action: 'process', json: '1', page_size: '20', fields: FIELDS })}`;

const toNum = (v) => {
  if (typeof v === 'number' && fin(v)) return v;
  if (typeof v === 'string' && v.trim() !== '') {
    const n = Number(v.replace(',', '.'));
    return fin(n) ? n : null;
  }
  return null;
};

export function productFromOFF(d) {
  const name = (d?.product_name_de || '').trim() || (d?.product_name || '').trim();
  const n = d?.nutriments;
  if (!name || !n) return null;
  const kcal = toNum(n['energy-kcal_100g']) ?? (toNum(n.energy_100g) !== null ? toNum(n.energy_100g) / 4.184 : null);
  if (kcal === null) return null;
  const cats = Array.isArray(d.categories_tags) ? d.categories_tags : [];
  const has = (...w) => cats.some((c) => w.some((x) => String(c).includes(x)));
  const tags = [];
  if (has('dairies', 'milks', 'cheeses', 'yogurts')) tags.push('dairy');
  if (has('fishes', 'seafood')) tags.push('fish');
  if (has('alcoholic-beverages', 'beers', 'wines')) tags.push('alcohol');
  if (has('coffees', 'energy-drinks')) tags.push('caffeine');
  if ((toNum(n.sugars_100g) ?? 0) >= 22.5) tags.push('sugar');
  const brand = String(d.brands || '').split(',')[0].trim() || null;
  return {
    id: String(d.code || name), name, brand, kcal100: kcal, protein100: toNum(n.proteins_100g) ?? 0, carbs100: toNum(n.carbohydrates_100g) ?? 0,
    fat100: toNum(n.fat_100g) ?? 0, fiber100: toNum(n.fiber_100g), serving: toNum(d.serving_quantity), tags,
  };
}

export const parseOFFSearch = (json) => (json?.products || []).map(productFromOFF).filter(Boolean);
export const parseOFFProduct = (json) => (json?.product ? productFromOFF(json.product) : null);

/** Eintrag aus Produkt und Grammzahl. */
export function foodEntry(product, grams, dateKey, time = Date.now()) {
  const f = grams / 100;
  return {
    id: `f-${time}-${Math.random().toString(36).slice(2, 8)}`, date: dateKey, time,
    name: product.brand ? `${product.name} (${product.brand})` : product.name, grams,
    kcal: product.kcal100 * f, protein: product.protein100 * f, carbs: product.carbs100 * f, fat: product.fat100 * f,
    fiber: product.fiber100 === null || product.fiber100 === undefined ? null : product.fiber100 * f, tags: [...(product.tags || [])],
  };
}

export function totals(entries) {
  const t = { kcal: 0, protein: 0, carbs: 0, fat: 0, fiber: 0 };
  for (const e of entries || []) {
    t.kcal += e.kcal || 0;
    t.protein += e.protein || 0;
    t.carbs += e.carbs || 0;
    t.fat += e.fat || 0;
    t.fiber += e.fiber || 0;
  }
  return t;
}

/** Ziele aus insights.energy(): bei BMI < 20 leicht über Erhaltung, sonst Erhaltung. */
export function nutritionTargets(energy, bmi) {
  if (!energy) return null;
  const lean = (bmi ?? 22) < 20;
  return { kcal: lean ? energy.gain : energy.tdee, proteinLow: energy.proteinLo, proteinHigh: energy.proteinHi, fiber: 30, reason: lean ? 'Ziel: leicht über Erhaltung, weil dein BMI unter 20 liegt.' : 'Ziel: Erhaltung.' };
}

export function fishMeals(entries, today) {
  const start = addDays(today, -6);
  return new Set((entries || []).filter((e) => e.tags?.includes('fish') && e.date >= start && e.date <= today).map((e) => e.date)).size;
}

/** Gen-Hinweise beim Eintragen. caffeineCutoffMin: Minuten nach Mitternacht oder null. */
export function geneFoodHints(entry, genes, { caffeineCutoffMin = null, fishThisWeek = 0 } = {}) {
  const g = genes || {};
  const out = [];
  const tags = entry.tags || [];
  if (tags.includes('alcohol')) out.push(g.alcoholFlush ? 'ALDH2: Alkohol ist für dich besonders schädlich – schon kleine Mengen erhöhen das Krebsrisiko.' : 'Alkohol dämpft heute Nacht deinen Puls-Abfall und die HRV.');
  if (tags.includes('caffeine') && caffeineCutoffMin !== null) {
    const d = new Date(entry.time);
    const minutes = d.getHours() * 60 + d.getMinutes();
    if (minutes > caffeineCutoffMin) {
      const hh = String(Math.floor(caffeineCutoffMin / 60)).padStart(2, '0');
      const mm = String(Math.round(caffeineCutoffMin % 60)).padStart(2, '0');
      out.push(`Nach deinem Koffein-Stopp um ${hh}:${mm}${g.caffeine === 'slow' ? ' (CYP1A2: langsamer Abbau)' : ''} – kann Tiefschlaf kosten.`);
    }
  }
  if (tags.includes('dairy') && g.lactose === 'maybeIntolerant') out.push('LCT: Laktose evtl. schlecht vertragen. Achte darauf, ob du danach einen Blähbauch hast.');
  if (tags.includes('fish') && (g.omega3Conversion ?? 0) >= 1) out.push(`FADS1: Fisch zählt für dich doppelt. Diese Woche ${fishThisWeek}/2.`);
  if (tags.includes('sugar') && ((g.apoa5Copies ?? 0) >= 1 || (g.diabetesCopies ?? 0) >= 1)) out.push('Zucker wirkt bei deinen Genen (APOA5/TCF7L2) stärker – 10 Minuten gehen danach hilft.');
  return out;
}

// ---------- Serien und Abzeichen ----------

/** Aktuelle Serie (bis heute bzw. gestern, falls heute noch offen) und beste Serie. */
export function streak(daySet, today) {
  const days = daySet instanceof Set ? daySet : new Set(daySet || []);
  if (!days.size) return { current: 0, best: 0 };
  let current = 0;
  let cursor = days.has(today) ? today : addDays(today, -1);
  while (days.has(cursor)) {
    current++;
    cursor = addDays(cursor, -1);
  }
  let best = 0;
  let run = 0;
  let prev = null;
  for (const d of [...days].sort()) {
    run = prev && addDays(prev, 1) === d ? run + 1 : 1;
    best = Math.max(best, run);
    prev = d;
  }
  return { current, best: Math.max(best, current) };
}

/** Einzahl bei 1 („1 Tag“, „1 Nacht“). */
export const unit = (plural, n) => (n === 1 ? { Tage: 'Tag', Nächte: 'Nacht' }[plural] || plural : plural);

export function streaks(x) {
  const sleepDays = Object.entries(x.sleepScoreByDay || {}).filter(([, v]) => v >= 85).map(([k]) => k);
  const stepDays = Object.entries(x.stepsByDay || {}).filter(([, v]) => v >= 8000).map(([k]) => k);
  const s = streak(sleepDays, x.today);
  const st = streak(stepDays, x.today);
  const j = streak(x.checkinDays || [], x.today);
  const n = streak(x.nutritionDays || [], x.today);
  return [
    { id: 'sleep', title: 'Schlaf ≥ 85', icon: 'moon', ...s, unit: 'Nächte' },
    { id: 'steps', title: '8000 Schritte', icon: 'walk', ...st, unit: 'Tage' },
    { id: 'journal', title: 'Check-in', icon: 'book', ...j, unit: 'Tage' },
    { id: 'food', title: 'Ernährung', icon: 'fork', ...n, unit: 'Tage' },
  ];
}

export function badges(x) {
  const sleepBest = streak(Object.entries(x.sleepScoreByDay || {}).filter(([, v]) => v >= 85).map(([k]) => k), x.today).best;
  const journalBest = streak(x.checkinDays || [], x.today).best;
  const b = (id, title, detail, icon, value, goal) => ({ id, title, detail, icon, unlocked: value >= goal, progress: clamp(value / goal, 0, 1) });
  return [
    b('sleep7', 'Schlafrhythmus', '7 Nächte in Folge Schlafwert ≥ 85', 'moon', sleepBest, 7),
    b('journal14', 'Selbstbeobachter', '14 Tage Check-in am Stück', 'book', journalBest, 14),
    b('vo2', 'VO₂max-Jäger', '8 Intervall-Einheiten', 'bolt', x.intervalSessions || 0, 8),
    b('cardio20', 'Herz-Motor', '20 geführte Cardio-Einheiten', 'heart', x.cardioSessions || 0, 20),
    b('strength12', 'Eisen', '12 Krafteinheiten', 'dumbbell', x.strengthSessions || 0, 12),
    b('green10', 'Grüne Welle', '10 Tage Bereitschaft grün', 'leaf', x.greenDays || 0, 10),
    b('food7', 'Teller-Profi', '7 Tage Ernährung eingetragen', 'fork', new Set(x.nutritionDays || []).size, 7),
    b('labs', 'Laborwissen', '5 Blutwerte eingetragen', 'drop', x.labCount || 0, 5),
    b('dna', 'DNA', 'Gen-Datei eingelesen', 'dna', x.hasDNA ? 1 : 0, 1),
    b('live', 'Live dabei', '5 Live-Sitzungen gesichert', 'pulse', x.liveSessions || 0, 5),
  ];
}

// ---------- Schlafwert (aus WHOOP-Import oder Google) ----------

const rate = (v, t) => (v >= t[0] ? 'excellent' : v >= t[1] ? 'good' : v >= t[2] ? 'fair' : 'poor');
export const RATING_LABEL = { excellent: 'Ausgezeichnet', good: 'Gut', fair: 'Okay', poor: 'Schwach' };
export const scoreRating = (s) => (s >= 85 ? 'excellent' : s >= 70 ? 'good' : s >= 55 ? 'fair' : 'poor');
const WEIGHTS = { duration: 0.35, rem: 0.1, deep: 0.1, efficiency: 0.15, consistency: 0.15 };
const hmText = (min) => {
  const m = Math.round(min);
  return `${Math.floor(m / 60)}:${String(m % 60).padStart(2, '0')}`;
};

/**
 * Schlafwert 1–100 aus einer Nacht: {sleepMin, deepMin?, remMin?, efficiency?, consistency?} und Bedarf (min).
 * Ohne Puls-Samples in der Nacht fehlt der Teil „Puls-Abfall“ – das wird nicht geraten.
 */
export function sleepScore(day, needMin) {
  const slept = day?.sleepMin ?? day?.mainSleepMinutes;
  if (!fin(slept) || slept <= 0 || !fin(needMin) || needMin <= 0) return null;
  const parts = [];
  const ratio = slept / needMin;
  parts.push({ key: 'duration', title: 'Schlafdauer', rating: rate(ratio, [0.95, 0.85, 0.7]), fraction: clamp(ratio, 0, 1), value: `${hmText(slept)} / ${hmText(needMin)} h`, text: 'Geschlafen im Verhältnis zu deinem heutigen Bedarf (Basis + Schlafschuld + Belastung).' });
  if (fin(day.remMin) && fin(day.deepMin) && day.remMin + day.deepMin > 0) {
    const rem = (day.remMin / slept) * 100;
    const deep = (day.deepMin / slept) * 100;
    parts.push({ key: 'rem', title: 'REM-Schlaf', rating: rate(rem, [21, 17, 12]), fraction: clamp(rem / 24, 0, 1), value: `${Math.round(rem)} % · ${hmText(day.remMin)} h`, text: 'Üblich sind etwa 20–25 % der Schlafzeit. REM häuft sich in der zweiten Nachthälfte – zu frühes Aufstehen kostet REM.' });
    parts.push({ key: 'deep', title: 'Tiefschlaf', rating: rate(deep, [16, 12, 8]), fraction: clamp(deep / 20, 0, 1), value: `${Math.round(deep)} % · ${hmText(day.deepMin)} h`, text: 'Üblich sind etwa 13–23 %. Tiefschlaf liegt vor allem in der ersten Nachthälfte; Alkohol und spätes Training drücken ihn. Wearables schätzen Phasen nur grob.' });
  }
  if (fin(day.efficiency)) parts.push({ key: 'efficiency', title: 'Effizienz', rating: rate(day.efficiency, [90, 85, 80]), fraction: clamp((day.efficiency - 65) / 30, 0, 1), value: `${Math.round(day.efficiency)} %`, text: 'Anteil der Zeit im Bett, in der du geschlafen hast. Ab 85 % gilt Schlaf als effizient.' });
  if (fin(day.consistency)) parts.push({ key: 'consistency', title: 'Beständigkeit', rating: rate(day.consistency, [85, 75, 60]), fraction: clamp(day.consistency / 95, 0, 1), value: `${Math.round(day.consistency)} %`, text: 'Wie gleich deine Zubett- und Aufstehzeiten sind. Ein fester Rhythmus hilft HRV und Erholung oft mehr als eine Stunde extra am Wochenende.' });
  let w = 0;
  let tot = 0;
  for (const p of parts) {
    w += (WEIGHTS[p.key] ?? 0.1) * p.fraction;
    tot += WEIGHTS[p.key] ?? 0.1;
  }
  const score = clamp(Math.round((w / tot) * 100), 1, 100);
  return { score, rating: scoreRating(score), parts };
}

// ---------- Gemini (Google AI Studio, eigener Schlüssel) ----------

export const GEMINI_BASE = 'https://generativelanguage.googleapis.com/v1beta';
export const GEMINI_DEFAULT_MODEL = 'gemini-2.5-flash';

/** Nachrichten [{role:'user'|'assistant', text}] → Gemini-Body (Rollen user/model, abwechselnd). */
export function geminiBody(system, messages) {
  const contents = [];
  for (const m of messages || []) {
    const role = m.role === 'user' ? 'user' : 'model';
    const text = String(m.text || '').trim();
    if (!text) continue;
    if (contents.length && contents.at(-1).role === role) contents.at(-1).parts[0].text += `\n\n${text}`;
    else contents.push({ role, parts: [{ text }] });
  }
  while (contents.length && contents[0].role !== 'user') contents.shift();
  return { systemInstruction: { parts: [{ text: system }] }, contents, generationConfig: { temperature: 0.6, maxOutputTokens: 2048 } };
}

/** Antworttext aus der Gemini-Antwort; wirft bei Blockade oder leerer Antwort. */
export function geminiText(json) {
  if (json?.promptFeedback?.blockReason) throw new Error('Gemini hat die Frage blockiert.');
  const first = json?.candidates?.[0];
  if (!first) throw new Error('Gemini hat keine Antwort geliefert.');
  if (first.finishReason === 'SAFETY') throw new Error('Gemini hat die Antwort aus Sicherheitsgründen abgelehnt.');
  const text = (first.content?.parts || []).filter((p) => p.thought !== true).map((p) => p.text || '').join('').trim();
  if (!text) throw new Error('Gemini hat keinen Text geliefert.');
  return text;
}

export function geminiError(status, json) {
  const msg = json?.error?.message || 'unbekannter Fehler';
  if ((status === 400 || status === 403) && /api key/i.test(msg)) return 'Gemini hat den Schlüssel abgelehnt. Prüfe ihn unter „Mehr“ → Coach.';
  if (status === 429) return 'Gemini: kostenloses Kontingent gerade erschöpft (429). Später nochmal versuchen.';
  return `Gemini: HTTP ${status} – ${msg}`;
}
