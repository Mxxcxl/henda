// Herkunft aus der DNA als Karte (Henda Web 1.7). Zeigt nur, was in der Profil-Datei steht (Feld „herkunft“);
// gerechnet wird hier nichts und es geht nichts ins Netz. Ergebnisse sind Schätzungen: Sie sagen, welchen
// heutigen Gruppen die DNA ähnelt, nicht, in welchem Land die Vorfahren lebten.
//
// herkunft = {
//   date, source, headline, summary, limits,
//   regions:   [{name, percent, note, lon, lat, width, height, turn}], // heutige Regionen als grobe Ellipsen (Grad)
//   countries: [{code: 'PT', level: 1–4, note}],
//   places:    [{name, lon, lat}],
//   parts:     [{name, percent, plusMinus?, note}],
//   lines:     [{side: 'father'|'mother', group, title, note, countries: [{code, level, note}]}],
//   parents:   [{name, side?: 'father'|'mother', note, regions: [{name, percent}]}], // welcher Elternteil welche Region gab
//   facts:     [{from: 'both'|'mother'|'father', title, value, note, sure: 'high'|'medium'|'low'}],
// }

import { LAND, OTHER, WORLD_WIDTH } from './weltkarte.js';

const isObj = (v) => v !== null && typeof v === 'object' && !Array.isArray(v);
const fin = Number.isFinite;
const str = (v, max = 600) => (typeof v === 'string' ? v.trim().slice(0, max) : '');
const list = (v, max = 60) => (Array.isArray(v) ? v.filter(isObj).slice(0, max) : []);
const esc = (s) => String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]);
const dateDE = (k) => (/^\d{4}-\d{2}-\d{2}$/.test(k || '') ? `${k.slice(8, 10)}.${k.slice(5, 7)}.${k.slice(0, 4)}` : '');
const de = (n, d = 0) => (n > 0 && n < 1 && !d ? '< 1' : n.toLocaleString('de-DE', { minimumFractionDigits: 0, maximumFractionDigits: d }));

export const LEVELS = { 4: 'am ähnlichsten', 3: 'sehr ähnlich', 2: 'verwandt', 1: 'kleine, alte Spur' };
export const LINE_LEVELS = { 4: 'besonders häufig', 3: 'häufig', 2: 'kommt vor', 1: 'selten' };
export const SURE = { high: 'sicher', medium: 'wahrscheinlich', low: 'unsicher' };
export const LAYERS = { regions: 'Regionen', all: 'Länder', father: 'Vater', mother: 'Mutter' };
const FROM = { both: 'Von beiden Eltern', mother: 'Von der Mutter', father: 'Vom Vater' };

let names = null;
/** Deutscher Ländername zum Code (ISO 3166-1 alpha-2). */
export function countryName(code) {
  try {
    names ||= new Intl.DisplayNames(['de'], { type: 'region' });
    return names.of(code) || code;
  } catch {
    return code;
  }
}

function countries(v) {
  const seen = new Set();
  return list(v, 250).map((c) => ({ code: str(c.code, 2).toUpperCase(), level: Math.round(Number(c.level)), note: str(c.note) }))
    .filter((c) => c.code in LAND && c.level >= 1 && c.level <= 4 && !seen.has(c.code) && seen.add(c.code))
    .sort((a, b) => b.level - a.level);
}

