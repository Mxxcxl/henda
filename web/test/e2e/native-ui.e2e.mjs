// App-Oberfläche, Wochenplan, Profiltrennung und Foto-Bestätigung. Ausschließlich synthetische Daten.
import { createRequire } from 'node:module';
import assert from 'node:assert/strict';
import { fileURLToPath } from 'node:url';
import { serve, fakeDrive, context, PHONE, DESKTOP } from './harness.mjs';
const require = createRequire(import.meta.url), { chromium, webkit } = require('playwright');
const out = process.argv[2] || '/tmp';
const { server, url } = await serve();
const browser = await (process.env.HENDA_BROWSER === 'webkit' ? webkit.launch() : chromium.launch({ executablePath: process.env.HENDA_CHROME || undefined }));
function seed() {
 const days = {}, key = (d) => `${d.getFullYear()}-${String(d.getMonth()+1).padStart(2,'0')}-${String(d.getDate()).padStart(2,'0')}`;
 for (let i=0; i<35; i++) { const wake = new Date(); wake.setDate(wake.getDate()-i); wake.setHours(7,30,0,0); const end = wake.getTime()/60000, start = end-465; days[key(wake)] = { sleepMin: 450, rhr: 56+i%4, hrv: 55+i%5, resp: 14, spo2: 98, steps: 8123+i, onsetMin: 1380, wakeMin: 450, sleepSegs: [[start,start+10,'w'],[start+10,start+120,'l'],[start+120,start+200,'d'],[start+200,start+285,'r'],[start+285,end,'l']] }; }
 return { 'vc.settings': { age:36, sex:'male', weightKg:80, heightCm:180, pal:1.55, geminiKey:'synthetic-ui-key' }, 'vc.profile.device':'ich', 'vc.profiles':[{id:'ich',name:'Testperson',birthday:'1990-01-01',sex:'male',heightCm:180,weightKg:80},{id:'test-guest',name:'Testprofil',birthday:'1960-01-01',sex:'female',heightCm:165,weightKg:65}], 'vc.apple.days':days };
}
const errors=[];
try {
 for (const [name,opts] of [['kleines-handy',{...PHONE,viewport:{width:320,height:740}}],['handy',PHONE],['desktop',DESKTOP]]) {
  const ctx=await context(browser,fakeDrive(),opts), page=await ctx.newPage();
  page.on('pageerror',(e)=>errors.push(`${name}: ${e.message}`));
  await page.addInitScript((data)=>{if(localStorage.getItem('vc.nativeSeed'))return;localStorage.setItem('vc.nativeSeed','1');for(const[k,v]of Object.entries(data))localStorage.setItem(k,JSON.stringify(v));},seed());
  const photoRequests=[];
  await ctx.route('https://generativelanguage.googleapis.com/**',r=>{photoRequests.push(r.request().postDataJSON());return r.fulfill({contentType:'application/json',body:JSON.stringify({candidates:[{content:{parts:[{text:JSON.stringify({items:[{name:'Testmahlzeit',grams:180,kcal100:200,protein100:10,carbs100:20,fat100:8,fiber100:4}]})}]}}]})});});
  for(const view of ['heute','schlaf','ernaehrung','koerper','mehr','essen']) {
   await page.goto(url+'#'+view);await page.locator('#main h1').first().waitFor();await page.waitForTimeout(250);
   assert.deepEqual(await page.locator('#tabs button').allTextContents(),['Heute','Schlaf','Essen','Körper','Mehr']);
   assert.equal(await page.evaluate(()=>document.documentElement.scrollWidth>document.documentElement.clientWidth),false,`${view}: kein Überlauf`);
   if(view==='ernaehrung')assert.equal(await page.locator('.rings3').evaluate(el=>[...el.querySelectorAll('.pring')].every(r=>r.getBoundingClientRect().right<=el.getBoundingClientRect().right+1)),true,'Alle Nährwertringe passen in die Karte');
   if(view==='heute')assert.equal(await page.locator('.home-ring-card').count(),3);
   await page.screenshot({path:`${out}/native-${view}-${name}.png`});
  }
  assert.equal(await page.locator('.week-row').count(),7);
  await page.click('[data-act="native-rhythm"]');await page.locator('#native-dialog[open]').waitFor();
  await page.click('[data-choice="two"]');assert.match(await page.locator('.rhythm-card h2').innerText(),/2 Mahlzeiten/);
  await page.click('[data-act="native-rhythm"]');await page.click('[data-choice="three"]');
  await page.click('[data-act="native-shopping"]');assert.ok(await page.locator('.shopping-items label').count()>10);await page.locator('.shopping-items input').first().check();await page.keyboard.press('Escape');
  assert.equal(await page.locator('#native-dialog').count(),0);
  const original=await page.locator('.native-meal .meal-heading').first().innerText();
  await page.locator('[data-act="native-swap"]').first().click();await page.locator('.native-swap-option').first().click();
  const swapped=await page.locator('.native-meal .meal-heading').first().innerText();assert.notEqual(swapped,original);
  await page.reload();assert.equal(await page.locator('.native-meal .meal-heading').first().innerText(),swapped);
  await page.locator('[data-act="native-eaten"]').first().click();assert.ok(await page.locator('[data-act="native-eaten"]').first().isDisabled());
  assert.equal(await page.evaluate(()=>JSON.parse(localStorage.getItem('vc.nutrition')).length),1);
  await page.locator('#tabs [data-view="ernaehrung"]').click();
  await page.click('[data-act="native-photo"]');
  await page.setInputFiles('#native-food-photo',fileURLToPath(new URL('../../photos/dish-ofenlachs-brokkoli.jpg',import.meta.url)));
  await page.locator('.photo-picker img').waitFor();assert.equal(photoRequests.length,0,'Kein Foto-Upload vor dem Bestätigen');
  await page.click('[data-act="native-photo-analyze"]');await page.locator('[data-photo-grams]').waitFor();
  assert.equal(photoRequests.length,1);assert.ok(photoRequests[0].contents[0].parts.some(p=>p.inlineData));assert.ok(!JSON.stringify(photoRequests[0]).includes('Testperson'));
  await page.fill('[data-photo-grams]','250');await page.locator('[data-photo-grams]').dispatchEvent('change');await page.click('[data-act="native-photo-add"]');
  const entry=await page.evaluate(()=>JSON.parse(localStorage.getItem('vc.nutrition')).at(-1));assert.equal(entry.grams,250);assert.equal(entry.kcal,500);
  await page.locator('.profile-avatar').click();await page.click('[data-act="pf-switch"][data-id="test-guest"]');
  assert.equal(await page.evaluate(()=>document.documentElement.scrollWidth>document.documentElement.clientWidth),false,'Profilformular bleibt im Bildschirm');
  await page.locator('#tabs [data-view="ernaehrung"]').click();assert.ok(!(await page.locator('#main').innerText()).includes('Testmahlzeit'));
  await page.locator('button[data-view="essen"]').click();assert.match(await page.locator('.rhythm-card h2').innerText(),/3 Mahlzeiten/);
  assert.equal(await page.evaluate(()=>JSON.parse(localStorage.getItem('vc.mealplans'))['test-guest']),undefined);
  await page.goto(url+'#schlaf');assert.match(await page.locator('#main').innerText(),/Kein Schlaf/,'Andere Profile zeigen keine Gerätenächte');
  await ctx.close();
 }
 assert.deepEqual(errors,[]);console.log('Native Oberfläche: Handy und Desktop, fünf Tabs, Wochenplan, Tauschen, Einkauf, Eintragen, Foto-Bestätigung und Profiltrennung bestanden.');
} finally {await browser.close();await new Promise(r=>server.close(r));}
