// Körperkarte: Zuordnung zu Regionen, Dringlichkeit, eigene Befunde, Zusammenhänge, Profil-Datei.
// Nur synthetische Daten.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import * as K from '../js/koerperkarte.js';
import * as P from '../js/profiles.js';

class MemoryStorage {
  constructor() { this.m = new Map(); }
  get length() { return this.m.size; }
  key(i) { return [...this.m.keys()][i] ?? null; }
  getItem(k) { return this.m.has(k) ? this.m.get(k) : null; }
  setItem(k, v) { this.m.set(k, String(v)); }
  removeItem(k) { this.m.delete(k); }
}
const at = (map, id) => map.regions.find((r) => r.id === id);

test('Ohne Daten: alle Regionen da, keine erfundenen Bewertungen', () => {
  const map = K.buildMap();
  assert.equal(map.regions.length, K.REGIONS.length);
  assert.ok(map.regions.every((r) => r.status === 'none' && r.findings.length === 0));
  assert.deepEqual(K.topFindings(map), []);
});

test('Laborwerte landen in der passenden Region, nur der neueste zählt', () => {
  const map = K.buildMap({ labs: [
    { id: '1', date: '2020-01-01', key: 'ldl', value: 190, group: 'Fette' },
    { id: '2', date: '2021-01-01', key: 'ldl', value: 90, group: 'Fette' },
    { id: '3', date: '2021-01-01', key: 'tsh', value: 2, refMin: 0.3, refMax: 4.2 },
    { id: '4', date: '2021-01-01', key: 'vitd', value: 12 },
  ] });
  assert.equal(at(map, 'herz').findings.length, 1);
  assert.equal(at(map, 'herz').findings[0].date, '2021-01-01');
  assert.equal(at(map, 'hals').status, 'ok');
  assert.equal(at(map, 'knochen').findings[0].lab, 'vitd');
  assert.equal(at(map, 'knochen').status, 'watch');
});

test('Messungen, Diagnosen und Einschränkungen', () => {
  const map = K.buildMap({ profile: { heightCm: 180, conditions: ['reflux', 'sleepApnea'], restrictions: ['knee'] }, body: [
    { id: 'a', date: '2022-01-01', weight: 75, systolic: 120, diastolic: 75 }, { id: 'b', date: '2022-02-01', weight: 58 },
  ] });
  assert.equal(at(map, 'muskeln').status, 'alert', 'BMI unter 18,5');
  assert.equal(at(map, 'herz').findings[0].value, '120/75 mmHg');
  assert.equal(at(map, 'magen').status, 'watch');
  assert.equal(at(map, 'kopf').findings[0].title, 'Schlafapnoe');
  assert.match(at(map, 'knochen').findings[0].title, /Knie/);
});

test('Eigene Befunde: dringendster zuerst, ersetzen den automatischen Laborwert, Unbekanntes fliegt raus', () => {
  const map = K.buildMap({
    labs: [{ id: '1', date: '2021-01-01', key: 'ldl', value: 90 }],
    findings: [
      { id: 'x', region: 'herz', title: 'Beispiel LDL', status: 'ok', kind: 'labor', lab: 'ldl' },
      { id: 'y', region: 'herz', title: 'Beispiel offen', status: 'open', kind: 'beschwerde', todo: 'Nachfragen' },
      { id: 'z', region: 'gibtsnicht', title: 'weg', status: 'alert' }, { region: 'herz' }, null,
      { id: 'q', region: 'lunge', title: 'Unklarer Status', status: 'quatsch' },
    ],
    links: [{ from: 'herz', to: 'lunge', text: 'Beispiel' }, { from: 'herz', to: 'herz' }, { from: 'herz', to: 'nix' }],
  });
  assert.deepEqual(at(map, 'herz').findings.map((f) => f.id), ['y', 'x']);
  assert.equal(at(map, 'herz').status, 'open');
  assert.equal(at(map, 'lunge').status, 'open', 'unbekannter Status gilt als offen, nicht als gut');
  assert.equal(map.links.length, 1);
  assert.deepEqual(K.linksOf(map, 'lunge'), [{ id: 'herz', text: 'Beispiel' }]);
  assert.equal(K.topFindings(map).length, 2);
});

test('Figur: jede Region ist beschriftet und bedienbar, Text wird maskiert', () => {
  const map = K.buildMap({ findings: [{ region: 'herz', title: '<img src=x>', status: 'alert' }] });
  const svg = K.figureSVG(map, { selected: 'herz' });
  for (const r of K.REGIONS) assert.ok(svg.includes(`data-region="${r.id}"`), r.id);
  assert.ok(!svg.includes('<img'));
  assert.ok(!K.figureSVG(map, { interactive: false }).includes('data-act'));
  assert.ok(!/NaN|undefined/.test(svg + K.bodyPath()));
});

