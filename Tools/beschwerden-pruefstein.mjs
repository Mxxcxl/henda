// Gemeinsamer Prüfstein für die Beschwerden-Auswertung: gleiche Eingaben, gleiche Ergebnisse in Web und App.
// Geprüft in web/test/beschwerden.test.mjs und SelfTest (ComplaintTests.swift). Nur erfundene Daten.
// Neu erzeugen: node Tools/beschwerden-pruefstein.mjs
import { writeFile } from 'node:fs/promises';
import * as B from '../web/js/beschwerden.js';
import { DATA } from '../web/js/beschwerden-daten.js';
import { RECIPES } from '../web/js/meals.js';

const TEXTS = ['Käsebrot', 'Laktosefreie Milch', 'Hafermilch-Latte', 'Obstplatte', 'Tortellini mit Pesto', 'Döner mit Knoblauchsoße, Cola', 'Alkoholfreies Bier', 'Entkoffeinierter Kaffee', 'Espresso', 'Glutenfreie Pasta', 'Rotwein', 'Erdnussbutter', 'Lachs mit Brokkoli', 'Garnelen-Curry', 'Linsensuppe', 'Eis', 'Reis', 'Weißkohl', 'Currywurst mit Pommes', 'Mineralwasser mit Kohlensäure', 'Champignonpfanne', 'Orangensaft', 'Kokosmilch', 'Zuckerfreies Kaugummi', 'Apfel', ''];
const FOODS = {
  breakfast: ['Haferflocken mit Banane', 'Vollkornbrot mit Käse', 'Müsli mit Joghurt', 'Rührei mit Brot', 'Reiswaffeln mit Avocado'],
  lunch: ['Hähnchen mit Reis', 'Spaghetti Bolognese', 'Linsensuppe', 'Pizza Margherita', 'Lachs mit Brokkoli', 'Kartoffeln mit Quark'],
  dinner: ['Gemüsepfanne mit Reis', 'Brot mit Schinken', 'Käsespätzle', 'Tomatensuppe', 'Chili con Carne', 'Wraps mit Pute'],
};
const random = (seed) => () => (seed = (seed * 16807) % 2147483647) / 2147483647;
const START = '2026-11-02';

function diary(days, seed, react) {
  const r = random(seed);
  const pick = (list) => list[Math.floor(r() * list.length)];
  const food = [];
  const complaints = [];
  for (let i = 0; i < days; i++) {
    const day = B.addDays(START, i);
    const meals = [[pick(FOODS.breakfast), 480], [pick(FOODS.lunch), 780], [pick(FOODS.dinner), 1140]];
    if (i % 9 === 4) meals.splice(1, 1);
    if (i % 11 === 6) meals.push(['Chips', 1290]);
    meals.forEach(([name, minute], n) => food.push({ day, minute, name, kcal: n === 1 && i % 7 === 0 ? 950 : 480, protein: 20, carbs: 50, fat: 14 }));
    react({ day, meals, complaints, r });
  }
  return { food, complaints };
}

