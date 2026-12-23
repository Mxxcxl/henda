// Erzeugt web/js/weltkarte.js aus Natural Earth (gemeinfrei, über das Paket world-atlas, 1:50 Mio.).
// Aufruf (in Tools/): npm i --no-save world-atlas@2 topojson-client topojson-simplify i18n-iso-countries && node weltkarte.mjs > ../web/js/weltkarte.js
// Für die iPhone-App: node weltkarte.mjs --swift > ../Core/Body/WorldMapData.swift
import { readFileSync } from 'node:fs';
import { feature } from 'topojson-client';
import { presimplify, simplify } from 'topojson-simplify';
import iso from 'i18n-iso-countries';

const W = 4000; // Breite der ganzen Welt in Karteneinheiten (Mercator)
const topo = JSON.parse(readFileSync(new URL('./node_modules/world-atlas/countries-50m.json', import.meta.url)));
const pre = presimplify(topo);
const simple = simplify(pre, 0.01);
const clampLat = (a) => Math.max(-57, Math.min(80, a));
const x = (lon) => Math.round(((lon + 180) / 360) * W);
const y = (lat) => Math.round(W / 2 - (W / (2 * Math.PI)) * Math.log(Math.tan(Math.PI / 4 + (clampLat(lat) * Math.PI) / 360)));
const EXTRA = { Kosovo: 'XK' };
/** Ring in Karteneinheiten; an der Datumsgrenze in zwei saubere Stücke geteilt. */
function split(ring) {
  const p = [];
  for (const [lon, lat] of ring) {
    const q = [x(lon), y(lat)];
    const l = p.at(-1);
    if (l) q[0] += Math.round((l[0] - q[0]) / W) * W;
    if (!l || l[0] !== q[0] || l[1] !== q[1]) p.push(q);
  }
  const clip = (pts, edge, keep) => pts.flatMap((b, i) => {
    const a = pts.at(i - 1);
    const cut = [edge, Math.round(a[1] + ((edge - a[0]) / (b[0] - a[0] || 1)) * (b[1] - a[1]))];
    return keep(a[0]) === keep(b[0]) ? (keep(b[0]) ? [b] : []) : keep(b[0]) ? [cut, b] : [cut];
  });
  const min = Math.min(...p.map((q) => q[0]));
  const max = Math.max(...p.map((q) => q[0]));
  if (min >= 0 && max <= W) return [p];
  const s = min < 0 ? p.map(([a, b]) => [a + W, b]) : p;
  return [clip(s, W, (v) => v <= W), clip(s, W, (v) => v >= W).map(([a, b]) => [a - W, b])];
}
const out = [];
for (const f of feature(simple, simple.objects.countries).features) {
  const code = (f.id && iso.numericToAlpha2(f.id)) || EXTRA[f.properties.name];
  if (code === 'AQ' || !f.geometry) continue;
  const polys = f.geometry.type === 'Polygon' ? [f.geometry.coordinates] : f.geometry.coordinates;
  let d = '';
  for (const rings of polys) for (const p of rings.flatMap(split)) {
    if (p.length > 1 && p[0][0] === p.at(-1)[0] && p[0][1] === p.at(-1)[1]) p.pop();
    if (p.length < 3) continue;
    const area = Math.abs(p.reduce((a, [px, py], i) => { const [nx, ny] = p[(i + 1) % p.length]; return a + px * ny - nx * py; }, 0) / 2);
    if (area < 6) continue;
    d += `M${p[0].join(' ')}l${p.slice(1).map((q, i) => `${q[0] - p[i][0]} ${q[1] - p[i][1]}`).join(' ')}z`.replace(/ -/g, '-');
  }
  if (d) out.push([code || '', d]);
}
out.sort((a, b) => (a[0] < b[0] ? -1 : 1));
const head = 'Weltkarte: vereinfachte Ländergrenzen aus Natural Earth 1:50 Mio. (gemeinfrei). Erzeugt mit Tools/weltkarte.mjs – nicht von Hand ändern.';
const sub = `Mercator, ganze Welt = ${W} Einheiten breit. Grenzen sind vereinfacht und keine politische Aussage.`;
const named = out.filter((o) => o[0]);
const rest = out.filter((o) => !o[0]).map((o) => o[1]).join('');
if (process.argv.includes('--swift')) {
  console.log(`// ${head}
// ${sub}
enum WorldMapData {
    static let width = ${W}.0
    static let land: [String: String] = [
${named.map(([c, d]) => `        "${c}": "${d}",`).join('\n')}
    ]
    static let other = "${rest}"
}`);
} else {
  console.log(`// ${head}
// ${sub}
export const WORLD_WIDTH = ${W};
export const LAND = {
${named.map(([c, d]) => `  ${c}: '${d}',`).join('\n')}
};
export const OTHER = '${rest}';`);
}
