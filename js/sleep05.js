// Schlafnacht im Detail und Schlafplaner – 1:1 aus Core/Metrics/SleepNight.swift und
// SleepPlanner.swift (iPhone-App 0.5). Web-Datenquellen: Apple-Health-Kurzbefehl (mit Phasen),
// Google Health (nur Beginn/Ende), WHOOP-Import (nur Zusammenfassung).

const fin = Number.isFinite;
const clamp = (v, lo, hi) => Math.min(hi, Math.max(lo, v));
const MIN = 60000;
const mean = (xs) => xs.reduce((a, b) => a + b, 0) / xs.length;
export function percentile(values, p) {
  if (!values.length) return null;
  const s = values.slice().sort((a, b) => a - b);
  const pos = clamp(p, 0, 1) * (s.length - 1);
  const lo = Math.floor(pos);
  const hi = Math.ceil(pos);
  return lo === hi ? s[lo] : s[lo] * (1 - (pos - lo)) + s[hi] * (pos - lo);
}
export function sd(values) {
  if (values.length < 2) return 0;
  const m = mean(values);
  return Math.sqrt(values.reduce((a, v) => a + (v - m) ** 2, 0) / (values.length - 1));
}

export const STAGES = ['awake', 'rem', 'light', 'deep'];
export const STAGE_LABEL = { awake: 'Wach', rem: 'REM', light: 'Leicht', deep: 'Tief', asleep: 'Schlaf', unknown: 'unbekannt' };
export const STAGE_COLOR = { awake: '#FF9B7A', rem: '#7FE0F2', light: '#6C9DFF', deep: '#8257F0', asleep: '#8fb8ff', unknown: '#3a3a40' };
export const isAsleep = (stage) => stage === 'light' || stage === 'deep' || stage === 'rem' || stage === 'asleep';

const CODE = { d: 'deep', r: 'rem', l: 'light', s: 'asleep', w: 'awake', b: 'inbed', u: 'asleep' };

function fromSegs(id, segs) {
  const spans = segs.map(([a, b, c]) => ({ stage: CODE[c], start: a * MIN, end: b * MIN })).filter((s) => s.stage && s.end > s.start);
  if (!spans.length) return null;
  const start = Math.min(...spans.map((s) => s.start));
  const end = Math.max(...spans.map((s) => s.end));
  const stages = spans.filter((s) => s.stage !== 'inbed');
  let asleep = 0;
  let cursor = -Infinity;
  for (const s of stages.filter((x) => isAsleep(x.stage)).sort((a, b) => a.start - b.start)) {
    const st = Math.max(s.start, cursor);
    if (s.end > st) asleep += (s.end - st) / MIN;
    cursor = Math.max(cursor, s.end);
  }
  return { id, start, end, stages, minutesAsleep: asleep, minutesInBed: (end - start) / MIN, source: 'Apple Health' };
}

const atMinutes = (dayKey, minutes) => {
  const [y, m, d] = dayKey.split('-').map(Number);
  return new Date(y, m - 1, d, 0, 0).getTime() + minutes * MIN;
};

/**
 * Schlaf-Sessions eines Tags (Tag = Aufwachtag). days = zusammengeführte Tage (insights.mergeDays),
 * google = Google-Tage (für Beginn/Ende mehrerer Episoden).
 */
