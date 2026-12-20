// Sync: Zusammenführen, Tombstones, Abgleich mit dem Speicher, Verschlüsselung, Drive-Ablauf (gemockt).
// Nur synthetische Daten.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import * as Y from '../js/sync.js';
import { driveClient, syncOnce, restoreBackup, listBackups, wipeDrive } from '../js/drive.js';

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
const put = (s, k, v) => s.setItem(`vc.${k}`, JSON.stringify(v));
const get = (s, k) => JSON.parse(s.getItem(`vc.${k}`));

const rec = (v, t, d) => ({ v, t, ...(d ? { d } : {}) });
const doc = (cols) => ({ schema: 1, collections: cols });

test('Feld-Zusammenführung: jüngere Zeit gewinnt je Feld', () => {
  const a = doc({ c: { x: rec({ name: 'A', farbe: 'rot' }, { name: 10, farbe: 30 }) } });
  const b = doc({ c: { x: rec({ name: 'B', farbe: 'blau' }, { name: 20, farbe: 5 }) } });
  const m = Y.mergeDocs(a, b);
  assert.deepEqual(Y.liveRecords(m, 'c').x, { name: 'B', farbe: 'rot' });
});

test('Zusammenführen ist kommutativ, assoziativ und idempotent (auch bei Gleichstand)', () => {
  const a = doc({ c: { x: rec({ f: 1, g: 'a' }, { f: 5, g: 7 }), y: rec({ f: 2 }, { f: 1 }) } });
  const b = doc({ c: { x: rec({ f: 2, g: 'b' }, { f: 5, g: 3 }), z: rec({}, {}, 9) } });
  const c = doc({ c: { y: rec({}, {}, 4) }, andere: { q: rec({ w: true }, { w: 2 }) } });
  const s = (d) => Y.canonical(d);
  assert.equal(s(Y.mergeDocs(a, b)), s(Y.mergeDocs(b, a)));
  assert.equal(s(Y.mergeDocs(Y.mergeDocs(a, b), c)), s(Y.mergeDocs(a, Y.mergeDocs(b, c))));
  const ab = Y.mergeDocs(a, b);
  assert.equal(s(Y.mergeDocs(ab, ab)), s(ab));
  // Gleichstand f (t=5): größerer UTF-8-Wert gewinnt, auf beiden Seiten gleich
  assert.equal(Y.liveRecords(ab, 'c').x.f, 2);
});

test('Tombstone: Löschung gewinnt gegen ältere Felder, spätere Änderung belebt wieder', () => {
  const alt = doc({ c: { x: rec({ a: 1 }, { a: 10 }) } });
  const weg = doc({ c: { x: rec({}, {}, 20) } });
  assert.equal(Y.liveRecords(Y.mergeDocs(alt, weg), 'c').x, undefined);
  const neu = doc({ c: { x: rec({ a: 2 }, { a: 30 }) } });
  assert.deepEqual(Y.liveRecords(Y.mergeDocs(Y.mergeDocs(alt, weg), neu), 'c').x, { a: 2 });
  // Alte Tombstones fallen nach 180 Tagen weg
  const sehrAlt = doc({ c: { x: rec({}, {}, 1000) } });
  assert.equal(Y.mergeDocs(sehrAlt, Y.emptyDoc(), { now: 1000 + 181 * 86400000 }).collections.c.x, undefined);
  assert.ok(Y.mergeDocs(sehrAlt, Y.emptyDoc(), { now: 1000 + 10 * 86400000 }).collections.c.x);
});

test('Unbekannte Sammlungen (z. B. nur iPhone-App) bleiben unverändert', () => {
  const remote = doc({ 'app.nur': { k: rec({ x: [1, 2] }, { x: 3 }) } });
  const m = Y.mergeDocs(remote, doc({ 'web.settings': {} }));
  assert.deepEqual(m.collections['app.nur'], remote.collections['app.nur']);
});

