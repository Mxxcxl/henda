// Playwright: Henda-Alter, Schlaf im Detail, Schlafplaner, Essensplan, KI fragen (Gemini gemockt).
// Nur synthetische Daten. Start: node web/test/e2e/v05.e2e.mjs [ausgabeordner]
import { createRequire } from 'node:module';
import assert from 'node:assert/strict';
import { serve, fakeDrive, context, PHONE, DESKTOP } from './harness.mjs';

const require = createRequire(import.meta.url);
const { chromium } = require('playwright');
const out = process.argv[2] || '/tmp';

/** Synthetische Daten: 40 Nächte mit Phasen, Puls der letzten Nächte, Testvater mit Laborwerten. */
function seed() {
  const pad = (n) => String(n).padStart(2, '0');
  const key = (d) => `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;
  const days = {};
  const minutes = {};
  const now = new Date();
  let rnd = 7;
  const r = () => ((rnd = (rnd * 16807) % 2147483647) / 2147483647);
  for (let i = 0; i < 40; i++) {
    const wake = new Date(now.getFullYear(), now.getMonth(), now.getDate() - i, 6, 40 + Math.round(r() * 30));
    const start = new Date(wake.getTime() - (7.3 + r() * 0.8) * 3600000);
    const s0 = Math.floor(start.getTime() / 60000);
    const e0 = Math.floor(wake.getTime() / 60000);
    const segs = [[s0, s0 + 14, 'w']];
    let t = s0 + 14;
    const cycle = ['l', 'd', 'l', 'r'];
    let c = 0;
    while (t < e0 - 10) {
      const len = cycle[c % 4] === 'd' ? 25 + Math.round(r() * 25) : cycle[c % 4] === 'r' ? 15 + Math.round(r() * 20) : 20 + Math.round(r() * 30);
      const end = Math.min(e0 - 5, t + len);
      segs.push([t, end, cycle[c % 4]]);
      t = end;
      if (r() < 0.25 && t < e0 - 20) {
        segs.push([t, t + 4 + Math.round(r() * 6), 'w']);
        t = segs.at(-1)[1];
      }
      c++;
    }
    segs.push([t, e0, 'w']);
    const asleep = segs.filter((x) => x[2] !== 'w').reduce((a, x) => a + x[1] - x[0], 0);
    const k = key(wake);
    days[k] = { sleepMin: asleep, sleepSegs: segs, rhr: 56 + Math.round(r() * 6), steps: 7000 + Math.round(r() * 5000), onsetMin: start.getHours() * 60 + start.getMinutes(), wakeMin: wake.getHours() * 60 + wake.getMinutes(), vo2max: i === 0 ? 45.5 : undefined };
    if (i < 3) {
      minutes[k] = [];
      for (let m = s0; m < e0; m++) minutes[k].push([m, Math.round(58 - 6 * Math.sin(((m - s0) / (e0 - s0)) * Math.PI) + r() * 4)]);
    }
  }
  const labs = [];
  for (let y = 0; y < 8; y++) {
    const date = `${2019 + y}-03-1${y % 9}`;
    labs.push({ profileId: 'p-test-vater', id: `h${y}`, date, key: 'hba1c', value: Math.round((5.5 + y * 0.09) * 10) / 10, unit: '%', refMax: 5.6, group: 'Zucker', name: 'HbA1c', lab: 'Testlabor' });
    labs.push({ profileId: 'p-test-vater', id: `l${y}`, date, key: 'ldl', value: 165 - y * 4, unit: 'mg/dl', refMax: 116, group: 'Fette', name: 'LDL-Cholesterin', lab: 'Testlabor' });
    labs.push({ profileId: 'p-test-vater', id: `u${y}`, date, key: 'harnsaeure', value: 7.2 + (y % 3) * 0.2, unit: 'mg/dl', refMax: 7, group: 'Niere', name: 'Harnsäure', lab: 'Testlabor' });
  }
  return {
    'vc.settings': { age: 36, sex: 'male', weightKg: 79, heightCm: 182, geminiKey: 'TEST-SCHLUESSEL-NICHT-ECHT' },
    'vc.profiles': [
      { id: 'ich', name: 'Ich', birthday: '1990-05-04', sex: 'male', heightCm: 182, weightKg: 79, goals: ['endurance'], avoid: [], diet: 'omnivore' },
      { id: 'p-test-vater', name: 'Testvater', birthday: '1958-02-11', sex: 'male', heightCm: 176, weightKg: 88, goals: ['bloodSugar'], avoid: ['nuts'], diet: 'omnivore', medications: 'Testmittel A', aiSharing: true, conditions: ['reflux', 'gout'], restrictions: ['shoulder'], medicationList: [{ id: 'm1', name: 'Testmittel B', dose: '20 mg', schedule: '1-0-0', since: '2026-10-01', source: 'synthetischer Testbrief', active: true }] },
    ],
    'vc.profile.device': 'ich',
    'vc.apple.days': days,
    'vc.apple.minutes': minutes,
    'vc.labs': labs,
    'vc.bodies': { 'p-test-vater': [{ id: 'b1', date: '2026-11-02', weight: 88, bodyFat: 27.5, visceralFat: 12, muscleKg: 60.1, source: 'Testwaage' }] },
  };
}

const { server, url } = await serve();
const browser = await chromium.launch();
const errors = [];
let geminiBody = null;
try {
  for (const [name, opts] of [['handy', PHONE], ['desktop', DESKTOP]]) {
    const ctx = await context(browser, fakeDrive(), opts);
    await ctx.route('https://generativelanguage.googleapis.com/**', (rt) => {
      geminiBody = rt.request().postData();
      rt.fulfill({ status: 200, contentType: 'application/json', headers: { 'access-control-allow-origin': '*' }, body: JSON.stringify({ candidates: [{ content: { parts: [{ text: 'Synthetische Testantwort: Der HbA1c ist von 5,5 % (2019) auf 6,1 % (2026) gestiegen. Bitte ärztlich besprechen.' }] } }] }) });
    });
    const page = await ctx.newPage();
    page.on('pageerror', (e) => errors.push(`${name}: ${e.message}`));
    const data = seed();
    await page.addInitScript((d) => {
      if (localStorage.getItem('vc.seeded')) return;
      localStorage.setItem('vc.seeded', '1');
      for (const [k, v] of Object.entries(d)) localStorage.setItem(k, JSON.stringify(v));
    }, data);
    const shot = async (view, file, full = name === 'desktop') => {
      await page.goto(`${url}#${view}`);
      await page.waitForTimeout(600);
      await page.screenshot({ path: `${out}/${file}-${name}.png`, fullPage: full });
    };
    await shot('alter', 'alter');
    const alterText = await page.locator('#main').innerText();
    assert.match(alterText, /von 9 Werten vorhanden/);
    // Verlauf antippen, Faktor aufklappen
    const tap = async (sel, fx = 0.6) => {
      const el = page.locator(sel).first();
      await el.scrollIntoViewIfNeeded();
      const bb = await el.boundingBox();
      await page.mouse.click(bb.x + bb.width * fx, bb.y + bb.height / 2);
    };
    await tap('[data-chart^="age-"] svg', 0.9);
    assert.match(await page.locator('[data-chart^="age-"] .ichart-read').innerText(), /Henda-Alter \d+,\d.*Kalender/s);
    await page.click('[data-act="age-factor"][data-key="steps"]');
    assert.match(await page.locator('#main').innerText(), /Relatives Risiko/);
    await page.screenshot({ path: `${out}/alter-interaktiv-${name}.png`, fullPage: name === 'desktop' });
    await shot('schlafdetail', 'schlafdetail', false);
    const svg = page.locator('.ichart svg').first();
    const box = await svg.boundingBox();
    await page.mouse.move(box.x + box.width * 0.5, box.y + box.height / 2);
    await page.mouse.down();
    await page.mouse.move(box.x + box.width * 0.6, box.y + box.height / 2, { steps: 4 });
    await page.mouse.up();
    const read = await page.locator('.ichart-read').first().innerText();
    assert.match(read, /\d{2}:\d{2}.*(Wach|REM|Leicht|Tief).*bpm/s, `Fadenkreuz: ${read}`);
    await page.locator('[data-zoom="in"]').first().click();
    await page.locator('[data-zoom="in"]').first().click();
    await page.waitForTimeout(200);
    await page.screenshot({ path: `${out}/schlafdetail-zoom-${name}.png`, fullPage: name === 'desktop' });
    await shot('schlafplan', 'schlafplan');
    assert.match(await page.locator('#main').innerText(), /Ins Bett/);
    await tap('[data-chart="sleepplan"] svg', 0.7);
    assert.match(await page.locator('[data-chart="sleepplan"] .ichart-read').innerText(), /Nacht zum .*ins Bett \d{2}:\d{2}.*auf \d{2}:\d{2}/s);
    await page.click('[data-act="need-part"][data-key="base"]');
    assert.match(await page.locator('#main').innerText(), /Grundbedarf: \+\d+ min/);
    await page.screenshot({ path: `${out}/schlafplan-interaktiv-${name}.png`, fullPage: name === 'desktop' });
    // Vater: Essensplan und KI
    await page.goto(`${url}#essen`);
    await page.click('[data-act="pf-switch"][data-id="p-test-vater"]');
    await page.waitForTimeout(500);
    await page.screenshot({ path: `${out}/essen-vater-${name}.png`, fullPage: name === 'desktop' });
    const essen = await page.locator('#main').innerText();
    assert.match(essen, /HbA1c/);
    assert.match(essen, /Reflux/);
    await tap('[data-chart^="meals-"] svg', 0.45);
    assert.match(await page.locator('[data-chart^="meals-"] .ichart-read').innerText(), /kcal.*Eiweiß/s);
    await page.click('[data-act="meal-open"][data-slot="lunch"]');
    await page.click('[data-act="macro"][data-key="protein"]');
    const essen2 = await page.locator('#main').innerText();
    assert.match(essen2, /Zutaten/);
    assert.match(essen2, /Eiweiß: \d+ g = \d+ kcal/);
    await page.locator('[data-chart^="meals-"]').scrollIntoViewIfNeeded();
    await page.screenshot({ path: `${out}/essen-interaktiv-${name}.png`, fullPage: name === 'desktop' });
    assert.ok(!/Hering|Sardinen|Makrele/.test(essen.split('Schwerpunkte')[1] || ''), 'keine purinreichen Gerichte bei hoher Harnsäure');
    await page.goto(`${url}#ki`);
    await page.fill('#ki-input', 'Wie hat sich mein Zucker entwickelt?');
    await page.click('button:has-text("Fragen")');
    await page.waitForSelector('text=Synthetische Testantwort');
    assert.ok(geminiBody.includes('Laborverlauf') && geminiBody.includes('Testmittel A'), 'Profilkontext wird gesendet');
    assert.ok(geminiBody.includes('niemals, Medikamente'), 'Medikamenten-Regel in der Systemanweisung');
    assert.ok(geminiBody.includes('Erkrankungen: Reflux') && geminiBody.includes('Testmittel B 20 mg') && geminiBody.includes('Viszeralfett 12'), 'neue Profilfelder im KI-Kontext');
    await page.waitForTimeout(300);
    await page.screenshot({ path: `${out}/ki-vater-${name}.png`, fullPage: name === 'desktop' });
    await page.goto(`${url}#profil`);
    await page.waitForTimeout(500);
    await page.locator('text=Medikamente').first().scrollIntoViewIfNeeded();
    await page.screenshot({ path: `${out}/profil-vater-${name}.png`, fullPage: name === 'desktop' });
    assert.match(await page.locator('#main').innerText(), /Testmittel B 20 mg 1-0-0 \(seit 2026-10-01, synthetischer Testbrief\)/);
    await page.goto(`${url}#koerper`);
    await page.waitForTimeout(600);
    await page.screenshot({ path: `${out}/koerper-${name}.png`, fullPage: false });
    await ctx.close();
  }
  assert.deepEqual(errors, []);
  console.log('0.5-E2E bestanden.');
} finally {
  await browser.close();
  server.close();
}
