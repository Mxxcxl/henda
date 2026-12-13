// Sicherung: Export und Wiederherstellung über einen nachgebauten localStorage.
import { test } from 'node:test';
import assert from 'node:assert/strict';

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
  clear() {
    this.m.clear();
  }
}

globalThis.localStorage = new MemoryStorage();
const store = await import('../js/store.js');

test('Sicherung: Export ohne Claude-Schlüssel, Einlesen auf leerem Gerät stellt alles her', () => {
  localStorage.clear();
  store.settings.set({ age: 41, claudeKey: 'sk-ant-geheim', pal: 1.7 });
  store.checkins.set('2026-12-10', { alcohol: true });
  store.notes.set('Frage an die Ärztin');
  const backup = JSON.parse(JSON.stringify(store.exportAll()));
  assert.equal(backup._app, 'Henda');
  assert.equal(backup['vc.settings'].claudeKey, '(entfernt)');
  assert.ok(!JSON.stringify(backup).includes('sk-ant-geheim'));

  localStorage.clear(); // neues Home-Bildschirm-Symbol = leerer Speicher
  const r = store.importAll(backup);
  assert.equal(r.failed.length, 0);
  assert.equal(r.written, r.total);
  const s = store.settings.get();
  assert.equal(s.age, 41);
  assert.equal(s.pal, 1.7);
  assert.equal(s.claudeKey, '', 'Platzhalter „(entfernt)“ darf nicht als Schlüssel landen');
  assert.equal(store.checkins.all()['2026-12-10'].alcohol, true);
  assert.equal(store.notes.get(), 'Frage an die Ärztin');
  assert.equal(localStorage.getItem('_app'), null, 'Metadaten werden nicht gespeichert');
});

test('Sicherung: vorhandener Claude-Schlüssel bleibt, fremde Einträge bleiben stehen', () => {
  localStorage.clear();
  store.settings.set({ claudeKey: 'sk-ant-hier', age: 30 });
  store.notes.set('bleibt nicht');
  localStorage.setItem('anderes', 'x');
  const r = store.importAll({ 'vc.settings': { age: 52, claudeKey: '(entfernt)' }, 'vc.notes': 'neu', fremd: 1 });
  assert.equal(r.total, 2);
  assert.equal(store.settings.get().claudeKey, 'sk-ant-hier');
  assert.equal(store.settings.get().age, 52);
  assert.equal(store.notes.get(), 'neu');
  assert.equal(localStorage.getItem('anderes'), 'x');
});

test('Sicherung: falsche Dateien werden abgewiesen', () => {
  assert.throws(() => store.importAll(null), /Keine gültige/);
  assert.throws(() => store.importAll([1, 2]), /Keine gültige/);
  assert.throws(() => store.importAll({ foo: 1 }), /keine Daten dieser App/);
});