/** Prüft und säubert die Daten aus einer Profil-Datei. Ohne brauchbaren Inhalt: null. */
export function normalizeOrigin(o) {
  if (!isObj(o)) return null;
  const out = {
    date: /^\d{4}-\d{2}-\d{2}$/.test(o.date || '') ? o.date : null,
    source: str(o.source), headline: str(o.headline, 160), summary: str(o.summary, 1200), limits: str(o.limits, 1200),
    regions: list(o.regions, 30).map((r) => ({ name: str(r.name, 60), percent: Number(r.percent), note: str(r.note), lon: Number(r.lon), lat: Number(r.lat), width: Number(r.width), height: Number(r.height), turn: Number(r.turn) || 0 }))
      .filter((r) => r.name && fin(r.percent) && r.percent >= 0 && r.percent <= 100 && fin(r.lon) && Math.abs(r.lon) <= 180 && fin(r.lat) && Math.abs(r.lat) < 80 && r.width >= 0.5 && r.width <= 90 && r.height >= 0.5 && r.height <= 90)
      .sort((a, b) => b.percent - a.percent),
    countries: countries(o.countries),
    places: list(o.places, 20).map((p) => ({ name: str(p.name, 40), lon: Number(p.lon), lat: Number(p.lat) }))
      .filter((p) => p.name && fin(p.lon) && Math.abs(p.lon) <= 180 && fin(p.lat) && Math.abs(p.lat) < 80),
    parts: list(o.parts, 20).map((p) => ({ name: str(p.name, 80), percent: Number(p.percent), plusMinus: p.plusMinus === undefined || p.plusMinus === null ? null : Number(p.plusMinus), note: str(p.note) }))
      .filter((p) => p.name && fin(p.percent) && p.percent >= 0 && p.percent <= 100).map((p) => ({ ...p, plusMinus: fin(p.plusMinus) && p.plusMinus > 0 ? p.plusMinus : null })),
    lines: ['father', 'mother'].map((side) => {
      const l = list(o.lines).find((x) => x.side === side);
      return l ? { side, group: str(l.group, 40), title: str(l.title, 120), note: str(l.note, 1200), countries: countries(l.countries) } : null;
    }).filter((l) => l && (l.group || l.title)),
    facts: list(o.facts).map((f) => ({ from: f.from in FROM ? f.from : 'both', title: str(f.title, 80), value: str(f.value, 80), note: str(f.note), sure: f.sure in SURE ? f.sure : 'low' })).filter((f) => f.title),
  };
  // Höchstens zwei Elternteile; nur Regionen, die es oben auch gibt (dort stehen Fläche und Farbe).
  const seen = new Set();
  out.parents = list(o.parents, 2).map((p) => ({
    name: str(p.name, 40), side: p.side === 'father' || p.side === 'mother' ? p.side : null, note: str(p.note),
    regions: list(p.regions, 30).map((r) => ({ name: str(r.name, 60), percent: Number(r.percent) }))
      .filter((r) => fin(r.percent) && r.percent > 0 && r.percent <= 100 && out.regions.some((q) => q.name === r.name)).sort((a, b) => b.percent - a.percent),
  })).filter((p) => p.name && p.regions.length && !seen.has(p.name) && seen.add(p.name));
  return out.regions.length || out.countries.length || out.parts.length || out.lines.length || out.facts.length ? out : null;
}

// ---------- Karte ----------

export const project = (lon, lat) => [((lon + 180) / 360) * WORLD_WIDTH, WORLD_WIDTH / 2 - (WORLD_WIDTH / (2 * Math.PI)) * Math.log(Math.tan(Math.PI / 4 + (lat * Math.PI) / 360))];

const geo = new Map();
/** Rahmen und Schriftpunkt (Mitte der größten Fläche) eines Landes. */
export function shapeOf(code) {
  if (geo.has(code)) return geo.get(code);
  let best = null;
  const box = [Infinity, Infinity, -Infinity, -Infinity];
  for (const part of (LAND[code] || '').split('z')) {
    const n = (part.match(/-?\d+/g) || []).map(Number);
    if (n.length < 6) continue;
    let [x, y] = n;
    const pts = [[x, y]];
    for (let i = 2; i + 1 < n.length; i += 2) pts.push([(x += n[i]), (y += n[i + 1])]);
    let a = 0;
    let cx = 0;
    let cy = 0;
    pts.forEach(([px, py], i) => {
      const [qx, qy] = pts[(i + 1) % pts.length];
      const k = px * qy - qx * py;
      a += k;
      cx += (px + qx) * k;
      cy += (py + qy) * k;
      box[0] = Math.min(box[0], px); box[1] = Math.min(box[1], py); box[2] = Math.max(box[2], px); box[3] = Math.max(box[3], py);
    });
    if (a && (!best || Math.abs(a) > best.area)) best = { area: Math.abs(a), x: cx / (3 * a), y: cy / (3 * a), box: [Math.min(...pts.map((p) => p[0])), Math.min(...pts.map((p) => p[1])), Math.max(...pts.map((p) => p[0])), Math.max(...pts.map((p) => p[1]))] };
  }
  const r = best ? { x: best.x, y: best.y, box: best.box } : null;
  geo.set(code, r);
  return r;
}

