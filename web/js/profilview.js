// Ansichten für Profile und Laborverlauf (Henda Web 1.6, Gleichstand mit der iPhone-App 0.5).

import * as P from './profiles.js';
import * as CH from './chart.js';

const esc = (s) => String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]);
const dateDE = (k) => (k ? `${k.slice(8, 10)}.${k.slice(5, 7)}.${k.slice(0, 4)}` : '');
const ls = () => localStorage;
const DAY = 86400000;
const t = (date) => Date.parse(`${date}T12:00:00Z`);

const UI = { marker: null, msg: null, group: null, adding: false };
let APP = { render: () => {}, go: () => {} };

export function setup(app) {
  APP = { ...APP, ...app };
}

export const activeProfile = () => P.active(ls());
export const activeLabs = () => P.labsOf(ls(), P.activeId(ls()));

// ---------- Profil-Umschalter ----------

export function chips({ manage = true } = {}) {
  const list = P.profiles(ls());
  const id = P.activeId(ls());
  return `<div class="pchips" role="group" aria-label="Profil wählen">${list
    .map((p) => `<button class="pchip press" data-act="pf-switch" data-id="${esc(p.id)}" aria-pressed="${p.id === id}">${esc(p.name || P.RELATIONS[p.relation] || 'Profil')}</button>`)
    .join('')}${manage ? '<button class="pchip press" data-act="go" data-view="profil" aria-label="Profile verwalten">Profile …</button>' : ''}</div>`;
}

// ---------- Profil verwalten ----------

const field = (label, key, value, type = 'text', extra = '') =>
  `<label class="field">${label}<input type="${type}" data-pf="${key}" value="${esc(value ?? '')}" ${extra}></label>`;
const area = (label, key, value, ph = '') => `<label class="field">${label}<textarea rows="2" data-pf="${key}" placeholder="${esc(ph)}">${esc(value ?? '')}</textarea></label>`;

/** Was „KI fragen“ von einem Profil an Google schickt (für die Anzeige). */
export const AI_SENDS = 'Name, Alter, Geschlecht, Größe, Gewicht, Ziele, Diagnosen, Medikamente, Allergien, Essensvorlieben, Notizen, alle Laborwerte mit Datum und Referenz, DNA-Hinweise, Henda-Alter und (nur beim Profil „auf diesem Gerät“) Schlaf-, Puls- und Schrittwerte der letzten Wochen';

