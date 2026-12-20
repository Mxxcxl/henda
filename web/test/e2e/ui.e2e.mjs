// Playwright: Profile, Laborverlauf, Marker-Diagramm (Fadenkreuz, Zoom) mit synthetischen Daten.
// Start: node web/test/e2e/ui.e2e.mjs [ausgabeordner]
import { createRequire } from 'node:module';
import assert from 'node:assert/strict';
import { writeFile, mkdtemp } from 'node:fs/promises';
import { join } from 'node:path';
import { tmpdir } from 'node:os';
import { serve, fakeDrive, context, PHONE, DESKTOP } from './harness.mjs';

const require = createRequire(import.meta.url);
const { chromium } = require('playwright');
const out = process.argv[2] || '/tmp';

// Synthetischer Laborverlauf (frei erfunden, keine echte Person)
function syntheticCSV() {
  const rows = ['id,datum,key,name,gruppe,wert,anzeige,einheit,ref_min,ref_max,referenz,bewertung,labor,hinweis'];
  const markers = [
    ['hba1c', 'HbA1c', 'Zucker', '%', 4, 5.6, (i) => 5.3 + i * 0.06 - (i > 9 ? (i - 9) * 0.1 : 0)],
    ['glukose', 'Glukose nüchtern', 'Zucker', 'mg/dl', 70, 100, (i) => 92 + i * 1.6 - (i > 9 ? (i - 9) * 3 : 0)],
    ['ldl', 'LDL-Cholesterin', 'Fette', 'mg/dl', null, 115, (i) => 150 - i * 3],
    ['hdl', 'HDL-Cholesterin', 'Fette', 'mg/dl', 40, null, (i) => 44 + (i % 3)],
    ['gpt', 'GPT (ALT)', 'Leber', 'U/l', null, 50, (i) => 38 + (i % 4) * 4],
    ['krea', 'Kreatinin', 'Niere', 'mg/dl', 0.7, 1.2, (i) => 1.0 + i * 0.012],
    ['hb', 'Hämoglobin', 'Blutbild', 'g/dl', 13.5, 17.5, (i) => 14.6 - (i % 2) * 0.3],
  ];
  let id = 1;
  for (let i = 0; i < 13; i++) {
    const date = `${2014 + i}-0${(i % 9) + 1}-1${i % 9}`;
    const lab = i < 6 ? 'Testlabor Nord' : 'Testlabor Süd';
    for (const [key, name, group, unit, lo, hi, f] of markers) {
      if (key === 'gpt' && i % 2) continue;
      const v = Math.round(f(i) * 100) / 100;
      rows.push([id++, date, key, name, group, String(v).replace('.', ','), '', unit, lo ?? '', hi ?? '', lo !== null && hi !== null ? `${lo}–${hi}` : hi !== null ? `< ${hi}` : `> ${lo}`, '', lab, ''].map((x) => (String(x).includes(',') ? `"${x}"` : x)).join(','));
    }
  }
  return rows.join('\n');
}

const { server, url } = await serve();
const browser = await chromium.launch();
const drive = fakeDrive();
const errors = [];
const dir = await mkdtemp(join(tmpdir(), 'henda-e2e-'));
const csvPath = join(dir, 'synthetisch.csv');
await writeFile(csvPath, syntheticCSV());
try {
  for (const [name, opts] of [['handy', PHONE], ['desktop', DESKTOP]]) {
    const ctx = await context(browser, drive, opts);
    const page = await ctx.newPage();
    page.on('pageerror', (e) => errors.push(`${name}: ${e.message}`));
    await page.goto(`${url}#profil`);
    await page.click('[data-act="pf-add"][data-name="Vater"]');
    await page.fill('[data-pf="name"]', 'Testvater');
    await page.locator('[data-pf="name"]').blur();
    await page.fill('[data-pf="birthday"]', '1958-04-02');
    await page.locator('[data-pf="birthday"]').dispatchEvent('change');
    await page.setInputFiles('input[data-import="labcsv"]', csvPath);
    await page.waitForSelector('text=/Marker, 13 Tage/');
    const msg = await page.locator('text=/Marker, 13 Tage/').textContent();
    assert.match(msg, /\d+ Werte \(\d+ Marker, 13 Tage\) für Testvater/);
    if (name === 'handy') await page.screenshot({ path: `${out}/profil-${name}.png`, fullPage: false });
    await page.click('[data-act="go"][data-view="labor"]');
    await page.waitForSelector('text=Überblick');
    await page.waitForTimeout(400);
    await page.screenshot({ path: `${out}/labor-${name}.png`, fullPage: name === 'desktop' });
    await page.click('[data-act="lab-open"][data-key="hba1c"]');
    await page.waitForSelector('.ichart svg');
    const box = await page.locator('.ichart svg').boundingBox();
    // Ziehen über das Diagramm: Fadenkreuz zeigt Wert, Datum, Labor
    await page.mouse.move(box.x + box.width * 0.3, box.y + box.height / 2);
    await page.mouse.down();
    await page.mouse.move(box.x + box.width * 0.55, box.y + box.height / 2, { steps: 5 });
    const read = await page.locator('.ichart-read').innerText();
    assert.match(read, /%.*\d{2}\.\d{2}\.\d{4}.*Testlabor/s, `Anzeige beim Ziehen: ${read}`);
    await page.mouse.up();
    await page.click('[data-zoom="in"]');
    await page.waitForTimeout(300);
    await page.screenshot({ path: `${out}/marker-${name}.png`, fullPage: name === 'desktop' });
    await ctx.close();
  }
  assert.deepEqual(errors, []);
  console.log('UI-E2E bestanden.');
} finally {
  await browser.close();
  server.close();
}
