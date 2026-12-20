// Essensplan: dieselben Fälle wie Tests05.swift („0.5 Essensplan“). Nur synthetische Daten.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import * as M from '../js/meals.js';
import { normalizeProfile } from '../js/profiles.js';

const near = (a, b, tol) => Math.abs(a - b) <= tol;

test('Rezeptliste wie in der App', () => {
  assert.equal(M.RECIPES.length, 71);
  assert.equal(new Set(M.RECIPES.map((r) => r.id)).size, M.RECIPES.length);
  for (const slot of M.SLOTS) assert.ok(M.RECIPES.filter((r) => r.slots.includes(slot) && r.source === 'vegan').length >= 3, slot);
  for (const r of M.RECIPES) {
    const calc = 4 * r.protein + 4 * r.carbs + 9 * r.fat + 2 * r.fiber;
    assert.ok(Math.abs(calc - r.kcal) / r.kcal <= 0.12 && r.satFat <= r.fat && r.sugar <= r.carbs, r.id);
  }
});

test('Plan für eine synthetische Testperson wie in der App', () => {
  const dad = normalizeProfile({ name: 'Testperson B', birthday: '1958-01-01', sex: 'male', heightCm: 176, weightKg: 88, avoid: ['nuts'] });
  const labs = {
    hba1c: { date: '2026-01-10', key: 'hba1c', value: 6.1, refMax: 5.6 },
    ldl: { date: '2026-01-10', key: 'ldl', value: 158, refMax: 116 },
    harnsaeure: { date: '2026-01-10', key: 'harnsaeure', value: 7.8, refMax: 7 },
    vitd: { date: '2026-01-10', key: 'vitd', value: 18, refMin: 30, refMax: 100 },
  };
  const ctx = { profile: dad, labs, weightKg: 88, heightCm: 176, age: 68, pal: 1.55 };
  const kinds = new Set(M.focus(ctx).map((f) => f.kind));
  for (const k of ['sugar', 'ldl', 'uricAcid', 'vitaminD', 'weightLoss']) assert.ok(kinds.has(k), k);
  assert.ok(M.focus(ctx).find((f) => f.kind === 'sugar').doctorHint);
  const plan = M.plan(ctx, '2026-03-14');
  assert.equal(plan.meals.length, 4);
  assert.ok(plan.meals.every((m) => !m.recipe.tags.includes('highPurine')));
  assert.ok(plan.meals.every((m) => !m.recipe.allergens.includes('nuts')));
  assert.ok(plan.meals.every((m) => m.reasons.length));
  assert.ok(plan.meals.some((m) => m.reasons.some((r) => r.includes('HbA1c'))));
  assert.equal(new Set(plan.meals.map((m) => m.recipe.id)).size, 4);
  assert.ok(near(plan.totalKcal, plan.targetKcal, plan.targetKcal * 0.25), `${plan.totalKcal} / ${plan.targetKcal}`);
  const next = M.plan(ctx, '2026-03-15');
  assert.notDeepEqual(next.meals.map((m) => m.recipe.id), plan.meals.map((m) => m.recipe.id));
  const vegan = M.plan({ profile: { ...dad, diet: 'vegan' }, labs: {}, pal: 1.55 }, '2026-03-14');
  assert.equal(vegan.meals.length, 4);
  assert.ok(vegan.meals.every((m) => m.recipe.source === 'vegan'));
  const picky = M.plan({ profile: { ...dad, foodDislikes: 'Linsen, Fisch' }, labs, pal: 1.55 }, '2026-03-14');
  assert.ok(picky.meals.every((m) => !M.searchText(m.recipe).includes('linsen') && !M.searchText(m.recipe).includes('fisch')));
  const prompt = M.aiPrompt(plan, dad);
  assert.ok(prompt.includes('Keine Medikamentenänderungen') && prompt.includes('HbA1c'));
});

test('Erkrankungen als feste Felder (wie Tests05.swift)', async () => {
  const L = await import('../js/labs.js');
  const P = await import('../js/profiles.js');
  const siCtx = { profile: normalizeProfile({ name: 'SI-Test', sex: 'female' }), labs: L.latestCanonical([{ date: '2026-01-01', key: 'vitd', value: 62, unit: 'nmol/l' }]), pal: 1.55 };
  assert.ok(M.focus(siCtx).some((f) => f.kind === 'vitaminD'), 'Vitamin D auch in nmol/l erkannt');
  const reflux = normalizeProfile({
    name: 'Testperson R', birthday: '1965-01-01', sex: 'male', heightCm: 175, weightKg: 75,
    conditions: ['reflux', 'diverticulosis', 'gout', 'sleepApnea'], restrictions: ['shoulder'],
    medicationList: [{ name: 'Testmittel', dose: '40 mg', schedule: '1-0-0', since: '2026-10-26', source: 'Testbrief' }],
  });
  const ctx = { profile: reflux, labs: {}, weightKg: 75, heightCm: 175, age: 61, pal: 1.55 };
  const kinds = new Set(M.focus(ctx).map((f) => f.kind));
  for (const k of ['reflux', 'diverticulosis', 'uricAcid', 'sleepApnea']) assert.ok(kinds.has(k), k);
  for (const day of ['2026-03-14', '2026-03-15', '2026-03-16']) {
    const rp = M.plan(ctx, day);
    const dinner = rp.meals.find((m) => m.slot === 'dinner');
    const text = M.searchText(dinner.recipe);
    assert.ok(!['chili', 'curry', 'scharf'].some((w) => text.includes(w)) && dinner.recipe.fat <= 25, `${day}: ${dinner.recipe.name}`);
    assert.ok(dinner.kcal < rp.meals.find((m) => m.slot === 'lunch').kcal, `${day}: Abendessen kleiner als Mittag`);
    assert.ok(rp.meals.every((m) => !m.recipe.tags.includes('highPurine')));
  }
  const withFree = { ...reflux, medications: 'Freitext-Hinweis' };
  const t = P.medicationsText(withFree);
  assert.ok(t.includes('Testmittel 40 mg 1-0-0 (seit 2026-10-26, Testbrief)') && t.includes('Freitext-Hinweis'));
  const back = normalizeProfile(JSON.parse(JSON.stringify(reflux)));
  assert.deepEqual(back.conditions, reflux.conditions);
  assert.deepEqual(back.restrictions, ['shoulder']);
  assert.equal(back.medicationList[0].source, 'Testbrief');
  const old = normalizeProfile({ id: 'x', name: 'Alt', conditions: ['reflux', 'unbekannt'] });
  assert.deepEqual(old.conditions, ['reflux']);
  assert.deepEqual(old.medicationList, []);
  assert.equal(P.normalizeBody({ id: 'b', date: '2026-08-21', weight: 70, bodyFat: 24.6, visceralFat: 6, muscleKg: 50.2, source: 'Waage' }).visceralFat, 6);
  assert.ok(M.aiPrompt(M.plan(ctx, '2026-03-14'), reflux).includes('Erkrankungen: Reflux'));
});

test('Erhöhtes Cholesterin als Erkrankung → LDL-Schwerpunkt, auch ohne Laborwert', () => {
  const p = normalizeProfile({ name: 'Testperson C', conditions: ['hypercholesterolemia'] });
  assert.ok(M.focus({ profile: p, labs: {}, pal: 1.55 }).some((f) => f.kind === 'ldl' && f.because === 'Erhöhtes Cholesterin'));
});
