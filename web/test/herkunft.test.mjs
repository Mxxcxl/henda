import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import * as P from '../js/profiles.js';
import * as H from '../js/herkunft.js';
import { LAND } from '../js/weltkarte.js';

class MemoryStorage {
  m = new Map();
  getItem(k) { return this.m.get(k) ?? null; }
  setItem(k, v) { this.m.set(k, String(v)); }
  removeItem(k) { this.m.delete(k); }
}
// Erfundene Beispieldaten, keine echte Person.
const SAMPLE = {
  date: '2026-01-02', headline: 'Beispiel', limits: 'Nur ein Beispiel.',
  regions: [{ name: 'Klein', percent: 5, lon: -3, lat: 48, width: 3, height: 2 }, { name: '<i>Portugal</i>', percent: 70, note: 'Text', lon: -8, lat: 39.6, width: 4, height: 6, turn: 10 }, { name: 'kaputt', percent: 120, lon: 0, lat: 0, width: 3, height: 3 }],
  countries: [{ code: 'pt', level: 4, note: '<b>Test</b>' }, { code: 'ES', level: 3 }, { code: 'ES', level: 1 }, { code: 'ZZ', level: 4 }, { code: 'FR', level: 9 }],
  places: [{ name: 'Lissabon', lon: -9.1, lat: 38.7 }, { name: 'kaputt', lon: 'x', lat: 1 }],
  parts: [{ name: 'A', percent: 60, plusMinus: 4 }, { name: 'B', percent: 140 }],
  lines: [{ side: 'mother', group: 'X1', countries: [{ code: 'IT', level: 2 }] }, { side: 'onkel', group: 'Y' }],
  facts: [{ from: 'father', title: 'Beispiel', value: 'ja', sure: 'high' }, { from: 'quatsch', title: 'Zwei', sure: 'x' }, { title: '' }],
};
const file = (id = 'test-a', name = 'Testperson A') => ({ format: 'henda-profil', version: 1, profile: { id, name }, labs: [], herkunft: SAMPLE });

test('Herkunft wird geprüft: unbekannte Länder, falsche Stufen und Prozente fallen raus', () => {
  const o = H.normalizeOrigin(SAMPLE);
  assert.deepEqual(o.countries.map((c) => [c.code, c.level]), [['PT', 4], ['ES', 3]]);
  assert.deepEqual(o.regions.map((r) => r.percent), [70, 5]);
  assert.equal(o.places.length, 1);
  assert.deepEqual(o.parts.map((p) => p.name), ['A']);
  assert.deepEqual(o.lines.map((l) => l.side), ['mother']);
  assert.deepEqual(o.facts.map((f) => [f.from, f.sure]), [['father', 'high'], ['both', 'low']]);
  for (const bad of [null, undefined, [], 'x', {}, { countries: [] }, { headline: 'nur Text' }]) assert.equal(H.normalizeOrigin(bad), null);
});

test('Import legt die Herkunft beim richtigen Profil ab, Export gibt sie zurück, Löschen räumt auf', () => {
  const s = new MemoryStorage();
  P.profiles(s);
  const r = P.importBundle(s, P.parseBundle(file()));
  assert.equal(r.herkunft, true);
  assert.match(r.text, /Herkunft/);
  assert.equal(P.originOf(s, 'test-a').headline, 'Beispiel');
  assert.equal(P.originOf(s, 'ich'), null);
  const p = P.profiles(s).find((x) => x.id === 'test-a');
  const again = P.parseBundle(JSON.stringify(P.makeBundle(p, [], { herkunft: P.originOf(s, 'test-a') })));
  assert.deepEqual(again.herkunft, P.originOf(s, 'test-a'));
  // Eine Datei ohne Herkunft löscht die vorhandene nicht.
  P.importBundle(s, P.parseBundle({ ...file(), herkunft: undefined }));
  assert.ok(P.originOf(s, 'test-a'));
  P.removeProfile(s, 'test-a');
  assert.equal(P.originOf(s, 'test-a'), null);
  P.importBundle(s, P.parseBundle(file('ich', 'Ich')));
  assert.ok(P.originOf(s, 'ich'));
  P.clearPersonData(s, 'ich');
  assert.equal(P.originOf(s, 'ich'), null);
});

