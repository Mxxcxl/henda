// Nach einer Änderung des geprüften Fotokatalogs: node Tools/meal-photos.mjs
// Keine automatische Bildsuche: Zuordnung, echte Fotografie und Lizenz vorher prüfen.
import { readFile, writeFile } from 'node:fs/promises';
const root = new URL('../', import.meta.url);
const text = await readFile(new URL('web/photos/catalog.json', root), 'utf8');
const catalog = JSON.parse(text);
await writeFile(new URL('web/js/meal-photos.js', root), `// Aus photos/catalog.json erzeugt: node Tools/meal-photos.mjs\n// Derselbe geprüfte Fotokatalog wird mit der iPhone-App ausgeliefert.\nexport const MEAL_PHOTOS = ${JSON.stringify(catalog, null, 2)};\n`);
const lines = ['# Fotos im Essensplan', '',
  'Echte Fotos von Wikimedia Commons, Flickr und aus dem WordPress Photo Directory. Die Fotos zeigen Serviervorschläge; Zubereitung, Beilagen und Mengen können vom Rezept abweichen. Bei drei einfachen Snacks werden die beiden Zutaten als zwei separate Fotos gezeigt.', '',
  'Die Dateien werden verkleinert und als JPEG gespeichert. Die Oberfläche zeigt einen Bildausschnitt. Jedes Foto behält seine unten angegebene Lizenz; die Apache-Lizenz des Programmcodes gilt dafür nicht.', '',
  'Neue Rezepte brauchen ein geprüftes, passendes echtes Foto und vollständige Nachweise in `web/photos/catalog.json`. Anschließend `node Tools/meal-photos.mjs` ausführen. Die Tests prüfen die vollständige Abdeckung und die identische Zuordnung in Web und App.', ''];
for (const [id, photos] of Object.entries(catalog)) {
  lines.push(`## ${id}`, '');
  for (const p of photos) lines.push(`- [${p.caption}](${p.source}) · ${p.author} · [${p.license}](${p.licenseURL}) · \`web/photos/${p.file}\``);
  lines.push('');
}
await writeFile(new URL('docs/ESSENSFOTOS.md', root), lines.join('\n'));
