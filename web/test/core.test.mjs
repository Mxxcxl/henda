// Tests der Kernlogik mit synthetischen Werten: node --test web/test
import test from 'node:test';
import assert from 'node:assert/strict';
import * as C from '../js/core.js';
import { findKey, parseSleep } from '../js/google.js';

const near = (a, b, eps = 1e-6) => assert.ok(Math.abs(a - b) <= eps, `${a} ≉ ${b}`);

test('Herzfrequenz-Paket: Fitbit-Air-Format (Flags 0x01, UInt16)', () => {
  const m = C.parseHeartRate([0x01, 0x48, 0x00]);
  assert.deepEqual(m, { bpm: 72, sensorContact: null, energyKJ: null, rrMs: [] });
});

test('Herzfrequenz-Paket: UInt8, Hautkontakt, Energie, RR (Brustgurt)', () => {
  // Flags: UInt8 + Kontakt unterstützt + erkannt + Energie + RR = 0x1E
  const m = C.parseHeartRate([0x1e, 60, 0x10, 0x00, 0x00, 0x04, 0x00, 0x02]);
  assert.equal(m.bpm, 60);
  assert.equal(m.sensorContact, true);
  assert.equal(m.energyKJ, 16);
  assert.equal(m.rrMs.length, 2);
  near(m.rrMs[0], 1000);
  near(m.rrMs[1], 500);
});

test('Herzfrequenz-Paket: abgeschnitten oder leer → null', () => {
  assert.equal(C.parseHeartRate([]), null);
  assert.equal(C.parseHeartRate([0x01, 0x48]), null);
  assert.equal(C.parseHeartRate([0x00]), null);
  assert.equal(C.parseHeartRate([0x08, 70, 0x01]), null);
});

test('Plausibilität: 0 bpm und fehlender Hautkontakt werden verworfen', () => {
  assert.equal(C.isPlausible({ bpm: 0, sensorContact: null }), false);
  assert.equal(C.isPlausible({ bpm: 70, sensorContact: false }), false);
  assert.equal(C.isPlausible({ bpm: 70, sensorContact: null }), true);
});

test('RR-Filter und RMSSD', () => {
  const rr = [800, 810, 790, 805, 1600, 795, 800, 812, 798, 803];
  const clean = C.cleanRR(rr);
  assert.ok(!clean.includes(1600));
  assert.equal(C.rmssd([800, 800, 800]), null);
  near(C.rmssd([800, 810, 800, 810, 800, 810, 800, 810]), 10);
});

test('Zonen nach Karvonen und Bereichsgrenzen', () => {
  const p = { age: 30, sex: 'male', weightKg: 80, heightCm: 180, restingHR: 58, maxHR: 187 };
  assert.equal(C.zone(70, p), null);
  assert.equal(C.zone(84, p), 0); // 58 + 0,2 × 129 = 83,8
  assert.equal(C.zone(150, p), 3); // 0,713 der Reserve → Fordernd
  assert.equal(C.zone(155, p), 4); // 0,752 → Hart
  assert.equal(C.zone(187, p), 5);
  assert.deepEqual(C.zoneRange(2, p), [116, 135]);
  assert.equal(C.defaultMaxHR(30), 187);
});

test('Kalorien: in Ruhe mindestens Grundumsatz', () => {
  const p = { age: 30, sex: 'male', weightKg: 80, heightCm: 180, restingHR: 58, maxHR: 187 };
  const basal = C.basalKcalPerDay(p) / 1440;
  near(C.kcalPerMinute(50, p), basal);
  assert.ok(C.kcalPerMinute(150, p) > 10);
});

test('Sitzung: Belastung, Lücken, doppelte Zeitstempel', () => {
  const p = { age: 30, sex: 'male', weightKg: 80, heightCm: 180, restingHR: 58, maxHR: 187 };
  const acc = C.newAccumulator();
  const t0 = 1_700_000_000_000;
  for (let i = 0; i < 600; i++) C.accumulate(acc, 155, t0 + i * 1000, p);
  C.accumulate(acc, 155, t0 + 599 * 1000, p); // doppelt → ignoriert
  C.accumulate(acc, 155, t0 + 900 * 1000, p); // 5 min Lücke → zählt nur 1 s
  assert.equal(acc.count, 601);
  // erste Probe zählt 1 s (wie in der iPhone-App), dann 599 × 1 s, dann 1 s für die Lücke
  near(C.accTrackedSeconds(acc), 601, 1e-9);
  // Zone 4 (Gewicht 8): 8 × 601 / 60 Rohlast
  near(acc.rawLoad, (8 * 601) / 60, 1e-9);
  near(C.accStrain(acc), 21 * (1 - Math.exp(-(8 * 601) / 60 / 450)), 1e-9);
  assert.equal(C.strainFromRaw(0), 0);
});

