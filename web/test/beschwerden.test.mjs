import test from 'node:test';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';

const memory = new Map();
globalThis.localStorage = {
  getItem: (k) => (memory.has(k) ? memory.get(k) : null),
  setItem: (k, v) => memory.set(k, String(v)),
  removeItem: (k) => memory.delete(k),
  key: (i) => [...memory.keys()][i] ?? null,
  get length() { return memory.size; },
  clear: () => memory.clear(),
};

const B = await import('../js/beschwerden.js');
const { DATA } = await import('../js/beschwerden-daten.js');
const { RECIPES } = await import('../js/meals.js');
const PR = await import('../js/profiles.js');
const store = await import('../js/store.js');
const { swiftSource } = await import('../../Tools/beschwerden.mjs');
const { fixture, serialize } = await import('../../Tools/beschwerden-pruefstein.mjs');
const file = (path) => readFile(new URL(path, import.meta.url), 'utf8');

const meal = (day, minute, name, extra = {}) => ({ id: `${day}-${minute}-${name}`, date: day, time: B.at(day, minute), name, kcal: 400, protein: 20, carbs: 40, fat: 10, tags: [], ...extra });
const ache = (day, minute, kind = 'bauch', extra = {}) => ({ id: `${day}-${kind}`, kind, date: day, time: B.at(day, minute), level: 2, around: [], ...extra });
const DAY = '2026-11-02';
const now = B.at('2026-12-20', 1200);

test('Daten: jede Beschwerde kennt nur vorhandene Auslöser und Warnungen', () => {
  const keys = new Set(DATA.triggers.map((t) => t.key));
  assert.equal(keys.size, DATA.triggers.length);
  assert.equal(new Set([...DATA.complaints, ...DATA.good].map((c) => c.key)).size, DATA.complaints.length + DATA.good.length, 'Schlüssel eindeutig');
  const around = [...DATA.circumstances, ...DATA.goodReasons].map((c) => c.key);
  assert.equal(new Set(around).size, around.length, 'Umstände und gute Gründe überschneiden sich nicht');
  for (const g of DATA.good) assert.ok(g.minute > 0 && g.minute < 1440 && !g.warn, g.key);
  for (const c of [...DATA.complaints, ...DATA.good]) {
    assert.ok(c.hours >= 1 && c.hours <= 72, c.key);
    for (const t of c.typical) assert.ok(keys.has(t), `${c.key}: ${t}`);
    if (c.warn) assert.ok(DATA.warnings[c.warn], `${c.key}: ${c.warn}`);
  }
  assert.equal(DATA.warnings[B.KINDS.brust.warn].emergency, true, 'Brustschmerzen zeigen zuerst den Notruf');
  assert.match(DATA.warnings[B.KINDS.brust.warn].text, /112/);
});

test('Erkennung: Namen, ganze Wörter und Ausnahmen', () => {
  const has = (text, key) => B.triggersInText(text).includes(key);
  assert.ok(has('Käsebrot', 'milk') && has('Käsebrot', 'gluten'));
  assert.ok(!has('Laktosefreie Milch', 'milk'));
  assert.ok(!has('Obstplatte', 'caffeine') && has('Latte', 'caffeine'));
  assert.ok(!has('Alkoholfreies Bier', 'alcohol') && has('Bier', 'alcohol'));
  assert.ok(!has('Entkoffeinierter Kaffee', 'caffeine'));
  assert.ok(!has('Erdnussbutter', 'nuts') && has('Erdnussbutter', 'peanut'));
  assert.ok(!has('Kokosmilch', 'milk'));
});

test('Erkennung: alle Allergene der Rezepte werden gefunden (Haferflocken zählen nicht als Weizen)', () => {
  const map = { milk: 'milk', egg: 'egg', fish: 'fish', soy: 'soy', nuts: 'nuts', shellfish: 'shellfish', gluten: 'gluten' };
  for (const r of RECIPES) {
    const set = B.triggersOf({ name: r.name, tags: [] });
    for (const a of r.allergens || []) {
      if (!map[a] || (a === 'gluten' && r.ingredients.some((x) => /hafer/i.test(x)))) continue;
      assert.ok(set.includes(map[a]), `${r.name}: ${a}`);
    }
  }
});

