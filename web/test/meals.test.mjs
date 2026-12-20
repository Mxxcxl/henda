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
