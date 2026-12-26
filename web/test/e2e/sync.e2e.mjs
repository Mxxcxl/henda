// Playwright: zwei Geräte gleichen über ein gemocktes Google Drive ab (verschlüsselt).
// Start: node web/test/e2e/sync.e2e.mjs [ausgabeordner]
import { createRequire } from 'node:module';
import assert from 'node:assert/strict';
import { serve, fakeDrive, context, PHONE, DESKTOP } from './harness.mjs';

const require = createRequire(import.meta.url);
const { chromium } = require('playwright');
const out = process.argv[2] || '/tmp';

const { server, url } = await serve();
const browser = await chromium.launch();
const drive = fakeDrive();
const errors = [];
async function openSync(page) {
  const group = page.locator('.native-settings-group').filter({ has: page.locator('#sync-card') });
  if (await group.getAttribute('open') === null) await group.locator('summary').first().click();
}
try {
  // Gerät A (Handy): synthetische Daten, verbinden, verschlüsseln
  const a = await context(browser, drive, PHONE);
  const pa = await a.newPage();
  pa.on('pageerror', (e) => errors.push(`A: ${e.message}`));
  await pa.addInitScript(() => {
    if (localStorage.getItem('vc.seeded')) return;
    localStorage.setItem('vc.seeded', '1');
    localStorage.setItem('vc.settings', JSON.stringify({ age: 44, sex: 'male', geminiKey: 'AIza-SYNTHETISCH-NIE-SYNCEN' }));
    localStorage.setItem('vc.notes', JSON.stringify('Synthetische Notiz A'));
  });
  await pa.goto(`${url}#mehr`);
  await openSync(pa);
  await pa.click('[data-act="sync-signin"]');
  await pa.waitForSelector('text=Zuletzt synchronisiert');
  const main = () => [...drive.files.values()].find((f) => f.name === 'henda-sync.json');
  assert.ok(main(), 'Sync-Datei angelegt');
  assert.ok(!main().text.includes('AIza'), 'kein Schlüssel in Drive');
  await pa.click('summary:has-text("Verschlüsselung, Backups")');
  await pa.fill('#sync-pw-1', 'synthetisches-passwort');
  await pa.fill('#sync-pw-2', 'synthetisches-passwort');
  await pa.click('button:has-text("Verschlüsselung einschalten")');
  await pa.waitForSelector('text=Ende-zu-Ende-verschlüsselt', { timeout: 20000 });
  await pa.waitForFunction(() => document.body.innerText.includes('verschlüsselt') && !document.body.innerText.includes('Synchronisiere'));
  assert.equal(JSON.parse(main().text).encrypted, true);
  assert.ok(!main().text.includes('Synthetische Notiz'));
  await pa.locator('#sync-card').scrollIntoViewIfNeeded();
  await pa.locator('#sync-card').screenshot({ path: `${out}/sync-handy-karte.png` });

  // Gerät B (Desktop): verbinden → Passwort nötig → Daten kommen an
  const b = await context(browser, drive, DESKTOP);
  const pb = await b.newPage();
  pb.on('pageerror', (e) => errors.push(`B: ${e.message}`));
  await pb.goto(`${url}#mehr`);
  await openSync(pb);
  await pb.click('[data-act="sync-signin"]');
  await pb.waitForSelector('#sync-pw-unlock');
  await pb.locator('#sync-card').screenshot({ path: `${out}/sync-desktop-passwort.png` });
  await pb.fill('#sync-pw-unlock', 'synthetisches-passwort');
  await pb.click('button:has-text("Entsperren")');
  await pb.waitForFunction(() => JSON.parse(localStorage.getItem('vc.notes') || 'null') === 'Synthetische Notiz A', null, { timeout: 20000 });
  const sb = await pb.evaluate(() => JSON.parse(localStorage.getItem('vc.settings')));
  assert.equal(sb.age, 44);
  assert.equal(sb.geminiKey ?? '', '', 'Schlüssel nicht übertragen');

  // B ändert etwas → automatischer Sync (entprellt) → A holt es beim Zurückkehren in den Tab
  await pb.evaluate(() => {
    localStorage.setItem('vc.notes', JSON.stringify('Geändert auf B'));
    window.dispatchEvent(new CustomEvent('vc-changed', { detail: 'notes' }));
  });
  await pb.waitForFunction(() => (JSON.parse(localStorage.getItem('vc.sync.meta') || '{}').reason || '') === 'Änderung', null, { timeout: 20000 });
  await pa.evaluate(() => {
    const m = JSON.parse(localStorage.getItem('vc.sync.meta'));
    m.last = 0;
    localStorage.setItem('vc.sync.meta', JSON.stringify(m));
    Object.defineProperty(document, 'visibilityState', { value: 'visible', configurable: true });
    document.dispatchEvent(new Event('visibilitychange'));
  });
  await pa.waitForFunction(() => JSON.parse(localStorage.getItem('vc.notes')) === 'Geändert auf B', null, { timeout: 20000 });

  // Sync-Status bleibt in Mehr erreichbar.
  await pa.goto(`${url}#mehr`);
  await openSync(pa);
  await pa.waitForSelector('#sync-card');
  await pa.screenshot({ path: `${out}/sync-handy-heute.png` });
  await pb.goto(`${url}#mehr`);
  await openSync(pb);
  await pb.waitForSelector('#sync-card');
  await pb.screenshot({ path: `${out}/sync-desktop-mehr.png`, fullPage: false });
  assert.deepEqual(errors, []);
  console.log('Sync-E2E bestanden. Drive-Aufrufe:', drive.log.length);
} finally {
  await browser.close();
  server.close();
}
