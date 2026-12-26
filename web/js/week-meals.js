// Wochenrotation und Einkaufsliste nach Core/Nutrition/WeekPlan.swift. Keine Netzabfragen.
import * as M from './meals.js';
import { addDays } from './plus.js';
export { addDays };
export function monday(key) { const d = new Date(`${key}T12:00:00`); return addDays(key, -((d.getDay() + 6) % 7)); }
export function jitter(...parts) { let h = 14695981039346656037n; for (const b of new TextEncoder().encode(parts.join('#'))) h = BigInt.asUintN(64, (h ^ BigInt(b)) * 1099511628211n); return Number((h >> 17n) % 1000n) / 1000; }
export function allowed(ctx, kinds, recipes = M.RECIPES) {
 const avoid = new Set(ctx.profile.avoid || []), dislikes = M.words(ctx.profile.foodDislikes);
 return recipes.filter((r) => M.fits(r, ctx.profile.diet) && !r.allergens.some((a) => avoid.has(a)) && !(avoid.has('pork') && r.source === 'pork') && !dislikes.some((w) => M.searchText(r).includes(w)) && !(kinds.has('uricAcid') && r.tags.includes('highPurine')));
}
export function rhythm(ctx, focus, choice = 'auto') {
 const kinds = new Set(focus.map((f) => f.kind)), diabetic = ctx.profile.conditions?.includes('diabetes') || ctx.labs?.hba1c?.value >= 6.5;
 let suggested = 3, reason = 'Drei Mahlzeiten passen für die meisten. Zwei gehen genauso, wenn du morgens keinen Hunger hast.';
 if (kinds.has('weightGain')) reason = `Dein Gewicht hat wenig Reserve (${focus.find((f) => f.kind === 'weightGain').because}). Drei Mahlzeiten und ein Snack bringen genug Energie. Zwei wären zu wenig.`;
 else if (diabetic) reason = 'Bei hohem Blutzucker ist ein gleichmäßiger Rhythmus sicherer. Mahlzeiten nur nach Rücksprache mit dem Arzt auslassen.';
 else if (kinds.has('reflux')) reason = 'Bei Reflux sind kleinere Portionen besser als zwei große. Abends früh und leicht.';
 else if (kinds.has('muscle')) reason = 'Für Muskeln hilft Eiweiß, das über den Tag verteilt ist.';
 else if (ctx.age >= 70) reason = 'Ab 70 fällt es mit zwei Mahlzeiten schwer, genug Eiweiß zu essen.';
 else if (kinds.has('weightLoss')) { suggested = 2; reason = 'Mit zwei größeren Mahlzeiten essen viele leichter etwas weniger. Entscheidend ist die Menge am Tag, nicht die Uhrzeit.'; }
 const gain = kinds.has('weightGain');
 const mains = choice === 'auto' ? suggested : choice === 'two' ? 2 : 3, early = kinds.has('reflux') || kinds.has('sleepApnea');
 const slots = mains === 2 ? [['lunch', 'Erste Mahlzeit', 660, .47], ['snack', 'Snack', 870, .13], ['dinner', 'Zweite Mahlzeit', early ? 1020 : 1050, .4]] : [['breakfast', 'Frühstück', 480, gain ? .27 : .25], ['lunch', 'Mittagessen', 750, early ? .43 : gain ? .32 : .35], ['snack', 'Snack', 930, gain ? .13 : .1], ['dinner', 'Abendessen', early ? 1050 : 1110, early ? .22 : gain ? .28 : .3]];
 return { mains, title: `${mains} Mahlzeiten + Snack`, slots: slots.map(([slot, title, minutes, share]) => ({ slot, title, minutes, share })), reason: mains === suggested ? reason : 'Von dir gewählt.', caution: mains === 2 && suggested === 3 && (diabetic || kinds.has('reflux') || gain) ? `Für dich passen drei besser. ${reason}` : null, benefits: mains === 2 ? ['Einmal weniger kochen, abspülen und überlegen', 'Größere Portionen: du wirst richtig satt', 'Abends früh fertig: ruhigere Nacht, weniger Naschen'] : gain ? ['Energie über den ganzen Tag, weniger Schwindel und Müdigkeit', 'Eiweiß alle paar Stunden: Muskeln bleiben erhalten', 'Kleinere Portionen sind leichter zu schaffen'] : ['Gleichmäßige Energie, kein Loch am Nachmittag', 'Weniger Heißhunger am Abend', early ? 'Leichtes, frühes Abendessen: weniger Sodbrennen im Bett' : 'Eiweiß gut verteilt: gut für die Muskeln'] };
}
export function plan(context, first, choice = 'auto', overrides = {}) {
 const ctx = { ...context, strainToday: null }, focus = M.focus(ctx), kinds = new Set(focus.map((f) => f.kind)), target = M.targetKcal(ctx, focus), rh = rhythm(ctx, focus, choice), pool = allowed(ctx, kinds), likes = M.words(ctx.profile.foodLikes), used = new Map();
 let fish = 0, meat = 0, yesterday = new Set(); const days = [];
 for (let index = 0; index < 7; index++) {
  const key = addDays(first, index), meals = [], today = new Set(); let lastSource = null;
  for (const slot of rh.slots) {
   const main = ['lunch', 'dinner'].includes(slot.slot); let best = null;
   for (const r of pool.filter((r) => r.slots.includes(slot.slot) && !today.has(r.id))) {
    const base = M.score(r, slot.slot, kinds, focus, likes, ctx); let score = base.score + jitter(key, slot.slot, r.id) * 1.4 - (used.get(r.id) || 0) * (main ? 5 : 1.6) - (yesterday.has(r.id) ? main ? 6 : 2 : 0);
    if (main) { if (r.source === lastSource && !['vegan', 'vegetarian'].includes(r.source)) score -= 2; if (r.source === 'fish') score += fish >= 3 ? -3 : fish < 2 && index >= 3 ? 1.5 : 0; if (['redMeat', 'pork'].includes(r.source)) score -= meat >= 2 ? 4 : .6; }
    if (overrides[`${key}|${slot.slot}`] === r.id) score = 1000;
    if (!best || score > best.score) best = { recipe: r, score, reasons: base.reasons };
   }
   if (!best) continue;
   const r = best.recipe, portion = Math.round(Math.max(.75, Math.min(rh.mains === 2 || kinds.has('weightGain') ? 2 : 1.5, target.kcal * slot.share / r.kcal)) * 4) / 4;
   today.add(r.id); used.set(r.id, (used.get(r.id) || 0) + 1);
   if (main) { lastSource = r.source; if (r.source === 'fish') fish++; if (['redMeat', 'pork'].includes(r.source)) meat++; }
   meals.push({ ...best, slot: slot.slot, portion, ...Object.fromEntries(['kcal', 'protein', 'carbs', 'fat', 'fiber'].map((k) => [k, r[k] * portion])) });
  }
  yesterday = today; days.push({ dayKey: key, meals, ...Object.fromEntries(['kcal', 'protein', 'fiber'].map((k) => [k, meals.reduce((sum, m) => sum + m[k], 0)])) });
 }
 return { days, rhythm: rh, focus, targetKcal: target.kcal, kcalNote: target.note, excludedCount: M.RECIPES.length - pool.length };
}
export function alternatives(ctx, slot, except = new Set()) { const focus = M.focus(ctx), kinds = new Set(focus.map((f) => f.kind)); return allowed(ctx, kinds).filter((r) => r.slots.includes(slot) && !except.has(r.id)).map((r) => ({ recipe: r, score: M.score(r, slot, kinds, focus, M.words(ctx.profile.foodLikes), { ...ctx, strainToday: null }).score })).sort((a, b) => b.score - a.score || a.recipe.id.localeCompare(b.recipe.id)).slice(0, 12).map((x) => x.recipe); }
export function benefits(meal) { const r = meal.recipe, out = []; if (meal.protein >= (meal.slot === 'snack' ? 12 : 28)) out.push(`${Math.round(meal.protein)} g Eiweiß: hält lange satt und erhält die Muskeln`); if (r.tags.includes('lowGI') || r.fiber >= 9) out.push('Blutzucker steigt langsam: weniger müde nach dem Essen'); if (r.tags.includes('omega3')) out.push('Omega-3: gut für Herz und Blutfette'); if (r.minutes <= 10) out.push(`In ${r.minutes} Minuten fertig`); else if (/dal|curry|chili|bolognese|suppe|eintopf|auflauf|overnight|pudding/.test(r.id)) out.push('Gut zum Vorkochen: morgen nur noch aufwärmen'); return (out.length ? out : ['Ausgewogen und schnell gemacht']).slice(0, 3); }
export function shopping(days) {
 const sums = new Map(), loose = new Set();
 for (const meal of days.flatMap((d) => d.meals)) for (const line of meal.recipe.ingredients) {
  const match = line.match(/^(\d+(?:[.,]\d+)?|[½¼¾])\s*(kg|g|ml|l|EL|TL|Scheiben?|Zehen?|Dose|Handvoll)?\s*(.*)$/);
  if (!match) { loose.add(line); continue; }
  const n = ({ '½': .5, '¼': .25, '¾': .75 })[match[1]] ?? Number(match[1].replace(',', '.')), unit = (match[2] || '').replace('Scheiben', 'Scheibe').replace('Zehen', 'Zehe'), name = match[3].replace(/^(kleine[r]?|große[r]?|etwas|wenig) /, '').replace(/\s*\(.*$/, ''), key = `${name}|${unit}`;
  sums.set(key, (sums.get(key) || 0) + n * meal.portion);
 }
 const items = [...sums].map(([key, n]) => { const [name, unit] = key.split('|'); return { name, amount: ['g', 'ml'].includes(unit) && n >= 1000 ? `${(n / 1000).toLocaleString('de-DE', { maximumFractionDigits: 1 })} ${unit === 'g' ? 'kg' : 'l'}` : `${['g', 'ml'].includes(unit) ? Math.ceil(n / 10) * 10 : Math.ceil(n)} ${unit || '×'}` }; });
 return [...items, ...[...loose].map((name) => ({ name, amount: '' }))].sort((a, b) => Number(!a.amount) - Number(!b.amount) || a.name.localeCompare(b.name, 'de'));
}
