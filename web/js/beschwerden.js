// Beschwerden-Tagebuch: Rückblick auf die letzten Mahlzeiten und fairer Vergleich
// „Tage mit Beschwerde“ gegen „Tage ohne“. Reine Rechenlogik, keine Anzeige.
// Dieselbe Rechnung wie Core/Nutrition/Complaints.swift; der gemeinsame Prüfstein ist
// SelfTest/Fixtures/beschwerden.json (Web-Test und Swift-Selbsttest).

import { DATA } from './beschwerden-daten.js';
import { RECIPES } from './meals.js';

const HOUR = 3600000;
const fin = Number.isFinite;

export const MIN_CASES = 3;
export const MIN_CONTROLS = 4;
export const TEST_DAYS = 14;
/** Zufallsgrenze für „Verdacht“: bekannte Auslöser dieser Beschwerde und alles andere. */
export const SUSPECT_KNOWN = 0.03;
export const SUSPECT_OTHER = 0.005;
/** Ab so vielen Tagen in 28 Tagen raten wir zum Arzt. */
export const OFTEN_DAYS = 6;

export const TRIGGERS = Object.fromEntries(DATA.triggers.map((t) => [t.key, t]));
export const KINDS = Object.fromEntries([...DATA.complaints, ...DATA.good].map((c) => [c.key, c]));
const GOOD = new Set(DATA.good.map((g) => g.key));
/** Guter Tag, guter Schlaf usw.: steht im selben Tagebuch, zählt aber nie als Beschwerde. */
export const isGood = (kind) => GOOD.has(kind);

const isCustom = (kind) => typeof kind === 'string' && kind.startsWith('eigen:');
const cleanText = (s) => String(s ?? '').trim().replace(/\s+/g, ' ');
/** Schlüssel für eine eigene Beschwerde: gleiche Schreibweise zählt zusammen. */
export const customKind = (text) => `eigen:${cleanText(text).slice(0, 60).toLowerCase()}`;
export function kindInfo(kind, label = null) {
  if (KINDS[kind]) return KINDS[kind];
  const text = isCustom(kind) ? kind.slice(6) : String(kind ?? '');
  return { key: kind, label: label || text.charAt(0).toUpperCase() + text.slice(1), hours: DATA.customHours, typical: [], custom: true };
}

// ---------- Tage und Zeiten ----------

const pad = (n) => String(n).padStart(2, '0');
export const dayKey = (ms) => {
  const d = new Date(ms);
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;
};
export function addDays(key, n) {
  const [y, m, d] = key.split('-').map(Number);
  return dayKey(new Date(y, m - 1, d + n, 12).getTime());
}
export const at = (key, minutes) => {
  const [y, m, d] = key.split('-').map(Number);
  return new Date(y, m - 1, d, 0, minutes).getTime();
};
export const distance = (a, b) => Math.round((at(b, 720) - at(a, 720)) / 86400000);
const minuteOfDay = (ms) => {
  const d = new Date(ms);
  return d.getHours() * 60 + d.getMinutes();
};
function median(list) {
  if (!list.length) return null;
  const s = [...list].sort((a, b) => a - b);
  const m = Math.floor(s.length / 2);
  return s.length % 2 ? s[m] : (s[m - 1] + s[m]) / 2;
}

// ---------- Was steckt in einer Mahlzeit? ----------

const recipeText = new Map(RECIPES.map((r) => [r.name.toLowerCase(), `${r.name} · ${r.ingredients.join(' · ')}`.toLowerCase()]));
const wholeWord = (text, word) => {
  let i = text.indexOf(word);
  while (i >= 0) {
    const before = i ? text[i - 1] : ' ';
    const after = text[i + word.length] ?? ' ';
    if (!/\p{L}/u.test(before) && !/\p{L}/u.test(after)) return true;
    i = text.indexOf(word, i + 1);
  }
  return false;
};

/** Auslöser aus einem Text (Name, Zutaten), in fester Reihenfolge. */
export function triggersInText(text) {
  const t = String(text ?? '').toLowerCase();
  return DATA.triggers.filter((g) => {
    if (g.pattern || g.none?.some((n) => t.includes(n))) return false;
    let s = t;
    for (const n of g.not || []) s = s.split(n).join(' ');
    return g.words.some((w) => (w.startsWith('=') ? wholeWord(s, w.slice(1)) : s.includes(w)));
  }).map((g) => g.key);
}