test('Snapshot: Änderungen bekommen neue Zeit, Unverändertes behält sie, Gelöschtes wird Tombstone', () => {
  const s = new MemoryStorage();
  put(s, 'settings', { age: 40, geminiKey: 'AIza-geheim' });
  put(s, 'sessions', [{ id: 's1', start: 1 }, { id: 's2', start: 2 }]);
  const d1 = Y.snapshot(s, null, 1000);
  assert.equal(d1.collections['web.settings'].main.t.age, Y.UNKNOWN_TIME, 'erster Abgleich: Zeit unbekannt');
  assert.ok(!JSON.stringify(d1).includes('geheim'), 'Schlüssel nie im Sync');
  const idx = Y.indexFrom(d1);
  put(s, 'settings', { age: 41, geminiKey: 'AIza-geheim' });
  put(s, 'sessions', [{ id: 's2', start: 2 }]);
  const d2 = Y.snapshot(s, idx, 5000);
  assert.equal(d2.collections['web.settings'].main.t.age, 5000);
  assert.equal(d2.collections['web.sessions'].s2.t.start, Y.UNKNOWN_TIME);
  assert.equal(d2.collections['web.sessions'].s1.d, 5000);
});

test('Ausgeschlossen: Sync-Zustand, Tokens, Pulsoid-state, Wetter-Zwischenspeicher', () => {
  const s = new MemoryStorage();
  put(s, 'sync.key', { raw: 'x' });
  put(s, 'drive.token', { value: 'ya29' });
  s.setItem('vc.pulsoid.state', 'abc');
  put(s, 'weather', { place: 1 });
  put(s, 'notes', 'Hallo');
  const d = Y.snapshot(s, null, 1);
  const txt = JSON.stringify(d);
  assert.ok(!txt.includes('ya29') && !txt.includes('"raw"') && !txt.includes('abc') && !txt.includes('place'));
  assert.equal(d.collections['web.kv'].notes.v.v, 'Hallo');
});

test('applyDoc schreibt zurück, lässt Schlüssel stehen und hält die Reihenfolge', () => {
  const s = new MemoryStorage();
  put(s, 'settings', { age: 30, claudeKey: 'sk-ant-x' });
  put(s, 'sessions', [{ id: 'b', start: 5 }, { id: 'a', start: 9 }]);
  const remote = doc({
    'web.settings': { main: rec({ age: 55, pal: 1.7 }, { age: 9, pal: 9 }) },
    'web.sessions': { a: rec({ id: 'a', start: 9 }, { id: 1, start: 1 }), c: rec({ id: 'c', start: 7 }, { id: 1, start: 1 }) },
    'web.kv': { notes: rec({ v: 'Text' }, { v: 3 }) },
  });
  const r = Y.applyDoc(s, remote);
  assert.deepEqual(get(s, 'settings'), { age: 55, pal: 1.7, claudeKey: 'sk-ant-x' });
  assert.deepEqual(get(s, 'sessions').map((x) => x.id), ['a', 'c'], 'nach Start absteigend');
  assert.equal(get(s, 'notes'), 'Text');
  assert.ok(r.changed.includes('settings'));
});

test('Verschlüsselung: Rundweg, falsches Passwort, falsches Salt, Klartext-Hülle', async () => {
  const d = doc({ c: { x: rec({ wert: 'synthetisch' }, { wert: 1 }) } });
  const key = await Y.deriveKey('richtig-langes-passwort');
  assert.equal(key.iterations, Y.PBKDF2_ITERATIONS);
  assert.ok(key.iterations >= 300000);
  const env = await Y.makeEnvelope(d, { key, device: 'test', now: 0 });
  assert.equal(env.encrypted, true);
  assert.ok(!JSON.stringify(env).includes('synthetisch'));
  assert.equal(Buffer.from(env.cipher.iv, 'base64').length, 12);
  assert.equal(Buffer.from(env.kdf.salt, 'base64').length, 16);
  assert.deepEqual(await Y.openEnvelope(env, key), d);
  const falsch = await Y.deriveKey('falsch', key.salt);
  await assert.rejects(Y.openEnvelope(env, falsch), Y.NeedsPassword);
  await assert.rejects(Y.openEnvelope(env, null), Y.NeedsPassword);
  const plain = await Y.makeEnvelope(d, {});
  assert.deepEqual(await Y.openEnvelope(JSON.parse(JSON.stringify(plain))), d);
  await assert.rejects(Y.openEnvelope({ ...plain, version: 99 }), /Version 99/);
});