test('Von Hand korrigierte Auslöser gehen vor der Erkennung', () => {
  assert.deepEqual(B.triggersOf({ name: 'Käsebrot', triggers: ['fish'] }), ['fish']);
  assert.deepEqual(B.triggersOf({ name: 'Käsebrot', triggers: [] }), []);
  assert.ok(B.triggersOf({ name: 'Mittagessen', tags: [], fat: 45 }).includes('fatty'));
});

test('Vergleich: Milch fällt auf, das täglich gegessene Brot nicht', () => {
  const food = [], sick = [];
  for (let i = 0; i < 30; i++) {
    const day = B.addDays(DAY, i);
    food.push(meal(day, 480, 'Brot'), meal(day, 780, i % 3 === 0 ? 'Pizza Margherita' : 'Hähnchen mit Reis'));
    if (i % 3 === 0 && i % 9 !== 0) sick.push(ache(day, 960, 'blaehung'));
  }
  const all = B.analyze(food, sick, now);
  assert.ok(all.suspects.some((s) => s.key === 'milk'));
  assert.ok(!all.suspects.some((s) => s.key === 'gluten'), 'Brot gibt es jeden Tag, ein Vergleich ist nicht möglich');
  assert.ok(all.daily.some((s) => s.key === 'gluten'));
});

test('Vergleich: unter drei Beschwerden gibt es kein Urteil', () => {
  const food = Array.from({ length: 20 }, (_, i) => meal(B.addDays(DAY, i), 780, i % 2 ? 'Pizza' : 'Reis'));
  const all = B.analyze(food, [ache(B.addDays(DAY, 1), 900), ache(B.addDays(DAY, 3), 900)], now);
  assert.equal(all.suspects.length, 0);
  assert.equal(all.kinds[0].needCases, 1);
  assert.ok(all.kinds[0].rows.every((r) => r.verdict === 'early'));
});

test('Rückblick: heute, gestern, vorgestern, fehlende Mahlzeiten und nichts nach der Beschwerde', () => {
  const day = B.addDays(DAY, 2);
  const items = B.annotate([meal(DAY, 780, 'Pizza'), meal(B.addDays(DAY, 1), 1140, 'Linsensuppe'), meal(day, 480, 'Müsli'), meal(day, 1200, 'Nach der Beschwerde')]);
  const back = B.lookback(items, ache(day, 900));
  assert.deepEqual(back.map((x) => x.key), [day, B.addDays(DAY, 1), DAY]);
  assert.deepEqual(back[0].eaten.map((x) => x.item.name), ['Müsli']);
  assert.deepEqual(back[0].missing, ['lunch']);
  assert.deepEqual(back[1].missing, ['breakfast', 'lunch']);
  assert.equal(back[1].eaten[0].inWindow, true);
  assert.equal(back[2].eaten[0].inWindow, false);
  assert.equal(B.likely(items, ache(day, 900, 'blaehung'), [ache(day, 900, 'blaehung')], now)[0].typical, true);
});

test('Spät und viel gegessen wird erkannt, ein Glas Wasser nicht', () => {
  const set = (list) => B.annotate(list).map((x) => [...x.set]);
  assert.ok(set([meal(DAY, 1300, 'Nudeln')])[0].includes('late'));
  assert.ok(!set([meal(DAY, 1300, 'Wasser', { kcal: 0, protein: 0, carbs: 0, fat: 0 })])[0].includes('late'));
  assert.ok(set([meal(DAY, 780, 'Reis', { kcal: 500 }), meal(DAY, 800, 'Kuchen', { kcal: 500 })]).flat().includes('big'));
});

test('Weglass-Test: startet morgen, erkennt Ausrutscher, Lücken und Besserung', () => {
  const t = { trigger: 'milk', kind: 'bauch', start: B.addDays(DAY, 14) };
  const food = (name) => Array.from({ length: 28 }, (_, i) => meal(B.addDays(DAY, i), 780, i < 14 ? 'Pizza' : name));
  const sick = [1, 4, 7, 10].map((i) => ache(B.addDays(DAY, i), 960));
  const end = B.addDays(DAY, 28);
  assert.equal(B.testState(t, [], [], B.addDays(DAY, 13)).day, 0);
  assert.equal(B.testState(t, B.annotate(food('Reis')), sick, B.addDays(DAY, 20)).verdict, 'running');
  assert.equal(B.testState(t, B.annotate(food('Reis')), sick, end).verdict, 'better');
  assert.equal(B.testState(t, B.annotate(food('Käse')), sick, end).verdict, 'broken');
  assert.equal(B.testState(t, B.annotate(food('Reis').slice(0, 16)), sick, end).verdict, 'gaps');
  assert.equal(B.testState(t, B.annotate(food('Reis')), sick.slice(0, 1), end).verdict, 'rare');
  assert.equal(B.testState(t, B.annotate(food('Reis')), [...sick, ...[15, 18, 21, 24].map((i) => ache(B.addDays(DAY, i), 960))], end).verdict, 'same');
});

