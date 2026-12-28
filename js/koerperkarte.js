// Körperfigur: Jede Region sammelt Laborwerte, Messungen, Diagnosen, Gen-Hinweise und eigene Befunde
// und zeigt den dringendsten Stand als Farbe. Dazu Muskeln, Fett und Aufbau aus Körperanalysen der Waage.
// Regionen und Regeln wie in Core/Body/BodyMap.swift (iPhone-App) – beide gleich halten.
// Gezeichnet wird in 3D (koerper3d.js), ohne WebGL als flache SVG-Figur.
// Der obere Teil ist reine Logik ohne DOM (web/test/koerperkarte.test.mjs).

import * as P from './profiles.js';
import * as L from './labs.js';
import { interpretDNA } from './health.js';

const esc = (s) => String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]);
const fin = Number.isFinite;

// ---------- Regionen ----------

/** Reihenfolge = Reihenfolge der Beschriftung; side: Spalte links/rechts, at: Ankerpunkt an der Figur, y: Zeile. */
export const REGIONS = [
  { id: 'gene', label: 'Gene & Familie', side: 'l', y: 34, at: null },
  { id: 'lunge', label: 'Lunge', side: 'l', y: 108, at: [80, 116] },
  { id: 'leber', label: 'Leber & Medikamente', side: 'l', y: 170, at: [76, 152] },
  { id: 'blut', label: 'Blut & Eisen', side: 'l', y: 232, at: [40, 186] },
  { id: 'nieren', label: 'Nieren & Blase', side: 'l', y: 294, at: [75, 179] },
  { id: 'hormone', label: 'Hormone', side: 'l', y: 356, at: [96, 230] },
  { id: 'knochen', label: 'Knochen & Gelenke', side: 'l', y: 440, at: [78, 332] },
  { id: 'kopf', label: 'Kopf & Schlaf', side: 'r', y: 34, at: [110, 21] },
  { id: 'hals', label: 'Schilddrüse', side: 'r', y: 96, at: [105, 67] },
  { id: 'herz', label: 'Herz & Kreislauf', side: 'r', y: 158, at: [115, 121] },
  { id: 'magen', label: 'Magen & Darm', side: 'r', y: 220, at: [122, 156] },
  { id: 'stoffwechsel', label: 'Zucker & Stoffwechsel', side: 'r', y: 282, at: [120, 171] },
  { id: 'muskeln', label: 'Gewicht & Muskeln', side: 'r', y: 376, at: [126, 284] },
];
const REGION = new Map(REGIONS.map((r) => [r.id, r]));
export const region = (id) => REGION.get(id) || null;

/** Dringlichkeit: größer = wichtiger. */
export const STATUS = {
  alert: { rank: 4, label: 'Handeln', color: '#ef5350' },
  open: { rank: 3, label: 'Offen', color: '#4a9dff' },
  watch: { rank: 2, label: 'Beobachten', color: '#f5c542' },
  ok: { rank: 1, label: 'Gut', color: '#2fd673' },
  none: { rank: 0, label: 'Keine Daten', color: '#6f6f78' },
};
export const KINDS = { labor: 'Labor', messung: 'Messung', beschwerde: 'Beschwerde', diagnose: 'Diagnose', familie: 'Familie', gene: 'Gene' };

const GROUP_REGION = {
  Zucker: 'stoffwechsel', Fette: 'herz', Leber: 'leber', Niere: 'nieren', Blutbild: 'blut', Eisen: 'blut', Vitamine: 'blut',
  Mineralstoffe: 'knochen', Schilddrüse: 'hals', Entzündung: 'blut', Hormone: 'hormone', 'Herz & Muskel': 'herz', Gerinnung: 'blut', Stoffwechsel: 'stoffwechsel',
};
const KEY_REGION = { vitd: 'knochen' };
const CONDITION_REGION = {
  reflux: 'magen', gastritis: 'magen', diverticulosis: 'magen', fattyLiver: 'leber', sleepApnea: 'kopf', atrialFibrillation: 'herz', hypertension: 'herz',
  gout: 'knochen', kidneyDisease: 'nieren', diabetes: 'stoffwechsel', hypercholesterolemia: 'herz',
};

export const labRegion = (key, group) => KEY_REGION[key] || GROUP_REGION[group] || GROUP_REGION[L.marker(key)?.group] || 'blut';

/** Eigener Befund aus der Profil-Datei; Unbekanntes wird verworfen. */
export function normalizeFinding(f) {
  if (!f || typeof f !== 'object' || !REGION.has(f.region) || typeof f.title !== 'string' || !f.title.trim()) return null;
  const out = { id: typeof f.id === 'string' && f.id ? f.id : `${f.region}-${f.title}`, region: f.region, title: f.title.trim(), status: f.status in STATUS ? f.status : 'open', kind: f.kind in KINDS ? f.kind : 'messung' };
  for (const k of ['value', 'text', 'todo', 'source', 'lab']) if (typeof f[k] === 'string' && f[k].trim()) out[k] = f[k].trim();
  if (/^\d{4}-\d{2}-\d{2}$/.test(f.date || '')) out.date = f.date;
  return out;
}
export function normalizeLink(l) {
  if (!l || !REGION.has(l.from) || !REGION.has(l.to) || l.from === l.to) return null;
  return { from: l.from, to: l.to, text: typeof l.text === 'string' ? l.text.trim() : '' };
}

const LAB_STATUS = { ok: 'ok', borderline: 'watch', high: 'watch', low: 'watch' };

/**
 * Baut die Karte: {regions: [{id, label, status, findings}], links}.
 * findings = eigene Befunde zuerst, danach automatisch aus Labor, Messungen, Diagnosen und Genen.
 */
