// Laborwerte: dieselben Fälle wie der Selbsttest der iPhone-App (Tests05.swift, Abschnitte
// Laborkatalog, Labor-CSV, Laborverlauf). Nur synthetische Daten.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import * as L from '../js/labs.js';

test('Laborkatalog wie in der App', () => {
  assert.equal(L.match(null, 'GPT (ALT)')?.key, 'alt');
  assert.equal(L.match('HbA1c', null)?.key, 'hba1c');
  assert.equal(L.match(null, 'LDL-Cholesterin')?.key, 'ldl');
  assert.equal(L.match(null, 'Gamma-GT')?.key, 'ggt');
  assert.equal(L.match(null, 'Harnsäure')?.key, 'harnsaeure');
  assert.equal(L.match('K', null, 'mmol/l')?.key, 'kalium');
  assert.equal(L.match('K', null, 'mg/dl'), null);
  assert.equal(L.match(null, 'Fantasiewert XY'), null);
  assert.equal(new Set(L.MARKERS.map((m) => m.key)).size, L.MARKERS.length);
  assert.equal(L.MARKERS.length, 72);
  assert.ok(L.DEFINITIONS.every((d) => L.marker(d.key)));
});

test('Labor-CSV wie in der App', () => {
  assert.equal(L.parseNumber('5,4'), 5.4);
  assert.equal(L.parseNumber('< 0,5'), 0.5);
  assert.equal(L.parseNumber('1.234,5'), 1234.5);
  assert.equal(L.parseNumber('negativ'), null);
  assert.equal(L.parseDate('15.03.2024'), '2024-03-15');
  assert.equal(L.parseDate('2024-03-15'), '2024-03-15');
  assert.equal(L.parseDate('1.2.19'), '2019-02-01');
  assert.deepEqual(L.parseReference('70 - 99'), { min: 70, max: 99 });
  assert.equal(L.parseReference('< 5,7').max, 5.7);
  assert.equal(L.parseReference('> 40').min, 40);
  const csv = `id,datum,key,name,gruppe,wert,anzeige,einheit,ref_min,ref_max,referenz,bewertung,labor,hinweis
t1,2021-04-01,hba1c,HbA1c,Zucker,"5,6",,%,,"5,6","< 5,7",normal,Testlabor A,
t2,2023-04-03,hba1c,HbA1c,Zucker,6.1,,%,,5.6,,hoch,Testlabor A,"Hinweis, mit Komma"
t3,2023-04-03,ldl,LDL-Cholesterin,Fette,162,,mg/dl,,116,,hoch,Testlabor A,
t4,03.04.2023,crp,CRP,Entzündung,0.5,< 0.5,mg/l,,5,,normal,Testlabor A,
t5,2023-04-03,xyz,Spezialwert,Sonstige,12,,U/l,10,20,,,Testlabor A,
t6,kaputt,ldl,LDL,Fette,100,,mg/dl,,,,,,`;
  const r = L.parseCSV(csv);
  assert.equal(r.entries.length, 5);
  assert.equal(r.skipped.length, 1);
  assert.equal(r.skipped[0].line, 7);
  const a1c = r.entries.find((e) => e.key === 'hba1c' && e.date === '2023-04-03');
  assert.equal(a1c.value, 6.1);
  assert.equal(a1c.refMax, 5.6);
  assert.equal(L.status(a1c), 'high');
  assert.equal(a1c.note, 'Hinweis, mit Komma');
  assert.equal(r.entries.find((e) => e.key === 'hba1c' && e.date === '2021-04-01').value, 5.6);
  const crp = r.entries.find((e) => e.key === 'crp');
  assert.equal(crp.date, '2023-04-03');
  assert.equal(L.valueText(crp), '< 0.5');
  const custom = r.entries.find((e) => e.key === 'xyz');
  assert.equal(L.displayName(custom), 'Spezialwert');
  assert.equal(L.status(custom), 'ok');
  assert.equal(L.displayGroup(custom), 'Sonstige');
  assert.equal(new Set(r.entries.map((e) => e.key)).size, 4);
  assert.equal(new Set(r.entries.map((e) => e.date)).size, 2);
  const round = L.parseCSV(L.exportCSV(r.entries));
  assert.deepEqual(round.entries.map((e) => e.value), r.entries.map((e) => e.value));
  const semi = L.parseCSV('Datum;Name;Wert;Einheit;Referenz\n01.02.2022;Kreatinin;1,4;mg/dl;0,7-1,2\n').entries[0];
  assert.equal(semi.key, 'krea');
  assert.equal(semi.value, 1.4);
  assert.equal(semi.refMax, 1.2);
  assert.equal(L.status(semi), 'high');
  assert.throws(() => L.parseCSV('a,b\n1,2'), /fehlen Spalten/);
  assert.throws(() => L.parseCSV(''), /leer/);
});

