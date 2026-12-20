// Henda-Alter: dieselben Prüfungen wie der App-Selbsttest (Tests05.swift, „0.5 Henda-Alter“).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import * as H from '../js/hendaage.js';

const near = (a, b, tol) => Math.abs(a - b) <= tol;

test('Kalibrierung: 4 Punkte, Toleranz ±0,3 Jahre (wie App)', () => {
  for (const p of H.CALIBRATION) {
    const r = H.compute(30, p.sex, p.inputs);
    assert.ok(near(r.deltaYears, p.expected, 0.3), `${p.name}: ${r.deltaYears.toFixed(2)} (Ziel ${p.expected})`);
  }
});

test('Randfälle wie in der App', () => {
  assert.equal(H.vo2Reference(32.5, 'male'), 43);
  assert.equal(H.vo2Reference(30, 'female'), 38);
  const empty = H.compute(45, 'female', {});
  assert.equal(empty.rawAge, 45);
  assert.equal(empty.availableCount, 0);
  const young = H.compute(19, 'male', H.CALIBRATION[1].inputs);
  assert.equal(young.displayAge, 18);
  assert.ok(young.rawAge < 18);
  const ideal = { regularity: 70, sleepHours: 8, zone13Minutes: 100, zone45Minutes: 10, strengthMinutes: 40, steps: 8000, vo2max: 44, restingHR: 55, leanPercent: 80 };
  assert.ok(near(H.compute(30, 'male', ideal).deltaYears, 0, 0.01));
  assert.ok(near(H.compute(65, 'male', { steps: 5600 }).deltaYears, 0, 0.01));
  const same = H.pace(40, 'male', H.CALIBRATION[0].inputs, H.CALIBRATION[0].inputs);
  assert.ok(near(same, 1, 0.2), `Tempo ${same}`);
  assert.equal(H.pace(40, 'male', H.CALIBRATION[0].inputs, H.CALIBRATION[1].inputs), -1);
  assert.equal(H.pace(40, 'male', H.CALIBRATION[1].inputs, H.CALIBRATION[0].inputs), 3);
  const z = H.zoneMinutes([60, 110, 170], 60, 180);
  assert.deepEqual(z, { z13: 1, z45: 1 });
  assert.ok(H.isStrength('Krafttraining') && H.isStrength('Traditional Strength Training') && !H.isStrength('Laufen'));
});

test('Genaue Werte (Gegenprobe zur Swift-Seite: gleiche Formel und Gewichte)', () => {
  const got = H.CALIBRATION.map((p) => Math.round(H.compute(30, p.sex, p.inputs).deltaYears * 100) / 100);
  assert.deepEqual(got, [6.07, -1.44, 7.66, -1.5]);
});