const RATIO = 1.12;
const WORLD = [0, 560, WORLD_WIDTH, 2130];
const unit = WORLD_WIDTH / 360;
/** Die drei größten Regionen farbig, der Rest grau. */
export const REGION_COLORS = ['#338ced', '#e76624', '#00a888'];
export const regionColor = (i) => REGION_COLORS[i] || '#9a9aa3';
function regionBox(r) {
  const [x, y] = project(r.lon, r.lat);
  const t = (r.turn * Math.PI) / 180;
  const a = (r.width / 2) * unit;
  const b = (r.height / 2) * unit;
  const w = Math.hypot(a * Math.cos(t), b * Math.sin(t));
  const h = Math.hypot(a * Math.sin(t), b * Math.cos(t));
  return [x - w, y - h, x + w, y + h];
}
/** Ausschnitt [x, y, Breite, Höhe]: rund um die Länder ab Stufe 3 der Ebene (sonst alle) oder ganze Welt. */
export function windowFor(data, wide = false, layer = 'all') {
  const marks = layerCountries(data, layer);
  const top = marks.filter((c) => c.level >= 3);
  const use = layer === 'regions' ? data.regions.map(regionBox) : (top.length ? top : marks).map((c) => shapeOf(c.code)?.box).filter(Boolean);
  if (wide || !use.length) return WORLD;
  const x0 = Math.min(...use.map((b) => b[0]));
  const y0 = Math.min(...use.map((b) => b[1]));
  const x1 = Math.max(...use.map((b) => b[2]));
  const y1 = Math.max(...use.map((b) => b[3]));
  const w = Math.min(WORLD_WIDTH, Math.max(layer === 'regions' ? 300 : 460, (x1 - x0) * 1.12, (y1 - y0) * 1.12 * RATIO));
  const h = w / RATIO;
  return [(x0 + x1) / 2 - w / 2, (y0 + y1) / 2 - h / 2, w, h].map(Math.round);
}

/** Regionen mit fester Farbnummer; mit Elternteil nur dessen Regionen und Anteile. */
export function regionsFor(data, parent = null) {
  const own = data.parents?.find((p) => p.name === parent);
  const all = data.regions.map((r, i) => ({ ...r, i }));
  return own ? all.map((r) => ({ ...r, percent: own.regions.find((q) => q.name === r.name)?.percent || 0 })).filter((r) => r.percent) : all;
}

/** Länder der gewählten Ebene. */
export const layerCountries = (data, layer) => (layer === 'regions' ? [] : layer === 'all' ? data.countries : data.lines.find((l) => l.side === layer)?.countries || []);