/** Auslöser eines Eintrags: von Hand festgelegt (`triggers`) oder aus Name, Rezept, Markierungen und Fett erkannt. */
export function triggersOf(entry) {
  if (Array.isArray(entry.triggers)) return DATA.triggers.filter((g) => !g.pattern && entry.triggers.includes(g.key)).map((g) => g.key);
  const name = String(entry.name ?? '').toLowerCase();
  const found = new Set(triggersInText(recipeText.get(name) || name));
  for (const g of DATA.triggers) {
    if (g.tag && entry.tags?.includes(g.tag)) found.add(g.key);
    if (g.minFat && (entry.fat || 0) >= g.minFat) found.add(g.key);
  }
  return DATA.triggers.filter((g) => found.has(g.key)).map((g) => g.key);
}

/** Einträge ohne Nährwerte (nur nachgetragener Name). */
export const noNutrition = (e) => !(e.kcal || e.protein || e.carbs || e.fat);
/** Name ohne Marke, für den Vergleich gleicher Lebensmittel. */
export const foodName = (e) => cleanText(String(e.name ?? '').replace(/\s*\([^)]*\)\s*$/, ''));

/** Einträge zeitlich sortiert mit Auslösern, spätem Essen und großen Mahlzeiten. */
export function annotate(entries) {
  const items = (entries || []).filter((e) => e && fin(e.time)).sort((a, b) => a.time - b.time)
    .map((e) => ({ e, t: e.time, day: e.date || dayKey(e.time), name: foodName(e), set: new Set(triggersOf(e)) }));
  for (const it of items) {
    const m = minuteOfDay(it.t);
    const drink = it.set.has('caffeine') || it.set.has('alcohol') || /wasser|tee(?!\p{L})/u.test(it.name.toLowerCase());
    if ((m >= 1260 || m < 240) && ((it.e.kcal || 0) >= 150 || (noNutrition(it.e) && !drink))) it.set.add('late');
  }
  // Was höchstens 60 Minuten auseinanderliegt, ist eine Mahlzeit.
  let start = 0;
  for (let i = 1; i <= items.length; i++) {
    if (i < items.length && items[i].t - items[i - 1].t <= HOUR) continue;
    const meal = items.slice(start, i);
    if (meal.reduce((s, x) => s + (x.e.kcal || 0), 0) >= 900) meal.reduce((a, x) => ((x.e.kcal || 0) > (a.e.kcal || 0) ? x : a)).set.add('big');
    start = i;
  }
  return items;
}

// ---------- Statistik ----------

const lf = [0];
const logFact = (n) => {
  for (let i = lf.length; i <= n; i++) lf[i] = lf[i - 1] + Math.log(i);
  return lf[n];
};
const logC = (n, k) => logFact(n) - logFact(k) - logFact(n - k);

/** Exakter Test nach Fisher, einseitig: Wie wahrscheinlich ist ein mindestens so starkes Zusammentreffen aus Zufall? */
export function fisher(a, b, c, d) {
  const n = a + b + c + d;
  const cases = a + b;
  const exposed = a + c;
  let p = 0;
  for (let x = a; x <= Math.min(cases, exposed); x++) {
    if (cases - x > n - exposed) continue;
    p += Math.exp(logC(exposed, x) + logC(n - exposed, cases - x) - logC(n, cases));
  }
  return Math.min(1, p);
}

/** Benjamini-Hochberg: berücksichtigt, dass viele Lebensmittel gleichzeitig geprüft werden. */
export function adjust(ps) {
  const order = ps.map((p, i) => [p, i]).sort((x, y) => x[0] - y[0]);
  const q = new Array(ps.length);
  let min = 1;
  for (let k = order.length - 1; k >= 0; k--) {
    min = Math.min(min, (order[k][0] * order.length) / (k + 1));
    q[order[k][1]] = min;
  }
  return q;
}

// ---------- Vergleich je Beschwerde ----------

