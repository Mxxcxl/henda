// Schlafnacht, Nickerchen, Regelmäßigkeit, Schlafplaner: dieselben Fälle wie Tests05.swift.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import * as S from '../js/sleep05.js';

const near = (a, b, tol) => a !== null && a !== undefined && Math.abs(a - b) <= tol;
const at = (day, h, m = 0) => {
  const [y, mo, d] = day.split('-').map(Number);
  return new Date(y, mo - 1, d, h, m).getTime();
};
const MIN = 60000;

test('Schlaf-Details wie in der App', () => {
  const start = at('2026-03-01', 23);
  const sp = (stage, a, b) => ({ stage, start: start + a * MIN, end: start + b * MIN });
  const stages = [sp('awake', 0, 12), sp('light', 12, 72), sp('deep', 72, 162), sp('awake', 162, 170), sp('light', 170, 290), sp('awake', 290, 292), sp('rem', 292, 420), sp('awake', 420, 450)];
  const session = { id: 'n1', start, end: start + 450 * MIN, minutesAsleep: 398, minutesInBed: 450, stages };
  const hr = Array.from({ length: 450 }, (_, i) => ({ t: start + i * MIN, bpm: 60 - (i % 60) / 10 }));
  const d = S.detail(session, hr);
  assert.ok(near(d.latencyMinutes, 12, 0.01));
  assert.equal(d.wakeEvents.length, 1);
  assert.ok(near(d.wakeEvents[0].minutes, 8, 0.01));
  assert.ok(near(d.wasoMinutes, 10, 0.01));
  assert.ok(near(d.asleepMinutes, 398, 0.01));
  assert.ok(near(d.efficiency, (398 / 450) * 100, 0.01));
  assert.ok(near(d.stageShares.deep, 90 / 398, 0.001));
  assert.equal(d.heartRate.length, 450);
  assert.ok(near(d.minHR, 54.3, 0.3), `minHR ${d.minHR}`);
  assert.equal(d.hypnogram[0].stage, 'awake');
  assert.equal(d.hypnogram.length, 8);
  const night = '2026-03-02';
  const napEarly = { id: 'nap', start: at(night, 14), end: at(night, 14, 40), minutesAsleep: 38, minutesInBed: 40, stages: [] };
  const napLong = { id: 'nap2', start: at(night, 13), end: at(night, 14, 30), minutesAsleep: 85, minutesInBed: 90, stages: [] };
  const c = S.classify([napEarly, session, napLong]);
  assert.equal(c.main.id, 'n1');
  assert.equal(c.naps.length, 2);
  const shift = { id: 'shift', start: at(night, 8), end: at(night, 14), minutesAsleep: 340, minutesInBed: 360, stages: [] };
  assert.equal(S.classify([shift, napEarly]).main.id, 'shift');
});

test('Regelmäßigkeit wie in der App', () => {
  const regular = {};
  const irregular = {};
  for (let i = 0; i < 14; i++) {
    const day = S.addDays('2026-03-14', -i);
    const prev = S.addDays(day, -1);
    regular[day] = [{ id: `r${i}`, start: at(prev, 23), end: at(day, 7), minutesAsleep: 470, minutesInBed: 480, stages: [] }];
    const late = i % 2 === 1;
    irregular[day] = [{ id: `i${i}`, start: late ? at(day, 1) : at(prev, 22), end: at(day, late ? 9 : 6), minutesAsleep: 470, minutesInBed: 480, stages: [] }];
  }
  assert.ok(near(S.regularity((k) => regular[k] || [], '2026-03-14'), 100, 0.01));
  assert.ok(S.regularity((k) => irregular[k] || [], '2026-03-14') < 70);
  assert.equal(S.regularity(() => [], '2026-03-14'), null);
});

test('Schlafplaner wie in der App', () => {
  const mains = Array.from({ length: 7 }, (_, j) => {
    const day = S.addDays('2026-03-14', -(j + 1));
    const prev = S.addDays(day, -1);
    return { id: `m${j}`, start: at(prev, 23), end: at(day, 7), minutesAsleep: 460, minutesInBed: 480, stages: [{ stage: 'awake', start: at(prev, 23), end: at(prev, 23, 20) }, { stage: 'light', start: at(prev, 23, 20), end: at(day, 7) }] };
  });
  const p = S.plan({ baseNeedMinutes: 450, debtMinutes: 100, strainToday: 8, napMinutesToday: 0, recentMainSleeps: mains });
  assert.ok(near(p.needMinutes, 480, 0.01));
  assert.ok(near(p.latencyMinutes, 20, 0.01));
  assert.ok(near(p.wakeMinutes, 420, 0.01));
  assert.ok(near(p.bedMinutes, 420 - 480 - 20, 0.01));
  assert.equal(S.clock(p.bedMinutes), '22:40');
  const n = S.plan({ baseNeedMinutes: 450, debtMinutes: 0, strainToday: 21, napMinutesToday: 120, recentMainSleeps: mains, fixedWakeMinutes: 360 });
  assert.ok(near(n.needMinutes, 450 + 45 - 90, 0.01));
  assert.ok(n.wakeIsFixed && near(n.wakeMinutes, 360, 0.01));
  assert.ok(near(p.wakeSpreadMinutes, 0, 0.01));
});

test('Sessions aus Web-Daten: Apple-Phasen, Nickerchen, Zusammenfassung', () => {
  const startMin = Math.floor(at('2026-03-01', 23) / MIN);
  const days = {
    '2026-03-02': {
      sleepSegs: [[startMin, startMin + 15, 'w'], [startMin + 15, startMin + 200, 'l'], [startMin + 200, startMin + 260, 'd'], [startMin + 260, startMin + 450, 'r']],
      napSegs: [[Math.floor(at('2026-03-02', 14) / MIN), Math.floor(at('2026-03-02', 14, 30) / MIN), 'l']],
    },
    '2026-03-03': { onsetMin: 23 * 60 + 30, wakeMin: 6 * 60 + 30, sleepMin: 400 },
  };
  const s = S.sessionsFor('2026-03-02', days, {});
  assert.equal(s.length, 2);
  const c = S.classify(s);
  assert.equal(c.main.source, 'Apple Health');
  assert.equal(c.naps.length, 1);
  assert.equal(S.detail(c.main).latencyMinutes, 15);
  const sum = S.sessionsFor('2026-03-03', days, {});
  assert.equal(sum.length, 1);
  assert.equal(sum[0].minutesInBed, 420);
  assert.equal(S.detail(sum[0]).hasStages, false);
});
