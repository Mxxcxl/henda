import { test } from 'node:test';
import assert from 'node:assert/strict';
import * as P from '../js/profiles.js';
import * as K from '../js/koerper.js';
import * as PF from '../js/profilview.js';
import * as V5 from '../js/v05.js';
import { renderForProfile } from '../js/profile-scope.js';
class MemoryStorage {
  m = new Map();
  getItem(k) { return this.m.get(k) ?? null; }
  setItem(k, v) { this.m.set(k, String(v)); }
  removeItem(k) { this.m.delete(k); }
}
function seed() {
  const s = new MemoryStorage(); globalThis.localStorage = s;
  P.profiles(s);
  P.saveProfile(s, P.normalizeProfile({ id: 'test-parent', name: 'Testperson P', birthday: '1965-06-15' }));
  P.saveProfile(s, P.normalizeProfile({ id: 'test-other', name: 'Testperson M' }));
  s.setItem('vc.health.data', JSON.stringify({ days: { '2026-03-01': { rhr: 61 } }, workouts: [], journal: [] }));
  P.upsertLabs(s, 'ich', [{ id: 'mine', date: '2026-03-01', key: 'ldl', value: 111 }]);
  P.upsertLabs(s, 'test-parent', [{ id: 'parent', date: '2026-03-01', key: 'ldl', value: 222 }]);
  P.addBody(s, 'ich', [{ id: 'weight-mine', date: '2026-03-01', weight: 70 }]);
  P.addBody(s, 'test-parent', [{ id: 'weight-parent', date: '2026-03-01', weight: 80 }]);
  return s;
}
test('Geräteansichten werden für andere Personen gar nicht ausgewertet, auch bei direkten Links', () => {
  for (const view of ['live', 'stress', 'atmen', 'laufband', 'player']) {
    let read = false;
    assert.equal(renderForProfile({ isThisDevice: false }, view, () => { read = true; return 'PRIVATE'; }, () => 'NO DATA'), 'NO DATA');
    assert.equal(read, false, view);
  }
  assert.equal(renderForProfile({ isThisDevice: true }, 'live', () => 'OWN', () => 'NO DATA'), 'OWN');
});
test('Körper-Kontext verwendet nur Labor, Waage und DNA der aktiven Person, ohne Uhrdaten-Fallback', () => {
  const s = seed(); P.setActive(s, 'test-parent');
  const ctx = K.context({ age: 20, heightCm: 190, weightKg: 70, restingHR: 61 });
  assert.equal(ctx.labEntries[0].value, 222);
  assert.equal(ctx.body[0].weight, 80);
  assert.deepEqual(ctx.days, {}); assert.deepEqual(ctx.data.workouts, []);
  assert.equal(ctx.settings.heightCm, null); assert.equal(ctx.settings.restingHR, null);
  assert.equal(ctx.dna, null);
});
test('Löschen einer Messung oder sämtlicher Personendaten lässt andere Profile unverändert', () => {
  const s = seed(); P.removeBody(s, 'test-parent', 'weight-parent');
  assert.equal(P.bodyOf(s, 'ich').length, 1);
  P.clearPersonData(s, 'test-parent');
  assert.equal(P.labsOf(s, 'test-parent').length, 0);
  assert.equal(P.labsOf(s, 'ich')[0].value, 111);
  assert.equal(P.bodyOf(s, 'ich')[0].weight, 70);
});
test('Profilwechsel während des CSV-Lesens schreibt keine Werte ins neue Profil', async () => {
  const s = seed(); P.setActive(s, 'test-parent'); PF.setup({ render() {} });
  let finish;
  const pending = PF.importFile('labcsv', { name: 'synthetic.csv', text: () => new Promise((resolve) => { finish = resolve; }) });
  P.setActive(s, 'test-other'); finish('datum,key,wert\n2026-03-02,ldl,333\n'); await pending;
  assert.equal(P.labsOf(s, 'test-other').length, 0);
  assert.equal(P.labsOf(s, 'test-parent').length, 1);
});
test('KI-Entwürfe bleiben im ursprünglichen Profil', () => {
  const s = seed(); V5.setup({ settings: () => ({}), chips: () => '', dnaFindings: () => [] });
  V5.onInput({ id: 'ki-input', value: 'Nur für Testperson D' });
  P.setActive(s, 'test-parent'); assert.ok(!V5.viewKI().includes('Nur für Testperson D'));
  P.setActive(s, 'ich'); assert.ok(V5.viewKI().includes('Nur für Testperson D'));
});
test('Gleiche Anzeigenamen führen bei mehrdeutigen Profilen nicht zur Zusammenführung', () => {
  const s = seed();
  P.saveProfile(s, P.normalizeProfile({ id: 'name-a', name: 'Gleicher Name' }));
  P.saveProfile(s, P.normalizeProfile({ id: 'name-b', name: 'Gleicher Name' }));
  const result = P.importBundle(s, P.parseBundle(P.makeBundle(P.normalizeProfile({ id: 'name-c', name: 'Gleicher Name' }), [{ id: 'x', date: '2026-03-01', key: 'ldl', value: 123 }])));
  assert.equal(result.id, 'name-c'); assert.equal(P.labsOf(s, 'name-a').length, 0); assert.equal(P.labsOf(s, 'name-b').length, 0);
});

test('Gespeicherte Bereiche bleiben für Eltern erreichbar', () => {
  for (const route of ['heute', 'alter', 'labor', 'koerper', 'bericht', 'trends', 'training', 'ernaehrung', 'mehr']) {
    assert.equal(renderForProfile({isThisDevice:false}, route, () => 'PERSONAL', () => 'BLOCKED'), 'PERSONAL');
  }
});
test('Training und Ernährung speichern getrennt pro Person', async () => {
  const s = seed(); const store = await import('../js/store.js');
  P.setActive(s, 'ich'); store.nutrition.save([{id:'mine',date:'2099-01-01',kcal:100}]);
  store.training.save({goal:'device',sessions:[],cardio:[]});
  P.setActive(s, 'test-parent');
  assert.deepEqual(store.nutrition.all(), []);
  store.nutrition.save([{id:'parent',date:'2099-01-01',kcal:200}]);
  store.training.save({goal:'parent',sessions:[],cardio:[]});
  P.setActive(s, 'ich'); assert.equal(store.nutrition.all()[0].id,'mine'); assert.equal(store.training.get().goal,'device');
  P.setActive(s, 'test-parent'); assert.equal(store.nutrition.all()[0].id,'parent'); assert.equal(store.training.get().goal,'parent');
});
