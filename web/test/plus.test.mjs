// Henda 0.4 im Browser: Logik mit synthetischen Werten prüfen.
import test from 'node:test';
import assert from 'node:assert/strict';
import * as P from '../js/plus.js';

test('Tage rechnen und Wochentag (Montag = 0)', () => {
  assert.equal(P.addDays('2026-12-31', 1), '2027-01-01');
  assert.equal(P.addDays('2026-03-29', 1), '2026-03-30'); // Zeitumstellung
  assert.equal(P.weekdayIndex('2026-12-14'), 0); // Montag
  assert.equal(P.weekdayIndex('2026-12-13'), 6); // Sonntag
});

test('Gen-Profil aus Befunden', () => {
  const f = [
    { rs: 'rs762551', copies: 2 },
    { rs: 'rs1815739', copies: 2 },
    { rs: 'rs10455872', copies: 1 },
    { rs: 'rs7903146', copies: 1 },
    { rs: 'rs4988235', copies: 0 },
    { rs: 'rs671', copies: null },
  ];
  const g = P.geneProfile(f);
  assert.equal(g.caffeine, 'slow');
  assert.equal(g.caffeineHoursBeforeBed, 11);
  assert.equal(g.actn3, 'xx');
  assert.equal(g.heartGeneRisk, true);
  assert.equal(g.metabolicRisk, true);
  assert.equal(g.lactose, 'maybeIntolerant');
  assert.equal(g.alcoholFlush, false);
  assert.equal(P.geneProfile([]).hasData, false);
});

test('Wochenplan: 7 Tage ab Montag, Sonntag Ruhetag, Pulsbereiche', () => {
  const week = P.weekPlan({ goal: 'health', daysPerWeek: 4, todayKey: '2026-12-16', maxHR: 190 });
  assert.equal(week.length, 7);
  assert.equal(week[0].key, '2026-12-14');
  assert.equal(week[6].kind, 'rest');
  assert.equal(week[5].kind, 'intervals');
  assert.deepEqual(week[5].hr, [162, 181]);
  assert.equal(week[0].kind, 'strengthA');
});

test('Wochenplan: niedrige Erholung tauscht harte Einheit heute', () => {
  const week = P.weekPlan({ goal: 'health', daysPerWeek: 4, todayKey: '2026-12-19', recoveryScore: 20, maxHR: 190 });
  const today = week.find((d) => d.key === '2026-12-19');
  assert.equal(today.kind, 'zone2');
  assert.equal(today.adjusted, true);
  const strengthDay = P.weekPlan({ goal: 'health', daysPerWeek: 4, todayKey: '2026-12-14', recoveryScore: 20, maxHR: 190 })[0];
  assert.equal(strengthDay.kind, 'mobility');
});

test('Wochenplan: Herz-Gene bringen Intervalle, Stoffwechsel-Gene zwei Krafttage', () => {
  const week = P.weekPlan({ goal: 'endurance', daysPerWeek: 3, todayKey: '2026-12-16', maxHR: 190, genes: { metabolicRisk: true, heartGeneRisk: true } });
  const kinds = week.map((d) => d.kind);
  assert.ok(kinds.includes('intervals'));
  assert.ok(kinds.filter((k) => k === 'strengthA' || k === 'strengthB').length >= 1);
});

test('Cardio-Routinen: Dauer und Position', () => {
  const r = P.routineById('norwegian-4x4');
  assert.equal(P.totalSeconds(r), 600 + 4 * 240 + 3 * 180 + 300);
  assert.deepEqual(P.position(r, 0), { index: 0, remaining: 600 });
  assert.deepEqual(P.position(r, 610), { index: 1, remaining: 230 });
  assert.equal(P.position(r, P.totalSeconds(r)), null);
  assert.equal(P.stepStart(r, 2), 840);
  assert.deepEqual(P.stepRange(r.steps[1], 200), [170, 190]);
  assert.equal(P.zoneHint(150, [170, 190]).kind, 'push');
  assert.equal(P.zoneHint(195, [170, 190]).kind, 'ease');
  assert.equal(P.zoneHint(180, [170, 190]).kind, 'in');
  assert.equal(P.zoneHint(null, [170, 190]), null);
});