export function buildMap({ profile = {}, labs = [], body = [], dna = null, findings = [], links = [] } = {}) {
  const by = new Map(REGIONS.map((r) => [r.id, []]));
  const own = findings.map(normalizeFinding).filter(Boolean);
  const covered = new Set(own.map((f) => f.lab).filter(Boolean));
  for (const f of own) by.get(f.region).push(f);

  for (const e of Object.values(L.latest(labs))) {
    if (covered.has(e.key)) continue;
    const s = L.status(e);
    by.get(labRegion(e.key, e.group)).push({
      id: `lab-${e.key}`, region: labRegion(e.key, e.group), title: L.displayName(e), status: LAB_STATUS[s] || 'none', kind: 'labor', auto: true,
      value: `${L.valueText(e)} ${L.displayUnit(e)}`.trim(), text: s ? `${L.STATUS_LABEL[s]}${L.referenceText(e) ? ` (Referenz ${L.referenceText(e)})` : ''}` : '', date: e.date, lab: e.key,
    });
  }

  const has = (id, kind) => own.some((f) => f.region === id && f.kind === kind);
  const w = body.filter((b) => fin(b.weight)).sort((a, b) => a.date.localeCompare(b.date));
  if (w.length && !has('muskeln', 'messung')) {
    const last = w.at(-1);
    const h = Number(profile.heightCm) / 100;
    const bmi = h ? last.weight / (h * h) : null;
    by.get('muskeln').push({
      id: 'auto-weight', region: 'muskeln', title: 'Gewicht', kind: 'messung', auto: true, date: last.date, value: `${L.de(last.weight, 1)} kg`,
      status: bmi === null ? 'none' : bmi < 18.5 || bmi >= 30 ? 'alert' : bmi < 20 || bmi >= 25 ? 'watch' : 'ok', text: bmi ? `BMI ${L.de(bmi, 1)}` : 'Für den BMI fehlt die Größe im Profil.',
    });
  }
  const bp = body.filter((b) => fin(b.systolic) && fin(b.diastolic)).sort((a, b) => a.date.localeCompare(b.date)).at(-1);
  if (bp && !has('herz', 'messung')) {
    by.get('herz').push({
      id: 'auto-bp', region: 'herz', title: 'Blutdruck', kind: 'messung', auto: true, date: bp.date, value: `${bp.systolic}/${bp.diastolic} mmHg`,
      status: bp.systolic >= 140 || bp.diastolic >= 90 ? 'alert' : bp.systolic >= 130 || bp.diastolic >= 85 || bp.systolic < 90 ? 'watch' : 'ok', text: 'Letzte eingetragene Messung.',
    });
  }
  for (const c of profile.conditions || []) {
    const id = CONDITION_REGION[c];
    if (id) by.get(id).push({ id: `cond-${c}`, region: id, title: P.CONDITIONS[c], status: 'watch', kind: 'diagnose', auto: true, text: 'Aus deinem Profil.' });
  }
  for (const r of profile.restrictions || []) {
    if (P.RESTRICTIONS[r]) by.get('knochen').push({ id: `res-${r}`, region: 'knochen', title: `${P.RESTRICTIONS[r]} schonen`, status: 'watch', kind: 'diagnose', auto: true, text: P.RESTRICTION_AVOID[r] });
  }
  if (dna?.genotypes && !has('gene', 'gene')) {
    const hits = interpretDNA(dna.genotypes).filter((x) => x.flag === 'achtung');
    if (hits.length) by.get('gene').push({ id: 'auto-dna', region: 'gene', title: `${hits.length} Gen-Hinweise`, status: 'watch', kind: 'gene', auto: true, text: `${hits.slice(0, 6).map((x) => x.gene).join(', ')}${hits.length > 6 ? ' …' : ''}. Veranlagung, keine Diagnose.` });
  }

  const rank = (f) => STATUS[f.status].rank;
  const regions = REGIONS.map((r) => {
    const list = by.get(r.id);
    const sorted = [...list.filter((f) => !f.auto), ...list.filter((f) => f.auto)].map((f, i) => [f, i]).sort((a, b) => rank(b[0]) - rank(a[0]) || a[1] - b[1]).map(([f]) => f);
    return { id: r.id, label: r.label, findings: sorted, status: sorted.length ? sorted[0].status : 'none' };
  });
  return { regions, links: links.map(normalizeLink).filter(Boolean) };
}

export const linksOf = (map, id) => map.links.filter((l) => l.from === id || l.to === id).map((l) => ({ id: l.from === id ? l.to : l.from, text: l.text }));

/** Die dringendsten Punkte über alle Regionen (für die Liste unter der Figur). */
export function topFindings(map, n = 4) {
  return map.regions.flatMap((r) => r.findings).filter((f) => STATUS[f.status].rank >= 3).sort((a, b) => STATUS[b.status].rank - STATUS[a.status].rank).slice(0, n);
}

// ---------- Körperanalysen (Waage) ----------

export const ZONES = { armL: 'Linker Arm', armR: 'Rechter Arm', rumpf: 'Rumpf', beinL: 'Linkes Bein', beinR: 'Rechtes Bein' };
export const LAYERS = [
  { id: 'waterKg', label: 'Wasser', color: '#2f8dff', text: 'Steckt in Blut, Muskeln und Organen.' },
  { id: 'proteinKg', label: 'Eiweiß', color: '#ff7a59', text: 'Baustoff von Muskeln und Organen.' },
  { id: 'fatKg', label: 'Fett', color: '#f5c542', text: 'Energiespeicher und Schutz für die Organe.' },
  { id: 'boneKg', label: 'Knochen', color: '#dfe3ea', text: 'Mineralien im Skelett.' },
];
export const RATING = { low: 'Niedrig', normal: 'Normal', high: 'Hoch' };
const SCAN_NUM = ['weight', 'fatKg', 'fatPct', 'muscleKg', 'skeletalKg', 'leanKg', 'waterKg', 'proteinKg', 'boneKg', 'visceralFat', 'bmr', 'metabolicAge', 'score'];
const ZONE_NUM = ['muscleKg', 'musclePct', 'muscleStd', 'fatKg', 'fatPct', 'fatStd'];