test('Schlaf: nur ein deutlicher Unterschied wird genannt', () => {
  const result = { caseDays: ['a', 'b', 'c'], controlDays: ['d', 'e', 'f', 'g', 'h'] };
  const sleep = (x, y) => ({ a: x, b: x + 5, c: x - 5, d: y, e: y + 5, f: y - 5, g: y, h: y });
  assert.equal(B.sleepBefore(result, sleep(330, 450)).clear, true);
  assert.equal(B.sleepBefore(result, sleep(445, 450)).clear, false);
  assert.equal(B.sleepBefore(result, { a: 300 }), null);
});

test('Jede Person hat eigene Beschwerden, Löschen räumt auf', () => {
  memory.clear();
  localStorage.setItem('vc.profiles', JSON.stringify([{ id: 'ich', name: 'Testperson' }, { id: 'gast', name: 'Testgast' }]));
  localStorage.setItem('vc.profile.device', JSON.stringify('ich'));
  PR.setActive(localStorage, 'gast');
  store.complaints.save([ache(DAY, 900)]);
  store.foodTests.save([{ id: 't', trigger: 'milk', kind: 'bauch', start: DAY }]);
  PR.setActive(localStorage, 'ich');
  assert.deepEqual(store.complaints.all(), []);
  store.complaints.save([ache(DAY, 800)]);
  PR.removeProfile(localStorage, 'gast');
  // Leere Liste statt gelöschtem Schlüssel: So kommt das Löschen auch auf anderen Geräten an.
  for (const k of ['vc.beschwerden.gast', 'vc.weglasstests.gast']) assert.equal(memory.get(k), '[]', k);
  assert.equal(store.complaints.all().length, 1);
});

test('Mitläufer stehen nur beim eigentlichen Verdacht', () => {
  const days = Array.from({ length: 30 }, (_, i) => B.addDays(DAY, i));
  const food = days.flatMap((d, i) => [meal(d, 480, i % 3 ? 'Rührei mit Brot' : 'Müsli mit Joghurt'), meal(d, 780, i % 6 ? 'Hähnchen mit Reis' : 'Pizza Margherita')]);
  const aches = days.filter((_, i) => i % 3 === 0 && i < 27).map((d) => ache(d, 1000, 'blaehung'));
  const { suspects } = B.analyze(food, aches, now);
  assert.equal(suspects[0].key, 'milk');
  assert.ok(suspects[0].along.includes('tomato'), 'Tomate steht bei Milch');
  assert.ok(!suspects.some((s) => s.key === 'tomato' || s.key === 'fatty'), 'nicht als eigener Verdacht');
  // Fällt Tomate auch ohne Milch auf, bleibt sie ein eigener Verdacht.
  const more = days.filter((_, i) => i % 3 === 1);
  const both = B.analyze([...food, ...more.map((d) => meal(d, 700, 'Tomatensuppe'))], [...aches, ...more.map((d) => ache(d, 1000, 'blaehung'))], now);
  assert.ok(both.suspects.some((s) => s.key === 'tomato'));
});

test('Gute Tage: zeigt, was fehlte und was dabei war, und zählt nie als Beschwerde', () => {
  const days = Array.from({ length: 32 }, (_, i) => B.addDays(DAY, i));
  const good = (i) => i % 4 === 1;
  const food = days.flatMap((d, i) => [meal(d, 480, good(i) ? 'Haferflocken mit Beeren' : 'Brot mit Käse'), meal(d, 780, 'Hähnchen mit Reis'), ...(i % 2 ? [] : [meal(d, 1150, 'Bier')])]);
  const entries = days.filter((_, i) => good(i)).map((d) => ache(d, 1200, 'gut', { level: 0, around: ['ruhe'] }));
  const all = B.analyze(food, entries, now);
  assert.equal(all.kinds.length, 0);
  assert.deepEqual([all.suspects, all.foods, all.calm, all.daily], [[], [], [], []], 'gute Tage lösen keinen Verdacht aus');
  assert.deepEqual(B.personalHints({ name: 'Haferflocken mit Beeren', tags: [] }, food, entries, now), [], 'und keinen Hinweis beim Essen');
  const [g] = all.good;
  assert.ok(g.rare.some((r) => r.key === 'milk'), 'Käse fehlte an guten Tagen');
  assert.ok(g.foods.some((r) => r.name === 'Haferflocken mit Beeren'));
  assert.equal(B.circumstancesOf(entries, 'gut')[0].key, 'ruhe');
  assert.deepEqual(B.likely(all.items, entries[0], entries, now), []);
});

