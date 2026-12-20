// Profile und Laborverlauf: CSV-Import, Bewertung, Vergleiche. Nur synthetische Werte.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import * as P from '../js/profiles.js';

class MemoryStorage {
  constructor() {
    this.m = new Map();
  }
  get length() {
    return this.m.size;
  }
  key(i) {
    return [...this.m.keys()][i] ?? null;
  }
  getItem(k) {
    return this.m.has(k) ? this.m.get(k) : null;
  }
  setItem(k, v) {
    this.m.set(k, String(v));
  }
  removeItem(k) {
    this.m.delete(k);
  }
}

const CSV = `id,datum,key,name,gruppe,wert,anzeige,einheit,ref_min,ref_max,referenz,bewertung,labor,hinweis
1,2015-03-02,hba1c,HbA1c,Zucker,"5,4",,%,4,"5,6",4–5.6,normal,Labor A,
2,2018-04-10,hba1c,HbA1c,Zucker,6.1,,%,4,5.6,4–5.6,hoch,Labor A,
3,2021-03-20,hba1c,HbA1c,Zucker,5.9,,%,4,5.6,4–5.6,,Labor B,
4,2024-03-01,hba1c,HbA1c,Zucker,5.7,,%,4,5.6,4–5.6,,Labor B,"Kontrolle, nüchtern"
5,2024-03-01,ldl,LDL-Cholesterin,Fette,130,,mg/dl,,115,< 115,,Labor B,
6,05.03.2026,ldl,LDL-Cholesterin,Fette,110,,mg/dl,,115,< 115,,Labor B,
7,2026-03-05,crp,CRP,Entzündung,< 0.5,<0.5,mg/l,,5,< 5,,Labor B,
8,kaputt,crp,CRP,Entzündung,1,,mg/l,,5,,,,
`;

test('CSV: Komma-Dezimalen, deutsches Datum, „<“-Werte, Zeilen mit Fehlern werden gemeldet', () => {
  const r = P.labsFromCSV(CSV, 'p-test');
  assert.equal(r.labs.length, 7);
  assert.equal(r.skipped.length, 1);
  assert.match(r.skipped[0].reason, /Datum/);
  const first = r.labs.find((l) => l.id === 'p-test:1');
  assert.equal(first.value, 5.4);
  assert.equal(first.refMax, 5.6);
  assert.equal(first.lab, 'Labor A');
  assert.equal(r.labs.find((l) => l.id === 'p-test:6').date, '2026-03-05');
  const crp = r.labs.find((l) => l.key === 'crp');
  assert.equal(crp.value, 0.5);
  assert.equal(P.shown(crp), '<0.5');
  assert.equal(r.labs.find((l) => l.id === 'p-test:4').note, 'Kontrolle, nüchtern');
});

test('CSV mit Semikolon und ohne id bekommt stabile IDs; erneuter Import ersetzt statt verdoppelt', () => {
  const csv = 'datum;key;wert;einheit\n2026-01-01;tsh;1,8;mU/l\n2026-06-01;tsh;2,1;mU/l\n';
  const a = P.labsFromCSV(csv, 'p');
  const b = P.labsFromCSV(csv, 'p');
  assert.deepEqual(a.labs.map((l) => l.id), b.labs.map((l) => l.id));
  const m = P.mergeLabs(a.labs, b.labs);
  assert.equal(m.list.length, 2);
  assert.equal(m.replaced, 2);
  assert.match(P.labsFromCSV('a,b\n1,2', 'p').skipped[0].reason, /Spalten fehlen/);
});

test('Bewertung aus Spalte, sonst aus Referenz; Vergleich „besser = näher am Bereich“', () => {
  const r = P.labsFromCSV(CSV, 'p').labs;
  const s = P.series(r, 'hba1c');
  assert.deepEqual(s.map((l) => l.value), [5.4, 6.1, 5.9, 5.7]);
  assert.equal(P.flag(s[1]), 'high');
  assert.equal(P.flag(s[3]), 'borderline');
  assert.equal(P.flag(s[0]), 'ok');
  assert.equal(P.compare(s[3], s[2]), 'better');
  assert.equal(P.compare(s[1], s[0]), 'worse');
  const row = P.overview(r).find((x) => x.key === 'hba1c');
  assert.equal(row.vsPrev, 'better');
  // vor 3 Jahren (2021) und vor 5 Jahren (~2019 → nimmt 2018, liegt nah genug) 
  assert.equal(row.vsYears[3].entry.date, '2021-03-20');
  assert.equal(row.vsYears[5].entry.date, '2018-04-10');
  assert.equal(row.vsYears[1], null, 'kein Wert vor einem Jahr');
  const ldl = P.overview(r).find((x) => x.key === 'ldl');
  assert.equal(ldl.vsPrev, 'better');
  assert.equal(ldl.flag, 'ok');
  assert.equal(P.groups(P.overview(r)).length, 3);
});

test('Migration: erstes Profil „Ich“ aus den Einstellungen, alte Blutwerte bleiben erhalten', () => {
  const s = new MemoryStorage();
  s.setItem('vc.settings', JSON.stringify({ sex: 'female', heightCm: 168, weightKg: 61, age: 35 }));
  s.setItem('vc.health.labs', JSON.stringify([{ id: 'x1', date: '2025-01-02', key: 'ferritin', value: 40 }]));
  const list = P.profiles(s);
  assert.equal(list.length, 1);
  assert.equal(list[0].thisDevice, true);
  assert.equal(list[0].heightCm, 168);
  assert.equal(P.labsOf(s, list[0].id).length, 1);
  // zweiter Aufruf legt nichts neu an
  assert.equal(P.profiles(s).length, 1);
  P.saveProfile(s, P.newProfile({ id: 'p-vater', name: 'Vater', relation: 'father' }));
  P.setActive(s, 'p-vater');
  assert.equal(P.active(s).name, 'Vater');
  P.removeProfile(s, 'p-vater');
  assert.equal(P.activeId(s), list[0].id);
});

test('Profil-Datei: hin und zurück, unbekanntes Format wird abgelehnt', () => {
  const p = P.newProfile({ id: 'p-x', name: 'Testperson', relation: 'father', aiShare: true });
  const labs = P.labsFromCSV(CSV, 'p-x').labs;
  const file = JSON.parse(JSON.stringify(P.profileFile(p, labs)));
  assert.equal(file.profile.aiShare, undefined, 'Geräte-Schalter nicht in der Datei');
  const back = P.parseProfileFile(file);
  assert.equal(back.profile.name, 'Testperson');
  assert.equal(back.labs.length, labs.length);
  assert.ok(back.labs.every((l) => l.profileId === 'p-x'));
  assert.throws(() => P.parseProfileFile({ format: 'anders' }), /Keine Henda-Profil-Datei/);
  assert.throws(() => P.parseProfileFile({ ...file, version: 9 }), /Version 9/);
});

test('Alter aus Geburtsdatum', () => {
  assert.equal(P.ageOf('1960-06-15', new Date(2026, 5, 14)), 65);
  assert.equal(P.ageOf('1960-06-15', new Date(2026, 5, 15)), 66);
  assert.equal(P.ageOf(''), null);
});
