// Interaktive SVG-Diagramme (ohne Bibliothek): Fadenkreuz beim Antippen/Ziehen,
// Zoom mit zwei Fingern, Mausrad oder Knöpfen, Verschieben mit zwei Fingern oder Knöpfen.
// Eine Ansicht liefert eine Beschreibung (spec); chart.js zeichnet und hält den Zoom-Zustand,
// ohne die ganze Seite neu zu zeichnen.

const charts = new Map(); // id → {spec, view:[a,b]}
const esc = (s) => String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]);
const fin = Number.isFinite;

const W = 340;
const PAD = { l: 34, r: 10, t: 10, b: 22 };

/**
 * spec: {
 *   id, height, x:[min,max], y:[min,max] | null (auto), zoom: bool,
 *   lines: [{pts:[{x,y}], color, width, dots:bool, dotColor?(pt)}],
 *   band: {lo, hi} (Referenzbereich, optional),
 *   steps: [{x0,x1,level,color}] mit levels: [Beschriftungen von oben nach unten] (Hypnogramm),
 *   xTicks(a,b) → [{x,label}], yFmt(v), readout(x) → HTML (Fadenkreuz-Text),
 *   snap: 'nearest' (auf nächsten Punkt der ersten Linie) | 'free'
 * }
 */
export function render(spec) {
  const prev = charts.get(spec.id);
  const full = spec.x;
  let view = prev?.view && prev.full?.[0] === full[0] && prev.full?.[1] === full[1] ? prev.view : full.slice();
  charts.set(spec.id, { spec, view, full, cross: null });
  const h = spec.height || 180;
  return `<div class="ichart" data-chart="${esc(spec.id)}">
    <div class="ichart-read small" aria-live="polite">${spec.hint ? esc(spec.hint) : 'Antippen oder ziehen für genaue Werte'}</div>
    <svg viewBox="0 0 ${W} ${h}" width="100%" height="${h}" preserveAspectRatio="none" role="img" aria-label="${esc(spec.label || 'Diagramm')}">${inner(spec, view, null)}</svg>
    ${spec.zoom ? `<div class="ichart-zoom"><button class="btn" data-zoom="in" aria-label="Hineinzoomen">+</button><button class="btn" data-zoom="out" aria-label="Herauszoomen">−</button><button class="btn" data-zoom="left" aria-label="Nach links">◀</button><button class="btn" data-zoom="right" aria-label="Nach rechts">▶</button><button class="btn" data-zoom="reset">Alles</button></div>` : ''}
  </div>`;
}

function yDomain(spec, view) {
  if (spec.y) return spec.y;
  const ys = [];
  for (const l of spec.lines || []) for (const p of l.pts) if (p.x >= view[0] && p.x <= view[1] && fin(p.y)) ys.push(p.y);
  if (spec.band) [spec.band.lo, spec.band.hi].forEach((v) => fin(v) && ys.push(v));
  for (const b of spec.bars || []) if (b.x1 >= view[0] && b.x0 <= view[1]) ys.push(b.y0, b.y1);
  if (!ys.length) return [0, 1];
  let lo = Math.min(...ys);
  let hi = Math.max(...ys);
  if (lo === hi) {
    lo -= Math.abs(lo) * 0.1 || 1;
    hi += Math.abs(hi) * 0.1 || 1;
  }
  const pad = (hi - lo) * 0.12;
  return [lo - pad, hi + pad];
}

