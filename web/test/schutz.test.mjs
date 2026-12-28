// Schutzregel (Content-Security-Policy) der Web-App: eigene Skripte, bekannte Dienste, keine Skripte in Attributen.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { readFileSync, readdirSync } from 'node:fs';

const read = (path) => readFileSync(new URL(path, import.meta.url), 'utf8');
const html = read('../index.html');
const policy = html.match(/http-equiv="Content-Security-Policy" content="([^"]+)"/)[1];
const rule = (name) => policy.split('; ').find((part) => part.startsWith(`${name} `)) ?? '';
const files = readdirSync(new URL('../js/', import.meta.url)).filter((name) => name.endsWith('.js'));

test('Die Regel steht vor allen Skripten und erlaubt nur die eigenen, unveränderten', () => {
  assert.ok(html.indexOf('Content-Security-Policy') < html.indexOf('<script'));
  const inline = [...html.matchAll(/<script>([\s\S]*?)<\/script>/g)].map((m) => `'sha256-${createHash('sha256').update(m[1]).digest('base64')}'`);
  assert.ok(inline.length > 0);
  for (const hash of inline) assert.ok(rule('script-src').includes(hash), `Inline-Skript geändert: ${hash} bei script-src eintragen`);
  assert.equal(rule('script-src').match(/'sha256-/g).length, inline.length, 'alte Prüfsumme entfernen');
  assert.ok(!/unsafe|\*/.test(rule('script-src')));
});

test('Jeder Dienst, den die App abruft, ist erlaubt', () => {
  // Adressen, die nur als Link oder Bildnachweis vorkommen, brauchen keine Freigabe.
  const links = /^https:\/\/(?:commons\.wikimedia\.org|upload\.wikimedia\.org|creativecommons\.org|pulsoid\.net|docs\.pulsoid\.net|github\.com|www\.flickr\.com|live\.staticflickr\.com|wordpress\.org|pd\.w\.org|console\.cloud\.google\.com|aistudio\.google\.com|apps\.apple\.com)$/;
  for (const name of files) {
    for (const [host] of read(`../js/${name}`).matchAll(/(?:https|wss):\/\/[a-z0-9.-]+\.[a-z]{2,}/g)) {
      if (!links.test(host)) assert.ok(rule('connect-src').includes(host), `${name}: ${host} fehlt bei connect-src`);
    }
  }
});

test('Kein Skript in HTML-Attributen', () => {
  for (const name of files) assert.doesNotMatch(read(`../js/${name}`), /<[a-z][^>]*\son[a-z]+=["'$]/i, name);
});