test('Profil-Datei: Befunde rein, raus, ersetzen, löschen – getrennt je Person', () => {
  const s = new MemoryStorage();
  P.profiles(s);
  const file = { format: 'henda-profil', version: 1, profile: { id: 'b', name: 'Testperson B' }, labs: [], findings: [{ id: '1', region: 'herz', title: 'Beispiel', status: 'watch' }], links: [{ from: 'herz', to: 'kopf', text: 'Beispiel' }] };
  const r = P.importBundle(s, P.parseBundle(file));
  assert.match(r.text, /1 Befunde/);
  assert.equal(P.findingsOf(s, 'b').findings.length, 1);
  assert.equal(P.findingsOf(s, 'ich').findings.length, 0);
  const p = P.profiles(s).find((x) => x.id === 'b');
  const out = P.makeBundle(p, [], P.findingsOf(s, 'b'));
  assert.equal(P.parseBundle(JSON.stringify(out)).links[0].to, 'kopf');
  P.importBundle(s, P.parseBundle({ ...file, findings: undefined }));
  assert.equal(P.findingsOf(s, 'b').findings.length, 1, 'Datei ohne Befunde lässt vorhandene stehen');
  P.importBundle(s, P.parseBundle({ ...file, findings: [{ id: '2', region: 'kopf', title: 'Neu' }] }));
  assert.deepEqual(P.findingsOf(s, 'b').findings.map((f) => f.id), ['2'], 'neue Datei ersetzt den Stand');
  P.removeProfile(s, 'b');
  assert.equal(P.findingsOf(s, 'b').findings.length, 0);
});

const scan = (id, date, extra = {}) => ({ id, date, weight: 80, fatKg: 20, fatPct: 25, muscleKg: 56, waterKg: 44, proteinKg: 12, boneKg: 4, ...extra });
const segments = { armL: { muscleKg: 3, musclePct: 95, fatKg: 1, fatPct: 150 }, armR: { muscleKg: 3.1, musclePct: 98, fatKg: 1, fatPct: 150 }, rumpf: { muscleKg: 26, musclePct: 100, fatKg: 11, fatPct: 220 }, beinL: { muscleKg: 9, musclePct: 101, fatKg: 3, fatPct: 160 }, beinR: { muscleKg: 9, musclePct: 101, fatKg: 3, fatPct: 160 } };

test('Körperanalysen: sortiert, Ungültiges fliegt raus, Schichten ergeben das Gewicht', () => {
  const list = K.scansOf([scan('b', '2022-02-01'), scan('a', '2022-01-01'), { id: 'x' }, null, { id: 'y', date: 'gestern', weight: 70 }]);
  assert.deepEqual(list.map((x) => x.id), ['a', 'b']);
  const sum = K.layersOf(list[0]).reduce((n, l) => n + l.kg, 0);
  assert.ok(Math.abs(sum - 80) < 0.11, `Summe ${sum}`);
});

test('Figur-Zustand: jede Ansicht liefert Farben für die Zonen, ohne Analyse keine Zahlen', () => {
  const map = K.buildMap();
  const full = K.scansOf([scan('a', '2022-01-01', { segments })])[0];
  for (const mode of ['befunde', 'muskeln', 'fett', 'aufbau']) {
    const state = K.figureState({ map, scan: full, mode, selected: null, sex: 'male', pulse: 60 });
    assert.ok(state && !/NaN|undefined/.test(JSON.stringify(state)), mode);
    assert.doesNotThrow(() => K.figureState({ map, scan: null, mode, selected: null, sex: 'female' }));
  }
  assert.notEqual(K.zoneColor('fett', 60), K.zoneColor('fett', 240));
});

test('Profil-Datei: Körperanalysen rein und wieder raus', () => {
  const s = new MemoryStorage();
  const r = P.importBundle(s, P.parseBundle({ format: 'henda-profil', version: 1, profile: { id: 'p1', name: 'Testperson' }, labs: [], scans: [scan('a', '2022-01-01', { segments })] }));
  assert.match(r.text, /1 Körperanalysen/);
  assert.equal(P.findingsOf(s, 'p1').scans.length, 1);
  assert.equal(P.makeBundle({ id: 'p1', name: 'Testperson' }, [], P.findingsOf(s, 'p1')).scans[0].segments.rumpf.fatKg, 11);
});
