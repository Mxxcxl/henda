// Nur synthetische App-Daten: Dateiimport am bisherigen Sicherungs-Knopf und verschlüsselter App-Abgleich.
import {createRequire} from 'node:module';import {readFileSync} from 'node:fs';import assert from 'node:assert/strict';
import {serve,context,fakeDrive,PHONE} from './harness.mjs';
const require=createRequire(import.meta.url),{chromium,webkit}=require('playwright');
const {server,url}=await serve(),browser=await(process.env.HENDA_BROWSER==='webkit'?webkit.launch():chromium.launch({executablePath:process.env.HENDA_CHROME||undefined}));
const env=readFileSync(process.env.HENDA_BRIDGE_TEST_FIXTURE||'/tmp/henda-native-bridge-fixture.json','utf8');
try{const drive=fakeDrive();drive.files.set('native',{id:'native',name:'henda-apple-health-synthetic.json',text:env,version:'1',modifiedTime:'2026-01-03T00:00:00Z'});
 const ctx=await context(browser,drive,PHONE),page=await ctx.newPage(),errors=[];page.on('pageerror',e=>errors.push(e.message));
 await page.goto(url+'#mehr');const group=page.locator('.native-settings-group').filter({has:page.locator('#sync-card')});await group.locator('summary').first().click();await page.click('[data-act="sync-signin"]');await page.locator('#sync-pw-unlock').waitFor();await page.fill('#sync-pw-unlock','henda-testpasswort');await page.click('button:has-text("Entsperren")');
 await page.waitForFunction(()=>JSON.parse(localStorage.getItem('vc.profiledays')||'{}')['synthetic-health']?.length===1);
 await page.locator('.profile-avatar').click();await page.click('#native-dialog [data-act="pf-switch"][data-id="synthetic-health"]');await page.locator('#tabs [data-view="heute"]').click();assert.match(await page.locator('#main').innerText(),/Synthetisches Testprofil/);assert.equal(await page.locator('.home-ring-card').count(),0,'Andere Personen haben die Profil-Startseite der App');
 await page.locator('#tabs [data-view="schlaf"]').click();assert.match(await page.locator('#main').innerText(),/7 Std. 50 Min./);await page.locator('button[data-view="schlafdetail"]').click();await page.locator('[data-chart^="hr-"]').waitFor();
 await page.goto(url+'#heart');await page.locator('[data-chart="native-heart"]').waitFor();
 await page.locator('#tabs [data-view="mehr"]').click();await page.locator('.profile-avatar').click();await page.click('#native-dialog [data-act="pf-switch"][data-id="ich"]');await page.goto(url+'#schlaf');assert.match(await page.locator('#main').innerText(),/Kein Schlaf/);
 await page.goto(url+'#mehr');await page.locator('.native-settings-group > summary').filter({hasText:/^Daten/}).click();
 const payload={format:'henda-profil',version:1,profile:{id:'test-file',name:'Synthetischer Dateitest'},labs:[],days:[{date:'2026-02-02',restingHR:61,steps:444,hrSamples:[],workouts:[],sleepSessions:[{id:'file-night',start:'2026-02-01T22:00:00Z',end:'2026-02-02T06:00:00Z',minutesAsleep:465,stages:[],isMainSleep:true}]}]};
 await page.setInputFiles('[data-import="backup"]',{name:'synthetisches-profil.json',mimeType:'application/json',buffer:Buffer.from(JSON.stringify(payload))});await page.locator('input[data-pf="name"]').waitFor();assert.equal(await page.locator('input[data-pf="name"]').inputValue(),'Synthetischer Dateitest');assert.equal(await page.evaluate(()=>JSON.parse(localStorage.getItem('vc.profiledays'))['test-file'].length),1);
 await page.locator('#tabs [data-view="schlaf"]').click();assert.match(await page.locator('#main').innerText(),/7 Std. 45 Min./);
 assert.deepEqual(errors,[]);await ctx.close();console.log('App → verschlüsselter Drive → Web, Schlafdetails, Puls, Profiltrennung und Profil-Datei über Sicherung einlesen: bestanden.');
}finally{await browser.close();await new Promise(r=>server.close(r));}
