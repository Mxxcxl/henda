// Nur öffentliche Rezept-/Bilddaten; keine Profile, keine Netzabfragen.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFile, readdir } from 'node:fs/promises';
import { RECIPES } from '../js/meals.js';
import { MEAL_PHOTOS } from '../js/meal-photos.js';

const photosURL = new URL('../photos/', import.meta.url);

test('Jedes Gericht hat feste, lokal verfügbare Fotos und vollständige Nachweise', async () => {
  const catalog = JSON.parse(await readFile(new URL('catalog.json', photosURL), 'utf8'));
  assert.deepEqual(MEAL_PHOTOS, catalog, 'Web und App müssen dieselben Fotos verwenden');
  assert.deepEqual(Object.keys(catalog).sort(), RECIPES.map((r) => r.id).sort(), 'Neue Rezepte brauchen ein echtes Foto');
  const files = [];
  for (const recipe of RECIPES) {
    assert.ok(catalog[recipe.id].length >= 1, recipe.id);
    for (const photo of catalog[recipe.id]) {
      assert.match(photo.file, /^dish-[a-z0-9-]+\.jpg$/);
      assert.ok(photo.author && photo.caption && photo.changes, recipe.id);
      assert.match(photo.source, /^https:\/\/(commons\.wikimedia\.org|www\.flickr\.com|wordpress\.org)\//);
      assert.match(photo.license, /^(CC BY|CC0|Public domain)/);
      assert.match(photo.licenseURL, /^https:\/\/(creativecommons\.org|commons\.wikimedia\.org)\//);
      const image = await readFile(new URL(photo.file, photosURL));
      assert.equal(image.readUInt16BE(0), 0xffd8, `${photo.file}: echtes JPEG statt Platzhalter/HTML`);
      assert.ok(image.length > 2000, photo.file);
      files.push(photo.file);
    }
  }
  assert.deepEqual((await readdir(photosURL)).filter((f) => f.endsWith('.jpg')).sort(), files.sort());
});

test('Fotos werden im Web offline gespeichert und in die App sowie Veröffentlichung aufgenommen', async () => {
  const sw = await readFile(new URL('../sw.js', import.meta.url), 'utf8');
  assert.ok(sw.includes("fetch('./photos/catalog.json')") && sw.includes('cache.addAll([...FILES, ...images])'));
  const project = await readFile(new URL('../../project.yml', import.meta.url), 'utf8');
  assert.match(project, /path: web\/photos\s+type: folder\s+buildPhase: resources/);
  const deploy = await readFile(new URL('../../.github/workflows/web.yml', import.meta.url), 'utf8');
  assert.match(deploy, /web\/photos "\$site\/"/);
  const installer = await readFile(new URL('../../Tools/iphone.sh', import.meta.url), 'utf8');
  assert.match(installer, /rsync[^\n]*web\/photos\/ "\$SOURCE_DIR\/web\/photos\/"/);
});