/** Erste Beschwerde dieser Art je Tag, zeitlich sortiert. */
export function casesOf(complaints, kind, now = Infinity) {
  const byDay = new Map();
  for (const c of complaints || []) {
    if (c.kind !== kind || !fin(c.time) || c.time > now) continue;
    const day = c.date || dayKey(c.time);
    if (!byDay.has(day) || byDay.get(day).time > c.time) byDay.set(day, c);
  }
  return [...byDay.values()].sort((a, b) => a.time - b.time);
}

/**
 * Zeitfenster vor jeder Beschwerde und gleich lange Fenster an beschwerdefreien Tagen (gleiche Uhrzeit).
 * Fenster ohne einen einzigen Eintrag sagen nichts und fallen heraus.
 */
export function windowsOf(items, complaints, kind, now = Date.now()) {
  const span = kindInfo(kind).hours * HOUR;
  const cases = casesOf(complaints, kind, now);
  const inside = (from, to) => items.filter((x) => x.t > from && x.t <= to);
  const out = { cases: [], controls: [], blind: 0 };
  let last = -Infinity;
  for (const c of cases) {
    const eaten = inside(Math.max(c.time - span, last), c.time);
    last = c.time;
    if (eaten.length) out.cases.push({ time: c.time, day: c.date || dayKey(c.time), eaten });
    else out.blind++;
  }
  if (!items.length || !cases.length) return out;
  const caseDays = new Set(cases.map((c) => c.date || dayKey(c.time)));
  const minute = Math.floor(median(cases.map((c) => minuteOfDay(c.time))));
  const today = dayKey(now);
  let end = -Infinity;
  for (let day = items[0].day; day <= today; day = addDays(day, 1)) {
    if (caseDays.has(day)) continue;
    const ref = at(day, minute);
    if (ref > now || ref - span < end) continue;
    let from = ref - span;
    for (const c of cases) if (c.time <= ref && c.time > from) from = c.time;
    const eaten = inside(from, ref);
    if (!eaten.length) continue;
    out.controls.push({ time: ref, day, eaten });
    end = ref;
  }
  return out;
}

/** Rundungsreste der Logarithmen dürfen die Reihenfolge nicht bestimmen. */
const byChance = (x, y) => (Math.abs(x.p - y.p) > 1e-9 ? x.p - y.p : 0);

function rowsFor(win, keysOf) {
  const rows = new Map();
  const add = (list, field) => list.forEach((w, i) => {
    const seen = new Map();
    for (const it of w.eaten) for (const k of keysOf(it)) seen.set(k, it);
    for (const [k, it] of seen) {
      if (!rows.has(k)) rows.set(k, { key: k, a: 0, c: 0, delays: [], hits: new Set() });
      const r = rows.get(k);
      r[field]++;
      r.hits.add(`${field}${i}`);
      if (field === 'a') r.delays.push((w.time - it.t) / HOUR);
    }
  });
  add(win.cases, 'a');
  add(win.controls, 'c');
  return [...rows.values()];
}

/**
 * Bewertet Zeilen (a = Beschwerde mit, c = beschwerdefrei mit dem Lebensmittel). Für allgemein bekannte
 * Auslöser (`typical`) reicht ein schwächerer Hinweis als für alles andere: Bei über 20 Gruppen
 * gleichzeitig fände sich sonst fast immer irgendein Zufallstreffer.
 */
function judge(rows, nCases, nControls, typical = []) {
  for (const r of rows) {
    r.b = nCases - r.a;
    r.d = nControls - r.c;
    r.with = r.a + r.c;
    r.without = r.b + r.d;
    r.rateWith = r.with ? r.a / r.with : null;
    r.rateWithout = r.without ? r.b / r.without : null;
    r.p = r.with && r.without ? fisher(r.a, r.b, r.c, r.d) : 1;
    r.q = 1;
    r.delay = median(r.delays);
  }
  const testable = rows.filter((r) => r.with >= 3 && r.without >= 3);
  adjust(testable.map((r) => r.p)).forEach((q, i) => (testable[i].q = q));
  for (const r of rows) {
    const diff = (r.rateWith ?? 0) - (r.rateWithout ?? 0);
    if (nCases < MIN_CASES || nControls < MIN_CONTROLS) r.verdict = 'early';
    else if (r.with < 3) r.verdict = 'few';
    else if (r.without < 3) r.verdict = r.a >= 3 ? 'daily' : 'few';
    else if (r.a >= 4 && r.rateWith >= 2 * r.rateWithout && diff >= 0.25 && r.q <= 0.1) r.verdict = 'strong';
    else if (r.a >= 3 && r.rateWith >= 1.5 * r.rateWithout && diff >= 0.15 && r.p <= (typical.includes(r.key) ? SUSPECT_KNOWN : SUSPECT_OTHER)) r.verdict = 'suspect';
    else if (r.with >= 8 && diff <= 0) r.verdict = 'ok';
    else r.verdict = 'unclear';
  }
  const rank = { strong: 0, suspect: 1, daily: 2, unclear: 3, few: 4, early: 5, ok: 6 };
  return rows.sort((x, y) => rank[x.verdict] - rank[y.verdict] || byChance(x, y) || y.a - x.a || (x.key < y.key ? -1 : 1));
}

