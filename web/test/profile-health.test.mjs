import {test} from 'node:test';
import assert from 'node:assert/strict';
import * as P from '../js/profiles.js';
import * as Y from '../js/sync.js';
import {syncOnce} from '../js/drive.js';
import {applyNativeHealth} from '../js/native-health.js';
import {webDays,heartSamples} from '../js/profile-days.js';
class Storage {m=new Map();getItem(k){return this.m.get(k)??null}setItem(k,v){this.m.set(k,String(v))}removeItem(k){this.m.delete(k)}key(i){return [...this.m.keys()][i]}get length(){return this.m.size}}
const day=(patch={})=>({date:'2026-01-02',source:'apple',syncedAt:'2026-01-03T10:00:00Z',steps:4321,restingHR:59,hrvRmssd:42,hrvIsSDNN:true,respiratoryRate:14,spo2Avg:98,bodyTemp:36.4,walkingHR:85,hrRecovery1Min:25,afibBurden:0,breathingDisturbances:2,ecgs:[{id:'test-ecg',classification:'sinusRhythm'}],heartEvents:[{type:'test-event'}],night:{hrv:[{t:'2026-01-02T03:00:00Z',value:42}]},hrSamples:[{t:'2026-01-02T02:00:00Z',bpm:58}],workouts:[{id:'test-training',name:'Testlauf'}],sleepSessions:[{id:'test-night',start:'2026-01-01T22:00:00Z',end:'2026-01-02T06:00:00Z',minutesAsleep:470,minutesAwake:10,isMainSleep:true,stages:[{stage:'awake',start:'2026-01-01T22:00:00Z',end:'2026-01-01T22:10:00Z'},{stage:'deep',start:'2026-01-01T22:10:00Z',end:'2026-01-02T06:00:00Z'}]}],...patch});
const file=()=>({format:'henda-profil',version:1,profile:{id:'test-health',name:'Synthetisches Testprofil'},labs:[],days:[day()]});
test('App-Profil: alle Tagesfelder verlustfrei, Nächte und SDNN korrekt, kein Vermischen',()=>{
 const s=new Storage();P.profiles(s);P.importBundle(s,P.parseBundle(file()));
 assert.deepEqual(P.daysOf(s,'test-health'),[day()]);assert.deepEqual(P.daysOf(s,'ich'),[]);
 const d=P.dayValuesOf(s,'test-health')['2026-01-02'];assert.equal(d.hrvSdnn,42);assert.equal(d.hrv,undefined);assert.equal(d.sleepMin,470);assert.equal(d.deepMin,470);assert.equal(d.rhr,59);assert.equal(d.ecgs[0].id,'test-ecg');
 const round=P.parseBundle(P.makeBundle(P.profiles(s).find(p=>p.id==='test-health'),[],{days:P.daysOf(s,'test-health')}));assert.deepEqual(round.days,[day()]);
 assert.equal(heartSamples([day()],'2026-01-02')[0].t,Date.parse('2026-01-02T02:00:00Z'));
 assert.equal(P.importBundle(s,P.parseBundle(file())).dayAdded,0);
 P.importBundle(s,P.parseBundle({...file(),days:[day({syncedAt:'2026-01-01T00:00:00Z',steps:10})]}));assert.equal(P.daysOf(s,'test-health')[0].steps,4321);
 P.removeProfile(s,'test-health');assert.deepEqual(P.daysOf(s,'test-health'),[]);
});
test('Native Health: Zeitstände und Profilidentität; exakt übertragene App-Ergebnisse',()=>{
 const s=new Storage(),bundle={...file(),webMetrics:{'2026-01-02':{recovery:81,strain:8.2,sleepPerformance:97,sleepScore:90}}};
 const doc={schema:1,collections:{'apple.health':{'test-health':{v:{bundle},t:{bundle:100}}}}};
 assert.ok(applyNativeHealth(s,doc).includes('profiledays'));assert.equal(P.dayValuesOf(s,'test-health')['2026-01-02'].webMetrics.sleepScore,90);assert.deepEqual(applyNativeHealth(s,doc),[]);
 assert.throws(()=>applyNativeHealth(s,{collections:{'apple.health':{wrong:{v:{bundle},t:{bundle:200}}}}}),/passen nicht/);
});
test('Drive übernimmt verschlüsselten App-Snapshot und synchronisiert ihn auf ein zweites Web-Gerät',async()=>{
 const key=await Y.deriveKey('synthetic-password'),s=new Storage(),remote=new Map();
 const envelope=await Y.makeEnvelope({schema:1,collections:{'apple.health':{'test-health':{v:{bundle:file()},t:{bundle:100}}}}},{key});
 remote.set('native',{id:'native',name:'henda-apple-health-synthetic.json',version:'1',modifiedTime:'2026-01-01',text:JSON.stringify(envelope)});
 const drive={list:async()=>[...remote.values()],download:async id=>remote.get(id).text,meta:async id=>remote.get(id),create:async(name,text)=>{const entry={id:name,name,text,version:'1',modifiedTime:'2026-01-02'};remote.set(name,entry);return entry},update:async(id,text)=>{remote.get(id).text=text},remove:async id=>remote.delete(id)};
 await assert.rejects(syncOnce({storage:s,drive,state:{device:'test',index:null,key:null}}),Y.NeedsPassword);assert.deepEqual(P.daysOf(s,'test-health'),[]);
 const r=await syncOnce({storage:s,drive,state:{device:'test',index:null,key},now:1000});assert.ok(r.changed.includes('profiledays'));assert.equal(P.daysOf(s,'test-health').length,1);assert.equal(JSON.parse(remote.get('henda-sync.json').text).encrypted,true);
 const other=new Storage();await syncOnce({storage:other,drive,state:{device:'test-two',index:null,key},now:2000});assert.equal(P.daysOf(other,'test-health').length,1);
});
test('Geräteprofil-Zuordnung nur bewusst für iPhone-Besitzer; weitere Personen bleiben getrennt',async()=>{
 const {associateDevice}=await import('../js/native-health.js'),s=new Storage();P.profiles(s);
 const doc={schema:1,collections:{'apple.health':{'test-health':{v:{bundle:file(),isDeviceProfile:true},t:{bundle:100,isDeviceProfile:100}}}}};applyNativeHealth(s,doc);
 P.importBundle(s,P.parseBundle({format:'henda-profil',version:1,profile:{id:'test-other',name:'Andere Testperson'},labs:[],days:[day({steps:111})]}));
 assert.throws(()=>associateDevice(s,'test-other'),/Geräteprofil/);associateDevice(s,'test-health');assert.equal(P.activeId(s),'ich');assert.equal(P.daysOf(s,'ich')[0].steps,4321);assert.equal(P.daysOf(s,'test-other')[0].steps,111);
 const fresh=structuredClone(doc);fresh.collections['apple.health']['test-health'].t.bundle=200;fresh.collections['apple.health']['test-health'].v.bundle.days=[day({steps:5432})];applyNativeHealth(s,fresh);assert.equal(P.daysOf(s,'ich')[0].steps,5432);assert.ok(!P.profiles(s).some(p=>p.id==='test-health'));
});