test('Kraft: Vorschlag steigert nur, wenn alle Sätze geschafft', () => {
  const plan = { id: 'squat', sets: 3, reps: 8, increment: 2.5 };
  const done = [{ date: 2, exercises: [{ id: 'squat', sets: [{ weight: 60, reps: 8 }, { weight: 60, reps: 8 }, { weight: 60, reps: 8 }] }] }];
  assert.equal(P.suggestion(plan, done).weight, 62.5);
  const missed = [{ date: 3, exercises: [{ id: 'squat', sets: [{ weight: 62.5, reps: 8 }, { weight: 62.5, reps: 6 }] }] }, ...done];
  assert.equal(P.suggestion(plan, missed).weight, 62.5);
  assert.match(P.suggestion(plan, missed).reason, /bis alle/);
  assert.equal(P.suggestion(plan, []), null);
  assert.equal(P.volume(done[0]), 1440);
});

test('Wetter: Open-Meteo-Antwort lesen, beste Trainingsstunde', () => {
  const hours = [];
  const temps = [];
  for (let h = 0; h < 24; h++) {
    hours.push(`2026-06-10T${String(h).padStart(2, '0')}:00`);
    temps.push(h === 9 ? 14 : 25);
  }
  const json = {
    utc_offset_seconds: 7200,
    current: { temperature_2m: 18.5, apparent_temperature: 17, relative_humidity_2m: 60, wind_speed_10m: 10, uv_index: 4, weather_code: 2, is_day: 1 },
    hourly: { time: hours, temperature_2m: temps, apparent_temperature: temps, precipitation_probability: hours.map(() => 0), uv_index: hours.map(() => 2), weather_code: hours.map(() => 1), is_day: hours.map((_, h) => (h >= 6 && h <= 21 ? 1 : 0)) },
    daily: { time: ['2026-06-10'], temperature_2m_max: [26], temperature_2m_min: [12], weather_code: [2], uv_index_max: [7], precipitation_probability_max: [10], sunrise: ['2026-06-10T04:50'], sunset: ['2026-06-10T21:30'] },
  };
  const r = P.parseForecast(json, { name: 'Testort', lat: 50, lon: 8 }, Date.UTC(2026, 5, 10, 4, 0));
  assert.equal(r.temp, 18.5);
  assert.equal(r.hours.length, 24);
  assert.equal(r.hours[9].t, Date.UTC(2026, 5, 10, 7, 0)); // 09:00 Ortszeit = 07:00 UTC
  const best = P.bestTrainingHour(r, Date.UTC(2026, 5, 10, 4, 0));
  assert.equal(best.hour, 9);
  assert.equal(P.parseForecast({}, {}), null);
  const adv = P.weatherAdvice(r, { vitDGene: true });
  assert.ok(adv.some((a) => a.id === 'vitd'));
  assert.ok(adv.some((a) => a.id === 'uv'));
  assert.equal(P.weatherText(95), 'Gewitter');
  assert.equal(P.weatherIcon(0, false), 'moon');
});

test('Wetter: Luft und Ortssuche', () => {
  const a = P.parseAir({ current: { european_aqi: 70, pm2_5: 12, grass_pollen: 80, birch_pollen: null } });
  assert.equal(a.maxPollen, 80);
  const places = P.parseGeocode({ results: [{ name: 'Teststadt', admin1: 'Land', latitude: 1, longitude: 2, country: 'X' }, { name: 'kaputt' }] });
  assert.deepEqual(places, [{ name: 'Teststadt, Land', lat: 1, lon: 2, country: 'X' }]);
  assert.deepEqual(P.parseGeocode({}), []);
  assert.match(P.geocodeUrl('Köln'), /name=K%C3%B6ln/);
});

test('Ernährung: Open-Food-Facts-Produkt, Eintrag, Summen, Ziele', () => {
  const p = P.productFromOFF({ code: '123', product_name: 'Joghurt', brands: 'Marke, Zweit', nutriments: { 'energy-kcal_100g': 60, proteins_100g: '4,5', carbohydrates_100g: 5, fat_100g: 2, sugars_100g: 5 }, categories_tags: ['en:yogurts'] });
  assert.equal(p.brand, 'Marke');
  assert.equal(p.protein100, 4.5);
  assert.deepEqual(p.tags, ['dairy']);
  const kj = P.productFromOFF({ product_name: 'Nur kJ', nutriments: { energy_100g: 418.4 } });
  assert.equal(Math.round(kj.kcal100), 100);
  assert.equal(P.productFromOFF({ product_name: '', nutriments: {} }), null);
  const e = P.foodEntry(p, 150, '2026-12-13', 1000);
  assert.equal(e.kcal, 90);
  assert.equal(e.name, 'Joghurt (Marke)');
  const t = P.totals([e, { kcal: 10, protein: 1, carbs: 1, fat: 1, fiber: 2 }]);
  assert.equal(t.kcal, 100);
  assert.equal(t.fiber, 2);
  const tg = P.nutritionTargets({ tdee: 2400, gain: 2650, proteinLo: 100, proteinHi: 140 }, 19);
  assert.equal(tg.kcal, 2650);
  assert.equal(P.offProductUrl('12'), null);
  assert.match(P.offProductUrl('4000-1234-5678'), /product\/400012345678\.json/);
});

