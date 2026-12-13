// Heute/Trends/Fitness/Laufband mit synthetischen Daten prüfen (keine echten Personendaten).
import test from 'node:test';
import assert from 'node:assert/strict';
import * as I from '../js/insights.js';
import * as L from '../js/laufband.js';

const pad = (n) => String(n).padStart(2, '0');
const dayKey = (i) => {
  const d = new Date(Date.UTC(2026, 0, 1 + i));
  return `${d.getUTCFullYear()}-${pad(d.getUTCMonth() + 1)}-${pad(d.getUTCDate())}`;
};
const steadyDays = (n, f = () => ({})) => {
  const days = {};
  for (let i = 0; i < n; i++) days[dayKey(i)] = { rhr: 52 + (i % 3) - 1, hrv: 90 + ((i * 7) % 11) - 5, sleepMin: 470 + ((i * 13) % 30) - 15, resp: 14.5, wakeMin: 7 * 60 + (i % 2) * 10, ...f(i) };
  return days;
};

test('Tage zusammenführen: WHOOP hat Vorrang, Google ergänzt', () => {
  const start = new Date(2026, 0, 4, 23, 30).getTime();
  const end = new Date(2026, 0, 5, 7, 0).getTime();
  const m = I.mergeDays({ '2026-01-05': { rhr: 50, hrv: null } }, { '2026-01-05': { restingHR: 58, hrv: 80, mainSleepMinutes: 420, sleep: [{ start, end }] }, '2026-01-06': { steps: 9000 } });
  assert.equal(m['2026-01-05'].rhr, 50);
  assert.equal(m['2026-01-05'].hrv, 80);
  assert.equal(m['2026-01-05'].sleepMin, 420);
  assert.equal(m['2026-01-05'].onsetMin, 23 * 60 + 30);
  assert.equal(m['2026-01-05'].wakeMin, 7 * 60);
  assert.equal(m['2026-01-06'].steps, 9000);
});

test('Bereitschaft: normale Nacht grün, schlechte Nacht rot', () => {
  const days = steadyDays(20);
  const normal = I.readinessFor(days, dayKey(19));
  assert.ok(normal.score >= 67, `normal ${normal.score}`);
  assert.equal(normal.band, 'gruen');
  assert.equal(normal.parts.length, 3);

  days[dayKey(20)] = { rhr: 61, hrv: 55, sleepMin: 300, resp: 16 };
  const bad = I.readinessFor(days, dayKey(20));
  assert.ok(bad.score < 34, `schlecht ${bad.score}`);
  assert.equal(bad.band, 'rot');
  assert.equal(bad.penalty, 10);

  assert.equal(I.readinessFor(steadyDays(2), dayKey(1)), null, 'zu wenig Basis');
  const r = I.readiness(days, dayKey(22));
  assert.equal(r.key, dayKey(20));
  assert.equal(r.stale, true);
  assert.equal(I.readiness(days, dayKey(20)).stale, false);
  assert.ok(I.readinessSeries(days).length >= 17);
});

test('Bereitschaft ohne HRV nutzt Ruhepuls und Schlaf', () => {
  const days = steadyDays(10, () => ({ hrv: null }));
  const r = I.readinessFor(days, dayKey(9));
  assert.deepEqual(r.parts.map((p) => p.key), ['rhr', 'sleep']);
  assert.equal(r.provisional, true);
});

test('Schlafplan: Schuld, Bedarf heute Nacht, Zubettgehzeit', () => {
  const days = {};
  for (let i = 0; i < 7; i++) days[dayKey(i)] = { sleepMin: 420, wakeMin: 7 * 60 };
  const p = I.sleepPlan(days, dayKey(6), { age: 20, loadToday: 160 });
  assert.equal(p.base, 480);
  assert.equal(p.debt, 7 * 60);
  assert.equal(p.tonight, 480 + 60 + 20);
  assert.equal(p.bedtime, (7 * 60 - 560 - 15 + 1440) % 1440);
  assert.equal(I.sleepPlan({ [dayKey(0)]: { sleepMin: 400 } }, dayKey(0)).debt, null);
  assert.equal(I.baseSleepNeed(70), 450);
});

