import { createRequire } from 'node:module';
import assert from 'node:assert/strict';
import { serve, fakeDrive, context, PHONE } from './harness.mjs';
const require = createRequire(import.meta.url);
const { chromium } = require('playwright');
const { server, url } = await serve();
const browser = await chromium.launch({ headless: true });
try {
  const ctx = await context(browser, fakeDrive(), PHONE);
  const page = await ctx.newPage();
  await page.addInitScript(() => {
    if (localStorage.getItem('vc.scopeSeed')) return;
    const seed = {
      'vc.scopeSeed': true,
      'vc.settings': { age: 20, heightCm: 190, weightKg: 70, geminiKey: 'fake-key' },
      'vc.profile.device': 'ich', 'vc.profile.active': 'parent',
      'vc.profiles': [{ id: 'ich', name: 'Testperson D' }, { id: 'parent', name: 'Testperson P', birthday: '1965-06-15' }],
      'vc.health.data': { days: { '2026-03-01': { rhr: 61, steps: 12345 } }, workouts: [], journal: [] },
      'vc.health.body': [{ id: 'weight', date: '2026-03-01', weight: 70 }],
      'vc.bodies': { parent: [{ id: 'weight', date: '2026-03-01', weight: 80 }] },
      'vc.health.labs': [{ id: 'lab', date: '2026-03-01', key: 'ldl', value: 111 }],
      'vc.labs': [{ id: 'lab', profileId: 'parent', date: '2026-03-01', key: 'ldl', value: 222 }],
    };
    for (const [k,v] of Object.entries(seed)) localStorage.setItem(k, JSON.stringify(v));
  });
  for (const route of ['live', 'stress']) {
    await page.goto(`${url}#${route}`);
    await page.waitForSelector('#main h1');
    const text = await page.locator('#main').innerText();
    assert.match(text, /Keine eigenen Uhr- oder Live-Daten/, route);
    assert.ok(!text.includes('12345'), route);
  }
  for (const route of ['heute','koerper','alter','trends','bericht','training','ernaehrung','mehr']) {
    await page.goto(`${url}#${route}`);
    await page.waitForSelector('#main h1');
    assert.ok(!(await page.locator('#main').innerText()).includes('12345'), route);
  }
  await page.goto(`${url}#koerper`);
  await page.waitForSelector('#main h1');
  const bodyContext = await page.evaluate(async () => {
    const K = await import('./js/koerper.js');
    const c = K.context(JSON.parse(localStorage.getItem('vc.settings')));
    return { weight: c.body[0].weight, labs: c.labEntries[0].value, days: Object.keys(c.days).length };
  });
  assert.deepEqual(bodyContext, { weight: 80, labs: 222, days: 0 });
  const before = await page.evaluate(() => localStorage.getItem('vc.health.body'));
  await page.evaluate(async () => {
    const P = await import('./js/profiles.js');
    P.removeBody(localStorage, 'parent', 'weight');
  });
  assert.equal(await page.evaluate(() => localStorage.getItem('vc.health.body')), before);
  await page.goto(`${url}#ki`);
  await page.fill('#ki-input', 'Frage nur für Testperson P');
  await page.click('[data-act="pf-switch"][data-id="ich"]');
  assert.equal(await page.locator('#ki-input').inputValue(), '');
  await page.click('[data-act="pf-switch"][data-id="parent"]');
  assert.equal(await page.locator('#ki-input').inputValue(), 'Frage nur für Testperson P');
  console.log('Profiltrennung im mobilen Browser bestanden.');
} finally { await browser.close(); await new Promise((resolve) => server.close(resolve)); }