function inner(spec, view, crossX) {
  const h = spec.height || 180;
  const [a, b] = view;
  const bEnd = b;
  const sx = (x) => PAD.l + ((x - a) / (b - a || 1)) * (W - PAD.l - PAD.r);
  let svg = '';
  const plotH = h - PAD.t - PAD.b;
  if (spec.steps) {
    const levels = spec.levels || [];
    const rowH = plotH / Math.max(1, levels.length);
    levels.forEach((lab, i) => {
      svg += `<text x="2" y="${PAD.t + rowH * i + rowH / 2 + 3}" class="ich-ax">${esc(lab)}</text><line x1="${PAD.l}" x2="${W - PAD.r}" y1="${PAD.t + rowH * (i + 1)}" y2="${PAD.t + rowH * (i + 1)}" class="ich-grid"/>`;
    });
    for (const s of spec.steps) {
      if (s.x1 < a || s.x0 > b) continue;
      const x0 = Math.max(sx(s.x0), PAD.l);
      const x1 = Math.min(sx(s.x1), W - PAD.r);
      svg += `<rect x="${x0.toFixed(1)}" y="${(PAD.t + rowH * s.level + 2).toFixed(1)}" width="${Math.max(0.6, x1 - x0).toFixed(1)}" height="${(rowH - 4).toFixed(1)}" rx="2" fill="${s.color}"/>`;
    }
  } else {
    const [lo, hi] = yDomain(spec, view);
    const sy = (y) => PAD.t + (1 - (y - lo) / (hi - lo || 1)) * plotH;
    if (spec.band && (fin(spec.band.lo) || fin(spec.band.hi))) {
      const y1 = sy(fin(spec.band.hi) ? Math.min(spec.band.hi, hi) : hi);
      const y0 = sy(fin(spec.band.lo) ? Math.max(spec.band.lo, lo) : lo);
      svg += `<rect x="${PAD.l}" y="${y1.toFixed(1)}" width="${W - PAD.l - PAD.r}" height="${Math.max(0, y0 - y1).toFixed(1)}" class="ich-band"/>`;
    }
    for (let i = 0; i <= 3; i++) {
      const v = lo + ((hi - lo) * i) / 3;
      svg += `<line x1="${PAD.l}" x2="${W - PAD.r}" y1="${sy(v).toFixed(1)}" y2="${sy(v).toFixed(1)}" class="ich-grid"/><text x="${PAD.l - 4}" y="${(sy(v) + 3).toFixed(1)}" text-anchor="end" class="ich-ax">${esc(spec.yFmt ? spec.yFmt(v) : Math.round(v))}</text>`;
    }
    const clip = `c-${String(spec.id).replace(/[^a-z0-9-]/gi, '')}`;
    svg += `<defs><clipPath id="${clip}"><rect x="${PAD.l - 6}" y="0" width="${W - PAD.l - PAD.r + 12}" height="${h}"/></clipPath></defs><g clip-path="url(#${clip})">`;
    // Balken (z. B. Schlafenszeit je Nacht, Kalorien je Mahlzeit): {x0,x1,y0,y1,color}; der unter dem Fadenkreuz wird hervorgehoben.
    for (const b of spec.bars || []) {
      if (b.x1 < a || b.x0 > bEnd) continue;
      const x0 = sx(b.x0);
      const x1 = sx(b.x1);
      const yt = sy(Math.max(b.y0, b.y1));
      const yb = sy(Math.min(b.y0, b.y1));
      const on = crossX !== null && crossX !== undefined && crossX >= b.x0 && crossX <= b.x1;
      svg += `<rect x="${(x0 + 1).toFixed(1)}" y="${yt.toFixed(1)}" width="${Math.max(1, x1 - x0 - 2).toFixed(1)}" height="${Math.max(1.5, yb - yt).toFixed(1)}" rx="3" fill="${b.color}" opacity="${on || crossX === null || crossX === undefined ? 1 : 0.45}"${on ? ' stroke="#f4f4f5" stroke-width="1.5"' : ''}/>`;
    }
    for (const l of spec.lines || []) {
      const pts = l.pts.filter((p) => fin(p.y));
      const visible = [];
      for (let i = 0; i < pts.length; i++) {
        if (pts[i].x >= a && pts[i].x <= b) visible.push(pts[i]);
        else if (pts[i].x < a && pts[i + 1]?.x >= a) visible.push(pts[i]);
        else if (pts[i].x > b && pts[i - 1]?.x <= b) visible.push(pts[i]);
      }
      // Lücken (gap in x-Einheiten) unterbrechen die Linie.
      let d = '';
      visible.forEach((p, i) => {
        const gap = l.gap && i && p.x - visible[i - 1].x > l.gap;
        d += `${i === 0 || gap ? 'M' : 'L'}${sx(p.x).toFixed(1)},${sy(p.y).toFixed(1)}`;
      });
      if (d) svg += `<path d="${d}" fill="none" stroke="${l.color}" stroke-width="${l.width || 2}" stroke-linejoin="round" stroke-linecap="round"/>`;
      if (l.dots) for (const p of visible) svg += `<circle cx="${sx(p.x).toFixed(1)}" cy="${sy(p.y).toFixed(1)}" r="4" fill="${l.dotColor ? l.dotColor(p) : l.color}" stroke="#070708" stroke-width="1.5"/>`;
    }
    svg += '</g>';
  }
  for (const tk of spec.xTicks ? spec.xTicks(a, b) : []) {
    if (tk.x < a || tk.x > b) continue;
    svg += `<text x="${sx(tk.x).toFixed(1)}" y="${h - 6}" text-anchor="middle" class="ich-ax">${esc(tk.label)}</text>`;
  }
  if (crossX !== null && crossX !== undefined) {
    const x = sx(crossX);
    svg += `<line x1="${x.toFixed(1)}" x2="${x.toFixed(1)}" y1="${PAD.t}" y2="${h - PAD.b}" class="ich-cross"/>`;
    if (!spec.steps && spec.lines?.length) {
      const [lo, hi] = yDomain(spec, view);
      const sy = (y) => PAD.t + (1 - (y - lo) / (hi - lo || 1)) * plotH;
      for (const l of spec.lines) {
        const p = nearest(l.pts, crossX);
        if (p && fin(p.y) && Math.abs(p.x - crossX) <= (l.maxSnap ?? Infinity)) svg += `<circle cx="${sx(p.x).toFixed(1)}" cy="${sy(p.y).toFixed(1)}" r="6" fill="none" stroke="#f4f4f5" stroke-width="2"/>`;
      }
    }
  }
  return svg;
}

