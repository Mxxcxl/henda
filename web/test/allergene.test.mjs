// Allergene müssen zu den Zutaten passen, in der App genauso wie auf der Website. Eine Lücke hier kann gefährlich werden.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import * as M from '../js/meals.js';
import { ALLERGENS, normalizeProfile } from '../js/profiles.js';

// Sojasoße wird üblicherweise mit Weizen gebraut, Brühe enthält üblicherweise Sellerie. Im Zweifel lieber einmal zu viel warnen.
const ZUTATEN = {
  gluten: /brot|toast|wrap|haferflocken|nudeln|spaghetti|bulgur|graupen|sojasoße/i,
  milk: /(?<!kokos)milch|joghurt|quark|skyr|käse|feta|parmesan|butter|kefir|sahne/i,
  egg: /\bEi(er)?\b/,
  nuts: /mandel|walnüss|walnuss|haselnuss|cashew|\bnüsse/i,
  peanut: /erdnuss|erdnüss/i,
  fish: /lachs|thunfisch|forelle|hering|kabeljau|makrele|sardine/i,
  shellfish: /garnele|krabbe|muschel/i,
  soy: /soja|tofu|tempeh|edamame/i,
  celery: /sellerie|brühe/i,
  mustard: /senf/i,
  sesame: /sesam|hummus|tahin/i,
};

test('Jedes Rezept nennt genau die Allergene seiner Zutaten', () => {
  assert.deepEqual(Object.keys(ZUTATEN).sort(), Object.keys(ALLERGENS).filter((a) => a !== 'pork').sort());
  for (const r of M.RECIPES) {
    const text = r.ingredients.join(' | ');
    assert.deepEqual([...r.allergens].sort(), Object.keys(ZUTATEN).filter((a) => ZUTATEN[a].test(text)).sort(), `${r.id}: ${text}`);
  }
});

test('App und Website haben dieselben Allergene', () => {
  const swift = readFileSync(new URL('../../Core/Nutrition/Recipes.swift', import.meta.url), 'utf8');
  for (const r of M.RECIPES) {
    const zeile = swift.split('\n').find((l) => l.includes(`r("${r.id}",`));
    assert.ok(zeile, r.id);
    const app = (zeile.match(/ all: \[([^\]]*)\]/)?.[1] || '').split(',').map((x) => x.trim().replace('.', '')).filter(Boolean);
    assert.deepEqual(app.sort(), [...r.allergens].sort(), r.id);
  }
});

test('Wer etwas meidet, bekommt es nie und hat trotzdem volle Tage', () => {
  for (const diet of ['omnivore', 'vegetarian', 'vegan']) for (const avoid of Object.keys(ALLERGENS)) {
    const profile = normalizeProfile({ name: 'Testperson', birthday: '1990-01-01', sex: 'male', heightCm: 180, weightKg: 80, diet, avoid: [avoid] });
    assert.equal(profile.diet, diet);
    for (let t = 1; t <= 14; t++) {
      const plan = M.plan({ profile, labs: {}, weightKg: 80, heightCm: 180, age: 36, pal: 1.55 }, `2026-03-${String(t).padStart(2, '0')}`);
      assert.equal(plan.meals.length, 4, `${diet} ohne ${avoid}`);
      assert.ok(plan.meals.every((m) => !m.recipe.allergens.includes(avoid)));
    }
  }
});