test('Training: Doppelte Sitzung wird nicht gezählt, CTL/ATL/TSB', () => {
  const t = Date.parse('2026-01-10T18:00:00');
  const items = I.trainingItems(
    [{ date: '2026-01-10', start: '2026-01-10 18:05:00', minutes: 60, zones: [0, 0, 100, 0, 0], name: 'Laufen' }],
    [{ kind: 'workout', start: t, zoneMinutes: [0, 0, 60, 0, 0, 0] }, { kind: 'breathing', start: t }, { kind: 'workout', start: t + 2 * 86400000, zoneMinutes: [0, 0, 30, 0, 0, 0] }],
    (ms) => new Date(ms).toISOString().slice(0, 10),
  );
  assert.equal(items.length, 2);
  assert.equal(items[0].load, 180);
  assert.equal(items[1].load, 60);

  const many = [];
  for (let i = 0; i < 60; i++) if (i % 2 === 0) many.push({ date: dayKey(i), load: 100 });
  const ff = I.fitnessFatigue(many, dayKey(60));
  assert.ok(ff.ctl > 45 && ff.ctl < 55, `ctl ${ff.ctl}`);
  // Gleichmäßiges Training ist „ausgeglichen“, nicht „ermüdet“ – auch bei kurzer Historie
  assert.equal(ff.verdict, 'ausgeglichen');
  assert.equal(I.fitnessFatigue(many.filter((x) => x.date >= dayKey(28)), dayKey(60)).verdict, 'ausgeglichen');
  assert.equal(ff.spanDays, 60);
  assert.notEqual(ff.verdict, 'zu-wenig-daten');
  // Nach 8 Tagen Pause frischer als mitten im Training
  const rest = I.fitnessFatigue(many, dayKey(66));
  assert.ok(rest.tsbPct > ff.tsbPct);
  assert.equal(rest.verdict, 'frisch');
  // Monate ohne Training: kein „frisch“, sondern nicht bewertbar
  const old = I.fitnessFatigue(many, dayKey(150));
  assert.equal(old.verdict, 'veraltet');
  assert.equal(old.daysSinceLoad, 92);
  assert.equal(I.fitnessFatigue([], dayKey(1)), null);

  const a = I.acwr(many, dayKey(60));
  assert.equal(a.acute, 300);
  assert.equal(a.chronic, 1300 / 4);
  assert.ok(Math.abs(a.ratio - 300 / 325) < 1e-9);
  assert.equal(I.acwr(many.slice(0, 5), dayKey(10)).ratio, null);
});

test('Tagesempfehlung: Frühwarnung schlägt grüne Bereitschaft', () => {
  const profile = { restingHR: 50, maxHR: 200 };
  const green = { score: 80, band: 'gruen', stale: false };
  assert.equal(I.dailyPlan({ readiness: green, profile }).level, 'hart');
  assert.equal(I.dailyPlan({ readiness: green, warning: { status: 'warnung' }, profile }).level, 'pause');
  assert.equal(I.dailyPlan({ readiness: green, acwr: 1.7, profile }).level, 'moderat');
  assert.equal(I.dailyPlan({ readiness: { score: 20, band: 'rot', stale: false }, profile }).level, 'locker');
  const open = I.dailyPlan({ profile });
  assert.equal(open.level, 'offen');
  assert.deepEqual(I.dailyPlan({ readiness: { score: 50, band: 'gelb', stale: false }, profile }).hr, [125, 148]);
});

test('Wochenbericht vergleicht 7 Tage mit den 7 davor', () => {
  const days = {};
  for (let i = 0; i < 14; i++) days[dayKey(i)] = { rhr: i < 7 ? 55 : 52, hrv: i < 7 ? 80 : 90 };
  const w = I.weeklyReport(days, dayKey(13), [{ date: dayKey(12), load: 100 }, { date: dayKey(2), load: 50 }]);
  const rhr = w.rows.find((r) => r.key === 'rhr');
  assert.equal(rhr.diff, -3);
  assert.equal(rhr.good, true);
  assert.equal(w.rows.find((r) => r.key === 'hrv').good, true);
  assert.deepEqual(w.training, { count: 1, load: 100, prevCount: 1, prevLoad: 50 });
});