export function viewProfil() {
  const p = activeProfile();
  const labs = activeLabs();
  const days = P.drawDays(labs);
  const age = P.ageOf(p.birthDate);
  return `<div class="title-row"><h1>Profile</h1></div>
  ${chips({ manage: false })}
  <div class="stack">
    <section class="card stack" style="gap:10px">
      <h2 class="sec" style="margin:0">${esc(p.name || 'Profil')}${age !== null ? ` · ${age} Jahre` : ''}</h2>
      <div class="grid2">
        ${field('Name', 'name', p.name)}
        <label class="field">Beziehung<select data-pf="relation">${Object.entries(P.RELATIONS).map(([k, v]) => `<option value="${k}" ${p.relation === k ? 'selected' : ''}>${v}</option>`).join('')}</select></label>
        ${field('Geburtsdatum', 'birthDate', p.birthDate, 'date')}
        <label class="field">Geschlecht<select data-pf="sex">${Object.entries(P.SEXES).map(([k, v]) => `<option value="${k}" ${p.sex === k ? 'selected' : ''}>${v}</option>`).join('')}</select></label>
        ${field('Größe (cm)', 'heightCm', p.heightCm, 'number', 'inputmode="numeric" min="50" max="230"')}
        ${field('Gewicht (kg)', 'weightKg', p.weightKg, 'number', 'inputmode="decimal" min="20" max="300" step="0.1"')}
      </div>
      ${area('Ziele', 'goals', p.goals, 'z. B. Blutzucker senken, fitter werden')}
      ${area('Diagnosen', 'diagnoses', p.diagnoses, 'z. B. Bluthochdruck')}
      ${area('Medikamente', 'medications', p.medications, 'Name, Dosis')}
      ${area('Allergien / Unverträglichkeiten', 'allergies', p.allergies, 'z. B. Nüsse, Laktose')}
      ${area('Essensvorlieben', 'foodPrefs', p.foodPrefs, 'z. B. vegetarisch, kein Fisch')}
      ${area('Notizen', 'notes', p.notes)}
      <label class="check">Das ist mein Profil auf diesem Gerät<input type="checkbox" data-pf="thisDevice" ${p.thisDevice ? 'checked' : ''}></label>
      <div class="tiny muted">Ehrlich: Live-Puls (Pulsoid/Bluetooth), Apple Health, Google Health und WHOOP-Importe gehören immer zum Profil „auf diesem Gerät“ – nicht zu Vater oder Mutter. Für andere Profile zählen nur deren Laborwerte, DNA und Angaben.</div>
    </section>

    <section class="card stack" style="gap:8px">
      <h2 class="sec" style="margin:0">KI fragen (Gemini)</h2>
      <label class="check">Profil an Google schicken, wenn ich „KI fragen“ nutze<input type="checkbox" data-pf="aiShare" ${p.aiShare ? 'checked' : ''}></label>
      <div class="tiny muted">Gesendet wird dann: ${esc(AI_SENDS)}. Es geht direkt von diesem Browser an Google (Gemini, dein eigener Schlüssel), nicht an Henda. Ohne Haken bekommt die KI nur deine Frage.</div>
    </section>

    <section class="card stack" style="gap:10px">
      <h2 class="sec" style="margin:0">Laborwerte importieren</h2>
      <div class="small muted">CSV mit Kopfzeile <span class="num tiny" style="word-break:break-all">${P.CSV_COLUMNS.join(', ')}</span> (Komma oder Semikolon) oder eine Henda-Profil-Datei (JSON). Bleibt auf deinem Gerät (und in deinem Drive, wenn Sync an ist).</div>
      <div class="grid2">
        <label class="btn primary" style="position:relative;text-align:center">CSV für ${esc(p.name || 'Profil')}<input type="file" accept=".csv,text/csv,text/plain" data-import="labcsv" style="position:absolute;inset:0;opacity:0"></label>
        <label class="btn" style="position:relative;text-align:center">Profil-Datei<input type="file" accept=".json,application/json" data-import="profilefile" style="position:absolute;inset:0;opacity:0"></label>
      </div>
      ${UI.msg ? `<div class="small" style="color:${UI.msg.ok ? 'var(--green)' : 'var(--red)'};white-space:pre-line">${esc(UI.msg.text)}</div>` : ''}
      <div class="tiny muted">${labs.length} Werte an ${days.length} Abnahmetagen${days.length ? ` (${dateDE(days.at(-1).date)} – ${dateDE(days[0].date)})` : ''}.</div>
      <div class="grid2"><button class="btn" data-act="pf-export" ${labs.length || p.name ? '' : 'disabled'}>Profil-Datei sichern</button><button class="btn" data-act="go" data-view="labor" ${labs.length ? '' : 'disabled'}>Laborverlauf</button></div>
    </section>

    <section class="card stack" style="gap:8px">
      <h2 class="sec" style="margin:0">Neues Profil</h2>
      <div class="grid2">
        <button class="btn" data-act="pf-add" data-rel="father">+ Vater</button>
        <button class="btn" data-act="pf-add" data-rel="mother">+ Mutter</button>
        <button class="btn" data-act="pf-add" data-rel="other">+ Andere Person</button>
        ${P.profiles(ls()).length > 1 ? `<button class="btn danger" data-act="pf-delete">Profil löschen</button>` : '<span></span>'}
      </div>
    </section>
  </div>`;
}

// ---------- Laborverlauf ----------

const CMP = (c) => (c ? `<span class="cmp" style="color:${P.CMP_COLOR[c]}">${c === 'better' ? '▲ ' : c === 'worse' ? '▼ ' : ''}${P.CMP_LABEL[c]}</span>` : '');

function labRow(r) {
  return `<button class="lab-row press" data-act="lab-open" data-key="${esc(r.key)}">
    <span><b style="font-size:14px">${esc(r.name)}</b></span>
    <span class="v" style="color:${P.FLAG_COLOR[r.flag]}">${esc(P.shown(r.last))} <span class="tiny muted" style="font-weight:400">${esc(r.unit)}</span></span>
    <span class="s"><span>${dateDE(r.last.date)}</span><span style="color:${P.FLAG_COLOR[r.flag]}">${P.FLAG_LABEL[r.flag]}</span>${r.vsPrev ? `<span>ggü. vorher: ${CMP(r.vsPrev)}</span>` : ''}<span>${r.n} Werte</span></span>
  </button>`;
}