test('Schlüsselableitung entspricht PBKDF2-SHA256 (Node-crypto als Gegenprobe)', async () => {
  const { pbkdf2Sync } = await import('node:crypto');
  const salt = Buffer.from('0123456789abcdef').toString('base64');
  const k = await Y.deriveKey('pässwort', salt, 300000);
  const ref = pbkdf2Sync(Buffer.from('pässwort'.normalize('NFC')), Buffer.from('0123456789abcdef'), 300000, 32, 'sha256');
  assert.equal(k.raw, ref.toString('base64'));
  // Entschlüsseln mit Node-crypto (so wie es die iPhone-App mit CryptoKit tun muss): Chiffrat = Daten || 16-Byte-Tag
  const { createDecipheriv } = await import('node:crypto');
  const env = await Y.makeEnvelope(doc({}), { key: k });
  const ct = Buffer.from(env.ciphertext, 'base64');
  const dc = createDecipheriv('aes-256-gcm', ref, Buffer.from(env.cipher.iv, 'base64'));
  dc.setAuthTag(ct.subarray(ct.length - 16));
  const plain = Buffer.concat([dc.update(ct.subarray(0, ct.length - 16)), dc.final()]).toString('utf8');
  assert.deepEqual(JSON.parse(plain), doc({}));
});

test('Testvektor aus docs/SYNC.md entschlüsselt sich', async () => {
  const key = await Y.deriveKey('henda-testpasswort', 'aGVuZGEtdGVzdHNhbHQxNg==', 310000);
  assert.equal(key.raw, 'VZsO6A2BoicUTBSbATx/0nugFseO7LPwoizyUcPuFLs=');
  const env = {
    format: 'henda-sync', version: 1, updatedAt: '2026-12-20T00:00:00.000Z', device: 'test', encrypted: true,
    kdf: { name: 'PBKDF2', hash: 'SHA-256', iterations: 310000, salt: 'aGVuZGEtdGVzdHNhbHQxNg==' },
    cipher: { name: 'AES-GCM', iv: 'aGVuZGEtaXYtMTJi' },
    ciphertext: 'VWQhziTra9I9t2SQcHN1MO5SfbmOwNdU6spEi7Xv1ExZiYdp6TN1nbA7tnLQm205GI8lNaz8dDJWHDfW9mWn4wMGyT07YaWEMPUnSs02lvGXKqAUVaGhBjRxLmZwAPxtJfCcdeO9',
  };
  assert.deepEqual(await Y.openEnvelope(env, key), { schema: 1, collections: { profiles: { p1: { v: { name: 'Test' }, t: { name: 1000 } } } } });
});

test('Backup-Namen und Aufräumen: die neuesten 10 bleiben', () => {
  assert.equal(Y.backupName(Date.UTC(2026, 11, 20, 8, 5, 3)), 'henda-backup-20261220T080503Z.json');
  const files = Array.from({ length: 13 }, (_, i) => ({ id: `b${i}`, name: Y.backupName(Date.UTC(2026, 0, i + 1)) }));
  const del = Y.backupsToDelete([...files, { id: 'm', name: Y.SYNC_FILE }]);
  assert.deepEqual(del.map((f) => f.id).sort(), ['b0', 'b1', 'b2']);
});

// ---------- Drive (gemockt, nie gegen echte Google-Konten) ----------

/** Nachgebautes Drive mit appDataFolder, versioniert. */
function fakeDrive() {
  const files = new Map();
  let n = 0;
  let clock = Date.UTC(2026, 11, 1);
  const calls = [];
  const touch = (f) => {
    f.version = String(Number(f.version || 0) + 1);
    clock += 1000;
    f.modifiedTime = new Date(clock).toISOString();
  };
  const fetchFn = async (url, { method, headers, body }) => {
    calls.push(`${method} ${url}`);
    const ok = (obj, status = 200) => ({ ok: true, status, text: async () => (typeof obj === 'string' ? obj : JSON.stringify(obj)) });
    if (headers.Authorization !== 'Bearer test-token') return { ok: false, status: 401, text: async () => '{"error":{"message":"Invalid Credentials"}}' };
    const u = new URL(url);
    const pub = (f) => ({ id: f.id, name: f.name, modifiedTime: f.modifiedTime, size: String(f.text.length), version: f.version });
    if (method === 'GET' && u.pathname === '/drive/v3/files') {
      assert.equal(u.searchParams.get('spaces'), 'appDataFolder');
      return ok({ files: [...files.values()].map(pub) });
    }
    let m = u.pathname.match(/^\/drive\/v3\/files\/([^/]+)$/);
    if (m && method === 'GET') {
      const f = files.get(m[1]);
      if (!f) return { ok: false, status: 404, text: async () => '{}' };
      return ok(u.searchParams.get('alt') === 'media' ? f.text : pub(f));
    }
    if (m && method === 'DELETE') {
      files.delete(m[1]);
      return ok('', 204);
    }
    if (method === 'POST' && u.pathname === '/upload/drive/v3/files') {
      const boundary = headers['Content-Type'].split('boundary=')[1];
      const parts = body.split(`--${boundary}`).slice(1, 3).map((p) => p.split('\r\n\r\n').slice(1).join('\r\n\r\n').replace(/\r\n$/, ''));
      const meta = JSON.parse(parts[0]);
      assert.deepEqual(meta.parents, ['appDataFolder']);
      const f = { id: `f${++n}`, name: meta.name, text: parts[1] };
      touch(f);
      files.set(f.id, f);
      return ok(pub(f));
    }
    m = u.pathname.match(/^\/upload\/drive\/v3\/files\/([^/]+)$/);
    if (m && method === 'PATCH') {
      const f = files.get(m[1]);
      f.text = body;
      touch(f);
      return ok(pub(f));
    }
    throw new Error(`unerwartet: ${method} ${url}`);
  };
  return { files, calls, fetchFn, drive: driveClient(() => 'test-token', fetchFn) };
}