const SCENARIOS = [
  { name: 'Milch macht Blähbauch', now: ['2026-12-13', 1200], ...diary(42, 7, ({ day, meals, complaints, r }) => {
    const milk = meals.filter(([n, m]) => /Käse|Joghurt|Pizza|Quark/.test(n) && m < 1100).at(-1);
    if (milk && r() < 0.8) complaints.push({ kind: 'blaehung', day, minute: milk[1] + 180, level: 2, around: r() < 0.6 ? ['stress'] : [] });
    if (r() < 0.12) complaints.push({ kind: 'kopf', day, minute: 1020, level: 1, around: ['schlaf'] });
  }), tests: [{ trigger: 'milk', kind: 'blaehung', start: '2026-12-01' }] },
  { name: 'Nur Zufall', now: ['2026-12-11', 1300], ...diary(40, 99, ({ day, complaints, r }) => { if (r() < 0.25) complaints.push({ kind: 'kopf', day, minute: 900, level: 2, around: [] }); }), tests: [{ trigger: 'gluten', kind: 'kopf', start: '2026-11-20' }] },
  { name: 'Eigene Beschwerde, erst zwei Einträge', now: ['2026-11-12', 1000], ...diary(10, 5, ({ day, complaints }) => { if (day === '2026-11-05' || day === '2026-11-09') complaints.push({ kind: B.customKind('Augen  Jucken'), label: 'Augen jucken', day, minute: 1200, level: 3, around: [] }); }), tests: [] },
  { name: 'Weglassen hilft', now: ['2026-12-05', 1200], food: Array.from({ length: 33 }, (_, i) => ({ day: B.addDays(START, i), minute: 780, name: i < 16 || i === 20 ? 'Pizza Margherita' : 'Hähnchen mit Reis', kcal: 700, protein: 30, carbs: 70, fat: 20 })),
    complaints: [3, 6, 9, 12, 15, 25].map((i) => ({ kind: 'bauch', day: B.addDays(START, i), minute: 960, level: 2, around: [] })), tests: [{ trigger: 'milk', kind: 'bauch', start: B.addDays(START, 16) }] },
  { name: 'Mitläufer: Pizza nur an Milchtagen', now: ['2026-12-05', 1200],
    food: Array.from({ length: 30 }, (_, i) => [[480, i % 3 === 0 ? 'Müsli mit Joghurt' : 'Rührei mit Brot'], [780, i % 6 === 0 ? 'Pizza Margherita' : 'Hähnchen mit Reis']].map(([minute, name]) => ({ day: B.addDays(START, i), minute, name, kcal: 500, protein: 20, carbs: 50, fat: 15 }))).flat(),
    complaints: Array.from({ length: 9 }, (_, i) => ({ kind: 'blaehung', day: B.addDays(START, i * 3), minute: 1000, level: 2, around: [] })), tests: [] },
  { name: 'Gute Tage: ohne Alkohol, mit Haferflocken, mehr Schlaf', now: ['2026-12-11', 1300],
    food: Array.from({ length: 40 }, (_, i) => [[480, i % 4 === 1 ? 'Haferflocken mit Beeren' : 'Brot mit Käse'], [780, 'Hähnchen mit Reis'], ...(i % 2 ? [] : [[1150, 'Bier']])].map(([minute, name]) => ({ day: B.addDays(START, i), minute, name, kcal: 450, protein: 20, carbs: 50, fat: 12 }))).flat(),
    complaints: [
      ...Array.from({ length: 9 }, (_, i) => ({ kind: 'gut', day: B.addDays(START, i * 4 + 1), minute: 1200, level: 0, around: i % 3 ? ['ausgeschlafen', 'ruhe'] : ['bewegt'] })),
      ...[1, 5].map((i) => ({ kind: 'gutschlaf', day: B.addDays(START, i), minute: 480, level: 0, around: [] })),
      ...[2, 6, 10, 14, 18].map((i) => ({ kind: 'kopf', day: B.addDays(START, i), minute: 1290, level: 2, around: [] })),
      { kind: 'gut', day: B.addDays(START, 37), minute: 1200, level: 0, around: ['ausgeschlafen'] },
    ],
    values: { sleep: Object.fromEntries(Array.from({ length: 40 }, (_, i) => [B.addDays(START, i), (i % 4 === 1 ? 480 : 405) + (i % 5) * 4])), steps: Object.fromEntries(Array.from({ length: 40 }, (_, i) => [B.addDays(START, i), 6000 + (i % 7) * 500])) }, tests: [] },
  { name: 'Leer', now: ['2026-11-12', 600], food: [], complaints: [{ kind: 'brust', day: '2026-11-12', minute: 590, level: 3, around: [] }], tests: [] },
];

const num = (v) => (Number.isFinite(v) ? Math.round(v * 1e6) / 1e6 : null);
const row = (r) => ({ key: r.key, a: r.a, b: r.b, c: r.c, d: r.d, p: num(r.p), q: num(r.q), delay: num(r.delay), verdict: r.verdict });

