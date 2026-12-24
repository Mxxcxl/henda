// Laufband-Analysen: Puls-Anlaufzeit (τ), Herz-Drift, Meter pro Herzschlag, Erholungspuls
// (HRR) und Form-Check. Übertragen aus der iOS-App (Core/Metrics/TrainingAnalytics.swift).
// Reine Rechenfunktionen: samples = [{t (ms), bpm}], segments = [{start (ms), kmh, incline}].
// Keine Diagnose – die Werte zeigen Tendenzen, die man mit sich selbst vergleicht.

const S = 1000;
const fin = Number.isFinite;
const mean = (xs) => (xs.length ? xs.reduce((s, x) => s + x, 0) / xs.length : null);
const median = (xs) => {
  const a = [...xs].sort((x, y) => x - y);
  if (!a.length) return null;
  const m = a.length >> 1;
  return a.length % 2 ? a[m] : (a[m - 1] + a[m]) / 2;
};

/** Gleichwertiges Flachtempo nach der ACSM-Laufformel: v · (1 + 4,5 · Steigung). */
export const flatKmh = (kmh, incline) => kmh * (1 + (4.5 * Math.max(0, incline || 0)) / 100);

/** Pace in min/km als Text, z. B. "6:15". */
export function pace(kmh) {
  if (!(kmh > 0.5)) return '–';
  const sec = Math.round(3600 / kmh);
  return `${Math.floor(sec / 60)}:${String(sec % 60).padStart(2, '0')}`;
}

/** 5-Sekunden-Mittel (wie in der iOS-App), damit Mindestzahlen unabhängig von der Sendefrequenz sind. */
export function bin5s(samples) {
  const map = new Map();
  for (const s of samples) {
    const k = Math.floor(s.t / 5000);
    const e = map.get(k) || { sum: 0, n: 0 };
    e.sum += s.bpm;
    e.n++;
    map.set(k, e);
  }
  return [...map.entries()].sort((a, b) => a[0] - b[0]).map(([k, e]) => ({ t: k * 5000 + 2500, bpm: e.sum / e.n }));
}

/** Abschnitte mit konstantem Tempo bis `end`; Stillstand (≤ 0,5 km/h) fällt weg. */
export function blocks(segments, end) {
  const sorted = [...(segments || [])].sort((a, b) => a.start - b.start);
  const out = [];
  sorted.forEach((s, i) => {
    if (s.start >= end) return;
    const stop = i + 1 < sorted.length ? Math.min(sorted[i + 1].start, end) : end;
    if (stop <= s.start || !(s.kmh > 0.5)) return;
    out.push({ start: s.start, end: stop, kmh: s.kmh, incline: s.incline || 0, seconds: (stop - s.start) / S, flat: flatKmh(s.kmh, s.incline) });
  });
  return out;
}

function meanIn(samples, a, b, minCount = 1) {
  const v = samples.filter((s) => s.t >= a && s.t < b).map((s) => s.bpm);
  return v.length >= minCount ? mean(v) : null;
}

/** Herz-Drift: Einschwingen (5 min) weglassen, Rest halbieren; < 5 % stabil (Friel). */
export function drift(samples, block, { settle = 300, minAnalyzed = 480 } = {}) {
  const from = block.start + settle * S;
  const analyzed = (block.end - from) / S;
  if (analyzed < minAnalyzed) return null;
  const mid = from + (analyzed / 2) * S;
  const minCount = Math.max(6, Math.floor((analyzed / 2 / 5) * 0.5));
  const a = meanIn(samples, from, mid, minCount);
  const b = meanIn(samples, mid, block.end, minCount);
  if (a === null || b === null || a <= 0) return null;
  const percent = (b / a - 1) * 100;
  return { first: a, second: b, percent, minutes: analyzed / 60, kmh: block.kmh, incline: block.incline, rating: percent < 5 ? 'stabil' : percent < 10 ? 'deutlich' : 'stark' };
}

export function bestDrift(samples, segments, end) {
  for (const b of blocks(segments, end).sort((x, y) => y.seconds - x.seconds)) {
    const d = drift(samples, b);
    if (d) return d;
  }
  return null;
}

/** Anlaufzeit τ: Sekunden bis 63 % des Pulsanstiegs nach einem schnelleren Tempo (≥ +0,8 km/h flach). */
export function kinetics(samples, segments, end) {
  const list = blocks(segments, end);
  const out = [];
  for (let i = 1; i < list.length; i++) {
    const prev = list[i - 1];
    const cur = list[i];
    if (cur.flat < prev.flat + 0.8 || Math.abs(cur.start - prev.end) >= S || cur.seconds < 120) continue;
    const change = cur.start;
    const base = meanIn(samples, change - 30 * S, change, 3);
    if (base === null) continue;
    const steadyEnd = Math.min(cur.end, change + 360 * S);
    const win = cur.seconds >= 240 ? 60 : 30;
    const steady = meanIn(samples, steadyEnd - win * S, steadyEnd, 3);
    if (steady === null) continue;
    const rise = steady - base;
    if (rise < 6) continue;
    const target = base + 0.632 * rise;
    const hit = samples.find((s) => s.t >= change && s.t < steadyEnd && s.bpm >= target);
    if (!hit) continue;
    out.push({ at: change, fromKmh: prev.kmh, toKmh: cur.kmh, base, steady, tau: Math.max(5, (hit.t - change) / S), provisional: cur.seconds < 240 });
  }
  return out;
}