export function sessionsFor(dayKey, days = {}, google = {}) {
  const d = days[dayKey] || {};
  const out = [];
  if (Array.isArray(d.sleepSegs) && d.sleepSegs.length) {
    const s = fromSegs(`${dayKey}-main`, d.sleepSegs);
    if (s) out.push(s);
  } else if (Array.isArray(google[dayKey]?.sleep) && google[dayKey].sleep.length) {
    google[dayKey].sleep.forEach((e, i) => {
      if (!fin(e.start) || !fin(e.end) || e.end <= e.start) return;
      const inBed = (e.end - e.start) / MIN;
      out.push({ id: `${dayKey}-g${i}`, start: e.start, end: e.end, stages: [], minutesAsleep: inBed * 0.92, minutesInBed: inBed, source: 'Google Health' });
    });
  } else if (fin(d.onsetMin) && fin(d.wakeMin) && fin(d.sleepMin)) {
    const end = atMinutes(dayKey, d.wakeMin);
    const dur = (((d.wakeMin - d.onsetMin) % 1440) + 1440) % 1440 || d.sleepMin;
    out.push({ id: `${dayKey}-sum`, start: end - dur * MIN, end, stages: [], minutesAsleep: d.sleepMin, minutesInBed: Math.max(dur, d.sleepMin), source: 'Zusammenfassung' });
  }
  if (Array.isArray(d.napSegs) && d.napSegs.length) {
    const n = fromSegs(`${dayKey}-nap`, d.napSegs);
    if (n) out.push(n);
  }
  return out;
}

/** Nickerchen-Regel wie in der App: < 60 min immer Nickerchen; ab 60 min Hauptschlaf, wenn die Mitte zwischen 20 und 10 Uhr liegt. */
export function classify(sessions) {
  if (!sessions.length) return { main: null, naps: [] };
  const night = (s) => {
    if (s.minutesInBed < 60) return false;
    const h = new Date(s.start + (s.end - s.start) / 2).getHours();
    return h >= 20 || h < 10;
  };
  const cands = sessions.filter(night);
  const pool = cands.length ? cands : sessions.filter((s) => s.minutesInBed >= 60);
  const main = pool.reduce((a, b) => (!a || b.minutesAsleep > a.minutesAsleep ? b : a), null);
  return { main, naps: sessions.filter((s) => s.id !== main?.id).sort((a, b) => a.start - b.start) };
}

export const WAKE_THRESHOLD = 3;

/** Detail einer Session. hr = [{t, bpm}] (Minutenwerte), sortiert. */
export function detail(session, hr = [], isNap = false) {
  const spans = session.stages.filter((s) => s.end > s.start).sort((a, b) => a.start - b.start);
  let hyp = [];
  let cursor = session.start;
  for (const sp of spans) {
    const start = Math.max(sp.start, cursor);
    if (sp.end <= start) continue;
    if (start - cursor >= 60000) hyp.push({ stage: 'unknown', start: cursor, end: start });
    const last = hyp.at(-1);
    if (last && last.stage === sp.stage && Math.abs(last.end - start) < 1000) last.end = sp.end;
    else hyp.push({ stage: sp.stage, start, end: sp.end });
    cursor = Math.max(cursor, sp.end);
  }
  const hasStages = hyp.some((s) => s.stage === 'deep' || s.stage === 'rem' || s.stage === 'light');
  if (!hyp.length) hyp = [{ stage: 'light', start: session.start, end: session.end }];
  const minutes = (s) => (s.end - s.start) / MIN;
  const stageMinutes = {};
  for (const s of hyp) stageMinutes[s.stage] = (stageMinutes[s.stage] || 0) + minutes(s);
  const fromStages = (stageMinutes.light || 0) + (stageMinutes.deep || 0) + (stageMinutes.rem || 0);
  const asleep = hasStages ? fromStages : session.minutesAsleep;
  const shares = {};
  if (asleep > 0 && hasStages) for (const st of ['light', 'deep', 'rem']) shares[st] = (stageMinutes[st] || 0) / asleep;
  const firstAsleep = hyp.find((s) => isAsleep(s.stage))?.start ?? null;
  const lastAsleep = [...hyp].reverse().find((s) => isAsleep(s.stage))?.end ?? null;
  const latency = hasStages && firstAsleep !== null ? Math.max(0, (firstAsleep - session.start) / MIN) : null;
  const wakeEvents = [];
  let waso = null;
  if (hasStages && firstAsleep !== null && lastAsleep !== null) {
    waso = 0;
    for (const s of hyp) {
      if (s.stage === 'awake' && s.start >= firstAsleep && s.end <= lastAsleep) {
        waso += minutes(s);
        if (minutes(s) >= WAKE_THRESHOLD) wakeEvents.push({ start: s.start, end: s.end, minutes: minutes(s) });
      }
    }
  }
  const inBed = session.minutesInBed;
  const nightHR = hr.filter((x) => x.t >= session.start && x.t <= session.end);
  const bpm = nightHR.map((x) => x.bpm);
  return {
    session, isNap, hypnogram: hyp, hasStages, inBedMinutes: inBed, asleepMinutes: asleep, latencyMinutes: latency,
    efficiency: inBed > 0 ? Math.min(100, (asleep / inBed) * 100) : null, wakeEvents, wasoMinutes: waso, stageMinutes, stageShares: shares,
    heartRate: nightHR, minHR: lowestSustained(bpm), avgHR: bpm.length ? mean(bpm) : null, firstAsleep, lastAsleep,
  };
}