test('Ernährung: Gen-Hinweise', () => {
  const t = new Date(2026, 11, 13, 17, 30).getTime();
  const coffee = { tags: ['caffeine'], time: t };
  const hints = P.geneFoodHints(coffee, { caffeine: 'slow' }, { caffeineCutoffMin: 14 * 60 });
  assert.equal(hints.length, 1);
  assert.match(hints[0], /14:00/);
  assert.match(hints[0], /CYP1A2/);
  assert.equal(P.geneFoodHints(coffee, {}, { caffeineCutoffMin: 18 * 60 }).length, 0);
  assert.match(P.geneFoodHints({ tags: ['alcohol'] }, { alcoholFlush: true })[0], /ALDH2/);
  assert.equal(P.fishMeals([{ date: '2026-12-10', tags: ['fish'] }, { date: '2026-12-01', tags: ['fish'] }], '2026-12-13'), 1);
});

test('Serien und Abzeichen', () => {
  assert.deepEqual(P.streak(['2026-12-11', '2026-12-12'], '2026-12-13'), { current: 2, best: 2 });
  assert.deepEqual(P.streak(['2026-12-01', '2026-12-02', '2026-12-03', '2026-12-13'], '2026-12-13'), { current: 1, best: 3 });
  assert.deepEqual(P.streak([], '2026-12-13'), { current: 0, best: 0 });
  assert.equal(P.unit('Tage', 1), 'Tag');
  assert.equal(P.unit('Nächte', 1), 'Nacht');
  assert.equal(P.unit('Tage', 2), 'Tage');
  const b = P.badges({ today: '2026-12-13', hasDNA: true, labCount: 2, cardioSessions: 20 });
  assert.equal(b.find((x) => x.id === 'dna').unlocked, true);
  assert.equal(b.find((x) => x.id === 'labs').progress, 0.4);
  assert.equal(b.find((x) => x.id === 'cardio20').unlocked, true);
  assert.equal(P.streaks({ today: '2026-12-13', stepsByDay: { '2026-12-13': 9000, '2026-12-12': 3000 } }).find((s) => s.id === 'steps').current, 1);
});

test('Schlafwert: Teile, Gewichtung, fehlende Werte', () => {
  const s = P.sleepScore({ sleepMin: 480, deepMin: 90, remMin: 110, consistency: 88 }, 480);
  assert.equal(s.parts.length, 4);
  assert.ok(s.score >= 90, `Score ${s.score}`);
  assert.equal(s.rating, 'excellent');
  const short = P.sleepScore({ sleepMin: 300 }, 480);
  assert.equal(short.parts.length, 1);
  assert.equal(short.score, 63);
  assert.equal(P.sleepScore({}, 480), null);
  assert.equal(P.sleepScore({ sleepMin: 400 }, 0), null);
});

test('Gemini: Body abwechselnd, Text, Fehler', () => {
  const body = P.geminiBody('System', [{ role: 'assistant', text: 'Hallo' }, { role: 'user', text: 'A' }, { role: 'user', text: 'B' }, { role: 'assistant', text: 'C' }]);
  assert.deepEqual(body.contents.map((c) => c.role), ['user', 'model']);
  assert.equal(body.contents[0].parts[0].text, 'A\n\nB');
  assert.equal(body.systemInstruction.parts[0].text, 'System');
  assert.equal(P.geminiText({ candidates: [{ content: { parts: [{ text: 'gedacht', thought: true }, { text: 'Antwort' }] } }] }), 'Antwort');
  assert.throws(() => P.geminiText({ promptFeedback: { blockReason: 'SAFETY' } }));
  assert.throws(() => P.geminiText({ candidates: [] }));
  assert.match(P.geminiError(429, {}), /Kontingent/);
  assert.match(P.geminiError(400, { error: { message: 'API key not valid' } }), /Schlüssel/);
});
