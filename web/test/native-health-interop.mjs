// Eine ausschließlich synthetische CryptoKit-Datei aus dem Swift-Selbsttest in WebCrypto lesen.
import {readFileSync} from 'node:fs';
import assert from 'node:assert/strict';
import * as Y from '../js/sync.js';
import * as P from '../js/profiles.js';
import {applyNativeHealth} from '../js/native-health.js';
const env=JSON.parse(readFileSync(process.argv[2],'utf8')),key=await Y.deriveKey('henda-testpasswort',env.kdf.salt,env.kdf.iterations),doc=await Y.openEnvelope(env,key);
const m=new Map(),storage={getItem:k=>m.get(k)??null,setItem:(k,v)=>m.set(k,v),removeItem:k=>m.delete(k)};
applyNativeHealth(storage,doc);const d=P.dayValuesOf(storage,'synthetic-health')['2026-01-02'];assert.equal(d.steps,4321);assert.equal(d.hrvSdnn,42);assert.equal(d.sleepMin,470);console.log('CryptoKit → WebCrypto → Profil und Schlafdaten: bestanden.');
