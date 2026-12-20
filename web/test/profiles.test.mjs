// Profile wie in der iPhone-App 0.5 (PersonProfile, ProfileStore, ProfileBundle „henda-profil“).
// Nur synthetische Daten.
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

test('Migration: Geräteprofil „Ich“ (id ich) aus den Einstellungen, alte Blutwerte zählen dazu', () => {
  const s = new MemoryStorage();
  s.setItem('vc.settings', JSON.stringify({ sex: 'female', heightCm: 168, weightKg: 61, age: 35 }));
  s.setItem('vc.health.labs', JSON.stringify([{ id: 'x1', date: '2025-01-02', key: 'ferritin', value: 40 }]));
  const list = P.profiles(s);
  assert.equal(list.length, 1);
  assert.equal(list[0].id, 'ich');
  assert.equal(list[0].isThisDevice, true);
  assert.equal(list[0].ageYears, 35);
  assert.equal(P.labsOf(s, 'ich').length, 1);
  assert.equal(P.profiles(s).length, 1, 'Migration nur einmal');
  assert.ok(!s.getItem('vc.profiles').includes('isThisDevice'), 'isThisDevice wird nicht gespeichert/synchronisiert');
  assert.equal(P.removeProfile(s, 'ich'), false, 'Geräteprofil nicht löschbar');
});

test('Weitere Profile, aktives Profil, Alter, Löschen', () => {
  const s = new MemoryStorage();
  P.profiles(s);
  const b = P.normalizeProfile({ name: 'Testperson B', birthday: '1960-06-15', sex: 'male', goals: ['bloodSugar', 'unbekannt'], avoid: ['nuts'] });
  assert.deepEqual(b.goals, ['bloodSugar'], 'unbekannte Ziele werden übersprungen');
  P.saveProfile(s, b);
  P.setActive(s, b.id);
  assert.equal(P.active(s).name, 'Testperson B');
  assert.equal(P.age(b, new Date(2025, 5, 14)), 64);
  assert.equal(P.age(b, new Date(2025, 5, 15)), 65);
  P.upsertLabs(s, b.id, [{ id: '1', date: '2024-01-01', key: 'ldl', value: 130 }]);
  P.upsertLabs(s, 'ich', [{ id: '1', date: '2024-01-01', key: 'ldl', value: 99 }]);
  assert.equal(P.labsOf(s, b.id)[0].value, 130, 'gleiche CSV-id bei zwei Personen kollidiert nicht');
  assert.ok(P.removeProfile(s, b.id));
  assert.equal(P.labsOf(s, b.id).length, 0);
  assert.equal(P.activeId(s), 'ich');
});

test('Profil-Datei „henda-profil“: Export/Import verlustfrei, nie Geräteprofil, Zusammenführen nach Name', () => {
  const s = new MemoryStorage();
  P.profiles(s);
  const person = P.normalizeProfile({ name: 'Testperson B', sex: 'male', medications: 'Testmittel 1×', aiSharing: true });
  const labs = [
    { id: 'a', date: '2023-05-01', key: 'ldl', value: 140, refMax: 116 },
    { id: 'b', date: '2024-05-01', key: 'ldl', value: 110, refMax: 116 },
  ];
  const file = JSON.parse(JSON.stringify(P.makeBundle(person, labs)));
  assert.equal(file.format, 'henda-profil');
  assert.equal(file.version, 1);
  assert.equal(file.profile.isThisDevice, false);
  assert.equal(file.profile.aiSharing, false);
  const bundle = P.parseBundle(file);
  assert.equal(bundle.labs.length, 2);
  const r1 = P.importBundle(s, bundle);
  assert.ok(r1.created);
  assert.equal(r1.added, 2);
  // gleiche Person mit neuer id (z. B. von einem anderen Gerät) → nach Namen zugeordnet
  const again = P.parseBundle({ ...file, profile: { ...file.profile, id: 'ANDERE-ID', medications: '' }, labs: [...file.labs, { id: 'c', date: '2025-05-01', key: 'ldl', value: 100 }] });
  const r2 = P.importBundle(s, again);
  assert.equal(r2.created, false);
  assert.equal(r2.added, 1);
  assert.equal(P.profiles(s).length, 2);
  assert.equal(P.profiles(s).find((p) => p.id === r1.id).medications, 'Testmittel 1×', 'leere Angaben überschreiben nicht');
  assert.throws(() => P.parseBundle({ format: 'anders', profile: {} }), /keine Henda-Profil-Datei/);
  assert.throws(() => P.parseBundle({ ...file, version: 9 }), /Version 9/);
  assert.throws(() => P.parseBundle('{kaputt'), /beschädigt/);
});

test('Profil-Datei mit Körperanalyse: Messungen landen bei der Person, Export enthält sie', () => {
  const s = new MemoryStorage();
  P.profiles(s);
  const file = {
    format: 'henda-profil', version: 1, profile: { id: 'p-r', name: 'Testperson R', conditions: ['gout'], medicationList: [{ name: 'Testmittel' }] },
    labs: [], body: [{ id: 'b1', date: '2026-08-21', weight: 70, bodyFat: 24.6, visceralFat: 6, muscleKg: 50.2, source: 'Waage' }, { id: 'x', date: 'kaputt', weight: 1 }],
  };
  const r = P.importBundle(s, P.parseBundle(file));
  assert.equal(r.bodyAdded, 1);
  assert.equal(P.bodyOf(s, 'p-r')[0].visceralFat, 6);
  assert.equal(P.importBundle(s, P.parseBundle(file)).bodyAdded, 0, 'gleiche Messung nicht doppelt');
  const p = P.profiles(s).find((x) => x.id === 'p-r');
  assert.deepEqual(p.conditions, ['gout']);
  assert.equal(p.medicationList[0].active, true);
  const out = P.makeBundle(p, [], { body: P.bodyOf(s, 'p-r') });
  assert.equal(out.body[0].muscleKg, 50.2);
  assert.ok(P.removeProfile(s, 'p-r'));
  assert.equal(P.bodyOf(s, 'p-r').length, 0);
});