export function mapSVG(data, { layer = 'all', selected = null, wide = false, labels = true, parent = null } = {}) {
  const box = windowFor(data, wide, layer);
  const marks = layerCountries(data, layer);
  const by = new Map(marks.map((c) => [c.code, c]));
  const fs = box[2] / 28;
  const land = Object.entries(LAND).filter(([c]) => !by.has(c)).map(([, d]) => d).join('') + OTHER;
  const places = layer === 'all' && !wide ? data.places.map((p) => { const [x, y] = project(p.lon, p.lat); return { ...p, x, y }; }) : [];
  // Schrift ohne Überlappung: gewähltes Land zuerst, dann nach Stufe. Was keinen Platz hat, steht in der Liste darunter.
  const taken = [];
  const put = (t, x, y, size, cls = '') => {
    const w = t.length * size * 0.56;
    const r = [x - w / 2, y - size * 0.85, x + w / 2, y + size * 0.3];
    if (r[0] < box[0] || r[2] > box[0] + box[2] || r[1] < box[1] || r[3] > box[1] + box[3]) return null;
    if (taken.some((q) => r[0] < q[2] && r[2] > q[0] && r[1] < q[3] && r[3] > q[1])) return null;
    taken.push(r);
    return `<text x="${x.toFixed(0)}" y="${y.toFixed(0)}" font-size="${size.toFixed(1)}"${cls && ` class="${cls}"`}>${esc(t)}</text>`;
  };
  const texts = [];
  const regions = layer === 'regions' ? regionsFor(data, parent).map((r) => ({ ...r, at: project(r.lon, r.lat) })) : [];
  if (labels && !wide) {
    for (const r of [...regions].sort((a, b) => (b.name === selected) - (a.name === selected) || a.i - b.i).filter((q) => q.i < 3 || q.name === selected)) {
      // Passt der Name nicht, steht nur der Anteil in der Fläche.
      for (const [text, dy] of [`${r.name} ${de(r.percent)} %`, `${de(r.percent)} %`].flatMap((x) => [0.35, 1.6, -0.9].map((y) => [x, y]))) {
        const t = put(text, r.at[0], r.at[1] + fs * dy, fs * 0.95);
        if (t) { texts.push(t); break; }
      }
    }
    // Ländernamen blass zur Orientierung.
    if (regions.length) {
      for (const c of data.countries.filter((k) => !regions.some((r) => r.name === countryName(k.code)))) {
        const s = shapeOf(c.code);
        for (const dy of [0.3, 2, -1.6, 3.4, -3]) {
          const t = put(countryName(c.code), s.x, s.y + fs * dy, fs * 0.74, 'dim');
          if (t) { texts.push(t); break; }
        }
      }
    }
  }
  for (const p of places) {
    const t = put(p.name, p.x + fs * 0.6 + (p.name.length * fs * 0.8 * 0.56) / 2, p.y + fs * 0.28, fs * 0.8);
    if (t) texts.push(t);
  }
  if (labels && !wide) {
    for (const c of [...marks].sort((a, b) => (b.code === selected) - (a.code === selected) || b.level - a.level)) {
      const s = shapeOf(c.code);
      const size = c.level >= 3 ? fs : fs * 0.82;
      if (!s) continue;
      for (const dy of [0.35, 1.5, -0.9, 2.6, -2]) {
        const t = put(countryName(c.code), s.x, s.y + fs * dy, size);
        if (t) { texts.push(t); break; }
      }
    }
  }
  return `<svg class="omap" data-layer="${layer}" viewBox="${box.join(' ')}" role="img" aria-label="Karte: ${esc(LAYERS[layer])}. ${esc((regions.length ? regions.map((r) => `${r.name} ${de(r.percent)} %`) : marks.map((c) => countryName(c.code))).join(', '))}">
    <path class="oland" d="${land}"/>
    ${marks.map((c) => `<path class="ol ol${c.level}${c.code === selected ? ' on' : ''}" data-act="ork-land" data-code="${c.code}" d="${LAND[c.code]}"/>`).join('')}
    ${selected && by.has(selected) ? `<path class="osel" d="${LAND[selected]}"/>` : ''}
    ${[...regions].sort((a, b) => b.width * b.height - a.width * a.height).map((r) => `<ellipse class="oregion${r.name === selected ? ' on' : ''}" data-act="ork-region" data-name="${esc(r.name)}" style="--c:${regionColor(r.i)}" cx="0" cy="0" rx="${((r.width / 2) * unit).toFixed(1)}" ry="${((r.height / 2) * unit).toFixed(1)}" transform="translate(${r.at[0].toFixed(1)} ${r.at[1].toFixed(1)}) rotate(${r.turn})"/>`).join('')}
    <g class="oplace">${places.map((p) => `<circle cx="${p.x.toFixed(1)}" cy="${p.y.toFixed(1)}" r="${(fs * 0.24).toFixed(1)}"/>`).join('')}</g>
    <g class="olabel">${texts.join('')}</g>
  </svg>`;
}

// ---------- Ansicht ----------

const UI = { layer: null, code: null, wide: false, parent: null };
let APP = { chips: () => '', current: () => ({ name: '', data: null }), remove: () => {} };
export function setup(app) {
  APP = { ...APP, ...app };
}
export const resetView = () => Object.assign(UI, { layer: null, code: null, wide: false, parent: null });

function legend(layer) {
  const t = layer === 'all' ? LEVELS : LINE_LEVELS;
  return `<div class="oleg" data-layer="${layer}">${[4, 3, 2, 1].map((k) => `<span><i class="ol${k}"></i>${t[k]}</span>`).join('')}</div>`;
}