const jaccard = (a, b) => {
  let both = 0;
  for (const x of a) if (b.has(x)) both++;
  return both / (a.size + b.size - both);
};
const flagged = (r) => r.verdict === 'strong' || r.verdict === 'suspect';

/**
 * Mitläufer erkennen: Wer Pizza mit Milchkäse isst, hat auch Fett und Tomate dabei. Fällt ein Lebensmittel ohne das
 * stärkere nicht auf, das stärkere allein aber schon, steht es nur noch dort als `along`.
 */
function explain(rows, nCases, nControls) {
  const sick = (hits) => hits.filter((h) => h[0] === 'a').length;
  const suspects = rows.filter(flagged);
  for (const r of rows) r.along = [];
  suspects.forEach((r, i) => {
    const leader = suspects.slice(0, i).find((o) => {
      if (o.via) return false;
      const only = [...r.hits].filter((h) => !o.hits.has(h));
      const alone = [...o.hits].filter((h) => !r.hits.has(h));
      const neither = nCases + nControls - o.hits.size - only.length;
      const base = neither ? (nCases - o.a - sick(only)) / neither : 0;
      return alone.length >= 3 && sick(alone) / alone.length - base >= 0.25 && (!only.length || sick(only) / only.length - base < 0.15);
    });
    if (!leader) return;
    r.via = leader.key;
    leader.along.push(r.key);
  });
  for (const r of suspects) if (r.via) r.verdict = 'unclear';
}

/** Was an guten Tagen auffällig selten dabei war: derselbe Test, nur andersherum gefragt. */
function rarely(rows, typical) {
  return rows.filter((r) => r.with >= 3 && r.without >= 3 && r.b >= 3 && r.rateWithout >= 1.5 * r.rateWith && r.rateWithout - r.rateWith >= 0.15)
    .map((r) => ({ key: r.key, a: r.a, b: r.b, with: r.with, without: r.without, p: fisher(r.b, r.a, r.d, r.c) }))
    .filter((r) => r.p <= (typical.includes(r.key) ? SUSPECT_KNOWN : SUSPECT_OTHER))
    .sort((x, y) => byChance(x, y) || (x.key < y.key ? -1 : 1)).slice(0, 3);
}

/** Kompletter Vergleich für eine Beschwerde (oder für gute Tage). */
export function analyzeKind(items, complaints, kind, now = Date.now()) {
  const win = windowsOf(items, complaints, kind, now);
  const typical = kindInfo(kind).typical;
  // Dass ein Lebensmittel gut tut, muss sich deutlich zeigen; bekannte Auslöser gibt es dafür nicht.
  const rows = judge(rowsFor(win, (it) => it.set), win.cases.length, win.controls.length, isGood(kind) ? [] : typical);
  explain(rows, win.cases.length, win.controls.length);
  for (const r of rows) {
    const names = new Map();
    for (const w of win.cases) {
      const seen = new Set(w.eaten.filter((it) => it.set.has(r.key)).map((it) => it.name));
      for (const n of seen) names.set(n, (names.get(n) || 0) + 1);
    }
    r.foods = [...names.entries()].sort((x, y) => y[1] - x[1] || (x[0] < y[0] ? -1 : 1)).slice(0, 3).map(([name, count]) => ({ name, count }));
    r.together = flagged(r) ? rows.filter((o) => o !== r && o.via !== r.key && o.a > 0 && jaccard(r.hits, o.hits) >= 0.7).slice(0, 3).map((o) => o.key) : [];
  }
  const label = new Map();
  const foods = judge(rowsFor(win, (it) => {
    const k = it.name.toLowerCase();
    if (!label.has(k)) label.set(k, it.name);
    return k ? [k] : [];
  }), win.cases.length, win.controls.length).filter(flagged)
    // Schon über eine verdächtige Gruppe erklärt? Dann nicht doppelt zeigen.
    .filter((f) => !rows.some((r) => flagged(r) && items.some((it) => it.name.toLowerCase() === f.key && it.set.has(r.key))))
    .map((f) => ({ ...f, name: label.get(f.key) }));
  const ready = win.cases.length >= MIN_CASES && win.controls.length >= MIN_CONTROLS;
  return {
    kind, rare: ready && isGood(kind) ? rarely(rows, typical) : [], cases: win.cases.length, controls: win.controls.length, blind: win.blind,
    ready,
    needCases: Math.max(0, MIN_CASES - win.cases.length), needControls: Math.max(0, MIN_CONTROLS - win.controls.length),
    rows, foods, caseDays: win.cases.map((w) => w.day), controlDays: win.controls.map((w) => w.day),
  };
}