test('VO₂max (Uth, Laufband) und Fitnessalter (HUNT-Normen)', () => {
  assert.equal(Math.round(I.vo2maxUth(200, 50) * 10) / 10, 61.2);
  // 10 km/h flach bei 75 % Herzfrequenz-Reserve
  const v = I.vo2FromTreadmill(10, 0, 50 + 0.75 * 150, 50, 200);
  assert.ok(v > 45 && v < 48, `vo2 ${v}`);
  assert.equal(I.vo2FromTreadmill(7, 0, 150, 50, 200), null, 'Übergang Gehen/Laufen');
  assert.equal(I.vo2FromTreadmill(10, 0, 70, 50, 200), null, 'zu niedrige Intensität');
  assert.equal(I.fitnessAge(54.4, 'male'), 25);
  assert.equal(I.fitnessAge(47.4, 'male'), 45);
  assert.equal(I.fitnessAge(70, 'male'), 19);
  assert.equal(Math.round(I.vo2Norm(45, 'female') * 10) / 10, 36);
});

test('Energie und Gewichtstrend', () => {
  const e = I.energy({ weightKg: 70, heightCm: 180, age: 30, sex: 'male', pal: 1.5 });
  assert.equal(e.bmr, 700 + 1125 - 150 + 5);
  assert.equal(e.tdee, e.bmr * 1.5);
  assert.equal(e.proteinLo, 112);
  const body = [0, 7, 14, 21].map((d, i) => ({ date: dayKey(d), weight: 70 - i * 0.5 }));
  const t = I.weightTrend(body, dayKey(21));
  assert.ok(Math.abs(t.perWeek + 0.5) < 1e-9);
  assert.ok(Math.abs(t.kcalPerDay + 550) < 1e-6);
  assert.equal(I.weightTrend(body.slice(0, 2), dayKey(21)), null);
});

test('Check-in: Gewohnheit gegen die folgende Nacht', () => {
  const checkins = {};
  const days = {};
  for (let i = 0; i < 12; i++) {
    const alk = i % 2 === 0;
    checkins[dayKey(i)] = { habits: { alkohol: alk }, mood: alk ? 2 : 4 };
    days[dayKey(i + 1)] = { hrv: alk ? 60 + (i % 3) : 90 + (i % 3), rhr: alk ? 58 : 52, sleepMin: alk ? 400 + i : 470 + i };
  }
  const eff = I.checkinEffects(checkins, days);
  const a = eff.find((e) => e.key === 'alkohol');
  assert.equal(a.nYes, 6);
  const hrv = a.effects.find((e) => e.key === 'hrv');
  assert.ok(hrv.clear);
  assert.equal(hrv.good, false);
  assert.ok(hrv.diff < -25);
  // Stimmung von Tag D gegen den Schlaf der Nacht davor (Aufwachtag D): hier synthetisch gegenläufig.
  const ml = I.moodLinks(checkins, days, { minN: 5 });
  assert.ok(ml[0].r < -0.9 && ml[0].clear, `r ${ml[0].r}`);
  assert.equal(ml[1].n, 0);
  assert.equal(I.pearson([1, 2], [1, 2]), null);
});

test('Gleitendes Mittel und Reihen', () => {
  const pts = [0, 1, 2, 10].map((d) => ({ key: dayKey(d), v: d }));
  const r = I.rolling(pts, 7);
  assert.equal(r[2].v, 1);
  assert.equal(r[3].v, 10);
  const days = { [dayKey(0)]: { hrv: 1 }, [dayKey(1)]: { hrv: null }, [dayKey(2)]: { hrv: 3 } };
  assert.deepEqual(I.seriesOf(days, 'hrv', dayKey(0), dayKey(5)).map((p) => p.v), [1, 3]);
});

// ---------- Laufband ----------

/** Synthetischer Lauf: Puls folgt dem Tempo mit Zeitkonstante tau (s), plus Drift. */
function simulateRun({ plan, tau = 30, rest = 60, driftPerMin = 0, recoverySec = 0 }) {
  const t0 = Date.parse('2026-01-10T10:00:00Z');
  const segments = [];
  let at = t0;
  for (const p of plan) {
    segments.push({ start: at, kmh: p.kmh, incline: p.incline || 0 });
    at += p.sec * 1000;
  }
  const workEnd = at;
  if (recoverySec) segments.push({ start: workEnd, kmh: 0, incline: 0 });
  const end = workEnd + recoverySec * 1000;
  const samples = [];
  let bpm = 90;
  for (let t = t0; t < end; t += 1000) {
    const seg = [...segments].reverse().find((s) => s.start <= t);
    const minutesIn = (t - seg.start) / 60000;
    const target = seg.kmh > 0.5 ? rest + 8.5 * L.flatKmh(seg.kmh, seg.incline) + driftPerMin * Math.max(0, minutesIn) : 95;
    const k = seg.kmh > 0.5 ? 1 / tau : 1 / 45;
    bpm += (target - bpm) * k;
    samples.push({ t, bpm });
  }
  return { start: t0, end, workEnd: recoverySec ? workEnd : null, segments, samples: L.bin5s(samples) };
}