/** Eine Messung prüfen; unbrauchbare Zahlen fallen weg, ohne Datum und Gewicht die ganze Messung. */
export function normalizeScan(x) {
  if (!x || typeof x !== 'object' || !/^\d{4}-\d{2}-\d{2}$/.test(x.date || '')) return null;
  const out = { id: typeof x.id === 'string' && x.id ? x.id : `scan-${x.date}`, date: x.date, source: typeof x.source === 'string' ? x.source : '', kind: x.kind === 'segment' ? 'segment' : 'simple' };
  for (const k of SCAN_NUM) if (fin(x[k]) && x[k] >= 0) out[k] = x[k];
  if (!(out.weight > 0)) return null;
  const zones = {};
  for (const z of Object.keys(ZONES)) {
    const e = x.segments?.[z];
    if (!e || typeof e !== 'object') continue;
    const v = {};
    for (const k of ZONE_NUM) if (fin(e[k]) && e[k] >= 0) v[k] = e[k];
    for (const k of ['muscleRating', 'fatRating']) if (e[k] in RATING) v[k] = e[k];
    if (fin(v.muscleKg) || fin(v.fatKg)) zones[z] = v;
  }
  if (Object.keys(zones).length) out.segments = zones;
  return out;
}
export const scansOf = (list) => (Array.isArray(list) ? list : []).map(normalizeScan).filter(Boolean).sort((a, b) => a.date.localeCompare(b.date));

/** Anteile der vier Schichten am Gewicht; null, wenn etwas fehlt. */
export function layersOf(scan) {
  if (!scan || !LAYERS.every((l) => fin(scan[l.id]))) return null;
  const sum = LAYERS.reduce((t, l) => t + scan[l.id], 0);
  return sum > 0 ? LAYERS.map((l) => ({ ...l, kg: scan[l.id], share: scan[l.id] / sum })) : null;
}

/** Farbe zwischen zwei Tönen, t von 0 bis 1. */
export function blend(a, b, t) {
  const k = Math.max(0, Math.min(1, t));
  return `#${[1, 3, 5].map((i) => Math.round(parseInt(a.slice(i, i + 2), 16) * (1 - k) + parseInt(b.slice(i, i + 2), 16) * k).toString(16).padStart(2, '0')).join('')}`;
}
export const zoneColor = (kind, pct) => (kind === 'fett' ? blend('#7a5a1c', '#ffc33d', ((pct ?? 100) - 60) / 180) : blend('#7a2f2a', '#ff5a4c', ((pct ?? 100) - 70) / 45));

/** Zustand für die 3D-Figur (koerper3d.js). */
export function figureState({ map, scan, mode, selected, sex, pulse }) {
  const own = map.regions.find((x) => x.id === selected);
  const kind = mode === 'fett' ? 'fat' : 'muscle';
  const layers = mode === 'aufbau' ? layersOf(scan) : null;
  const organs = Object.fromEntries(map.regions.map((x) => [x.id, { color: STATUS[x.status].color, on: x.status !== 'none', glow: x.status === 'alert' ? 1 : 0 }]));
  const segments = {};
  let tags = [];
  if (mode === 'befunde' && !own) {
    tags = map.regions.filter((x) => x.status === 'alert').slice(0, 3).map((x) => ({ id: x.id, text: x.label, sub: STATUS.alert.label, color: STATUS.alert.color }));
  } else if (mode === 'muskeln' || mode === 'fett') {
    for (const [id, z] of Object.entries(scan?.segments || {})) {
      segments[id] = { color: zoneColor(mode, z[`${kind}Pct`]) };
      const rating = z[`${kind}Rating`];
      tags.push({ id, text: `${L.de(z[`${kind}Kg`], 2)} kg`, sub: fin(z[`${kind}Pct`]) ? `${L.de(z[`${kind}Pct`], 0)} %` : '', color: rating === 'normal' ? STATUS.ok.color : rating ? STATUS.watch.color : '#c9c9ce' });
    }
  }
  return {
    mode, sex: sex === 'female' ? 'female' : 'male', organs, segments, tags, pulse: pulse > 30 && pulse < 200 ? pulse : 62,
    selected: mode === 'befunde' ? own?.id ?? null : selected ?? null, links: own && mode === 'befunde' ? linksOf(map, own.id).map((l) => l.id) : [],
    layers: (layers || LAYERS.map((l) => ({ ...l, share: 0.25 }))).map((l) => ({ color: l.color, share: l.share })),
  };
}

// ---------- Geometrie (Figur 200 × 460, Mitte x = 100) ----------

/** Rechte Körperhälfte als Abstand zur Mitte; die linke ist gespiegelt. */
export const OUTLINE = [
  [0, 5], [8.5, 6.4], [14.2, 12], [16.4, 21], [16.2, 30], [14.4, 39], [10.6, 47], [8.8, 52.5], [8.8, 60], [11, 66.5], [18, 71.5], [30, 76], [41, 80.5], [48.5, 88], [52, 98], [54, 114],
  [57, 134], [60, 152], [63, 168], [67, 188], [70.5, 208], [73, 220], [77.5, 231], [79, 244], [76, 257], [70.5, 261], [66.5, 254], [65, 241], [62.5, 224], [57, 206], [51, 184],
  [46.5, 166], [43, 146], [39.5, 124], [37.5, 116], [37, 128], [35, 148], [32.5, 166], [32, 182], [35, 200], [39, 218], [40.5, 238], [39.5, 262], [36.5, 290], [32.5, 316], [31, 334],
  [32.5, 352], [31.5, 372], [27, 398], [23.5, 420], [23, 432], [27, 442], [28, 450], [20, 453], [12, 451], [10.5, 440], [11.5, 424], [11.5, 402], [11, 374], [12, 352],
  [10.5, 332], [9, 306], [6, 276], [3, 250], [0, 238],
];
const mirror = (pts) => pts.map(([x, y]) => [200 - x, y]);
const LUNG = [[94, 91], [87, 89], [79, 97], [73, 112], [70, 130], [74, 138], [86, 136], [95, 130], [96, 110]];
const KIDNEY = [[78, 170], [73.5, 171], [70.5, 179], [73, 188], [78, 189], [80, 184], [78, 179.5], [80, 175]];
const THIGH = [[74, 250], [66, 262], [65.5, 288], [71, 312], [79, 314], [86, 292], [87, 268], [82, 252]];
const KNEE = [[78.5, 324], [71.5, 327], [70.5, 335], [75, 341], [82, 341], [86, 335], [85, 327]];
export const ORGANS = {
  kopf: { loops: [[[100, 11], [107.5, 13], [112, 20], [111, 28.5], [104, 32.5], [95, 32], [88.8, 27.5], [88.2, 19.5], [92.5, 13]]] },
  hals: { loops: [[[98.5, 68], [95.5, 62], [92.8, 64], [93, 70.5], [96, 74], [99, 71.5]], mirror([[98.5, 68], [95.5, 62], [92.8, 64], [93, 70.5], [96, 74], [99, 71.5]])] },
  lunge: { loops: [LUNG, [[106, 91], [113, 89], [121, 97], [127, 112], [130, 130], [126, 138], [120, 136], [121, 122], [115, 110], [106, 107]]] },
  herz: { loops: [[[102, 113], [108, 109], [115, 111.5], [119, 119], [116, 129], [108, 136.5], [101, 131], [98, 121]]] },
  leber: { loops: [[[69, 144], [82, 140.5], [97, 141], [107, 145], [101, 151], [90, 158], [77, 164], [69, 160]]] },
  magen: { loops: [[[110, 143], [118, 142], [126, 147], [128, 157], [121, 166], [110, 167], [106, 163.5], [113, 159], [114, 151]], [[83, 190], [100, 186], [117, 190], [122, 203], [115, 216], [100, 220], [85, 216], [78, 203]]] },
  stoffwechsel: { loops: [[[88, 174], [97, 170], [109, 172], [122, 168.5], [125, 172], [115, 178], [101, 179], [90, 181]]] },
  nieren: { loops: [KIDNEY, mirror(KIDNEY)] },
  hormone: { loops: [[[94, 227], [100, 225], [106, 227], [107, 233], [100, 238], [93, 233]]] },
  blut: { lines: [[[62, 92], [52, 108], [47.5, 132], [43, 158], [38, 188], [32.5, 214], [27, 238]], [[43, 158], [47, 176], [41, 204], [33, 226]]] },
  muskeln: { loops: [THIGH, mirror(THIGH), [[148, 104], [153, 118], [156, 138], [153, 150], [148, 140], [145, 120]]] },
  knochen: { loops: [KNEE, mirror(KNEE)] },
};