/** Alle Beschwerden und guten Tage, dazu Verdächtige, fast täglich Gegessenes und bisher Unauffälliges. */
export function analyze(entries, complaints, now = Date.now()) {
  const items = annotate(entries);
  const count = new Map();
  for (const c of complaints || []) count.set(c.kind, (count.get(c.kind) || 0) + 1);
  const results = [...count.entries()].sort((a, b) => b[1] - a[1] || (a[0] < b[0] ? -1 : 1)).map(([k]) => analyzeKind(items, complaints, k, now));
  const kinds = results.filter((k) => !isGood(k.kind));
  const good = results.filter((k) => isGood(k.kind));
  const ready = kinds.filter((k) => k.ready);
  const pick = (test) => ready.flatMap((k) => k.rows.filter(test).map((r) => ({ ...r, kind: k.kind })));
  const order = (x, y) => (x.verdict === y.verdict ? byChance(x, y) || y.a - x.a : x.verdict === 'strong' ? -1 : 1);
  const suspects = pick(flagged).sort(order);
  const foods = ready.flatMap((k) => k.foods.map((r) => ({ ...r, kind: k.kind }))).sort(order);
  const daily = pick((r) => r.verdict === 'daily').filter((r) => kindInfo(r.kind).typical.includes(r.key));
  const calm = ready.length
    ? DATA.triggers.filter((t) => !t.pattern && ready.every((k) => k.rows.find((r) => r.key === t.key)?.verdict === 'ok')).map((t) => t.key)
    : [];
  return { items, kinds, good, suspects, foods, daily, calm };
}

// ---------- Rückblick auf eine einzelne Beschwerde ----------

const MEALS = [['breakfast', 240, 660], ['lunch', 660, 1020], ['dinner', 1020, 1440]];

/** Alles, was am Tag der Beschwerde, gestern und vorgestern gegessen wurde – mit fehlenden Mahlzeiten. */
export function lookback(items, complaint, days = 3) {
  const span = kindInfo(complaint.kind).hours * HOUR;
  const date = complaint.date || dayKey(complaint.time);
  return Array.from({ length: days }, (_, i) => {
    const key = addDays(date, -i);
    const eaten = items.filter((x) => x.day === key && x.t <= complaint.time);
    const missing = MEALS.filter(([, from, to]) => at(key, from) < complaint.time - HOUR && !eaten.some((x) => minuteOfDay(x.t) >= from && minuteOfDay(x.t) < to)).map(([slot]) => slot);
    return {
      key, ago: i, missing,
      eaten: eaten.map((x) => ({ item: x, hours: (complaint.time - x.t) / HOUR, inWindow: complaint.time - x.t < span })).reverse(),
    };
  });
}

/**
 * Was kommt bei DIESER Beschwerde am ehesten infrage? Eigene Auffälligkeiten zuerst, dann allgemein bekannte
 * Auslöser. Was bei der Person bisher unauffällig war, erscheint nicht.
 */