test('Karte zeigt die Länder der gewählten Ebene, Texte sind entschärft', () => {
  const o = H.normalizeOrigin(SAMPLE);
  H.setup({ chips: () => '', current: () => ({ name: 'Testperson A', data: o }) });
  H.resetView();
  let html = H.viewHerkunft();
  // Mit Regionen beginnt die Karte dort.
  assert.equal((html.match(/<ellipse class="oregion/g) || []).length, 2);
  assert.doesNotMatch(html, /<i>Portugal/);
  H.actions['ork-region']({ dataset: { name: 'Klein' } });
  assert.match(H.viewHerkunft(), /oregion on" data-act="ork-region" data-name="Klein"/);
  H.actions['ork-ebene']({ dataset: { id: 'all' } });
  html = H.viewHerkunft();
  assert.match(html, /class="ol ol4" data-act="ork-land" data-code="PT"/);
  assert.match(html, /Portugal/);
  H.actions['ork-land']({ dataset: { code: 'PT' } });
  html = H.viewHerkunft();
  assert.match(html, /&lt;b&gt;Test/);
  assert.doesNotMatch(html, /<b>Test<\/b>/);
  H.actions['ork-ebene']({ dataset: { id: 'mother' } });
  html = H.viewHerkunft();
  assert.match(html, /data-code="IT"/);
  assert.doesNotMatch(html, /class="ol ol4"/);
  H.setup({ current: () => ({ name: 'Leer', data: null }) });
  assert.match(H.viewHerkunft(), /Noch keine Herkunftsdaten/);
});

test('Kartendaten: Ausschnitt enthält die Länder, Projektion trifft das richtige Land', () => {
  const o = H.normalizeOrigin(SAMPLE);
  for (const [layer, codes] of [['all', ['PT', 'ES']], ['mother', ['IT']]]) {
    const [x, y, w, h] = H.windowFor(o, false, layer);
    for (const c of codes) {
      const s = H.shapeOf(c);
      assert.ok(s.x > x && s.x < x + w && s.y > y && s.y < y + h, c);
    }
  }
  // Kein Strich quer über die Karte (Datumsgrenze).
  for (const [c, d] of Object.entries(LAND)) for (const n of d.split('z').flatMap((r) => (r.match(/-?\d+/g) || []).slice(2))) assert.ok(Math.abs(Number(n)) < 1500, c);
  assert.ok(Object.keys(LAND).length > 170);
  // Bekannte Punkte liegen im Rahmen ihres Landes.
  for (const [c, lon, lat] of [['PT', -8.0, 39.5], ['EG', 31.2, 30.0], ['JP', 138.5, 36.2], ['BR', -47.9, -15.8]]) {
    const [px, py] = H.project(lon, lat);
    const b = H.shapeOf(c).box;
    assert.ok(px > b[0] && px < b[2] && py > b[1] && py < b[3], c);
  }
});

test('Neue Dateien liegen im Offline-Speicher, Versionen passen zusammen', () => {
  const sw = readFileSync(new URL('../sw.js', import.meta.url), 'utf8');
  const html = readFileSync(new URL('../index.html', import.meta.url), 'utf8');
  for (const f of ['./js/herkunft.js', './js/weltkarte.js']) assert.ok(sw.includes(`'${f}'`));
  assert.ok(sw.includes(html.match(/name="VC_VERSION" content="([\d.]+)"/)[1]));
});

test('Regionen lassen sich nach Eltern trennen, Farben bleiben gleich, Unbekanntes fällt weg', () => {
  const o = H.normalizeOrigin({ ...SAMPLE, parents: [
    { name: 'Elternteil 1', regions: [{ name: '<i>Portugal</i>', percent: 48 }, { name: 'gibt es nicht', percent: 2 }] },
    { name: 'Elternteil 2', side: 'mother', note: '<b>Text</b>', regions: [{ name: 'Klein', percent: 0.4 }, { name: '<i>Portugal</i>', percent: 22 }] },
    { name: 'Elternteil 3', regions: [{ name: 'Klein', percent: 1 }] }] });
  assert.deepEqual(o.parents.map((p) => [p.name, p.side, p.regions.length]), [['Elternteil 1', null, 1], ['Elternteil 2', 'mother', 2]]);
  assert.deepEqual(H.normalizeOrigin(o), o);
  assert.deepEqual(H.regionsFor(o, 'Elternteil 2').map((r) => [r.i, r.percent]), [[0, 22], [1, 0.4]]);
  H.setup({ chips: () => '', current: () => ({ name: 'Testperson A', data: o }) });
  H.resetView();
  assert.match(H.viewHerkunft(), /Nach Eltern getrennt/);
  assert.match(H.viewHerkunft(), /&lt; 1 %|< 1 %/);
  H.actions['ork-eltern']({ dataset: { name: 'Elternteil 1' } });
  let html = H.viewHerkunft();
  assert.equal((html.match(/<ellipse class="oregion/g) || []).length, 1);
  assert.doesNotMatch(html, /<b>Text<\/b>/);
  H.actions['ork-eltern']({ dataset: { name: '' } });
  assert.equal((H.viewHerkunft().match(/<ellipse class="oregion/g) || []).length, 2);
  // Ohne Aufteilung bleibt alles wie vorher.
  assert.deepEqual(H.normalizeOrigin(SAMPLE).parents, []);
});