/** Niedrigster Puls als gleitender 5-Minuten-Mittelwert. */
export function lowestSustained(bpm) {
  if (bpm.length < 5) return bpm.length ? Math.min(...bpm) : null;
  let best = Infinity;
  for (let i = 0; i <= bpm.length - 5; i++) best = Math.min(best, mean(bpm.slice(i, i + 5)));
  return fin(best) ? best : null;
}

export function addDays(key, n) {
  const [y, m, d] = key.split('-').map(Number);
  const t = new Date(Date.UTC(y, m - 1, d + n));
  return t.toISOString().slice(0, 10);
}

/** Durchschnitt der Hauptschlaf-Nächte in den `days` Tagen vor `dayKey`. hrFor(session) → Minutenwerte. */
export function comparison(days, dayKey, sessionsOf, hrFor = () => []) {
  const details = [];
  for (let o = 1; o <= days; o++) {
    const key = addDays(dayKey, -o);
    const main = classify(sessionsOf(key)).main;
    if (main) details.push(detail(main, hrFor(main)));
  }
  if (!details.length) return null;
  const avg = (vals) => {
    const v = vals.filter((x) => x !== null && x !== undefined && fin(x));
    return v.length ? mean(v) : null;
  };
  return {
    days, nights: details.length,
    asleepMinutes: avg(details.map((d) => d.asleepMinutes)), efficiency: avg(details.map((d) => d.efficiency)),
    deepShare: avg(details.map((d) => d.stageShares.deep ?? null)), remShare: avg(details.map((d) => d.stageShares.rem ?? null)),
    latencyMinutes: avg(details.map((d) => d.latencyMinutes)), wakeEvents: avg(details.map((d) => (d.hasStages ? d.wakeEvents.length : null))),
    avgHR: avg(details.map((d) => d.avgHR)),
  };
}

/** 96 Viertelstunden-Slots (ab 12:00 gezählt), in denen geschlafen wurde. */
export function asleepSlots(sessions) {
  const slots = new Set();
  for (const s of sessions) {
    const spans = s.stages.filter((x) => isAsleep(x.stage));
    const ranges = spans.length ? spans.map((x) => [x.start, x.end]) : [[s.start, s.end]];
    for (const [a, b] of ranges) {
      for (let t = a; t < b; t += 15 * MIN) {
        const d = new Date(t);
        slots.add(Math.floor(((d.getHours() * 60 + d.getMinutes() + 720) % 1440) / 15));
      }
    }
  }
  return slots;
}