function device(name) {
  return { storage: new MemoryStorage(), state: { index: null, key: null, device: name } };
}
async function run(dev, fd, now, extra = {}) {
  const r = await syncOnce({ storage: dev.storage, drive: fd.drive, state: dev.state, now, ...extra });
  dev.state.index = r.index;
  return r;
}

test('Zwei Geräte über (gemocktes) Drive: beide Änderungen kommen überall an', async () => {
  const fd = fakeDrive();
  const a = device('web-a');
  const b = device('web-b');
  put(a.storage, 'settings', { age: 33, geminiKey: 'AIza-A' });
  put(a.storage, 'sessions', [{ id: 's1', start: 100 }]);
  put(b.storage, 'checkins', { '2026-12-01': { mood: 4, t: 1 } });
  let t = Date.UTC(2026, 11, 10);
  await run(a, fd, (t += 1000));
  await run(b, fd, (t += 1000));
  await run(a, fd, (t += 1000));
  assert.deepEqual(get(b.storage, 'sessions'), [{ id: 's1', start: 100 }]);
  assert.equal(get(b.storage, 'settings').age, 33);
  assert.equal(get(b.storage, 'settings').geminiKey, undefined, 'Schlüssel von A landet nie bei B');
  assert.deepEqual(get(a.storage, 'checkins'), { '2026-12-01': { mood: 4, t: 1 } });
  // gleichzeitige Änderungen an verschiedenen Feldern
  put(a.storage, 'settings', { ...get(a.storage, 'settings'), age: 34 });
  put(b.storage, 'settings', { ...get(b.storage, 'settings'), pal: 1.9 });
  // B löscht die Sitzung
  put(b.storage, 'sessions', []);
  await run(a, fd, (t += 1000));
  await run(b, fd, (t += 1000));
  await run(a, fd, (t += 1000));
  for (const d of [a, b]) {
    assert.equal(get(d.storage, 'settings').age, 34);
    assert.equal(get(d.storage, 'settings').pal, 1.9);
    assert.deepEqual(get(d.storage, 'sessions'), []);
  }
  assert.equal(get(a.storage, 'settings').geminiKey, 'AIza-A');
  const main = [...fd.files.values()].find((f) => f.name === Y.SYNC_FILE);
  assert.ok(!main.text.includes('AIza'), 'kein Schlüssel in Drive');
  // Ohne Änderung kein Hochladen
  const r = await run(a, fd, (t += 1000));
  assert.equal(r.uploaded, false);
});

test('Verschlüsselt über Drive; zweites Gerät braucht das Passwort', async () => {
  const fd = fakeDrive();
  const a = device('a');
  const b = device('b');
  a.state.key = await Y.deriveKey('geheimes-passwort-123');
  put(a.storage, 'notes', 'nur synthetisch');
  await run(a, fd, Date.UTC(2026, 11, 10));
  const main = [...fd.files.values()].find((f) => f.name === Y.SYNC_FILE);
  assert.ok(!main.text.includes('synthetisch'));
  assert.equal(JSON.parse(main.text).encrypted, true);
  await assert.rejects(run(b, fd, Date.UTC(2026, 11, 10, 1)), Y.NeedsPassword);
  b.state.key = await Y.deriveKey('geheimes-passwort-123', JSON.parse(main.text).kdf.salt);
  await run(b, fd, Date.UTC(2026, 11, 10, 2));
  assert.equal(get(b.storage, 'notes'), 'nur synthetisch');
});