const r1 = (v) => Math.round(v * 10) / 10;
/** Weiche Kurve durch die Punkte (Catmull-Rom als Bézier). */
export function smooth(points, closed = true, k = 1 / 6) {
  const n = points.length;
  const p = (i) => (closed ? points[(i + n) % n] : points[Math.max(0, Math.min(n - 1, i))]);
  let d = `M${r1(points[0][0])} ${r1(points[0][1])}`;
  for (let i = 0; i < (closed ? n : n - 1); i++) {
    const [a, b, c, e] = [p(i - 1), p(i), p(i + 1), p(i + 2)];
    d += `C${r1(b[0] + (c[0] - a[0]) * k)} ${r1(b[1] + (c[1] - a[1]) * k)} ${r1(c[0] - (e[0] - b[0]) * k)} ${r1(c[1] - (e[1] - b[1]) * k)} ${r1(c[0])} ${r1(c[1])}`;
  }
  return closed ? `${d}Z` : d;
}
export function bodyPath() {
  const right = OUTLINE.map(([x, y]) => [100 + x, y]);
  const left = OUTLINE.slice(1, -1).reverse().map(([x, y]) => [100 - x, y]);
  return smooth([...right, ...left]);
}

// ---------- Zeichnung (Szene 360 × 560) ----------

const SCALE = 1.13;
const OX = 180 - 100 * SCALE;
const OY = 26;
const toScene = ([x, y]) => [r1(OX + x * SCALE), r1(OY + y * SCALE)];
const GENE_AT = [62, 60];
const anchor = (id) => (REGION.get(id).at ? toScene(REGION.get(id).at) : GENE_AT);

function organ(id, color, opacity, strong) {
  const o = ORGANS[id];
  if (!o) return '';
  const loops = (o.loops || []).map((l) => `<path d="${smooth(l)}" fill="${color}" fill-opacity="${strong ? 0.85 : 0.5}" stroke="${color}" stroke-width="${strong ? 1.4 : 0.8}"/>`).join('');
  const lines = (o.lines || []).map((l) => `<path d="${smooth(l, false)}" fill="none" stroke="${color}" stroke-width="${strong ? 3.6 : 2.6}" stroke-linecap="round"/>`).join('');
  return `<g opacity="${opacity}">${loops}${lines}</g>`;
}

function helix(color, opacity) {
  const wave = (sign) => smooth(Array.from({ length: 9 }, (_, i) => [GENE_AT[0] - 40 + i * 8.5, GENE_AT[1] + sign * 6.5 * Math.sin((i * Math.PI) / 2.6)]), false);
  return `<g opacity="${opacity}" fill="none" stroke="${color}" stroke-width="2.2" stroke-linecap="round"><path d="${wave(1)}"/><path d="${wave(-1)}"/></g>`;
}

/** Zwei Zeilen, wenn die Beschriftung lang ist. */
function wrapLabel(text) {
  const parts = text.split(' ');
  if (text.length <= 12 || parts.length === 1) return [text];
  const i = text.includes('& ') ? parts.indexOf('&') + 1 : 1;
  return [parts.slice(0, i).join(' '), parts.slice(i).join(' ')];
}

/**
 * SVG der Figur. selected = gewählte Region (Verbindungen werden dann gezeichnet).
 * interactive=false lässt Knöpfe weg (Vorschau, Druck).
 */