test('Laborverlauf wie in der App', () => {
  const e = (date, key, value, extra = {}) => ({ id: `${key}-${date}`, date, key, value, ...extra });
  const labs = [
    e('2019-05-01', 'ldl', 170, { refMax: 116 }),
    e('2022-05-01', 'ldl', 150, { refMax: 116 }),
    e('2023-05-01', 'ldl', 140, { refMax: 116 }),
    e('2024-05-01', 'ldl', 110, { refMax: 116 }),
    e('2023-05-01', 'hdl', 48, { refMin: 40 }),
    e('2024-05-01', 'hdl', 38, { refMin: 40 }),
    e('2023-05-01', 'hb', 14.0, { refMin: 13.5, refMax: 17.5 }),
    e('2024-05-01', 'hb', 14.1, { refMin: 13.5, refMax: 17.5 }),
  ];
  const series = L.series(labs);
  const ldl = series.find((s) => s.key === 'ldl');
  assert.equal(ldl.points.length, 4);
  assert.equal(ldl.group, 'Fette');
  assert.equal(L.changeVsPrevious(ldl).kind, 'improved');
  assert.equal(L.changeVsYearsAgo(ldl, 1).fromValue, 140);
  assert.equal(L.changeVsYearsAgo(ldl, 5).fromValue, 170);
  assert.equal(L.changeVsYearsAgo(ldl, 3), null);
  assert.equal(L.changeVsPrevious(series.find((s) => s.key === 'hdl')).kind, 'worsened');
  assert.equal(L.changeVsPrevious(series.find((s) => s.key === 'hb')).kind, 'stable');
  assert.equal(series[0].group, 'Fette');
  const h = L.headline(series);
  assert.equal(h.improved.length, 1);
  assert.equal(h.worsened.length, 1);
  assert.equal(h.outOfRange.length, 1);
});

test('Bewertungstexte und Upsert nach stabiler Befund-ID', () => {
  assert.equal(L.fromText('erhöht'), 'high');
  assert.equal(L.fromText('L'), 'low');
  assert.equal(L.fromText('grenzwertig'), 'borderline');
  assert.equal(L.fromText('unauffällig'), 'ok');
  assert.equal(L.fromText('???'), null);
  const a = [{ id: 'x', date: '2024-01-01', key: 'ldl', value: 120 }];
  const r = L.upsert(a, [{ id: 'x', date: '2024-01-01', key: 'ldl', value: 125 }, { id: 'z', date: '2024-02-01', key: 'ldl', value: 118 }]);
  assert.equal(r.added, 1);
  assert.equal(r.updated, 1);
  assert.equal(r.list.find((l) => l.date === '2024-01-01').id, 'x', 'alte id bleibt');
  assert.equal(L.compact(5.6), '5,6');
  assert.equal(L.compact(162), '162');
});

test('Neue App-Regel: außerhalb der Referenz zählt zuerst der Abstand zur Grenze', () => {
  const s = L.series([
    { id: 'a', date: '2024-01-01', key: 'hba1c', value: 6.0, refMax: 5.6 },
    { id: 'b', date: '2025-01-01', key: 'hba1c', value: 6.2, refMax: 5.6 },
  ])[0];
  assert.equal(L.changeVsPrevious(s).kind, 'worsened', 'HbA1c 6,0 → 6,2 (Grenze 5,6) = schlechter, obwohl nur +3 %');
});

test('Einheiten wie LabUnits.swift (SI-Befunde)', () => {
  assert.equal(L.parseNumber('unter 5'), 5);
  assert.equal(L.parseNumber('über 90'), 90);
  const vitdSI = { date: '2026-01-01', key: 'vitd', value: 62, unit: 'nmol/l' };
  assert.ok(Math.abs(L.canonicalValue(vitdSI) - 24.8) <= 0.1);
  assert.equal(L.status(vitdSI), 'borderline', 'ohne Referenz → grenzwertig, nicht „im Rahmen“');
  assert.equal(L.latestCanonical([vitdSI]).vitd.unit, 'ng/ml');
  assert.equal(L.canonicalValue({ key: 'ferritin', value: 80, unit: 'µg/l' }), 80);
  assert.ok(Math.abs(L.canonicalValue({ key: 'apob', value: 1.01, unit: 'g/l' }) - 101) <= 0.01);
  assert.equal(L.canonicalValue({ key: 'vitd', value: 62, unit: 'Furlong' }), null, 'unbekannte Einheit wird nicht geraten');
});

test('Einheitliche Nachkommastellen im Verlauf (6,0 und 6,2) wie die App', () => {
  const s = L.series([
    { id: 'a', date: '2024-01-01', key: 'hba1c', value: 6 },
    { id: 'b', date: '2025-01-01', key: 'hba1c', value: 6.2 },
  ])[0];
  assert.deepEqual(s.points.map((p) => p.valueText), ['6,0', '6,2']);
});


test('Mehrere Befunde am selben Tag bleiben erhalten und Einheiten werden gemeinsam normalisiert', () => {
  const entries = [{ id: 'a', date: '2026-03-01', key: 'vitd', value: 62.4, unit: 'nmol/l', refMin: 49.92 },
    { id: 'b', date: '2026-03-01', key: 'vitd', value: 30, unit: 'ng/ml' }];
  const result = L.upsert([], entries);
  assert.equal(result.added, 2);
  assert.equal(L.upsert(result.list, entries).added, 0);
  const series = L.series(result.list)[0];
  assert.equal(series.points.length, 2);
  assert.ok(Math.abs(series.points[0].value - 25) < 0.01);
  assert.ok(Math.abs(series.points[0].refMin - 20) < 0.01);
  assert.equal(series.unit, 'ng/ml');
  assert.equal(L.series([{id:'c',date:'2026-03-01',key:'vitd',value:900,unit:'unknown'}])[0].refMin, null);
});
