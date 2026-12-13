// Apple-Health-Kurzbefehl: Parser mit synthetischen Werten prüfen.
import test from 'node:test';
import assert from 'node:assert/strict';
import { parseAppleText, parseWhen, parseNumber, sleepStage, textFromHash, mergeAppleDays } from '../js/apple.js';
import { mergeDays, readinessFor } from '../js/insights.js';
import { authorizeUrl, tokenFromRedirect } from '../js/pulsoid.js';

test('Datum: ISO und deutsch', () => {
  assert.equal(parseWhen('2026-12-13T07:12:00+01:00'), Date.parse('2026-12-13T07:12:00+01:00'));
  assert.equal(parseWhen('13.12.2026, 07:12'), new Date(2026, 11, 13, 7, 12).getTime());
  assert.equal(parseWhen('13.12.26 um 07:12'), new Date(2026, 11, 13, 7, 12).getTime());
  assert.equal(parseWhen('13. Dez. 2026 um 23:05'), new Date(2026, 11, 13, 23, 5).getTime());
  assert.equal(parseWhen('kein Datum'), null);
});

test('Zahl: Komma, Einheit, Prozent', () => {
  assert.equal(parseNumber('54 Schläge/Min.'), 54);
  assert.equal(parseNumber('42,7 ms'), 42.7);
  assert.equal(parseNumber('x'), null);
});

test('Schlafphasen deutsch und englisch', () => {
  assert.equal(sleepStage('Kern'), 'core');
  assert.equal(sleepStage('Tief'), 'deep');
  assert.equal(sleepStage('REM'), 'rem');
  assert.equal(sleepStage('Wach'), 'awake');
  assert.equal(sleepStage('Im Bett'), 'inbed');
  assert.equal(sleepStage('Asleep'), 'asleep');
});

test('Kurzbefehl-Text → Tage, Schritte ohne Doppelzählung, Schlaf je Nacht', () => {
  const t = (h, m, d = 13) => `2026-12-${d}T${String(h).padStart(2, '0')}:${String(m).padStart(2, '0')}:00`;
  const text = [
    `Ruhepuls;${t(7, 0)};54`,
    `hrv;${t(3, 0)};40`,
    `hrv;${t(5, 0)};50`,
    `steps;${t(9, 0)};3000;${t(10, 0)};iPhone`,
    `steps;${t(9, 0)};2800;${t(10, 0)};Apple Watch`,
    `steps;${t(12, 0)};1000;${t(13, 0)};iPhone`,
    `sleep;${t(23, 0, 12)};Kern;${t(2, 0)};Apple Watch`,
    `sleep;${t(2, 0)};Tief;${t(3, 0)};Apple Watch`,
    `sleep;${t(3, 0)};Wach;${t(3, 10)};Apple Watch`,
    `sleep;${t(3, 10)};REM;${t(6, 30)};Apple Watch`,
    `sleep;${t(22, 30, 12)};Im Bett;${t(7, 0)};iPhone`,
    `spo2;${t(4, 0)};0,97`,
    `hr;${t(8, 0)};60`,
    `hr;${t(8, 0)};70`,
    `Müll ohne Datum`,
  ].join('\n');
  const r = parseAppleText(text);
  const d = r.days['2026-12-13'];
  assert.equal(d.rhr, 54);
  assert.equal(d.hrvSdnn, 45);
  assert.equal(d.hrv, undefined, 'SDNN darf nicht im RMSSD-Feld landen');
  assert.equal(d.steps, 4000, 'iPhone-Summe (größte Quelle), nicht iPhone + Uhr');
  assert.equal(d.sleepMin, 7 * 60 + 20);
  assert.equal(d.deepMin, 60);
  assert.equal(d.remMin, 200);
  assert.equal(d.onsetMin, 23 * 60);
  assert.equal(d.wakeMin, 6 * 60 + 30);
  assert.equal(d.spo2, 97);
  assert.equal(r.minutes['2026-12-13'][0][1], 65);
  assert.equal(r.skipped, 1);
});

test('SDNN-Fallback in der Bereitschaft, RMSSD bleibt bevorzugt', () => {
  const apple = {};
  for (let i = 1; i <= 8; i++) apple[`2026-12-0${i}`] = { hrvSdnn: 50, rhr: 55, sleepMin: 470 };
  apple['2026-12-09'] = { hrvSdnn: 30, rhr: 60, sleepMin: 470 };
  const days = mergeDays({}, {}, apple);
  const r = readinessFor(days, '2026-12-09');
  const hrvPart = r.parts.find((p) => p.key === 'hrv');
  assert.equal(hrvPart.label, 'HRV (SDNN)');
  assert.ok(r.score < 50);
  const both = mergeDays({ '2026-12-09': { hrv: 70 } }, {}, { '2026-12-09': { hrvSdnn: 30, rhr: 50 } });
  assert.equal(both['2026-12-09'].hrv, 70);
  assert.equal(both['2026-12-09'].rhr, 50);
});

test('Adresse: #apple= URL-kodiert und base64', () => {
  assert.equal(textFromHash('#apple=rhr%3B2026-12-13%3B54'), 'rhr;2026-12-13;54');
  const b64 = btoa('rhr;2026-12-13;54').replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
  assert.equal(textFromHash(`#apple=b64:${b64}`), 'rhr;2026-12-13;54');
  assert.equal(textFromHash('#live'), null);
  assert.deepEqual(mergeAppleDays({ a: { x: 1, y: 2 } }, { a: { y: 3 } }), { a: { x: 1, y: 3 } });
});

test('Pulsoid-Anmeldung: Adresse und Rücksprung', () => {
  const u = new URL(authorizeUrl('cid', 'https://mxxcxl.github.io/henda/', 'abc'));
  assert.equal(u.origin + u.pathname, 'https://pulsoid.net/oauth2/authorize');
  assert.equal(u.searchParams.get('response_type'), 'token');
  assert.equal(u.searchParams.get('scope'), 'data:heart_rate:read');
  assert.equal(u.searchParams.get('redirect_uri'), 'https://mxxcxl.github.io/henda/');
  assert.deepEqual(tokenFromRedirect('#token_type=bearer&access_token=8c4d-12&expires_in=100&state=abc'), { token: '8c4d-12', state: 'abc', expiresIn: 100 });
  // Schreibweise aus der Pulsoid-Doku („#token=token_type=…“)
  assert.equal(tokenFromRedirect('#token=token_type=bearer&access_token=xyz&state=s').token, 'xyz');
  assert.deepEqual(tokenFromRedirect('#error=access_denied&state=s'), { error: 'access_denied' });
  assert.equal(tokenFromRedirect('#live'), null);
});