export function viewLabor() {
  const p = activeProfile();
  const labs = activeLabs();
  if (!labs.length) {
    return `<div class="title-row"><h1>Laborwerte</h1></div>${chips()}<section class="card stack small muted">Für ${esc(p.name)} sind noch keine Laborwerte da. Unter „Profile …“ eine CSV oder Profil-Datei importieren.</section>`;
  }
  const rows = P.overview(labs);
  const ch = P.changes(rows);
  const days = P.drawDays(labs);
  const groups = P.groups(rows);
  const off = rows.filter((r) => ['high', 'low', 'borderline'].includes(r.flag));
  const yearsCmp = (y) => {
    const list = rows.filter((r) => r.vsYears[y]);
    const b = list.filter((r) => r.vsYears[y].cmp === 'better').length;
    const w = list.filter((r) => r.vsYears[y].cmp === 'worse').length;
    return list.length ? `<div class="between small"><span>vs. vor ${y} ${y === 1 ? 'Jahr' : 'Jahren'} (${list.length} Marker)</span><span><span style="color:var(--green)">${b} besser</span> · <span style="color:var(--red)">${w} schlechter</span></span></div>` : '';
  };
  return `<div class="title-row"><h1>Laborwerte</h1></div>
  ${chips()}
  <div class="stack">
    <section class="card stack" style="gap:8px">
      <div class="between"><h2 class="sec" style="margin:0">Überblick</h2><span class="tiny muted">${rows.length} Marker · ${days.length} Abnahmetage</span></div>
      <div class="small">Letzte Abnahme <b>${dateDE(days[0].date)}</b>${days[0].labs.length ? ` (${esc(days[0].labs.join(', '))})` : ''}. ${off.length ? `<span style="color:var(--yellow)">${off.length} außerhalb des Referenzbereichs.</span>` : 'Alles im Referenzbereich.'}</div>
      ${yearsCmp(1)}${yearsCmp(3)}${yearsCmp(5)}
      <div class="tiny muted">„Besser“ = näher am Referenzbereich als der Vergleichswert. Referenzen stammen aus der Datei (je Labor verschieden). Kein Befund – auffällige Werte mit Ärztin oder Arzt besprechen.</div>
    </section>
    ${ch.worse.length ? `<section class="card stack" style="gap:2px"><h2 class="sec" style="margin:0 0 6px;color:var(--red)">Verschlechtert seit dem letzten Wert</h2>${ch.worse.map(labRow).join('')}</section>` : ''}
    ${ch.better.length ? `<section class="card stack" style="gap:2px"><h2 class="sec" style="margin:0 0 6px;color:var(--green)">Verbessert seit dem letzten Wert</h2>${ch.better.map(labRow).join('')}</section>` : ''}
    ${groups.map((g) => `<section class="card stack" style="gap:2px"><div class="between" style="margin-bottom:6px"><h2 class="sec" style="margin:0">${esc(g.name)}</h2>${g.off ? `<span class="pill warn">${g.off} auffällig</span>` : '<span class="pill ok">ok</span>'}</div>${g.items.map(labRow).join('')}</section>`).join('')}
  </div>`;
}

function yearTicks(a, b) {
  const out = [];
  const y0 = new Date(a).getUTCFullYear();
  const y1 = new Date(b).getUTCFullYear();
  const step = Math.max(1, Math.ceil((y1 - y0 + 1) / 6));
  for (let y = y0; y <= y1 + 1; y += step) out.push({ x: Date.UTC(y, 0, 1), label: String(y) });
  if (out.length < 2) {
    const d = new Date((a + b) / 2);
    return [{ x: (a + b) / 2, label: `${String(d.getUTCMonth() + 1).padStart(2, '0')}/${d.getUTCFullYear()}` }];
  }
  return out;
}