test('Gute Tage: reiner Zufall ergibt fast nie einen Fund', () => {
  let seed = 7;
  const r = () => { seed = (seed * 16807) % 2147483647; return seed / 2147483647; };
  const names = ['Pizza', 'Linsensuppe', 'Hähnchen mit Reis', 'Bier', 'Lachs mit Brokkoli', 'Schokolade', 'Kaffee', 'Joghurt', 'Brot', 'Apfel'];
  let found = 0;
  for (let run = 0; run < 100; run++) {
    const days = Array.from({ length: 40 }, (_, i) => B.addDays(DAY, i));
    const food = days.flatMap((d) => [480, 780, 1140].map((m) => meal(d, m, names[Math.floor(r() * names.length)])));
    const { good } = B.analyze(food, days.filter(() => r() < 0.3).map((d) => ache(d, 1200, 'gut')), now);
    if (good.some((g) => g.rare.length || g.foods.length || g.rows.some((x) => x.verdict === 'strong' || x.verdict === 'suspect'))) found++;
  }
  assert.ok(found <= 25, `${found} von 100 Zufallstagebüchern mit Fund`);
});

test('Gute Tage: Schlaf aus der Nacht davor, Schritte vom Vortag, nur deutliche Unterschiede', () => {
  const days = Array.from({ length: 24 }, (_, i) => B.addDays(DAY, i));
  const entries = days.filter((_, i) => i % 4 === 1).map((d) => ache(d, 1200, 'gut'));
  const values = (sleep, steps) => ({ sleep: Object.fromEntries(days.map((d, i) => [d, (i % 4 === 1 ? sleep : 400) + (i % 3) * 5])), steps: Object.fromEntries(days.map((d, i) => [d, (i % 4 === 0 ? steps : 6000) + (i % 3) * 100])) });
  const clear = B.goodBody(entries, 'gut', values(480, 11000), days.at(-1));
  assert.ok(clear.sleep.clear && clear.sleep.diff > 0);
  assert.ok(clear.steps.clear && clear.steps.diff > 0, 'zählt den Tag davor');
  const flat = B.goodBody(entries, 'gut', values(405, 6100), days.at(-1));
  assert.ok(!flat.sleep.clear && !flat.steps.clear);
  assert.deepEqual(B.goodBody(entries, 'gut', {}, days.at(-1)), { sleep: null, steps: null }, 'ohne Messwerte keine Aussage');
  const slept = entries.map((e) => ({ ...e, kind: 'gutschlaf' }));
  assert.equal(B.goodBody(slept, 'gutschlaf', values(480, 6000), days.at(-1)).sleep, null, 'Schlaf erklärt sich nicht selbst');
  assert.equal(Math.round(B.goodDay(days[13], values(480, 6000)).sleep.value), 485);
  assert.equal(B.goodDay(days[2], values(480, 6000)).sleep, null, 'erst ab fünf Nächten zum Vergleichen');
});

test('Alle Dateien der Seite liegen im Offline-Speicher', async () => {
  const sw = await file('../sw.js');
  for (const f of ['beschwerden', 'beschwerden-daten', 'beschwerdenview']) assert.ok(sw.includes(`'./js/${f}.js'`), f);
  const version = sw.match(/henda-web-([\d.]+)/)[1];
  assert.ok((await file('../index.html')).includes(`name="VC_VERSION" content="${version}"`));
});

test('App und Website benutzen dieselben Daten und denselben Prüfstein', async () => {
  assert.equal(await file('../../Core/Nutrition/ComplaintData.swift'), swiftSource(), 'node Tools/beschwerden.mjs ausführen');
  assert.equal(await file('../../SelfTest/Fixtures/beschwerden.json'), serialize(fixture()), 'node Tools/beschwerden-pruefstein.mjs ausführen');
});