export function evaluate(sc) {
  const now = B.at(...sc.now);
  const today = sc.now[0];
  const food = sc.food.map((f, i) => ({ id: `f${i}`, date: f.day, time: B.at(f.day, f.minute), name: f.name, kcal: f.kcal, protein: f.protein, carbs: f.carbs, fat: f.fat, tags: [] }));
  const complaints = sc.complaints.map((c, i) => ({ id: `c${i}`, kind: c.kind, label: c.label, date: c.day, time: B.at(c.day, c.minute), level: c.level, around: c.around }));
  const all = B.analyze(food, complaints, now);
  const last = complaints.at(-1);
  const measured = (m) => m && { with: num(m.with), without: num(m.without), clear: m.clear };
  const usual = (m) => m && { value: num(m.value), usual: num(m.usual) };
  const day = B.goodDay(last.date, sc.values);
  return {
    good: all.good.map((k) => {
      const body = B.goodBody(complaints, k.kind, sc.values, today);
      return {
        kind: k.kind, cases: k.cases, controls: k.controls, ready: k.ready, rows: k.rows.map((r) => ({ ...row(r), along: r.along })), foods: k.foods.map((r) => ({ ...row(r), name: r.name })),
        rare: k.rare.map((r) => ({ key: r.key, a: r.a, b: r.b, with: r.with, without: r.without, p: num(r.p) })),
        around: B.circumstancesOf(complaints, k.kind).map((c) => `${c.key}:${c.n}/${c.of}`), sleep: measured(body.sleep), steps: measured(body.steps),
      };
    }),
    goodDay: { sleep: usual(day.sleep), steps: usual(day.steps) }, avoided: B.avoided(all, last),
    kinds: all.kinds.map((k) => ({
      kind: k.kind, cases: k.cases, controls: k.controls, blind: k.blind, ready: k.ready, needCases: k.needCases, needControls: k.needControls,
      rows: k.rows.map((r) => ({ ...row(r), foods: r.foods.map((f) => `${f.name}:${f.count}`), together: r.together, along: r.along })),
      foods: k.foods.map((r) => ({ ...row(r), name: r.name })),
      often: B.daysWith(complaints, k.kind, today, 28), around: B.circumstancesOf(complaints, k.kind).map((c) => `${c.key}:${c.n}/${c.of}`),
    })),
    suspects: all.suspects.map((s) => `${s.kind}/${s.key}`), foods: all.foods.map((s) => `${s.kind}/${s.key}`),
    daily: all.daily.map((s) => `${s.kind}/${s.key}`), calm: all.calm,
    lookback: B.lookback(all.items, last).map((d) => ({ key: d.key, missing: d.missing, eaten: d.eaten.map((x) => ({ name: x.item.name, hours: num(x.hours), inWindow: x.inWindow, triggers: DATA.triggers.filter((t) => x.item.set.has(t.key)).map((t) => t.key) })) })),
    likely: B.likely(all.items, last, complaints, now).map((x) => ({ key: x.key, verdict: x.verdict, typical: x.typical, hours: num(x.hours), foods: x.foods, before: x.before, cases: x.cases })),
    tests: sc.tests.map((t) => { const s = B.testState(t, all.items, complaints, today); return { day: s.day, finished: s.finished, slips: s.slips, before: s.before, during: s.during, verdict: s.verdict }; }),
    frequent: B.frequentFoods(food), hints: B.personalHints({ name: 'Milchreis', tags: [] }, food, complaints, now),
  };
}

export function fixture() {
  return {
    hinweis: 'Erzeugt mit node Tools/beschwerden-pruefstein.mjs. Nur erfundene Daten.',
    texts: TEXTS.map((text) => ({ text, triggers: B.triggersInText(text) })),
    recipes: RECIPES.map((r) => ({ name: r.name, triggers: B.triggersOf({ name: r.name, tags: [], fat: 0 }) })),
    fisher: [[8, 0, 11, 19], [3, 1, 2, 9], [0, 4, 5, 5]].map((v) => ({ v, p: num(B.fisher(...v)) })),
    scenarios: SCENARIOS.map((sc) => ({ ...sc, expected: evaluate(sc) })),
  };
}
export const serialize = (f) => `${JSON.stringify(f, null, 1)}\n`;

if (process.argv[1] && import.meta.url === new URL(`file://${process.argv[1]}`).href) {
  await writeFile(new URL('../SelfTest/Fixtures/beschwerden.json', import.meta.url), serialize(fixture()));
  console.log('SelfTest/Fixtures/beschwerden.json geschrieben.');
}