export function likely(items, complaint, complaints, now = Date.now(), limit = 4) {
  if (isGood(complaint.kind)) return [];
  const info = kindInfo(complaint.kind);
  const eaten = items.filter((x) => x.t <= complaint.time && x.t > complaint.time - info.hours * HOUR);
  const own = analyzeKind(items, complaints, complaint.kind, now);
  const keys = new Set(eaten.flatMap((x) => [...x.set]));
  const out = [];
  for (const key of keys) {
    const r = own.rows.find((x) => x.key === key);
    const typical = info.typical.includes(key);
    const verdict = r?.verdict ?? 'early';
    if (verdict === 'ok') continue;
    const repeated = own.cases >= 2 && r && r.a >= 2;
    const score = verdict === 'strong' ? 100 : verdict === 'suspect' ? 70 : (typical ? 30 : 0) + (repeated ? 12 * (r.a / own.cases) : 0);
    if (!typical && !flagged({ verdict }) && !(repeated && r.a / own.cases >= 0.8)) continue;
    const last = eaten.filter((x) => x.set.has(key)).at(-1);
    out.push({ key, verdict, typical, score, hours: (complaint.time - last.t) / HOUR, foods: [...new Set(eaten.filter((x) => x.set.has(key)).map((x) => x.name))].slice(0, 3), before: r ? r.a : 0, cases: own.cases });
  }
  return out.sort((a, b) => b.score - a.score || a.hours - b.hours || (a.key < b.key ? -1 : 1)).slice(0, limit);
}

/** Vorgeschlagene Namen zum Nachtragen: zuletzt und oft Gegessenes. */
export function frequentFoods(entries, limit = 8) {
  const map = new Map();
  for (const e of [...(entries || [])].sort((a, b) => a.time - b.time)) {
    const name = foodName(e);
    if (!name) continue;
    const k = name.toLowerCase();
    map.set(k, { name, n: (map.get(k)?.n || 0) + 1, last: e.time });
  }
  return [...map.values()].sort((a, b) => b.n - a.n || b.last - a.last).slice(0, limit).map((x) => x.name);
}

// ---------- Umstände, Häufigkeit, Schlaf ----------

/** Wie oft Stress, wenig Schlaf usw. bei dieser Beschwerde mit angegeben wurden. */
export function circumstancesOf(complaints, kind) {
  const list = (complaints || []).filter((c) => c.kind === kind);
  return (isGood(kind) ? DATA.goodReasons : DATA.circumstances).map((c) => ({ ...c, n: list.filter((x) => x.around?.includes(c.key)).length, of: list.length })).filter((c) => c.n >= 2 && c.n / c.of >= 0.4).sort((a, b) => b.n - a.n);
}

/** Tage mit dieser Beschwerde in den letzten `days` Tagen (heute eingeschlossen). */
export const daysWith = (complaints, kind, today, days) => new Set((complaints || []).filter((c) => c.kind === kind && c.date <= today && c.date > addDays(today, -days)).map((c) => c.date)).size;

const mean = (v) => v.reduce((s, x) => s + x, 0) / v.length;
/** Mittelwerte zweier Gruppen; `clear` nur bei mindestens `least` Unterschied und doppeltem Standardfehler. */
function compareMeans(a, b, least) {
  if (a.length < 3 || b.length < 5) return null;
  const variance = (v) => v.reduce((s, x) => s + (x - mean(v)) ** 2, 0) / (v.length - 1);
  const diff = mean(a) - mean(b);
  const se = Math.sqrt(variance(a) / a.length + variance(b) / b.length);
  return { with: mean(a), without: mean(b), diff, clear: Math.abs(diff) >= least && Math.abs(diff) >= 2 * se };
}

/** Schlaf in der Nacht vor Beschwerde-Tagen gegen beschwerdefreie Tage (Minuten je Aufwachtag). */
export function sleepBefore(result, sleepByDay) {
  const get = (days) => days.map((d) => sleepByDay?.[d]).filter(fin);
  const s = compareMeans(get(result.caseDays), get(result.controlDays), 30);
  return s && { ...s, clear: s.clear && s.diff < 0 };
}

// ---------- Gute Tage: Schlaf und Bewegung ----------

/**
 * Gute Tage gegen alle anderen Tage ab vier Wochen vor dem ersten Eintrag. Schlaf zählt aus der Nacht davor, Schritte vom
 * Vortag: Am guten Tag selbst könnte viel Bewegung auch die Folge sein. `values`: { sleep: {Tag: Minuten}, steps: {Tag: Schritte} }.
 */