export function viewMarker() {
  const labs = activeLabs();
  const key = UI.marker;
  const s = P.series(labs, key);
  if (!s.length) return `<div class="title-row"><h1>Marker</h1></div><section class="card small muted">Kein Wert gefunden.</section>`;
  const last = s.at(-1);
  const row = P.overview(labs).find((r) => r.key === key);
  const pts = s.map((l) => ({ x: t(l.date), y: l.value, l }));
  const x0 = pts[0].x;
  const x1 = pts.at(-1).x;
  const pad = Math.max((x1 - x0) * 0.05, 20 * DAY);
  const unit = last.unit || '';
  const chart = CH.render({
    id: `lab-${key}`,
    label: `${last.name} Verlauf`,
    height: 200,
    x: [x0 - pad, x1 + pad],
    zoom: s.length > 3,
    minSpan: 60 * DAY,
    band: { lo: last.refMin, hi: last.refMax },
    lines: [{ pts, color: '#f4f4f5', width: 2, dots: true, dotColor: (p) => ({ ok: '#2fd673', borderline: '#f5c542', high: '#ef5350', low: '#f5c542', unknown: '#8d8d93' })[P.flag(p.l)] }],
    snap: 'nearest',
    xTicks: yearTicks,
    yFmt: (v) => (Math.abs(v) >= 100 ? Math.round(v) : v.toLocaleString('de-DE', { maximumFractionDigits: 1 })),
    readout: (x) => {
      const p = CH.nearest(pts, x);
      if (!p) return '';
      const l = p.l;
      return `<b>${esc(P.shown(l))} ${esc(l.unit || '')}</b> · ${dateDE(l.date)}${l.lab ? ` · ${esc(l.lab)}` : ''} · <span style="color:${P.FLAG_COLOR[P.flag(l)]}">${P.FLAG_LABEL[P.flag(l)]}</span>${l.reference ? ` · Ref. ${esc(l.reference)}` : ''}${l.note ? `<br><span class="tiny">${esc(l.note)}</span>` : ''}`;
    },
  });
  const cmpLine = (label, e, c) =>
    e ? `<div class="between small" style="padding:6px 0;border-top:1px solid var(--stroke)"><span>${label}<span class="tiny muted"> · ${dateDE(e.date)}</span></span><span><span class="num">${esc(P.shown(e))}</span> ${CMP(c)}</span></div>` : '';
  return `<div class="title-row"><h1 style="font-size:28px">${esc(last.name)}</h1></div>
  <div class="stack">
    <section class="card stack" style="gap:6px">
      <div class="between"><span class="small muted">${esc(last.group || '')}</span><span class="pill" style="color:${P.FLAG_COLOR[row.flag]};background:rgba(255,255,255,.06)">${P.FLAG_LABEL[row.flag]}</span></div>
      <div><b class="num" style="font-size:40px">${esc(P.shown(last))}</b> <span class="muted">${esc(unit)}</span></div>
      <div class="tiny muted">${dateDE(last.date)}${last.lab ? ` · ${esc(last.lab)}` : ''}${last.reference ? ` · Referenz ${esc(last.reference)}` : (Number.isFinite(last.refMin) || Number.isFinite(last.refMax)) ? ` · Referenz ${Number.isFinite(last.refMin) ? last.refMin : ''}–${Number.isFinite(last.refMax) ? last.refMax : ''}` : ''}</div>
      ${chart}
      <div class="tiny muted">Grünes Band = Referenzbereich des letzten Werts. Punkte: grün im Bereich, gelb grenzwertig/niedrig, rot hoch.</div>
    </section>
    <section class="card stack" style="gap:0">
      <h2 class="sec">Vergleich</h2>
      ${cmpLine('Vorheriger Wert', row.prev, row.vsPrev)}
      ${[1, 3, 5].map((y) => cmpLine(`Vor ${y} ${y === 1 ? 'Jahr' : 'Jahren'}`, row.vsYears[y]?.entry, row.vsYears[y]?.cmp)).join('')}
      ${!row.prev ? '<div class="small muted">Erst ein Wert – Vergleiche erscheinen ab der zweiten Abnahme.</div>' : ''}
    </section>
    <section class="card stack" style="gap:0">
      <h2 class="sec">Alle Werte</h2>
      ${s.slice().reverse().map((l) => `<div class="between small" style="padding:6px 0;border-top:1px solid var(--stroke)"><span>${dateDE(l.date)}${l.lab ? `<span class="tiny muted"> · ${esc(l.lab)}</span>` : ''}</span><span class="num" style="color:${P.FLAG_COLOR[P.flag(l)]}">${esc(P.shown(l))} ${esc(l.unit || '')}</span></div>`).join('')}
    </section>
  </div>`;
}