/** Erholungspuls: Mittel der letzten 15 s vor Belastungsende gegen 60 s und 120 s danach (Cole 1999). */
export function recovery(samples, workEnd) {
  const peak = meanIn(samples, workEnd - 15 * S, workEnd, 2);
  if (peak === null) return null;
  const a60 = meanIn(samples, workEnd + 50 * S, workEnd + 70 * S, 2);
  const a120 = meanIn(samples, workEnd + 110 * S, workEnd + 130 * S, 2);
  const drop60 = a60 === null ? null : peak - a60;
  const rating = drop60 === null ? null : drop60 < 12 ? 'niedrig' : drop60 < 18 ? 'mittel' : drop60 < 25 ? 'gut' : 'sehr gut';
  return { peak, after60: a60, after120: a120, drop60, drop120: a120 === null ? null : peak - a120, rating };
}

export const metersPerBeat = (kmh, incline, bpm) => (bpm > 30 && kmh > 0.5 ? (flatKmh(kmh, incline) * 1000) / 60 / bpm : null);

/** Meter pro Herzschlag je Abschnitt ab 4 min (ohne die ersten 2 min). */
export function efficiency(samples, segments, end) {
  return blocks(segments, end)
    .map((b) => {
      if (b.seconds < 240) return null;
      const bpm = meanIn(samples, b.start + 120 * S, b.end, 6);
      const mpb = bpm === null ? null : metersPerBeat(b.kmh, b.incline, bpm);
      return mpb === null ? null : { kmh: b.kmh, incline: b.incline, bpm, minutes: b.seconds / 60, mpb };
    })
    .filter(Boolean);
}

export const distanceKm = (segments, end) => blocks(segments, end).reduce((s, b) => s + (b.kmh * b.seconds) / 3600, 0);

/** Gesamtbericht einer Sitzung (samples bereits als 5-s-Mittel). */
export function report({ samples, segments, workEnd = null, end }) {
  const stop = workEnd ?? end;
  const kin = kinetics(samples, segments, stop);
  const done = kin.filter((k) => !k.provisional).map((k) => k.tau);
  return {
    distanceKm: distanceKm(segments, stop),
    drift: bestDrift(samples, segments, stop),
    kinetics: kin,
    meanTau: done.length ? mean(done) : null,
    recovery: workEnd ? recovery(samples, workEnd) : null,
    efficiency: efficiency(samples, segments, stop),
  };
}

/** Form-Check: Puls in Minute 4–5 des ersten Abschnitts (beginnt ≤ 60 s nach Start, läuft ≥ 5 min). */
export function formCheckValue({ start, end, workEnd = null, samples, segments }) {
  const first = blocks(segments, workEnd ?? end)[0];
  if (!first || first.start - start > 60 * S || first.seconds < 300) return null;
  const bpm = meanIn(samples, first.start + 240 * S, first.start + 300 * S, 6);
  return bpm === null ? null : { kmh: first.kmh, incline: first.incline, bpm };
}

/** Vergleich mit früheren Form-Checks gleichen Tempos (Median, ab 3 früheren Läufen). */
export function formCheck(now, history) {
  if (!now) return null;
  const prev = (history || []).filter((h) => h && Math.abs(h.kmh - now.kmh) < 0.05 && Math.abs(h.incline - now.incline) < 0.25).slice(0, 10).map((h) => h.bpm);
  const usual = prev.length >= 3 ? median(prev) : null;
  const delta = usual === null ? null : now.bpm - usual;
  let text;
  const sp = now.kmh.toFixed(1).replace('.', ',');
  if (delta === null) text = `Noch ${Math.max(0, 3 - prev.length)} Läufe mit ${sp} km/h zum Start, dann vergleicht die App deine Tagesform.`;
  else {
    const d = Math.round(delta);
    if (d >= 5) text = `Puls ${d} Schläge höher als sonst bei diesem Tempo. Möglich: nicht erholt, wenig Schlaf, Hitze, Koffein oder ein Infekt. Heute eher locker.`;
    else if (d <= -4) text = `Puls ${-d} Schläge niedriger als sonst bei diesem Tempo: gut erholt oder fitter geworden.`;
    else text = `Puls im üblichen Bereich (${d >= 0 ? '+' : ''}${d}): normale Tagesform.`;
  }
  return { ...now, usual, delta, previous: prev.length, text };
}

/** Pulstrend der letzten `seconds` Sekunden in bpm/min (lineare Regression). */
export function hrTrend(samples, now, seconds = 90) {
  const pts = samples.filter((s) => s.t >= now - seconds * S && s.t <= now);
  if (pts.length < 6 || pts.at(-1).t - pts[0].t < (seconds * S) / 2) return null;
  const mx = mean(pts.map((p) => p.t));
  const my = mean(pts.map((p) => p.bpm));
  const sxx = pts.reduce((s, p) => s + (p.t - mx) ** 2, 0);
  if (!sxx) return null;
  return (pts.reduce((s, p) => s + (p.t - mx) * (p.bpm - my), 0) / sxx) * 60000;
}

/** Laufender Abschnitt mit Live-Kennzahlen für den Monitor. */
export function liveBlock(samples, segments, now) {
  const list = blocks(segments, now);
  const cur = list.at(-1);
  if (!cur || cur.end < now - S) return null;
  const sec = (now - cur.start) / S;
  const settled = sec >= 120 ? meanIn(samples, cur.start + 120 * S, now, 6) : null;
  return { ...cur, sec, avg: settled, mpb: settled === null ? null : metersPerBeat(cur.kmh, cur.incline, settled), drift: drift(samples, { ...cur, end: now }) };
}