test('Stress-Skala: typischer ruhiger Moment ≈ 0,9, höher bei stärkerem Puls', () => {
  const calm = C.stressValue(18);
  assert.ok(calm > 0.8 && calm < 1.0, String(calm));
  assert.ok(C.stressValue(40) > 2);
  assert.ok(C.stressValue(0) < 0.4);
  assert.equal(C.stressBand(0.5), 'low');
  assert.equal(C.stressBand(1.5), 'medium');
  assert.equal(C.stressBand(2.5), 'high');
});

test('Live-Stress: misst erst nach 60 s, Bewegung zählt nicht', () => {
  const p = { age: 30, sex: 'male', weightKg: 80, heightCm: 180, restingHR: 58, maxHR: 187 };
  const now = 1_700_000_000_000;
  const short = Array.from({ length: 30 }, (_, i) => ({ t: now - (29 - i) * 1000, bpm: 75 }));
  assert.equal(C.liveStress(short, now, p).kind, 'measuring');
  const calm = Array.from({ length: 120 }, (_, i) => ({ t: now - (119 - i) * 1000, bpm: 76 }));
  const r = C.liveStress(calm, now, p);
  assert.equal(r.kind, 'value');
  assert.ok(r.value > 0.8 && r.value < 1.0);
  const moving = calm.map((s) => ({ ...s, bpm: 120 }));
  assert.equal(C.liveStress(moving, now, p).kind, 'moving');
});

/** Synthetischer Tag: ruhig, eine hohe Phase 07:40–08:35, ein Workout, Schlaf bis 06:40. */
function syntheticDay(key) {
  const start = new Date(`${key}T00:00:00`).getTime();
  const minutes = [];
  for (let m = 0; m < 15 * 60; m++) {
    let bpm = 76;
    if (m < 400) bpm = 55;
    if (m >= 460 && m < 515) bpm = 100; // hoch, aber unter 40 % Reserve (109,6)
    if (m >= 730 && m < 775) bpm = 150; // Workout
    minutes.push({ t: start + m * 60000, bpm });
  }
  return {
    minutes,
    sleep: [{ start, end: start + 400 * 60000 }],
    sessions: [{ kind: 'workout', start: start + 730 * 60000, end: start + 775 * 60000 }],
  };
}

test('Tagesanalyse: Bereiche, Schlaf, Aktivität, längste hohe Phase', () => {
  const p = { age: 30, sex: 'male', weightKg: 80, heightCm: 180, restingHR: 58, maxHR: 187 };
  const d = syntheticDay('2026-12-07');
  const day = C.analyzeDay(d.minutes, p, C.POPULATION_REFERENCE, d);
  assert.ok(day);
  assert.equal(day.sleepMinutes, 400);
  assert.ok(day.activityMinutes >= 45 && day.activityMinutes <= 70, String(day.activityMinutes)); // inkl. 20 min Nachlauf
  assert.equal(day.bandMinutes.high, 55);
  assert.equal(new Date(day.longestHigh.start).getHours(), 7);
  assert.equal(new Date(day.longestHigh.start).getMinutes(), 40);
  assert.equal((day.longestHigh.end - day.longestHigh.start) / 60000, 55);
  const text = C.stressSummary(day);
  assert.match(text, /meiste Zeit im Bereich mit (niedrigem|mittlerem) Stress/);
  assert.match(text, /begann um 07:40 und dauerte 55 Minuten/);
});

test('Tagesanalyse: unter 30 Minuten → null', () => {
  const p = C.profileFrom({});
  assert.equal(C.analyzeDay([{ t: 0, bpm: 70 }], p, C.POPULATION_REFERENCE), null);
});

test('Persönliche Referenz erst ab 3 guten Tagen', () => {
  const p = { age: 30, sex: 'male', weightKg: 80, heightCm: 180, restingHR: 58, maxHR: 187 };
  const days = ['2026-12-01', '2026-12-02'].map(syntheticDay);
  assert.equal(C.personalReference(days, p).isPersonal, false);
  const more = ['2026-12-01', '2026-12-02', '2026-12-03', '2026-12-04'].map(syntheticDay);
  const ref = C.personalReference(more, p);
  assert.equal(ref.isPersonal, true);
  assert.equal(ref.dayCount, 4);
  near(ref.meanElevation, 18); // 76 − 58
});

