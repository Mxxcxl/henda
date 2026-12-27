// Beschwerden: eintragen, Rückblick, nachtragen, korrigieren, Weglass-Test, Profiltrennung. Nur erfundene Daten.
import { createRequire } from 'node:module';
import assert from 'node:assert/strict';
import { serve, fakeDrive, context, PHONE, DESKTOP } from './harness.mjs';
const require = createRequire(import.meta.url), { chromium, webkit } = require('playwright');
const out = process.argv[2] || '/tmp';
const { server, url } = await serve();
const browser = await (process.env.HENDA_BROWSER === 'webkit' ? webkit.launch() : chromium.launch({ executablePath: process.env.HENDA_CHROME || undefined }));

function seed() {
  const key = (d) => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
  const nutrition = [], beschwerden = [], tage = {};
  for (let i = 30; i >= 1; i--) {
    const at = (h) => { const d = new Date(); d.setDate(d.getDate() - i); d.setHours(h, 0, 0, 0); return d; };
    const food = (h, name) => nutrition.push({ id: `f${i}-${h}`, date: key(at(h)), time: at(h).getTime(), name, grams: null, kcal: 500, protein: 20, carbs: 50, fat: 12, fiber: 5, tags: [] });
    food(8, 'Reiswaffeln');
    if (i !== 1) food(13, i % 3 === 0 ? 'Kartoffeln mit Quark' : 'Hähnchen mit Reis');
    // Gute Tage: länger geschlafen, davor kein Quark.
    tage[key(at(12))] = { mainSleepMinutes: (i % 3 === 1 ? 480 : 400) + (i % 4) * 5, steps: 6000 + (i % 5) * 300 };
    if (i % 3 === 1 && i > 3) beschwerden.push({ id: `g${i}`, kind: 'gut', date: key(at(20)), time: at(20).getTime(), level: 0, around: ['ruhe'], note: '' });
    if (i % 3 === 0 && i % 9 !== 0) beschwerden.push({ id: `c${i}`, kind: 'blaehung', date: key(at(16)), time: at(16).getTime(), level: 2, around: [], note: '' });
  }
  return { 'vc.settings': { age: 36, sex: 'male', weightKg: 80, heightCm: 180, pal: 1.55 }, 'vc.profile.device': 'ich', 'vc.profiles': [{ id: 'ich', name: 'Testperson' }, { id: 'test-guest', name: 'Testprofil' }], 'vc.nutrition': nutrition, 'vc.beschwerden': beschwerden, 'vc.google.days': tage };
}