export function nearest(pts, x) {
  let best = null;
  for (const p of pts) if (fin(p.y) && (!best || Math.abs(p.x - x) < Math.abs(best.x - x))) best = p;
  return best;
}

function redraw(el, c, follow = true) {
  el.querySelector('svg').innerHTML = inner(c.spec, c.view, c.cross);
  const read = el.querySelector('.ichart-read');
  if (c.cross !== null && c.spec.readout) read.innerHTML = c.spec.readout(c.cross);
  // Diagramme derselben Gruppe (z. B. Hypnogramm + Puls einer Nacht) zoomen und zeigen gemeinsam.
  if (follow && c.spec.group) {
    for (const [id, o] of charts) {
      if (o === c || o.spec.group !== c.spec.group) continue;
      const other = document.querySelector(`[data-chart="${CSS.escape(id)}"]`);
      if (!other) continue;
      o.view = c.view.slice();
      o.cross = c.cross;
      redraw(other, o, false);
    }
  }
}

function clampView(c, a, b) {
  const [fa, fb] = c.full;
  const minSpan = c.spec.minSpan || (fb - fa) / 40;
  let span = Math.max(minSpan, Math.min(fb - fa, b - a));
  let na = a;
  if (na < fa) na = fa;
  if (na + span > fb) na = fb - span;
  return [na, na + span];
}

function xAt(el, c, clientX) {
  const r = el.querySelector('svg').getBoundingClientRect();
  const px = ((clientX - r.left) / r.width) * W;
  const f = (px - PAD.l) / (W - PAD.l - PAD.r);
  return c.view[0] + Math.max(0, Math.min(1, f)) * (c.view[1] - c.view[0]);
}

function setCross(el, c, x) {
  if (c.spec.snap === 'bar' && c.spec.bars?.length) {
    const vis = c.spec.bars.filter((q) => q.x1 >= c.view[0] && q.x0 <= c.view[1]);
    const hit = vis.find((q) => x >= q.x0 && x <= q.x1) || vis.reduce((best, q) => (!best || Math.abs((q.x0 + q.x1) / 2 - x) < Math.abs((best.x0 + best.x1) / 2 - x) ? q : best), null);
    if (hit) x = (hit.x0 + hit.x1) / 2;
  }
  if (c.spec.snap === 'nearest' && c.spec.lines?.[0]) {
    const p = nearest(c.spec.lines[0].pts.filter((q) => q.x >= c.view[0] && q.x <= c.view[1]), x);
    if (p) x = p.x;
  }
  c.cross = x;
  redraw(el, c);
}

function zoomAt(el, c, center, factor) {
  const [a, b] = c.view;
  const na = center - (center - a) * factor;
  const nb = center + (b - center) * factor;
  c.view = clampView(c, na, nb);
  redraw(el, c);
}