test('Typische Minuten: nur Tage mit ≥ 4 h ruhiger Wachzeit', () => {
  assert.equal(C.typicalBandMinutes([null, { bandMinutes: { low: 100, medium: 20, high: 0 } }]), null);
  const t = C.typicalBandMinutes([
    { bandMinutes: { low: 300, medium: 60, high: 10 } },
    { bandMinutes: { low: 200, medium: 80, high: 30 } },
  ]);
  assert.deepEqual(t, { low: 250, medium: 70, high: 20 });
});

test('Minuten-Median und Hilfen', () => {
  const t0 = 1_700_000_040_000 - (1_700_000_040_000 % 60000);
  const m = C.toMinutes([
    { t: t0, bpm: 70 },
    { t: t0 + 10000, bpm: 74 },
    { t: t0 + 20000, bpm: 90 },
    { t: t0 + 60000, bpm: 80 },
  ]);
  assert.deepEqual(m, [{ t: t0, bpm: 74 }, { t: t0 + 60000, bpm: 80 }]);
  assert.equal(C.hm(65), '1:05');
  assert.equal(C.dec(1.25), '1,3');
  assert.equal(C.percentile([1, 2, 3, 4], 0.5), 2.5);
});

test('Atemphasen', () => {
  const box = C.BREATHING_PATTERNS[2];
  assert.equal(C.breathingPhase(box, 0).name, 'Einatmen');
  assert.equal(C.breathingPhase(box, 5).name, 'Halten');
  assert.equal(C.breathingPhase(box, 5).index, 1);
  assert.equal(C.breathingPhase(box, 9).name, 'Ausatmen');
  assert.equal(C.breathingPhase(box, 17).cycle, 1);
});

test('Coach-Verlauf: beginnt mit Nutzer, gleiche Rollen zusammengefasst', () => {
  const out = C.alternating([
    { role: 'assistant', text: 'a' },
    { role: 'user', text: 'b' },
    { role: 'user', text: 'c' },
    { role: 'assistant', text: 'd' },
  ]);
  assert.deepEqual(out, [{ role: 'user', text: 'b\n\nc' }, { role: 'assistant', text: 'd' }]);
});

test('Google: tolerante Feldsuche und Schlaf-Parser', () => {
  assert.equal(findKey({ a: { b: { beatsPerMinute: 61 } } }, ['bpm', 'beatsPerMinute']), 61);
  assert.equal(findKey({ a: 1 }, ['x']), undefined);
  const s = parseSleep({ sleep: { interval: { startTime: '2026-12-07T23:10:00Z', endTime: '2026-12-08T06:40:00Z' }, summary: { minutesAsleep: 410 }, isMainSleep: true } });
  assert.equal(s.minutesAsleep, 410);
  assert.equal(s.isMain, true);
  assert.equal((s.end - s.start) / 60000, 450);
  assert.equal(parseSleep({ sleep: { interval: {} } }), null);
});

test('Gemini überlastet: neuer Versuch, dann anderes Modell, sonst klare Meldung', async () => {
  const { askGeminiWith } = await import('../js/coach.js');
  const run = async (status) => {
    const asked = [];
    const fetchFn = async (url) => {
      const name = decodeURIComponent(url.split('/models/')[1].split(':')[0]);
      const code = status(asked.length, name); asked.push(name);
      return { status: code, ok: code === 200, json: async () => (code === 200 ? { candidates: [{ content: { parts: [{ text: 'Antwort' }] } }] } : { error: { message: 'overloaded' } }) };
    };
    const text = await askGeminiWith('k', 'gemini-3.8-flash', [{ role: 'user', text: 'Frage' }], 'S', fetchFn, [0, 0]).catch((e) => e.message);
    return { asked, text };
  };
  assert.equal((await run((n) => (n === 0 ? 503 : 200))).text, 'Antwort');
  const other = await run((n, name) => (name === 'gemini-3.8-flash' ? 503 : 200));
  assert.equal(other.text, 'Antwort'); assert.equal(other.asked.at(-1), 'gemini-3.6-flash');
  const down = await run(() => 503);
  assert.match(down.text, /überlastet/); assert.equal(down.asked.length, 6);
  const quota = await run((n, name) => (name === 'gemini-3.8-flash' ? 429 : 200));
  assert.deepEqual(quota.asked, ['gemini-3.8-flash', 'gemini-3.6-flash']);
  assert.equal((await run(() => 403)).asked.length, 1);
});