test('Laufband: Blöcke, Strecke, Pace, Flachtempo', () => {
  const run = simulateRun({ plan: [{ kmh: 8, sec: 600 }, { kmh: 10, sec: 600 }] });
  const b = L.blocks(run.segments, run.end);
  assert.equal(b.length, 2);
  assert.ok(Math.abs(L.distanceKm(run.segments, run.end) - (8 / 6 + 10 / 6)) < 1e-9);
  assert.equal(L.pace(10), '6:00');
  assert.equal(L.pace(0), '–');
  assert.ok(Math.abs(L.flatKmh(10, 2) - 10.9) < 1e-9);
});

test('Laufband: Anlaufzeit τ wird ungefähr erkannt', () => {
  const run = simulateRun({ plan: [{ kmh: 7, sec: 360 }, { kmh: 11, sec: 360 }], tau: 30 });
  const k = L.kinetics(run.samples, run.segments, run.end);
  assert.equal(k.length, 1);
  assert.ok(k[0].tau >= 20 && k[0].tau <= 45, `tau ${k[0].tau}`);
  assert.equal(k[0].provisional, false);
});

test('Laufband: Drift stabil vs. stark', () => {
  const stable = simulateRun({ plan: [{ kmh: 9, sec: 1500 }] });
  const ds = L.bestDrift(stable.samples, stable.segments, stable.end);
  assert.equal(ds.rating, 'stabil');
  const drifting = simulateRun({ plan: [{ kmh: 9, sec: 1500 }], driftPerMin: 1.2 });
  const dd = L.bestDrift(drifting.samples, drifting.segments, drifting.end);
  assert.ok(dd.percent > 5, `drift ${dd.percent}`);
  assert.equal(L.bestDrift(stable.samples, stable.segments, stable.start + 600000), null, 'zu kurz');
});

test('Laufband: Erholungspuls, Effizienz, Bericht, Form-Check', () => {
  const run = simulateRun({ plan: [{ kmh: 8, sec: 420 }, { kmh: 10, sec: 420 }], recoverySec: 150 });
  const rep = L.report(run);
  assert.ok(rep.recovery.drop60 > 20, `hrr ${rep.recovery.drop60}`);
  assert.ok(rep.recovery.after120 < rep.recovery.after60);
  assert.equal(rep.efficiency.length, 2);
  assert.ok(rep.efficiency[0].mpb > 1 && rep.efficiency[0].mpb < 2);
  assert.ok(rep.meanTau > 0);

  const fv = L.formCheckValue(run);
  assert.equal(fv.kmh, 8);
  assert.ok(fv.bpm > 120);
  assert.match(L.formCheck(fv, []).text, /Noch 3 Läufe/);
  const hist = [fv.bpm - 8, fv.bpm - 7, fv.bpm - 9].map((bpm) => ({ kmh: 8, incline: 0, bpm }));
  const fc = L.formCheck(fv, hist);
  assert.equal(Math.round(fc.delta), 8);
  assert.match(fc.text, /höher als sonst/);
  assert.match(L.formCheck(fv, hist.map((h) => ({ ...h, bpm: fv.bpm }))).text, /üblichen Bereich/);
  assert.equal(L.formCheck(fv, hist.map((h) => ({ ...h, kmh: 9 }))).usual, null, 'anderes Tempo zählt nicht');
});

test('Laufband: Live-Abschnitt und Pulstrend', () => {
  const run = simulateRun({ plan: [{ kmh: 9, sec: 900 }] });
  const lb = L.liveBlock(run.samples, run.segments, run.end);
  assert.ok(lb.sec >= 899);
  assert.ok(lb.mpb > 1);
  const rising = [];
  for (let i = 0; i < 90; i++) rising.push({ t: i * 1000, bpm: 100 + i / 6 });
  assert.ok(Math.abs(L.hrTrend(rising, 89000) - 10) < 0.01);
  assert.equal(L.hrTrend(rising.slice(0, 3), 3000), null);
});