export function figureSVG(map, { selected = null, interactive = true, labels = true, palette = {} } = {}) {
  const c = { body: '#17171b', edge: '#7d7d86', line: '#4a4a52', text: '#f4f4f5', sub: '#8d8d93', link: '#f4f4f5', ...palette };
  const by = new Map(map.regions.map((r) => [r.id, r]));
  const near = selected ? new Set([selected, ...linksOf(map, selected).map((l) => l.id)]) : null;
  const dim = (id) => (near && !near.has(id) ? 0.22 : 1);
  const color = (id) => STATUS[by.get(id).status].color;
  const leaders = !labels ? '' : REGIONS.filter((r) => r.at).map((r) => {
    const [x, y] = anchor(r.id);
    const sx = r.side === 'l' ? 84 : 276;
    return `<path d="M${sx} ${r.y}L${r.side === 'l' ? sx + 12 : sx - 12} ${r.y}L${x} ${y}" fill="none" stroke="${selected === r.id ? c.text : c.line}" stroke-width="1" opacity="${dim(r.id)}"/><circle cx="${x}" cy="${y}" r="2.2" fill="${c.text}" opacity="${dim(r.id)}"/>`;
  }).join('');
  const links = !selected ? '' : linksOf(map, selected).map((l) => {
    const [a, b] = [anchor(selected), anchor(l.id)];
    const mx = (a[0] + b[0]) / 2 + (a[1] < b[1] ? 34 : -34);
    return `<path class="kk-link" d="M${a[0]} ${a[1]}Q${r1(mx)} ${r1((a[1] + b[1]) / 2)} ${b[0]} ${b[1]}" fill="none" stroke="${c.link}" stroke-width="1.8" stroke-dasharray="4 4" stroke-linecap="round"/>`;
  }).join('');
  const texts = !labels ? '' : REGIONS.map((r) => {
    const m = by.get(r.id);
    const lines = wrapLabel(r.label);
    const left = r.side === 'l';
    const x = left ? 16 : 344;
    const y0 = r.y - (lines.length - 1) * 7.5;
    const attrs = interactive ? `role="button" tabindex="0" data-act="figur-wahl" data-region="${r.id}" aria-pressed="${selected === r.id}" aria-label="${esc(r.label)}: ${STATUS[m.status].label}"` : '';
    return `<g ${attrs} class="kk-label" opacity="${selected && !near.has(r.id) ? 0.5 : 1}">
      ${interactive ? `<rect x="${left ? 0 : 268}" y="${r.y - 25}" width="92" height="50" rx="12" fill="${selected === r.id ? 'rgba(255,255,255,.1)' : 'transparent'}"/>` : ''}
      <circle cx="${left ? 7 : 353}" cy="${r1(y0)}" r="4" fill="${STATUS[m.status].color}"/>
      ${lines.map((t, i) => `<text x="${x}" y="${r1(y0 + 4.3 + i * 15)}" text-anchor="${left ? 'start' : 'end'}" font-size="12.5" font-weight="${selected === r.id ? 700 : 550}" fill="${c.text}">${esc(t)}</text>`).join('')}
    </g>`;
  }).join('');
  const hits = !interactive ? '' : REGIONS.filter((r) => ORGANS[r.id]).map((r) => `<g data-act="figur-wahl" data-region="${r.id}" style="cursor:pointer">${(ORGANS[r.id].loops || []).map((l) => `<path d="${smooth(l)}" fill="transparent" stroke="transparent" stroke-width="8"/>`).join('')}${(ORGANS[r.id].lines || []).map((l) => `<path d="${smooth(l, false)}" fill="none" stroke="transparent" stroke-width="16"/>`).join('')}</g>`).join('');
  const order = REGIONS.filter((r) => r.id !== 'gene').sort((a, b) => (a.id === selected ? 1 : 0) - (b.id === selected ? 1 : 0));
  return `<svg class="kk-fig" viewBox="0 0 360 560" role="group" aria-label="Körperfigur">
    <defs><radialGradient id="kk-g" cx="50%" cy="30%" r="75%"><stop offset="0" stop-color="${c.body2 || '#26262c'}"/><stop offset="1" stop-color="${c.body}"/></radialGradient></defs>
    <g transform="translate(${r1(OX)} ${OY}) scale(${SCALE})"><path d="${bodyPath()}" fill="url(#kk-g)" stroke="${c.edge}" stroke-width="1"/>
      ${order.map((r) => organ(r.id, color(r.id), dim(r.id), selected === r.id)).join('')}</g>
    ${labels ? helix(color('gene'), dim('gene')) : ''}
    ${leaders}${links}
    <g transform="translate(${r1(OX)} ${OY}) scale(${SCALE})">${hits}</g>
    ${texts}
  </svg>`;
}

// ---------- Ansicht ----------

const UI = { mode: 'befunde', selected: {}, all: {}, scan: {} };
const MODES = [['befunde', 'Befunde'], ['muskeln', 'Muskeln'], ['fett', 'Fett'], ['aufbau', 'Aufbau']];
const dateDE = (k) => (k ? `${k.slice(8, 10)}.${k.slice(5, 7)}.${k.slice(0, 4)}` : '');
const ls = () => localStorage;
let openMarker = () => {};
let redraw = () => {};
let pulseOf = () => null;
let navigate = () => {};

function currentMap() {
  const p = P.active(ls());
  const f = P.findingsOf(ls(), p.id);
  return { p, scans: scansOf(f.scans), map: buildMap({ profile: p, labs: P.labsOf(ls(), p.id), body: P.bodyOf(ls(), p.id), dna: P.dnaOf(ls(), p.id), findings: f.findings, links: f.links }) };
}
/** Messungen, die zur Ansicht passen, und die gewählte davon. */
function scanFor(scans, mode, pid) {
  const list = scans.filter((x) => (mode === 'aufbau' ? layersOf(x) : x.segments));
  return { list, scan: list.find((x) => x.id === UI.scan[pid]) || list.at(-1) || null };
}
const pill = (status) => `<span class="pill" style="color:${STATUS[status].color};background:color-mix(in srgb, ${STATUS[status].color} 16%, transparent)">${STATUS[status].label}</span>`;

function findingRow(f, withRegion = false) {
  const meta = [KINDS[f.kind], f.date ? dateDE(f.date) : '', f.source || ''].filter(Boolean).join(' · ');
  return `<div class="kk-row" style="border-left-color:${STATUS[f.status].color}">
    <div class="between" style="align-items:flex-start"><b>${esc(f.title)}</b>${f.value ? `<span class="num kk-val">${esc(f.value)}</span>` : ''}</div>
    ${withRegion ? `<button class="kk-more" data-act="figur-wahl" data-region="${f.region}">${esc(region(f.region).label)} ansehen</button>` : ''}
    ${f.text ? `<div class="kk-text">${esc(f.text)}</div>` : ''}
    ${f.todo ? `<div class="kk-todo"><b>Tun:</b> ${esc(f.todo)}</div>` : ''}
    <div class="between" style="margin-top:4px"><span class="tiny muted">${esc(meta)}</span>${f.lab && !withRegion ? `<button class="kk-more" data-act="figur-labor" data-key="${esc(f.lab)}">Verlauf</button>` : ''}</div>
  </div>`;
}