/** Einmal aufrufen: verteilt Zeiger-, Rad- und Knopfereignisse an die Diagramme. */
export function bind(root = document) {
  const touches = new Map();
  let pinch = null;
  const find = (target) => {
    const el = target.closest?.('[data-chart]');
    const c = el && charts.get(el.dataset.chart);
    return c ? [el, c] : [null, null];
  };
  root.addEventListener('pointerdown', (ev) => {
    const [el, c] = find(ev.target);
    if (!el || ev.target.closest('.ichart-zoom')) return;
    touches.set(ev.pointerId, ev.clientX);
    el.setPointerCapture?.(ev.pointerId);
    if (touches.size === 2 && c.spec.zoom) {
      const xs = [...touches.values()];
      pinch = { el, c, dist: Math.abs(xs[0] - xs[1]) || 1, view: c.view.slice(), center: xAt(el, c, (xs[0] + xs[1]) / 2), mid: (xs[0] + xs[1]) / 2 };
      return;
    }
    setCross(el, c, xAt(el, c, ev.clientX));
  });
  root.addEventListener('pointermove', (ev) => {
    const [el, c] = find(ev.target);
    if (!el || !touches.has(ev.pointerId)) {
      if (el && ev.pointerType === 'mouse' && !ev.target.closest('.ichart-zoom')) setCross(el, c, xAt(el, c, ev.clientX));
      return;
    }
    touches.set(ev.pointerId, ev.clientX);
    if (pinch && touches.size === 2) {
      const xs = [...touches.values()];
      const dist = Math.abs(xs[0] - xs[1]) || 1;
      const f = pinch.dist / dist;
      const [a, b] = pinch.view;
      const span = (b - a) * f;
      const r = el.querySelector('svg').getBoundingClientRect();
      const shift = ((((xs[0] + xs[1]) / 2 - pinch.mid) / r.width) * (b - a));
      const left = pinch.center - (pinch.center - a) * f - shift;
      c.view = clampView(c, left, left + span);
      redraw(el, c);
      return;
    }
    setCross(el, c, xAt(el, c, ev.clientX));
  });
  const end = (ev) => {
    touches.delete(ev.pointerId);
    if (touches.size < 2) pinch = null;
  };
  root.addEventListener('pointerup', end);
  root.addEventListener('pointercancel', end);
  root.addEventListener(
    'wheel',
    (ev) => {
      const [el, c] = find(ev.target);
      if (!el || !c.spec.zoom) return;
      ev.preventDefault();
      if (Math.abs(ev.deltaX) > Math.abs(ev.deltaY)) {
        const span = c.view[1] - c.view[0];
        c.view = clampView(c, c.view[0] + (ev.deltaX / 300) * span, c.view[1] + (ev.deltaX / 300) * span);
        redraw(el, c);
      } else zoomAt(el, c, xAt(el, c, ev.clientX), ev.deltaY > 0 ? 1.25 : 0.8);
    },
    { passive: false },
  );
  root.addEventListener('click', (ev) => {
    const btn = ev.target.closest('[data-zoom]');
    if (!btn) return;
    const [el, c] = find(btn);
    if (!el) return;
    ev.preventDefault();
    ev.stopPropagation();
    const [a, b] = c.view;
    const span = b - a;
    const mid = c.cross ?? (a + b) / 2;
    if (btn.dataset.zoom === 'in') zoomAt(el, c, mid, 0.5);
    else if (btn.dataset.zoom === 'out') zoomAt(el, c, mid, 2);
    else if (btn.dataset.zoom === 'left') (c.view = clampView(c, a - span * 0.4, b - span * 0.4)), redraw(el, c);
    else if (btn.dataset.zoom === 'right') (c.view = clampView(c, a + span * 0.4, b + span * 0.4)), redraw(el, c);
    else (c.view = c.full.slice()), redraw(el, c);
  }, true);
}

/** Für Tests: aktuellen Ausschnitt eines Diagramms. */
export const viewOf = (id) => charts.get(id)?.view;

/** Balken, der an Position x liegt (für Anzeigen). */
export const barAt = (bars, x) => (bars || []).find((q) => x >= q.x0 && x <= q.x1) || null;