/** Schlafregelmäßigkeit 0–100 (Überlappung aufeinanderfolgender Tage, 14 Tage). null bei < 3 Tagespaaren. */
export function regularity(sessionsOf, dayKey, days = 14) {
  const keys = Array.from({ length: days }, (_, i) => addDays(dayKey, -(days - 1 - i)));
  const by = {};
  for (const k of keys) {
    const s = sessionsOf(k);
    if (s.length) by[k] = asleepSlots(s);
  }
  const scores = [];
  for (let i = 1; i < keys.length; i++) {
    const a = by[keys[i - 1]];
    const b = by[keys[i]];
    if (!a || !b) continue;
    const union = new Set([...a, ...b]).size;
    if (!union) continue;
    let inter = 0;
    for (const x of a) if (b.has(x)) inter++;
    scores.push((inter / union) * 100);
  }
  return scores.length >= 3 ? mean(scores) : null;
}

export function regularityLabel(v) {
  if (v >= 80) return 'sehr regelmäßig';
  if (v >= 70) return 'regelmäßig';
  if (v >= 55) return 'eher unregelmäßig';
  return 'unregelmäßig';
}

// ---------- Schlafplaner ----------

export const MAX_NAP_CREDIT = 90;
export const DEFAULT_LATENCY = 15;
export const CONFIG = { debtRepayFraction: 0.3, strainNeedBoostMaxMinutes: 45 };

const clockMinutes = (t) => {
  const d = new Date(t);
  return d.getHours() * 60 + d.getMinutes();
};

/**
 * input: {baseNeedMinutes, debtMinutes, strainToday (0–21), napMinutesToday, recentMainSleeps:[session], fixedWakeMinutes?, regularity?}
 */
export function plan(input) {
  const base = input.baseNeedMinutes;
  const debtAdd = Math.max(0, input.debtMinutes || 0) * CONFIG.debtRepayFraction;
  const strainAdd = clamp(((input.strainToday || 0) - 8) / 13, 0, 1) * CONFIG.strainNeedBoostMaxMinutes;
  const napCredit = Math.min(Math.max(0, input.napMinutesToday || 0), MAX_NAP_CREDIT);
  const need = clamp(base + debtAdd + strainAdd - napCredit, base - 60, base + 150);
  const recent = (input.recentMainSleeps || []).slice(-14);
  const wakes = recent.map((s) => clockMinutes(s.end));
  const beds = recent.map((s) => {
    const m = clockMinutes(s.start);
    return m >= 720 ? m - 1440 : m;
  });
  const lat = recent
    .map((s) => {
      const first = s.stages.filter((x) => isAsleep(x.stage)).map((x) => x.start);
      if (!first.length) return null;
      const v = (Math.min(...first) - s.start) / MIN;
      return v >= 0 && v <= 120 ? v : null;
    })
    .filter((v) => v !== null);
  const latency = lat.length >= 3 ? clamp(percentile(lat, 0.5) ?? DEFAULT_LATENCY, 5, 45) : DEFAULT_LATENCY;
  const fixed = fin(input.fixedWakeMinutes) ? input.fixedWakeMinutes : null;
  const wake = fixed ?? (wakes.length >= 3 ? percentile(wakes, 0.5) : null);
  const bed = wake === null ? null : wake - need - latency;
  const windowMinutes = 15;
  return {
    baseMinutes: base, debtMinutes: input.debtMinutes || 0, debtAddMinutes: debtAdd, strainAddMinutes: strainAdd, napCreditMinutes: napCredit,
    needMinutes: need, latencyMinutes: latency, wakeMinutes: wake, wakeIsFixed: fixed !== null, bedMinutes: bed, windowMinutes,
    regularity: input.regularity ?? null, bedSpreadMinutes: beds.length >= 3 ? sd(beds) : null, wakeSpreadMinutes: wakes.length >= 3 ? sd(wakes) : null,
    nightsUsed: recent.length,
    bedWindow: bed === null ? null : [bed - windowMinutes, bed + windowMinutes],
    wakeWindow: wake === null ? null : [wake - windowMinutes, wake + windowMinutes],
  };
}

export const clock = (minutes) => {
  const m = ((Math.round(minutes) % 1440) + 1440) % 1440;
  return `${String(Math.floor(m / 60)).padStart(2, '0')}:${String(m % 60).padStart(2, '0')}`;
};