export function goodBody(complaints, kind, values, today) {
  const days = new Set((complaints || []).filter((c) => c.kind === kind && c.date <= today).map((c) => c.date));
  if (!days.size) return { sleep: null, steps: null };
  const good = [], other = [];
  for (let d = addDays([...days].sort()[0], -28); d <= today; d = addDays(d, 1)) (days.has(d) ? good : other).push(d);
  const pick = (list, map, shift) => list.map((d) => map?.[addDays(d, shift)]).filter(fin);
  return {
    // Bei „Gut geschlafen“ wäre längerer Schlaf keine Erklärung.
    sleep: kind === 'gutschlaf' ? null : compareMeans(pick(good, values?.sleep, 0), pick(other, values?.sleep, 0), 30),
    steps: compareMeans(pick(good, values?.steps, -1), pick(other, values?.steps, -1), 1000),
  };
}

/** Ein einzelner guter Tag: Schlaf davor und Schritte am Vortag neben dem eigenen Schnitt der vier Wochen davor. */
export function goodDay(date, values) {
  const one = (map, day) => {
    const past = Array.from({ length: 28 }, (_, i) => map?.[addDays(day, -i - 1)]).filter(fin);
    return fin(map?.[day]) && past.length >= 5 ? { value: map[day], usual: mean(past) } : null;
  };
  return { sleep: one(values?.sleep, date), steps: one(values?.steps, addDays(date, -1)) };
}

/** Eigene Verdächtige, die im Zeitraum vor diesem guten Tag nicht gegessen wurden. */
export function avoided(all, entry) {
  const span = kindInfo(entry.kind).hours * HOUR;
  const eaten = all.items.filter((x) => x.t <= entry.time && x.t > entry.time - span);
  return eaten.length ? [...new Set(all.suspects.map((s) => s.key))].filter((k) => !eaten.some((x) => x.set.has(k))).slice(0, 3) : [];
}

// ---------- Weglass-Test ----------

/** Stand eines Weglass-Tests: 14 Tage ohne das Lebensmittel gegen die 14 Tage davor. */
export function testState(test, items, complaints, today) {
  const end = addDays(test.start, TEST_DAYS - 1);
  const before = [addDays(test.start, -TEST_DAYS), addDays(test.start, -1)];
  const until = today < end ? today : end;
  const daysIn = (from, to) => new Set((complaints || []).filter((c) => c.kind === test.kind && c.date >= from && c.date <= to).map((c) => c.date)).size;
  const logged = (from, to) => new Set([...items.filter((x) => x.day >= from && x.day <= to).map((x) => x.day), ...(complaints || []).filter((c) => c.date >= from && c.date <= to).map((c) => c.date)]).size;
  const slips = [...new Set(items.filter((x) => x.day >= test.start && x.day <= until && x.set.has(test.trigger)).map((x) => x.day))];
  const s = {
    day: Math.min(TEST_DAYS, distance(test.start, today) + 1), days: TEST_DAYS, end, finished: today > end, slips,
    before: daysIn(...before), during: daysIn(test.start, until), loggedBefore: logged(...before), loggedDuring: logged(test.start, until),
  };
  if (!s.finished) s.verdict = 'running';
  else if (slips.length > 3) s.verdict = 'broken';
  else if (s.loggedBefore < 7 || s.loggedDuring < 7) s.verdict = 'gaps';
  else if (s.before < 2) s.verdict = 'rare';
  else if (s.during === 0 || (s.before >= 3 && s.during <= s.before / 2)) s.verdict = 'better';
  else s.verdict = 'same';
  return s;
}

/** Hinweis beim Eintragen: enthält etwas, das bei dieser Person schon auffällig war. */
export function personalHints(entry, entries, complaints, now = Date.now()) {
  if (!complaints?.length) return [];
  const set = new Set(triggersOf(entry));
  return analyze(entries, complaints, now).suspects.filter((s) => set.has(s.key)).slice(0, 2)
    .map((s) => `${TRIGGERS[s.key].short}: Bei dir folgte darauf an ${s.a} von ${s.with} Tagen „${kindInfo(s.kind).label}“, sonst an ${s.b} von ${s.without}.`);
}