// ---------- Aktionen ----------

function download(name, obj) {
  const blob = new Blob([JSON.stringify(obj, null, 2)], { type: 'application/json' });
  const a = document.createElement('a');
  a.href = URL.createObjectURL(blob);
  a.download = name;
  a.click();
  setTimeout(() => URL.revokeObjectURL(a.href), 2000);
}

export const actions = {
  'pf-switch': (el) => {
    P.setActive(ls(), el.dataset.id);
    UI.msg = null;
    APP.onSwitch?.();
  },
  'pf-add': (el) => {
    const rel = el.dataset.rel;
    const p = P.newProfile({ relation: rel, name: rel === 'other' ? 'Neues Profil' : P.RELATIONS[rel], sex: rel === 'father' ? 'male' : rel === 'mother' ? 'female' : 'unspecified' });
    P.saveProfile(ls(), p);
    P.setActive(ls(), p.id);
    UI.msg = null;
  },
  'pf-delete': () => {
    const p = activeProfile();
    if (!confirm(`Profil „${p.name}“ mit allen Laborwerten löschen? (Mit Sync auch auf den anderen Geräten.)`)) return;
    P.removeProfile(ls(), p.id);
  },
  'pf-export': () => {
    const p = activeProfile();
    download(`henda-profil-${(p.name || 'profil').toLowerCase().replace(/[^a-z0-9äöüß]+/g, '-')}.json`, P.profileFile(p, activeLabs()));
  },
  'lab-open': (el) => {
    UI.marker = el.dataset.key;
    APP.go('marker');
  },
};

/** Eingaben im Profilformular. */
export function onChange(el) {
  const key = el.dataset.pf;
  if (!key) return false;
  const p = activeProfile();
  let v = el.type === 'checkbox' ? el.checked : el.value;
  if (['heightCm', 'weightKg'].includes(key)) v = v === '' ? null : Number(String(v).replace(',', '.'));
  const next = { ...p, [key]: v };
  if (key === 'thisDevice' && v) {
    // Nur ein Profil kann „auf diesem Gerät“ sein.
    for (const o of P.profiles(ls())) if (o.id !== p.id && o.thisDevice) P.saveProfile(ls(), { ...o, thisDevice: false });
  }
  P.saveProfile(ls(), next);
  APP.onProfileChange?.(next, key);
  return true;
}

export async function importFile(kind, file) {
  try {
    const text = await file.text();
    if (kind === 'labcsv') {
      const p = activeProfile();
      const r = P.labsFromCSV(text, p.id);
      if (!r.labs.length) throw new Error(r.skipped[0]?.reason || 'Keine Werte erkannt.');
      const m = P.mergeLabs(P.labs(ls()), r.labs);
      if (!P.saveLabs(ls(), m.list)) throw new Error('Speicher voll – Werte nicht gespeichert.');
      const skip = r.skipped.length ? `\n${r.skipped.length} Zeilen übersprungen, z. B. Zeile ${r.skipped[0].line}: ${r.skipped[0].reason}` : '';
      UI.msg = { ok: true, text: `${file.name}: ${r.labs.length} Werte für ${p.name} (${m.added} neu, ${m.replaced} aktualisiert).${skip}` };
    } else {
      const r = P.parseProfileFile(text);
      const existing = P.profiles(ls()).find((x) => x.id === r.profile.id);
      if (existing && !confirm(`Profil „${existing.name}“ gibt es schon. Mit der Datei aktualisieren?`)) return;
      P.saveProfile(ls(), existing ? { ...existing, ...r.profile, thisDevice: existing.thisDevice, aiShare: existing.aiShare } : r.profile);
      const m = P.mergeLabs(P.labs(ls()), r.labs);
      P.saveLabs(ls(), m.list);
      P.setActive(ls(), r.profile.id);
      UI.msg = { ok: true, text: `Profil „${r.profile.name}“ übernommen: ${r.labs.length} Laborwerte (${m.added} neu).` };
    }
  } catch (e) {
    UI.msg = { ok: false, text: e instanceof SyntaxError ? 'Die Datei ist kein lesbares JSON.' : e.message };
  }
  APP.render();
}

export const PARENTS = { profil: 'koerper', labor: 'koerper', marker: 'labor' };