const errors = [];
try {
  for (const [name, opts] of [['kleines-handy', { ...PHONE, viewport: { width: 320, height: 740 } }], ['handy', PHONE], ['desktop', DESKTOP]]) {
    const ctx = await context(browser, fakeDrive(), opts), page = await ctx.newPage();
    page.on('pageerror', (e) => errors.push(`${name}: ${e.message}`));
    page.on('dialog', (d) => d.accept());
    await page.addInitScript((data) => { if (localStorage.getItem('vc.bsSeed')) return; localStorage.setItem('vc.bsSeed', '1'); for (const [k, v] of Object.entries(data)) localStorage.setItem(k, JSON.stringify(v)); }, seed());
    const main = page.locator('#main');
    const stored = (k) => page.evaluate((x) => JSON.parse(localStorage.getItem(x) || '[]'), k);
    const fits = async (what) => assert.equal(await page.evaluate(() => document.documentElement.scrollWidth > document.documentElement.clientWidth), false, `${name} ${what}: kein Überlauf`);

    await page.goto(`${url}#ernaehrung`);
    await page.locator('.bs-row').click();
    await page.locator('.bs-pick').waitFor();
    assert.match(await main.innerText(), /Milch und Milchprodukte/, 'Milch steht unter Verdacht');
    await fits('Übersicht');
    await page.waitForTimeout(500); // Einblenden abwarten
    await page.screenshot({ path: `${out}/beschwerden-${name}.png`, fullPage: true });

    // Guter Tag: eigene Karte mit Schlaf, nie als Beschwerde gezählt.
    const goodText = await page.locator('.bs-goodcard').innerText();
    assert.match(goodText, /Das tut dir wohl gut/);
    assert.match(goodText, /Länger geschlafen/);
    assert.match(goodText, /Wenig Stress/);
    assert.ok(!/Guter Tag/.test(await page.locator('.bs-freq').first().innerText()));
    assert.equal(await page.locator('.bs-cal button.fine').count() > 3, true, 'gute Tage im Kalender');
    await page.click('.bs-pick [data-kind="gut"]');
    assert.equal(await page.locator('[data-act="bs-level"]').count(), 0, 'keine Stärke bei guten Tagen');
    await page.locator('[data-act="bs-on"]').nth(1).click();
    await page.click('[data-act="bs-around"][data-v="ausgeschlafen"]');
    await fits('Guter Tag');
    await page.screenshot({ path: `${out}/beschwerden-guter-tag-${name}.png`, fullPage: true });
    await page.click('[data-act="bs-save"]');
    const goodEntry = (await stored('vc.beschwerden')).findLast((c) => c.kind === 'gut');
    assert.equal(goodEntry.level, 0);
    assert.deepEqual(goodEntry.around, ['ausgeschlafen']);
    assert.match(await main.innerText(), /Was geholfen haben könnte/);
    assert.match(await main.innerText(), /Schlaf davor/);
    assert.ok(!/Bewegung am Vortag/.test(await main.innerText()), 'gewöhnliche Schritte erklären nichts');
    assert.ok(!/Min\.\./.test(await main.innerText()));
    assert.equal(await page.locator('.bs-warn').count(), 0);
    await fits('Rückblick guter Tag');
    await page.screenshot({ path: `${out}/beschwerden-guter-rueckblick-${name}.png`, fullPage: true });
    await page.click('[data-act="bs-close"]');
    const count = (await stored('vc.beschwerden')).length;
    await page.click('.bs-pick [data-kind="gut"]');
    await page.locator('[data-act="bs-on"]').nth(1).click();
    await page.click('[data-act="bs-save"]');
    assert.equal((await stored('vc.beschwerden')).length, count, 'derselbe gute Tag zählt nur einmal');
    await page.click('[data-act="bs-close"]');
    await page.uncheck('[data-bs-toggle="good"]');
    assert.equal(await page.locator('.bs-goodcard, .bs-good, .bs-cal .fine').count(), 0, 'gute Tage sind ausblendbar');
    assert.equal((await stored('vc.beschwerden')).length, count, 'Ausblenden löscht nichts');
    await page.check('[data-bs-toggle="good"]');
    await page.locator('.bs-goodcard').waitFor();

    await page.click('[data-act="bs-kinds"]');
    await page.click('[data-kind="brust"]');
    assert.match(await page.locator('.bs-draft .bs-warn').innerText(), /112/, 'Brustschmerzen zeigen zuerst den Warnhinweis');
    assert.equal(await page.locator('a[href^="tel:"]').count(), 0, 'kein Anrufknopf');
    await page.click('[data-act="bs-cancel"]');

    await page.click('.bs-pick [data-kind="blaehung"]');
    await page.click('[data-act="bs-level"][data-v="3"]');
    await page.click('[data-act="bs-save"]');
    await page.locator('.bs-day').first().waitFor();
    assert.equal(await page.locator('.bs-day').count(), 3, 'Heute, gestern, vorgestern');
    assert.deepEqual((await page.locator('.bs-day h2').allInnerTexts()), ['Heute', 'Gestern', 'Vorgestern']);
    await fits('Rückblick');
    await page.screenshot({ path: `${out}/beschwerden-rueckblick-${name}.png`, fullPage: true });

    await page.locator('.bs-day').nth(1).locator('[data-slot="lunch"]').click();
    await page.fill('#bs-food', 'Pizza Margherita');
    await page.click('.bs-add button[type="submit"]');
    const added = (await stored('vc.nutrition')).at(-1);
    assert.equal(added.name, 'Pizza Margherita');
    assert.equal(new Date(added.time).getHours(), 12);
    await page.locator('.bs-food', { hasText: 'Pizza Margherita' }).locator('> button').click();
    await page.click('.bs-edit [data-key="milk"]');
    assert.ok(!(await stored('vc.nutrition')).at(-1).triggers.includes('milk'), 'Auslöser lässt sich abwählen');
    await fits('Korrigieren');
    await page.click('[data-act="bs-close"]');

    await page.locator('[data-act="bs-test"][data-trigger="milk"]').first().click();
    assert.match(await page.locator('.bs-test').innerText(), /startet morgen/);
    await page.fill('#bs-custom', 'Augen jucken');
    await page.locator('[data-form="bs-custom"] button').click();
    await page.click('[data-act="bs-save"]');
    assert.equal((await stored('vc.beschwerden')).at(-1).kind, 'eigen:augen jucken');
    await page.click('[data-act="bs-close"]');

    await page.uncheck('[data-bs-toggle="onFood"]');
    await page.locator('#tabs [data-view="ernaehrung"]').click();
    assert.equal(await page.locator('.bs-row').count(), 0, 'Zeile auf der Essen-Seite ist abschaltbar');
    await page.locator('.profile-avatar').click();
    await page.click('[data-act="pf-switch"][data-id="test-guest"]');
    await page.goto(`${url}#beschwerden`);
    await page.locator('.bs-pick').waitFor();
    assert.match(await main.innerText(), /So findest du deine Auslöser/, 'Andere Person sieht keine fremden Beschwerden');
    await ctx.close();
  }
  assert.deepEqual(errors, []);
  console.log('Beschwerden: Eintragen, Rückblick, Nachtragen, Korrigieren, Weglass-Test, gute Tage, Notruf-Hinweis und Profiltrennung bestanden.');
} finally {
  await browser.close();
  await new Promise((r) => server.close(r));
}
