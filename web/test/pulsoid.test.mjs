// Pulsoid-Brücke: Nachrichten und Token mit synthetischen Werten prüfen.
import test from 'node:test';
import assert from 'node:assert/strict';
import { parsePulsoidMessage, cleanToken, lacksHeartRateScope, authorizeUrl, parseRedirect, redirectFor, PULSOID_CLIENT_ID } from '../js/pulsoid.js';

test('Pulsoid-Nachricht: gültiger Puls', () => {
  const m = parsePulsoidMessage(JSON.stringify({ measured_at: 1609459200000, data: { heart_rate: 76 } }));
  assert.deepEqual(m, { bpm: 76, t: 1609459200000 });
});

test('Pulsoid-Nachricht: kaputt, leer oder unplausibel → null', () => {
  assert.equal(parsePulsoidMessage('kein json'), null);
  assert.equal(parsePulsoidMessage('{}'), null);
  assert.equal(parsePulsoidMessage(JSON.stringify({ data: { heart_rate: 'x' } })), null);
  assert.equal(parsePulsoidMessage(JSON.stringify({ data: { heart_rate: 0 } })), null);
  assert.equal(parsePulsoidMessage(JSON.stringify({ data: { heart_rate: 400 } })), null);
});

test('Pulsoid-Nachricht: ohne Zeitstempel → Jetzt', () => {
  const before = Date.now();
  const m = parsePulsoidMessage({ data: { heart_rate: 60 } });
  assert.equal(m.bpm, 60);
  assert.ok(m.t >= before);
});

test('Pulsoid-Token: Leerzeichen, „Bearer“ und kopierte URL', () => {
  assert.equal(cleanToken('  abc-123  '), 'abc-123');
  assert.equal(cleanToken('Bearer abc-123'), 'abc-123');
  assert.equal(cleanToken('wss://dev.pulsoid.net/api/v1/data/real_time?access_token=8c4da8e6-1234-4c1d-9e1a-0123456789ab'), '8c4da8e6-1234-4c1d-9e1a-0123456789ab');
  assert.equal(cleanToken(''), '');
});

test('Pulsoid-Berechtigung: nur ablehnen, wenn sie ausdrücklich fehlt', () => {
  assert.equal(lacksHeartRateScope({ scopes: ['data:heart_rate:read'] }), false);
  assert.equal(lacksHeartRateScope({ scopes: ['profile:read'] }), true);
  assert.equal(lacksHeartRateScope({}), false);
  assert.equal(lacksHeartRateScope({ scopes: [] }), false);
  assert.equal(lacksHeartRateScope(null), false);
});

test('Pulsoid-Anmeldung: Adresse enthält Client-ID, Weiterleitung, Scope und state', () => {
  const url = new URL(authorizeUrl({ redirectUri: 'https://beispiel.test/henda/', state: 'abc' }));
  assert.equal(url.origin + url.pathname, 'https://pulsoid.net/oauth2/authorize');
  assert.equal(url.searchParams.get('response_type'), 'token');
  assert.equal(url.searchParams.get('client_id'), PULSOID_CLIENT_ID);
  assert.equal(url.searchParams.get('redirect_uri'), 'https://beispiel.test/henda/');
  assert.equal(url.searchParams.get('scope'), 'data:heart_rate:read');
  assert.equal(url.searchParams.get('state'), 'abc');
});

test('Pulsoid-Antwort: Token aus dem Fragment, Fehler, fremde Fragmente', () => {
  const ok = parseRedirect('#access_token=8c4da8e6-1234&token_type=bearer&expires_in=3600&scope=data%3Aheart_rate%3Aread&state=xyz');
  assert.deepEqual(ok, { token: '8c4da8e6-1234', state: 'xyz', expiresIn: 3600, scope: 'data:heart_rate:read' });
  assert.deepEqual(parseRedirect('', '?error=access_denied&state=s1'), { error: 'access_denied', state: 's1' });
  assert.equal(parseRedirect('#live', ''), null);
  assert.equal(parseRedirect('', ''), null);
  assert.equal(parseRedirect('#access_token=&state=x'), null);
  assert.equal(redirectFor({ origin: 'https://mxxcxl.github.io', pathname: '/henda/' }), 'https://mxxcxl.github.io/henda/');
});
