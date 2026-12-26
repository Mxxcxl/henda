import { test } from 'node:test';
import assert from 'node:assert/strict';
import * as W from '../js/week-meals.js';
import * as M from '../js/meals.js';
import { normalizeProfile } from '../js/profiles.js';

const context = (patch = {}) => ({ profile: normalizeProfile({ id: 'test', name: 'Synthetisches Testprofil', sex: 'male', diet: 'omnivore', goals: [] }), labs: {}, age: 36, weightKg: 80, heightCm: 180, pal: 1.55, ...patch });
test('Wochenplan bleibt stabil, rotiert Gerichte und berücksichtigt Allergien und Ernährungsform', () => {
 const ctx = context({ profile: normalizeProfile({ name: 'Synthetisch', diet: 'vegan', avoid: ['nuts'], foodDislikes: 'pilze' }) });
 const plan = W.plan(ctx, '2026-12-21');
 assert.deepEqual(plan, W.plan(ctx, '2026-12-21'));
 assert.equal(plan.days.length, 7);
 assert.equal(W.monday('2026-12-27'), '2026-12-21');
 assert.equal(W.monday('2027-01-01'), '2026-12-28');
 for (const day of plan.days) {
  assert.equal(new Set(day.meals.map((m) => m.recipe.id)).size, day.meals.length);
  assert.ok(day.meals.every((m) => m.recipe.source === 'vegan' && !m.recipe.allergens.includes('nuts') && !M.searchText(m.recipe).includes('pilze')));
  assert.equal(day.kcal, day.meals.reduce((sum, m) => sum + m.kcal, 0));
 }
 assert.ok(new Set(plan.days.flatMap((d) => d.meals.filter((m) => m.slot === 'lunch').map((m) => m.recipe.id))).size >= 4);
 assert.notDeepEqual(plan.days.map((d) => d.meals.map((m) => m.recipe.id)), W.plan(ctx, '2026-12-28').days.map((d) => d.meals.map((m) => m.recipe.id)));
});
test('Tauschen akzeptiert nur passende Gerichte; Tagesanteile bleiben auf 100 Prozent', () => {
 const ctx = context(), first = W.plan(ctx, '2026-12-21'), old = first.days[0].meals.find((m) => m.slot === 'lunch');
 const alternative = W.alternatives(ctx, 'lunch', new Set([old.recipe.id]))[0];
 const swapped = W.plan(ctx, '2026-12-21', 'auto', { '2026-12-21|lunch': alternative.id });
 assert.equal(swapped.days[0].meals.find((m) => m.slot === 'lunch').recipe.id, alternative.id);
 const invalid = W.plan(ctx, '2026-12-21', 'auto', { '2026-12-21|lunch': 'haferbrei-beeren' });
 assert.notEqual(invalid.days[0].meals.find((m) => m.slot === 'lunch').recipe.id, 'haferbrei-beeren');
 for (const choice of ['auto','two','three']) assert.ok(Math.abs(W.plan(ctx, '2026-12-21', choice).rhythm.slots.reduce((sum, s) => sum + s.share, 0) - 1) < .001);
});
test('Wenig Gewichtsreserve oder großer Gewichtsverlust: derselbe Schutz wie in der iPhone-App', () => {
 for (const ctx of [context({ weightKg: 57, heightCm: 180 }), context({ weightLossPercent: 12, weightKg: 75 })]) {
  ctx.profile.goals = ['loseWeight'];
  const plan = W.plan(ctx, '2026-12-21');
  assert.ok(plan.focus.some((f) => f.kind === 'weightGain'));
  assert.ok(!plan.focus.some((f) => f.kind === 'weightLoss'));
  assert.equal(plan.rhythm.mains, 3);
  assert.match(plan.kcalNote, /\+300 kcal/);
  assert.ok(W.plan(ctx, '2026-12-21', 'two').rhythm.caution);
 }
});
test('Einkaufsliste rechnet Portionsfaktoren und Einheiten zusammen', () => {
 const items = W.shopping([{ meals: [{ portion: 2, recipe: { ingredients: ['600 g Kartoffeln', '250 ml Milch', '½ Gurke', 'Salz'] } }, { portion: 1, recipe: { ingredients: ['300 g Kartoffeln', '500 ml Milch'] } }] }]);
 assert.equal(items.find((i) => i.name === 'Kartoffeln').amount, '1,5 kg');
 assert.equal(items.find((i) => i.name === 'Milch').amount, '1 l');
 assert.equal(items.find((i) => i.name === 'Gurke').amount, '1 ×');
 assert.ok(items.some((i) => i.name === 'Salz' && !i.amount));
});