const closeBtn = '<button class="iconbtn" style="width:36px;height:36px" data-act="figur-zu" aria-label="Auswahl schließen">✕</button>';

function detail(map, id, key) {
  const r = map.regions.find((x) => x.id === id);
  const links = linksOf(map, id);
  const limit = 5;
  const open = UI.all[key] === id;
  const list = open ? r.findings : r.findings.slice(0, limit);
  return `<section class="card stack kk-detail" style="gap:10px" aria-live="polite">
    <div class="between"><h2 style="margin:0;font-size:20px">${esc(r.label)}</h2><span class="row" style="gap:8px">${pill(r.status)}${closeBtn}</span></div>
    ${list.length ? list.map((f) => findingRow(f)).join('') : '<div class="small muted">Hier gibt es noch keine Daten. Trag Laborwerte ein oder lies eine Profil-Datei ein.</div>'}
    ${r.findings.length > limit ? `<button class="btn block" data-act="figur-alle" data-region="${id}">${open ? 'Weniger zeigen' : `Alle ${r.findings.length} zeigen`}</button>` : ''}
    ${links.length ? `<div><div class="small muted" style="margin-bottom:6px">Hängt zusammen mit</div>${links.map((l) => `<button class="kk-linkbtn" data-act="figur-wahl" data-region="${l.id}"><b>${esc(region(l.id).label)}</b>${l.text ? `<span>${esc(l.text)}</span>` : ''}</button>`).join('')}</div>` : ''}
  </section>`;
}

const kg = (x, d = 2) => `${L.de(x, d)} kg`;
const rate = (r) => (r ? `<span class="pill" style="color:${r === 'normal' ? STATUS.ok.color : STATUS.watch.color};background:color-mix(in srgb, ${r === 'normal' ? STATUS.ok.color : STATUS.watch.color} 16%, transparent)">${RATING[r]}</span>` : '');

/** Muskeln oder Fett je Körperzone. */
function zonePanel(scan, mode, sel) {
  const k = mode === 'fett' ? 'fat' : 'muscle';
  const word = mode === 'fett' ? 'Fett' : 'Muskeln';
  const zone = scan.segments[sel];
  if (zone) {
    const twin = { armL: 'armR', armR: 'armL', beinL: 'beinR', beinR: 'beinL' }[sel];
    const other = twin && scan.segments[twin];
    const cell = (label, key) => (fin(zone[`${key}Kg`]) ? `<div class="kk-cell"><span class="small muted">${label}</span><b class="num">${kg(zone[`${key}Kg`])}</b>${fin(zone[`${key}Pct`]) ? `<div class="kk-bar"><i style="width:${Math.min(100, zone[`${key}Pct`] / 2)}%;background:${key === 'fat' ? '#f5c542' : '#ff5a4c'}"></i></div><span class="tiny muted">${L.de(zone[`${key}Pct`], 0)} % vom Standard${fin(zone[`${key}Std`]) ? ` (${kg(zone[`${key}Std`])})` : ''}</span>` : ''}${rate(zone[`${key}Rating`])}</div>` : '');
    const diff = other && fin(other[`${k}Kg`]) && fin(zone[`${k}Kg`]) ? Math.abs(other[`${k}Kg`] - zone[`${k}Kg`]) : null;
    return `<section class="card stack" style="gap:12px" aria-live="polite"><div class="between"><h2 style="margin:0;font-size:20px">${ZONES[sel]}</h2>${closeBtn}</div>
      <div class="kk-cells">${cell('Muskeln', 'muscle')}${cell('Fett', 'fat')}</div>
      ${diff !== null ? `<div class="small muted">Andere Seite: ${kg(other[`${k}Kg`])} ${word}. ${diff <= 0.05 * Math.max(other[`${k}Kg`], zone[`${k}Kg`]) ? 'Beide Seiten sind fast gleich.' : `Unterschied: ${kg(diff)}.`}</div>` : ''}</section>`;
  }
  const rows = Object.entries(ZONES).filter(([z]) => fin(scan.segments[z]?.[`${k}Kg`]));
  return `<section class="card stack" style="gap:4px"><div class="between"><h2 style="margin:0 0 6px;font-size:20px">${word}</h2>${fin(scan[`${k}Kg`]) ? `<b class="num">${kg(scan[`${k}Kg`])}</b>` : ''}</div>
    ${rows.map(([z, label]) => { const e = scan.segments[z]; return `<button class="kk-zone" data-act="figur-wahl" data-region="${z}"><i class="dot" style="background:${zoneColor(mode, e[`${k}Pct`])}"></i><span>${label}</span><span class="num">${kg(e[`${k}Kg`])}</span>${rate(e[`${k}Rating`])}</button>`; }).join('')}
    <div class="tiny muted" style="margin-top:6px">Prozent = Vergleich mit dem Standard der Waage für Größe und Geschlecht. Kopf und Hals misst sie nicht einzeln.</div></section>`;
}

/** Wasser, Eiweiß, Fett, Knochen und die übrigen Werte der Waage. */
function layerPanel(scan, list, sel) {
  const layers = layersOf(scan);
  const pct = (x) => `${L.de(x * 100, 1)} %`;
  const l = layers[sel];
  const others = [['muscleKg', 'Muskelmasse', (v) => kg(v)], ['skeletalKg', 'Skelettmuskeln', (v) => kg(v)], ['leanKg', 'Fettfreie Masse', (v) => kg(v)], ['visceralFat', 'Bauchfett innen (Index)', (v) => L.de(v, 0)], ['bmr', 'Grundumsatz', (v) => `${L.de(v, 0)} kcal`], ['metabolicAge', 'Stoffwechselalter', (v) => `${L.de(v, 0)} Jahre`]].filter(([k]) => fin(scan[k]));
  if (l) {
    const same = list.filter((x) => x.kind === scan.kind);
    return `<section class="card stack" style="gap:10px" aria-live="polite"><div class="between"><h2 style="margin:0;font-size:20px">${l.label}</h2>${closeBtn}</div>
      <div class="row" style="gap:10px;align-items:baseline"><b class="num" style="font-size:28px">${kg(l.kg)}</b><span class="muted">${pct(l.share)} von dir</span></div>
      <div class="small">${l.text}</div>
      ${same.length > 1 ? `<div class="small muted">Gleiche Messart, Verlauf</div>${same.map((x) => `<div class="between small"><span>${dateDE(x.date)}</span><span class="num">${kg(x[l.id])}</span></div>`).join('')}` : ''}</section>`;
  }
  return `<section class="card stack" style="gap:4px"><div class="between"><h2 style="margin:0 0 6px;font-size:20px">Woraus du bestehst</h2><b class="num">${kg(scan.weight)}</b></div>
    ${layers.map((x, i) => `<button class="kk-zone" data-act="figur-wahl" data-region="${i}"><i class="dot" style="background:${x.color}"></i><span>${x.label}</span><span class="num">${kg(x.kg)}</span><span class="num muted">${pct(x.share)}</span></button>`).reverse().join('')}</section>
    ${others.length ? `<section class="card stack" style="gap:8px">${others.map(([k, label, f]) => `<div class="between small"><span>${label}</span><b class="num">${f(scan[k])}</b></div>`).join('')}</section>` : ''}`;
}

