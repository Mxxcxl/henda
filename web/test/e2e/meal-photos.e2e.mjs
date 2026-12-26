// node web/test/e2e/meal-photos.e2e.mjs [Screenshot-Ordner] · nur leere, lokale Testdaten.
import { createRequire } from 'node:module';
import assert from 'node:assert/strict';
import { serve } from './harness.mjs';
import { MEAL_PHOTOS } from '../../js/meal-photos.js';
const require=createRequire(import.meta.url);
const { chromium }=require('playwright');
const {server,url}=await serve();
const browser=await chromium.launch({ executablePath: process.env.HENDA_CHROME || undefined });
try {
 const context=await browser.newContext({viewport:{width:390,height:844},locale:'de-DE'});
 const page=await context.newPage();
 const errors=[];page.on('pageerror', e=>errors.push(e.message));
 await page.goto(url+'#essen');
 await page.locator('.native-meal .dish-photo').first().waitFor();
 await page.locator('.native-meal .dish-photo').last().scrollIntoViewIfNeeded();
 await page.waitForFunction(()=>[...document.querySelectorAll('.native-meal .dish-photo img')].every(i=>i.complete&&i.naturalWidth>0));
 assert.ok(await page.locator('.native-meal .dish-photo').count()>=3);
 await page.locator('[data-act="native-meal-open"]').first().click();
 await page.locator('.native-meal .dish-photo').first().scrollIntoViewIfNeeded();
 await page.screenshot({path:`${process.argv[2] || '/tmp'}/henda-essen-fotos-web.png`});
 assert.equal(await page.evaluate(()=>document.documentElement.scrollWidth>window.innerWidth),false,'Kein horizontaler Überlauf');
 await page.evaluate(async()=>{
  const registration=await navigator.serviceWorker.register('./sw.js');
  await navigator.serviceWorker.ready;
  if(!navigator.serviceWorker.controller)await new Promise(r=>navigator.serviceWorker.addEventListener('controllerchange',r,{once:true}));
 });
 await context.setOffline(true);
 await page.reload();
 await page.locator('.native-meal .dish-photo').first().waitFor();
 // Alle Fotos müssen offline tatsächlich dekodiert werden können, auch noch nie geöffnete Gerichte.
 const count=await page.evaluate(async()=>{
  const catalog=await (await fetch('./photos/catalog.json')).json();
  const files=Object.values(catalog).flat().map(x=>x.file);
  await Promise.all(files.map(file=>new Promise((resolve,reject)=>{
   const image=new Image();image.onload=()=>resolve();image.onerror=()=>reject(new Error(file));image.src='./photos/'+file;
  })));
  return files.length;
 });
 assert.equal(count, Object.values(MEAL_PHOTOS).flat().length);
 assert.deepEqual(errors,[]);
 console.log('Mobile Ansicht: Fotos geladen, aufklappbar, ohne Überlauf. Offline: alle '+count+' Fotos dekodiert.');
 await context.close();
} finally {await browser.close();await new Promise(r=>server.close(r));}