test('Backups: höchstens eins je 20 h, die letzten 10 bleiben, Wiederherstellen setzt den alten Stand durch', async () => {
  const fd = fakeDrive();
  const a = device('a');
  const b = device('b');
  let t = Date.UTC(2026, 0, 1);
  put(a.storage, 'notes', 'v0');
  await run(a, fd, t);
  for (let i = 1; i <= 14; i++) {
    put(a.storage, 'notes', `v${i}`);
    await run(a, fd, (t += 21 * 3600 * 1000));
  }
  const backups = await listBackups(fd.drive);
  assert.equal(backups.length, 10);
  // innerhalb von 20 h kein weiteres Backup
  put(a.storage, 'notes', 'v15');
  await run(a, fd, (t += 3600 * 1000));
  assert.equal((await listBackups(fd.drive)).length, 10);
  await run(b, fd, (t += 1000));
  assert.equal(get(b.storage, 'notes'), 'v15');
  // ältestes behaltenes Backup wiederherstellen
  const oldest = (await listBackups(fd.drive)).at(-1);
  const oldText = JSON.parse(fd.files.get(oldest.id).text).data.collections['web.kv'].notes.v.v;
  const r = await restoreBackup({ storage: a.storage, drive: fd.drive, state: a.state, backupId: oldest.id, now: (t += 1000) });
  a.state.index = r.index;
  assert.equal(get(a.storage, 'notes'), oldText);
  await run(b, fd, (t += 1000));
  assert.equal(get(b.storage, 'notes'), oldText, 'anderes Gerät übernimmt den wiederhergestellten Stand');
  assert.equal(await wipeDrive(fd.drive), 11, '1 Sync-Datei + 10 Backups');
  assert.equal(fd.files.size, 0);
});

test('Drive-Fehler werden verständlich gemeldet', async () => {
  const bad = driveClient(() => 'falsch', fakeDrive().fetchFn);
  await assert.rejects(bad.list(), (e) => e.auth === true && /abgelaufen/.test(e.message));
  const off = driveClient(() => 'x', async () => ({ ok: false, status: 403, text: async () => JSON.stringify({ error: { message: 'Google Drive API has not been used in project 1 before or it is disabled.', errors: [{ reason: 'accessNotConfigured' }] } }) }));
  await assert.rejects(off.list(), /nicht aktiviert/);
  const net = driveClient(() => 'x', async () => {
    throw new TypeError('Failed to fetch');
  });
  await assert.rejects(net.list(), /offline/);
});

test('Profile und Laborwerte: Sammlungen „profiles“/„labs“ mit ID <profileId>/<labId>, isThisDevice nie im Sync', async () => {
  const P = await import('../js/profiles.js');
  const fd = fakeDrive();
  const a = device('a');
  const b = device('b');
  P.profiles(a.storage);
  P.saveProfile(a.storage, P.normalizeProfile({ id: 'p-x', name: 'Testperson' }));
  P.upsertLabs(a.storage, 'p-x', [{ id: '1', date: '2024-01-01', key: 'ldl', value: 130 }]);
  P.upsertLabs(a.storage, 'ich', [{ id: '1', date: '2024-01-01', key: 'ldl', value: 99 }]);
  await run(a, fd, Date.UTC(2026, 11, 10));
  const main = JSON.parse([...fd.files.values()].find((f) => f.name === Y.SYNC_FILE).text);
  assert.deepEqual(Object.keys(main.data.collections.labs).sort(), ['ich/1', 'p-x/1']);
  assert.ok(!JSON.stringify(main.data.collections.profiles).includes('isThisDevice'));
  await run(b, fd, Date.UTC(2026, 11, 10, 1));
  const list = P.profiles(b.storage);
  assert.equal(list.length, 2);
  assert.equal(list.find((p) => p.id === 'ich').isThisDevice, true, 'auf Gerät B ist „ich“ ebenfalls das Geräteprofil');
  assert.equal(P.labsOf(b.storage, 'p-x')[0].value, 130);
});