const TEASER_TEXT = 'Drehen, antippen, ansehen ›';
/** Karte für die Körper-Seite: kleine Figur plus dringendste Punkte. */
export function teaser() {
  const { map } = currentMap();
  const used = map.regions.filter((r) => r.status !== 'none');
  const top = topFindings(map, 3);
  return `<section class="card kk-teaser press" role="button" tabindex="0" data-act="go" data-view="figur" aria-label="Körperfigur öffnen">
    <div class="kk-mini">${figureSVG(map, { interactive: false, labels: false })}</div>
    <div class="stack" style="gap:8px"><b style="font-size:19px">Körperfigur</b>
      <span class="small muted">${used.length ? `${used.length} von ${map.regions.length} Bereichen mit Daten` : 'Noch keine Daten – trag Laborwerte ein oder lies eine Profil-Datei ein.'}</span>
      ${top.map((f) => `<span class="row small" style="gap:7px;align-items:flex-start"><i class="dot" style="background:${STATUS[f.status].color};margin-top:4px"></i>${esc(f.title)}</span>`).join('')}
      <span class="small" style="font-weight:600">${TEASER_TEXT}</span></div>
  </section>`;
}

/** Große Startseiten-Karte mit derselben Figur und denselben Ansichten wie die iPhone-App. */
export function homeHero() {
  const { p, map, scans } = currentMap(), mode = UI.mode;
  const scan = scanFor(scans, mode, p.id).scan;
  F3.want = figureState({ map, scan, mode: mode !== 'befunde' && !scan ? 'befunde' : mode, selected: null, sex: p.sex, pulse: pulseOf(p) });
  F3.fromHome = true;
  const findings = topFindings(map, 6);
  const side = mode === 'befunde' ? findings.map((f) => `<button class="body-hero-finding" data-act="figur-home-pick" data-region="${f.region}"><i style="background:${STATUS[f.status].color}"></i><span><b>${esc(region(f.region)?.label || f.title)}</b><small>${esc(f.title)}</small></span></button>`).join('') || '<p class="small muted">Nichts Auffälliges eingetragen.</p>' : scan ? `<div class="body-hero-value"><span>${mode === 'fett' ? 'Fettmasse' : mode === 'muskeln' ? 'Muskelmasse' : 'Gewicht'}</span><b>${kg(mode === 'fett' ? scan.fatKg : mode === 'muskeln' ? scan.muscleKg : scan.weight)}</b></div>` : '<p class="small muted">Noch keine Körperanalyse.</p>';
  return `<section class="card body-hero"><div class="between"><div><h2>${p.isThisDevice ? 'Dein Körper' : 'Körper'}</h2><div class="tiny muted">Antippen zeigt, was dahinter steckt</div></div><button class="circle-tool" data-act="go" data-view="figur" aria-label="Körperfigur groß öffnen">↗</button></div><div class="body-hero-layout"><div class="kk-3d" id="kk-3d">${F3.off ? figureSVG(map, { interactive: false, labels: false }) : ''}</div><div class="body-hero-side">${side}</div></div><div class="seg pill-seg" role="group" aria-label="Ansicht">${MODES.map(([m, t]) => `<button data-act="figur-modus" data-mode="${m}" aria-pressed="${mode === m}">${t}</button>`).join('')}</div></section>`;
}

const selectedNow = (pid) => { const v = UI.selected[pid]; return v?.mode === UI.mode ? v.id : null; };