export function viewHerkunft() {
  const { name, data } = APP.current();
  const head = `<div class="title-row"><h1>Herkunft</h1></div>${APP.chips()}`;
  if (!data) {
    return `${head}<section class="card stack" style="gap:8px"><h2 class="sec" style="margin:0">Noch keine Herkunftsdaten</h2>
      <div class="small">Für ${esc(name)} ist noch nichts da. Unter „Profile …“ eine Profil-Datei mit Herkunft importieren.</div>
      <div class="tiny muted">Die Rohdatei eines DNA-Tests wird hier nicht ausgewertet. Henda zeigt nur ein fertiges Ergebnis.</div></section>`;
  }
  const layers = ['regions', 'all', ...data.lines.map((l) => l.side)].filter((l) => (l === 'regions' ? data.regions.length : layerCountries(data, l).length));
  const layer = layers.includes(UI.layer) ? UI.layer : layers[0] || 'all';
  const marks = layerCountries(data, layer);
  const sel = marks.find((c) => c.code === UI.code) || null;
  const parent = layer === 'regions' ? data.parents.find((p) => p.name === UI.parent) || null : null;
  const regions = layer === 'regions' ? regionsFor(data, parent?.name) : [];
  const reg = regions.find((r) => r.name === UI.code) || null;
  const words = layer === 'all' ? LEVELS : LINE_LEVELS;
  const line = data.lines.find((l) => l.side === layer);
  return `${head}
  <div class="stack">
    ${layers.length ? `<section class="card stack" style="gap:12px">
      ${data.headline ? `<div class="ohead">${esc(data.headline)}</div>` : ''}
      ${layers.length > 1 ? `<div class="seg pill-seg" role="group" aria-label="Karte zeigt">${layers.map((l) => `<button data-act="ork-ebene" data-id="${l}" aria-pressed="${l === layer}">${LAYERS[l]}</button>`).join('')}</div>` : ''}
      ${layer === 'regions' && data.parents.length ? `<div class="seg pill-seg" role="group" aria-label="Regionen von">${[null, ...data.parents].map((p) => `<button data-act="ork-eltern" data-name="${esc(p?.name || '')}" aria-pressed="${(p?.name || null) === (parent?.name || null)}">${p ? esc(p.name) : 'Beide'}</button>`).join('')}</div>` : ''}
      <div class="omapbox">${mapSVG(data, { layer, selected: reg?.name || sel?.code || null, wide: UI.wide, parent: parent?.name })}
        <button class="ozoom press" data-act="ork-zoom" aria-pressed="${UI.wide}">${UI.wide ? 'Näher' : 'Ganze Welt'}</button></div>
      ${layer === 'regions' ? '' : legend(layer)}
      <div class="oinfo" aria-live="polite">${reg
        ? `<b>${esc(reg.name)}</b> <span class="muted">· ${de(reg.percent)} %</span>${reg.note ? `<div class="small">${esc(reg.note)}</div>` : ''}`
        : sel
        ? `<b>${esc(countryName(sel.code))}</b> <span class="muted">· ${words[sel.level]}</span>${sel.note ? `<div class="small">${esc(sel.note)}</div>` : ''}`
        : `<span class="small muted">${layer === 'regions' ? 'Tippe auf eine Region.' : line ? esc(`${line.group}: tippe auf ein Land.`) : 'Tippe auf ein Land.'}</span>`}</div>
      <div class="pchips" style="flex-wrap:wrap;overflow:visible;padding:0">${regions.length ? regions.map((r) => `<button class="pchip press" data-act="ork-region" data-name="${esc(r.name)}" aria-pressed="${r.name === reg?.name}">${esc(r.name)}</button>`).join('') : ''}${marks.map((c) => `<button class="pchip press" data-act="ork-land" data-code="${c.code}" aria-pressed="${c.code === sel?.code}">${esc(countryName(c.code))}</button>`).join('')}</div>
    </section>` : ''}

    ${data.summary ? `<section class="card small">${esc(data.summary)}</section>` : ''}

    ${data.regions.length ? `<section class="card stack" style="gap:12px"><h2 class="sec" style="margin:0">Heutige Regionen</h2>
      ${data.regions.map((r, i) => `<div class="opart"><div class="between"><b>${esc(r.name)}</b><span class="num">${de(r.percent)} %</span></div>
        <div class="bar" role="presentation"><i style="width:${Math.max(1, r.percent)}%;background:${regionColor(i)}"></i></div>${r.note ? `<div class="small muted">${esc(r.note)}</div>` : ''}</div>`).join('')}</section>` : ''}

    ${data.parents.length ? `<section class="card stack" style="gap:16px"><h2 class="sec" style="margin:0">Nach Eltern getrennt</h2>
      ${data.parents.map((p) => {
        const own = regionsFor(data, p.name).sort((a, b) => b.percent - a.percent);
        const sum = own.reduce((t, r) => t + r.percent, 0);
        return `<div class="opart"><div class="between"><b>${esc(p.name)}</b><span class="tiny muted">${p.side ? (p.side === 'father' ? 'Vater' : 'Mutter') : 'Vater oder Mutter: unklar'}</span></div>
          <div class="osplit" role="presentation">${own.map((r) => `<i style="flex:${(r.percent / sum).toFixed(4)};background:${regionColor(r.i)}"></i>`).join('')}</div>
          ${own.map((r) => `<div class="between small"><span><i class="odot" style="background:${regionColor(r.i)}"></i>${esc(r.name)}</span><span class="num">${de(r.percent)} %</span></div>`).join('')}
          ${p.note ? `<div class="small muted">${esc(p.note)}</div>` : ''}
          <button class="btn" style="align-self:flex-start;min-height:36px" data-act="ork-eltern" data-name="${esc(p.name)}" data-top="1">Auf der Karte</button></div>`;
      }).join('')}
      <div class="tiny muted">Anteile an deiner ganzen DNA. Jeder Elternteil gibt etwa die Hälfte.</div></section>` : ''}

    ${data.parts.length ? `<section class="card stack" style="gap:12px"><h2 class="sec" style="margin:0">Alte Bausteine</h2>
      ${data.parts.map((p) => `<div class="opart"><div class="between"><b>${esc(p.name)}</b><span class="num">${de(p.percent)} %${p.plusMinus ? `<span class="tiny muted"> ± ${de(p.plusMinus)}</span>` : ''}</span></div>
        <div class="bar" role="presentation"><i style="width:${Math.max(1, p.percent)}%"></i></div>${p.note ? `<div class="small muted">${esc(p.note)}</div>` : ''}</div>`).join('')}
      <div class="tiny muted">Das sind sehr alte Bausteine, keine Länder und keine einzelnen Großeltern.</div></section>` : ''}

    ${data.lines.map((l) => `<section class="card stack" style="gap:6px"><h2 class="sec" style="margin:0">${l.side === 'father' ? 'Vaterlinie' : 'Mutterlinie'}</h2>
      <div class="between" style="align-items:baseline;gap:12px"><div class="big-t">${esc(l.group)}</div>${l.countries.length ? `<button class="btn" style="min-height:36px" data-act="ork-ebene" data-id="${l.side}" data-top="1">Auf der Karte</button>` : ''}</div>
      ${l.title ? `<b>${esc(l.title)}</b>` : ''}${l.note ? `<div class="small">${esc(l.note)}</div>` : ''}</section>`).join('')}

    ${Object.keys(FROM).filter((k) => data.facts.some((f) => f.from === k)).map((k) => `<section class="card stack" style="gap:10px"><h2 class="sec" style="margin:0">${FROM[k]}</h2>
      ${data.facts.filter((f) => f.from === k).map((f) => `<div class="ofact"><div class="between" style="gap:10px"><b>${esc(f.title)}</b><span class="tiny muted">${SURE[f.sure]}</span></div>
        ${f.value ? `<div>${esc(f.value)}</div>` : ''}${f.note ? `<div class="small muted">${esc(f.note)}</div>` : ''}</div>`).join('')}</section>`).join('')}

    <section class="card stack small" style="gap:6px"><h2 class="sec" style="margin:0">Wie genau ist das?</h2>
      <div>${esc(data.limits || 'Eine Schätzung. Die DNA zeigt, welchen heutigen Gruppen jemand ähnelt. Ein genaues Land kann sie nicht nennen.')}</div>
      <div class="tiny muted">${[data.source, dateDE(data.date) && `Stand ${dateDE(data.date)}`, 'Grenzen vereinfacht (Natural Earth)'].filter(Boolean).map(esc).join(' · ')}</div>
      <button class="btn danger" style="align-self:flex-start;min-height:36px" data-act="ork-weg">Herkunft entfernen</button></section>
  </div>`;
}

export const PARENTS = { herkunft: 'koerper' };
// app.js zeichnet nach jeder Aktion neu.
export const actions = {
  'ork-ebene': (el) => {
    UI.layer = el.dataset.id;
    UI.code = null;
    if (el.dataset.top) setTimeout(() => document.querySelector('.omapbox')?.scrollIntoView({ block: 'center' }), 0);
  },
  'ork-eltern': (el) => {
    UI.layer = 'regions';
    UI.parent = el.dataset.name || null;
    UI.code = null;
    if (el.dataset.top) setTimeout(() => document.querySelector('.omapbox')?.scrollIntoView({ block: 'center' }), 0);
  },
  'ork-land': (el) => {
    UI.code = UI.code === el.dataset.code ? null : el.dataset.code;
  },
  'ork-region': (el) => {
    UI.code = UI.code === el.dataset.name ? null : el.dataset.name;
  },
  'ork-weg': () => {
    if (confirm('Herkunft dieser Person von diesem Gerät entfernen?')) APP.remove();
  },
  'ork-zoom': () => {
    UI.wide = !UI.wide;
  },
};