export function viewFigur(chips = '') {
  const { p, map, scans } = currentMap();
  F3.fromHome = false;
  const mode = UI.mode;
  const { list, scan } = mode === 'befunde' ? { list: [], scan: null } : scanFor(scans, mode, p.id);
  const id = selectedNow(p.id);
  const sel = mode === 'befunde' ? (region(id) ? id : null) : mode === 'aufbau' ? (LAYERS[id] ? id : null) : scan?.segments?.[id] ? id : null;
  const top = topFindings(map, 5);
  const empty = mode !== 'befunde' && !scan;
  F3.want = figureState({ map, scan, mode: empty ? 'befunde' : mode, selected: empty ? null : sel, sex: p.sex, pulse: pulseOf(p) });
  const panel = mode === 'befunde'
    ? (sel ? detail(map, sel, p.id) : top.length ? `<section class="card stack" style="gap:10px"><h2 style="margin:0;font-size:20px">Das Wichtigste</h2>${top.map((f) => findingRow(f, true)).join('')}</section>` : '<section class="card small muted">Tipp auf eine Stelle am Körper. Je mehr Werte im Profil stehen, desto mehr zeigt die Figur.</section>')
    : empty ? `<section class="card small muted">Noch keine Körperanalyse${mode === 'aufbau' ? '' : ' mit Armen und Beinen'} für ${esc(p.name)}. Sie kommt aus einer Profil-Datei.</section>`
      : mode === 'aufbau' ? layerPanel(scan, list, sel) : zonePanel(scan, mode, sel);
  return `<div class="title-row"><h1>Körperfigur</h1><button class="btn" style="min-height:36px" data-act="go" data-view="bericht">Arztbericht</button></div>
  ${chips}
  <div class="stack">
    <section class="card kk-stage">
      <div class="seg pill-seg" role="group" aria-label="Ansicht">${MODES.map(([m, t]) => `<button data-act="figur-modus" data-mode="${m}" aria-pressed="${mode === m}">${t}</button>`).join('')}</div>
      <div class="kk-3d" id="kk-3d">${F3.off ? figureSVG(map, { selected: mode === 'befunde' ? sel : null }) : ''}</div>
      ${F3.off ? '' : `<div class="kk-tools"><button class="btn" data-act="figur-dreh">Umdrehen</button><button class="btn" data-act="figur-ganz">Ganz zeigen</button></div>`}
      ${list.length > 1 ? `<div class="kk-dates" role="group" aria-label="Messung">${list.map((x) => `<button class="pchip" data-act="figur-scan" data-id="${esc(x.id)}" aria-pressed="${x.id === scan.id}">${dateDE(x.date).slice(0, 6)}</button>`).join('')}</div>` : ''}
      ${scan ? `<div class="tiny muted" style="text-align:center">${dateDE(scan.date)} · ${esc(scan.source || 'Waage')} · ${scan.kind === 'segment' ? 'gemessen mit Armen und Beinen' : 'einfache Messung'}</div>` : ''}
      ${mode === 'befunde' ? `<div class="kk-key">${['alert', 'open', 'watch', 'ok', 'none'].map((s) => `<span><i class="dot" style="background:${STATUS[s].color}"></i>${STATUS[s].label}</span>`).join('')}</div>
      <div class="kk-chips">${map.regions.map((x) => `<button class="pchip" data-act="figur-wahl" data-region="${x.id}" aria-pressed="${sel === x.id}"><i class="dot" style="background:${STATUS[x.status].color}"></i>${esc(x.label)}</button>`).join('')}</div>` : ''}</section>
    ${panel}
    <div class="tiny muted">${mode === 'befunde' ? 'Übersicht aus deinen Angaben. Keine Diagnose, ersetzt keinen Arzt. Organe vereinfacht gezeichnet.' : 'Körperwaagen schätzen mit schwachem Strom. Vergleiche nur Messungen gleicher Art. Die Figur ist ein Modell, nicht dein Körper.'}</div>
  </div>`;
}

// ---------- 3D-Figur: ein dauerhaftes Element, das nach jedem Neuzeichnen wieder eingehängt wird ----------

const F3 = { host: null, fig: null, want: null, off: false, loading: null };

async function load3D() {
  const [{ createFigure, FIGURE_CSS }, { BODY }] = await Promise.all([import('./koerper3d.js'), import('./koerper3d-daten.js')]);
  const style = document.createElement('style');
  style.textContent = FIGURE_CSS;
  document.head.append(style);
  F3.host = document.createElement('div');
  F3.host.className = 'kk-host';
  F3.host.setAttribute('role', 'img');
  F3.host.setAttribute('aria-label', 'Drehbare Körperfigur. Alle Bereiche stehen auch als Knöpfe darunter.');
  F3.fig = createFigure(F3.host, BODY, {
    scroll: true,
    calm: matchMedia('(prefers-reduced-motion: reduce)').matches,
    onPick: (id) => { choose(id); if (F3.fromHome) navigate('figur'); else redraw(); },
  });
  if (!F3.fig) throw new Error('kein WebGL');
}

/** Nach jedem Neuzeichnen: Figur einhängen und auf den neuen Stand bringen. */
export function mount() {
  const slot = document.getElementById('kk-3d');
  if (!slot) return F3.fig?.show(false);
  if (F3.off) return undefined;
  if (!F3.fig) {
    F3.loading ??= load3D().then(mount, () => { F3.off = true; redraw(); });
    return undefined;
  }
  slot.append(F3.host);
  F3.fig.set(F3.want);
  return F3.fig.show(true);
}

function choose(id) {
  const pid = P.activeId(ls());
  UI.selected[pid] = id === null || id === undefined ? null : { mode: UI.mode, id };
  UI.all[pid] = null;
}

/** Abschnitt „Befunde“ für den Arztbericht. */
export function reportSection() {
  const { map } = currentMap();
  const own = map.regions.flatMap((r) => r.findings.filter((f) => !f.auto && f.status !== 'ok').map((f) => ({ ...f, where: r.label }))).sort((a, b) => STATUS[b.status].rank - STATUS[a.status].rank);
  if (!own.length) return '';
  return `<section class="card"><h2 class="sec">Befunde und offene Punkte</h2><table class="rtable"><tbody>${own.map((f) => `<tr><td>${esc(f.where)}<div class="tiny">${esc(STATUS[f.status].label)}</div></td><td><b>${esc(f.title)}</b>${f.value ? ` · ${esc(f.value)}` : ''}${f.text ? `<div class="tiny">${esc(f.text)}</div>` : ''}${f.todo ? `<div class="tiny"><b>Tun:</b> ${esc(f.todo)}</div>` : ''}</td><td class="tiny">${dateDE(f.date)}</td></tr>`).join('')}</tbody></table></section>`;
}

export function setup(app) {
  openMarker = app.openMarker || openMarker;
  redraw = app.render || redraw;
  pulseOf = app.pulse || pulseOf;
  navigate = app.go || navigate;
}
export const actions = {
  'figur-home-pick': (el) => { choose(el.dataset.region); navigate('figur'); },
  'figur-wahl': (el) => {
    const id = UI.mode === 'aufbau' ? Number(el.dataset.region) : el.dataset.region;
    choose(selectedNow(P.activeId(ls())) === id ? null : id);
  },
  'figur-modus': (el) => { UI.mode = el.dataset.mode; choose(null); },
  'figur-scan': (el) => { UI.scan[P.activeId(ls())] = el.dataset.id; },
  'figur-zu': () => choose(null),
  'figur-dreh': () => { F3.fig?.flip(); },
  'figur-ganz': () => { choose(null); F3.fig?.reset(); },
  'figur-alle': (el) => {
    const pid = P.activeId(ls());
    UI.all[pid] = UI.all[pid] === el.dataset.region ? null : el.dataset.region;
  },
  'figur-labor': (el) => openMarker(el.dataset.key),
};
export const PARENTS = { figur: 'koerper' };
