// Ansichten für Profile und Laborverlauf (Henda Web 1.6, Gleichstand mit der iPhone-App 0.5).

import * as P from './profiles.js';
import * as L from './labs.js';
import * as CH from './chart.js';

const esc = (s) => String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]);
const dateDE = (k) => (k ? `${k.slice(8, 10)}.${k.slice(5, 7)}.${k.slice(0, 4)}` : '');
const ls = () => localStorage;
const DAY = 86400000;

const UI = { marker: null, msg: null, medOpen: false };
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
    .map((p) => `<button class="pchip press" data-act="pf-switch" data-id="${esc(p.id)}" aria-pressed="${p.id === id}">${esc(p.name)}</button>`)
    .join('')}${manage ? '<button class="pchip press" data-act="go" data-view="profil" aria-label="Profile verwalten">Profile …</button>' : ''}</div>`;
}

// ---------- Profil verwalten ----------

const field = (label, key, value, type = 'text', extra = '') => `<label class="field">${label}<input type="${type}" data-pf="${key}" value="${esc(value ?? '')}" ${extra}></label>`;
const area = (label, key, value, ph = '') => `<label class="field">${label}<textarea rows="2" data-pf="${key}" placeholder="${esc(ph)}">${esc(value ?? '')}</textarea></label>`;
const toggles = (key, options, selected) =>
  `<div class="pchips" style="flex-wrap:wrap;overflow:visible">${Object.entries(options)
    .map(([k, v]) => `<button class="pchip press" data-act="pf-toggle" data-key="${key}" data-val="${k}" aria-pressed="${selected.includes(k)}">${esc(v)}</button>`)
    .join('')}</div>`;

/** Was „KI fragen“ von einem Profil an Google schickt (für die Anzeige). */
export const AI_SENDS =
  'Name, Alter, Geschlecht, Größe, Gewicht, Körperanalyse, Blutdruck, Ziele, Erkrankungen, Trainings-Einschränkungen, Diagnosen, Medikamente (mit Datum und Quelle), Allergien, Essensvorlieben, Notizen, alle Laborwerte mit Datum und Referenz, Gen-Hinweise, Henda-Alter und – nur beim Profil „auf diesem Gerät“ – Schlaf-, Puls- und Schrittwerte der letzten Wochen';

export function viewProfil() {
  const p = activeProfile();
  const labs = activeLabs();
  const days = L.drawDays(labs);
  const age = P.age(p);
  return `<div class="title-row"><h1>Profile</h1></div>
  ${chips({ manage: false })}
  <div class="stack">
    <section class="card stack" style="gap:10px">
      <h2 class="sec" style="margin:0">${esc(p.name)}${age !== null ? ` · ${age} Jahre` : ''}${p.isThisDevice ? ' · dieses Gerät' : ''}</h2>
      <div class="grid2">
        ${field('Name', 'name', p.name)}
        <label class="field">Geschlecht<select data-pf="sex">${Object.entries(P.SEXES).map(([k, v]) => `<option value="${k}" ${p.sex === k ? 'selected' : ''}>${v}</option>`).join('')}</select></label>
        ${field('Geburtsdatum', 'birthday', p.birthday, 'date')}
        ${field(`Alter${p.birthday ? ' (aus Geburtsdatum)' : ''}`, 'ageYears', p.birthday ? age : p.ageYears, 'number', `inputmode="numeric" min="1" max="120" ${p.birthday ? 'disabled' : ''}`)}
        ${field('Größe (cm)', 'heightCm', p.heightCm, 'number', 'inputmode="numeric" min="50" max="230"')}
        ${field('Gewicht (kg)', 'weightKg', p.weightKg, 'number', 'inputmode="decimal" min="20" max="300" step="0.1"')}
      </div>
      <div class="field">Ziele</div>${toggles('goals', P.GOALS, p.goals)}
      ${area('Ziel in eigenen Worten', 'goalNote', p.goalNote)}
      <div class="field">Erkrankungen (wirken auf Essensplan und Hinweise)</div>${toggles('conditions', P.CONDITIONS, p.conditions)}
      ${area('Weitere Diagnosen (Freitext)', 'diagnoses', p.diagnoses, 'z. B. Zustand nach …')}
      <div class="field">Einschränkungen beim Training</div>${toggles('restrictions', P.RESTRICTIONS, p.restrictions)}
      ${p.restrictions.length ? `<div class="tiny muted">${p.restrictions.map((r) => `<b>${esc(P.RESTRICTIONS[r])}:</b> ${esc(P.RESTRICTION_AVOID[r])}`).join('<br>')}. Allgemeine Hinweise, ersetzen keine ärztliche Freigabe.</div>` : ''}
    </section>

    <section class="card stack" style="gap:8px">
      <h2 class="sec" style="margin:0">Medikamente</h2>
      ${p.medicationList.length
        ? p.medicationList.map((m) => `<div class="between small" style="gap:8px;padding:6px 0;border-top:1px solid var(--stroke)">
            <span style="${m.active ? '' : 'color:var(--muted);text-decoration:line-through'}">${esc(P.medicationText(m))}</span>
            <span class="row" style="gap:6px;flex:none"><button class="btn" style="min-height:32px;padding:0 10px" data-act="med-toggle" data-id="${esc(m.id)}">${m.active ? 'Abgesetzt' : 'Wieder aktiv'}</button><button class="btn danger" style="min-height:32px;padding:0 10px" data-act="med-del" data-id="${esc(m.id)}" aria-label="Löschen">✕</button></span>
          </div>`).join('')
        : '<div class="small muted">Noch keine Medikamente eingetragen.</div>'}
      <details data-med-details ${UI.medOpen ? 'open' : ''}><summary class="small">Medikament hinzufügen</summary>
        <div class="stack" style="gap:8px;margin-top:8px">
          <div class="grid2">
            <label class="field">Name<input type="text" id="med-name" autocomplete="off"></label>
            <label class="field">Dosis<input type="text" id="med-dose" placeholder="z. B. 40 mg" autocomplete="off"></label>
            <label class="field">Einnahme<input type="text" id="med-schedule" placeholder="z. B. 1-0-0" autocomplete="off"></label>
            <label class="field">Seit / Stand<input type="date" id="med-since"></label>
          </div>
          <label class="field">Quelle<input type="text" id="med-source" placeholder="z. B. Arztbrief vom …" autocomplete="off"></label>
          <button class="btn" data-act="med-add">Hinzufügen</button>
        </div>
      </details>
      ${area('Medikamente – Freitext', 'medications', p.medications, 'z. B. bei Bedarf …')}
      <div class="tiny muted">Henda empfiehlt nie, Medikamente zu ändern; die Liste dient dem Bericht, dem Essensplan und „KI fragen“.</div>
    </section>

    <section class="card stack" style="gap:10px">
      <h2 class="sec" style="margin:0">Essen & Notizen</h2>
      <div class="field">Meiden (Allergien/Unverträglichkeiten)</div>${toggles('avoid', P.ALLERGENS, p.avoid)}
      ${area('Allergien – Notiz', 'allergiesNote', p.allergiesNote)}
      <label class="field">Ernährungsform<select data-pf="diet">${Object.entries(P.DIETS).map(([k, v]) => `<option value="${k}" ${p.diet === k ? 'selected' : ''}>${v}</option>`).join('')}</select></label>
      <div class="grid2">${area('Mag gern', 'foodLikes', p.foodLikes, 'z. B. Linsen, Fisch')}${area('Mag nicht', 'foodDislikes', p.foodDislikes, 'z. B. Pilze')}</div>
      ${area('Notizen', 'notes', p.notes)}
      ${(() => {
        const a = [...P.bodyOf(ls(), p.id)].reverse().find((b) => [b.visceralFat, b.muscleKg, b.leanKg, b.bodyFat].some(Number.isFinite));
        if (!a) return '';
        const parts = [];
        if (Number.isFinite(a.bodyFat)) parts.push(`Körperfett ${L.de(a.bodyFat, 1)} %`);
        if (Number.isFinite(a.visceralFat)) parts.push(`Viszeralfett ${L.de(a.visceralFat, 0)}`);
        if (Number.isFinite(a.muscleKg)) parts.push(`Muskelmasse ${L.de(a.muscleKg, 1)} kg`);
        if (Number.isFinite(a.leanKg)) parts.push(`fettfreie Masse ${L.de(a.leanKg, 1)} kg`);
        return `<div class="small">Körperanalyse ${dateDE(a.date)}${a.source ? ` (${esc(a.source)})` : ''}: ${parts.join(' · ')}<div class="tiny muted">Bioimpedanz-Waagen schätzen nur – Trend zählt mehr als der Einzelwert.</div></div>`;
      })()}
      <div class="tiny muted">Ehrlich: Live-Puls (Pulsoid/Bluetooth), Apple Health, Google Health und WHOOP-Importe gehören immer zum Profil „auf diesem Gerät“ (${esc(P.profiles(ls()).find((x) => x.isThisDevice)?.name || 'Ich')}) – nicht zu Vater oder Mutter. Für andere Profile zählen nur deren Laborwerte, Gen-Daten und Angaben.</div>
    </section>

    <section class="card stack" style="gap:8px">
      <h2 class="sec" style="margin:0">KI fragen (Gemini)</h2>
      <label class="check">Dieses Profil darf an Google gehen, wenn ich „KI fragen“ nutze<input type="checkbox" data-pf="aiSharing" ${p.aiSharing ? 'checked' : ''}></label>
      <div class="tiny muted">Gesendet wird dann: ${esc(AI_SENDS)}. Es geht direkt von diesem Browser an Google (Gemini, dein eigener Schlüssel unter „Mehr“), nicht an Henda. Ohne Haken bekommt die KI nur deine Frage.</div>
    </section>

    <section class="card stack" style="gap:10px">
      <h2 class="sec" style="margin:0">Profil und Laborwerte importieren</h2>
      <div class="small muted">CSV mit Kopfzeile <span class="num tiny" style="word-break:break-all">${L.CSV_HEADER.replace(/,/g, ', ')}</span> (Komma, Semikolon oder Tab; nur datum, wert und key oder name sind Pflicht) oder eine Henda-Profil-Datei (JSON aus der iPhone-App). Bleibt auf deinem Gerät – und in deinem Drive, wenn Sync an ist.</div>
      <div class="grid2">
        <label class="btn primary" style="position:relative;text-align:center">CSV für ${esc(p.name)}<input type="file" accept=".csv,text/csv,text/plain" data-import="labcsv" style="position:absolute;inset:0;opacity:0"></label>
        <label class="btn" style="position:relative;text-align:center">Profil-Datei<input type="file" accept=".json,application/json" data-import="profilefile" style="position:absolute;inset:0;opacity:0"></label>
      </div>
      ${UI.msg ? `<div class="small" style="color:${UI.msg.ok ? 'var(--green)' : 'var(--red)'};white-space:pre-line">${esc(UI.msg.text)}</div>` : ''}
      <div class="tiny muted">${labs.length} Werte an ${days.length} Abnahmetagen${days.length ? ` (${dateDE(days.at(-1))} – ${dateDE(days[0])})` : ''}.</div>
      <div class="grid2"><button class="btn" data-act="pf-export">Profil-Datei sichern</button><button class="btn" data-act="go" data-view="labor" ${labs.length ? '' : 'disabled'}>Laborverlauf</button></div>
      <button class="btn" data-act="pf-csv" ${labs.length ? '' : 'disabled'}>Laborwerte als CSV</button>
    </section>

    <section class="card stack" style="gap:8px">
      <h2 class="sec" style="margin:0">Neues Profil</h2>
      <div class="grid2">
        <button class="btn" data-act="pf-add" data-name="Vater" data-sex="male">+ Vater</button>
        <button class="btn" data-act="pf-add" data-name="Mutter" data-sex="female">+ Mutter</button>
        <button class="btn" data-act="pf-add" data-name="Neues Profil" data-sex="unspecified">+ Andere Person</button>
        ${p.isThisDevice ? '<span></span>' : '<button class="btn danger" data-act="pf-delete">Profil löschen</button>'}
      </div>
    </section>
  </div>`;
}

// ---------- Laborverlauf ----------

const CHG = (c) => (c ? `<span class="cmp" style="color:${L.CHANGE_COLOR[c.kind]}">${c.kind === 'improved' ? '▲ ' : c.kind === 'worsened' ? '▼ ' : ''}${L.CHANGE_LABEL[c.kind]}</span>` : '');
const stColor = (s) => (s ? L.STATUS_COLOR[s] : 'var(--muted)');
const stLabel = (s) => (s ? L.STATUS_LABEL[s] : 'ohne Referenz');

function labRow(s) {
  const last = s.points.at(-1);
  const c = L.changeVsPrevious(s);
  return `<button class="lab-row press" data-act="lab-open" data-key="${esc(s.key)}">
    <span><b style="font-size:14px">${esc(s.name)}</b></span>
    <span class="v" style="color:${stColor(last.status)}">${esc(last.valueText)} <span class="tiny muted" style="font-weight:400">${esc(s.unit)}</span></span>
    <span class="s"><span>${dateDE(last.date)}</span><span style="color:${stColor(last.status)}">${stLabel(last.status)}</span>${c ? `<span>ggü. vorher: ${CHG(c)}</span>` : ''}<span>${s.points.length} ${s.points.length === 1 ? 'Wert' : 'Werte'}</span></span>
  </button>`;
}

export function viewLabor() {
  const p = activeProfile();
  const labs = activeLabs();
  if (!labs.length) {
    return `<div class="title-row"><h1>Laborwerte</h1></div>${chips()}<section class="card stack small muted">Für ${esc(p.name)} sind noch keine Laborwerte da. Unter „Profile …“ eine CSV oder Profil-Datei importieren.</section>`;
  }
  const series = L.series(labs);
  const h = L.headline(series);
  const days = L.drawDays(labs);
  const groups = L.groups(series);
  const lastLabs = [...new Set(labs.filter((l) => l.date === days[0]).map((l) => l.lab).filter(Boolean))];
  const years = (y) => {
    const list = series.map((s) => L.changeVsYearsAgo(s, y)).filter(Boolean);
    if (!list.length) return '';
    const b = list.filter((c) => c.kind === 'improved').length;
    const w = list.filter((c) => c.kind === 'worsened').length;
    return `<div class="between small"><span>ggü. vor ${y} ${y === 1 ? 'Jahr' : 'Jahren'} (${list.length} Werte)</span><span><span style="color:var(--green)">${b} besser</span> · <span style="color:var(--red)">${w} schlechter</span></span></div>`;
  };
  return `<div class="title-row"><h1>Laborwerte</h1></div>
  ${chips()}
  <div class="stack">
    <section class="card stack" style="gap:8px">
      <div class="between"><h2 class="sec" style="margin:0">Überblick</h2><span class="tiny muted">${series.length} Werte · ${days.length} Abnahmetage</span></div>
      <div class="small">Letzte Abnahme <b>${dateDE(days[0])}</b>${lastLabs.length ? ` (${esc(lastLabs.join(', '))})` : ''}. ${h.outOfRange.length ? `<span style="color:var(--yellow)">${h.outOfRange.length} außerhalb des Referenzbereichs.</span>` : 'Nichts außerhalb des Referenzbereichs.'}</div>
      ${years(1)}${years(3)}${years(5)}
      <div class="tiny muted">„Besser“ heißt: in den Referenzbereich hinein bzw. in die gesündere Richtung (z. B. LDL kleiner). Änderungen unter 5 % der Bereichsbreite zählen als „gleich“. Vergleich „vor N Jahren“ nimmt den Wert, der am nächsten daran liegt (±9 Monate). Kein Befund – auffällige Werte mit Ärztin oder Arzt besprechen.</div>
    </section>
    ${h.worsened.length ? `<section class="card stack" style="gap:2px"><h2 class="sec" style="margin:0 0 6px;color:var(--red)">Schlechter als beim letzten Mal</h2>${h.worsened.map(labRow).join('')}</section>` : ''}
    ${h.improved.length ? `<section class="card stack" style="gap:2px"><h2 class="sec" style="margin:0 0 6px;color:var(--green)">Besser als beim letzten Mal</h2>${h.improved.map(labRow).join('')}</section>` : ''}
    ${groups.map((g) => `<section class="card stack" style="gap:2px"><div class="between" style="margin-bottom:6px"><h2 class="sec" style="margin:0">${esc(g.group)}</h2>${g.outOfRange ? `<span class="pill warn">${g.outOfRange} außerhalb</span>` : '<span class="pill ok">im Rahmen</span>'}</div>${g.series.map(labRow).join('')}</section>`).join('')}
  </div>`;
}

function yearTicks(a, b) {
  const out = [];
  const y0 = new Date(a).getFullYear();
  const y1 = new Date(b).getFullYear();
  if (y1 - y0 < 1) {
    for (let m = 0; m < 24; m += 3) {
      const t = new Date(y0, m, 1).getTime();
      if (t >= a && t <= b) out.push({ x: t, label: `${String((m % 12) + 1).padStart(2, '0')}/${String(new Date(t).getFullYear()).slice(2)}` });
    }
    return out;
  }
  const step = Math.max(1, Math.ceil((y1 - y0 + 1) / 6));
  for (let y = y0; y <= y1 + 1; y += step) out.push({ x: new Date(y, 0, 1).getTime(), label: String(y) });
  return out;
}

export function viewMarker() {
  const series = L.series(activeLabs());
  const s = series.find((x) => x.key === UI.marker);
  if (!s) return `<div class="title-row"><h1>Laborwert</h1></div><section class="card small muted">Kein Wert gefunden.</section>`;
  const last = s.points.at(-1);
  const pts = s.points.map((p) => ({ x: p.day, y: p.value, p }));
  const x0 = pts[0].x;
  const x1 = pts.at(-1).x;
  const pad = Math.max((x1 - x0) * 0.05, 20 * DAY);
  const chart = CH.render({
    id: `lab-${s.key}`,
    label: `${s.name} Verlauf`,
    height: 210,
    x: [x0 - pad, x1 + pad],
    zoom: s.points.length > 3,
    minSpan: 60 * DAY,
    band: { lo: s.refMin, hi: s.refMax },
    lines: [{ pts, color: '#f4f4f5', width: 2, dots: true, dotColor: (q) => (q.p.status ? L.STATUS_HEX[q.p.status] : '#8d8d93') }],
    snap: 'nearest',
    xTicks: yearTicks,
    yFmt: (v) => (Math.abs(v) >= 100 ? Math.round(v) : L.de(v, Math.abs(v) >= 10 ? 0 : 1)),
    readout: (x) => {
      const q = CH.nearest(pts, x);
      if (!q) return '';
      const p = q.p;
      const ref = L.referenceText(p.entry);
      return `<b>${esc(p.valueText)} ${esc(s.unit)}</b> · ${dateDE(p.date)}${p.lab ? ` · ${esc(p.lab)}` : ''} · <span style="color:${stColor(p.status)}">${stLabel(p.status)}</span>${ref ? ` · Ref. ${esc(ref)}` : ''}${p.note ? `<br><span class="tiny">${esc(p.note)}</span>` : ''}`;
    },
  });
  const line = (label, c) =>
    c ? `<div class="between small" style="padding:7px 0;border-top:1px solid var(--stroke)"><span>${label}<span class="tiny muted"> · ${dateDE(c.fromDate)}</span></span><span><span class="num">${L.compact(c.fromValue)}</span> → <span class="num">${L.compact(c.toValue)}</span> ${CHG(c)}</span></div>` : '';
  const prev = L.changeVsPrevious(s);
  return `<div class="title-row"><h1 style="font-size:28px">${esc(s.name)}</h1></div>
  <div class="stack">
    <section class="card stack" style="gap:6px">
      <div class="between"><span class="small muted">${esc(s.group)}</span><span class="pill" style="color:${stColor(last.status)};background:rgba(255,255,255,.06)">${stLabel(last.status)}</span></div>
      <div><b class="num" style="font-size:40px">${esc(last.valueText)}</b> <span class="muted">${esc(s.unit)}</span></div>
      <div class="tiny muted">${dateDE(last.date)}${last.lab ? ` · ${esc(last.lab)}` : ''}${s.referenceText ? ` · Referenz ${esc(s.referenceText)}` : ''}</div>
      ${chart}
      <div class="tiny muted">Grünes Band = Referenzbereich des letzten Werts. Punkte: grün im Rahmen, gelb grenzwertig/niedrig, rot hoch, grau ohne Referenz.</div>
    </section>
    <section class="card stack" style="gap:0">
      <h2 class="sec">Vergleich</h2>
      ${line('Vorheriger Wert', prev)}
      ${[1, 3, 5].map((y) => line(`Vor ${y} ${y === 1 ? 'Jahr' : 'Jahren'}`, L.changeVsYearsAgo(s, y))).join('')}
      ${!prev ? '<div class="small muted">Erst ein Wert – Vergleiche erscheinen ab der zweiten Abnahme.</div>' : ''}
    </section>
    <section class="card stack" style="gap:0">
      <h2 class="sec">Alle Werte</h2>
      ${s.points.slice().reverse().map((p) => `<div class="between small" style="padding:7px 0;border-top:1px solid var(--stroke)"><span>${dateDE(p.date)}${p.lab ? `<span class="tiny muted"> · ${esc(p.lab)}</span>` : ''}</span><span class="num" style="color:${stColor(p.status)}">${esc(p.valueText)} ${esc(s.unit)}</span></div>`).join('')}
    </section>
  </div>`;
}

// ---------- Aktionen ----------

function download(name, text, type = 'application/json') {
  const blob = new Blob([text], { type });
  const a = document.createElement('a');
  a.href = URL.createObjectURL(blob);
  a.download = name;
  a.click();
  setTimeout(() => URL.revokeObjectURL(a.href), 2000);
}
const slug = (s) => (s || 'profil').toLowerCase().replace(/ä/g, 'ae').replace(/ö/g, 'oe').replace(/ü/g, 'ue').replace(/ß/g, 'ss').replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '');

export const actions = {
  'pf-switch': (el) => {
    P.setActive(ls(), el.dataset.id);
    UI.msg = null;
    APP.onSwitch?.();
  },
  'pf-add': (el) => {
    const p = P.normalizeProfile({ name: el.dataset.name, sex: el.dataset.sex });
    P.saveProfile(ls(), p);
    P.setActive(ls(), p.id);
    UI.msg = null;
  },
  'pf-toggle': (el) => {
    const p = activeProfile();
    const key = el.dataset.key;
    const v = el.dataset.val;
    const list = p[key].includes(v) ? p[key].filter((x) => x !== v) : [...p[key], v];
    P.saveProfile(ls(), { ...p, [key]: list });
  },
  'med-add': () => {
    const v = (id) => document.getElementById(id)?.value.trim() || '';
    if (!v('med-name')) return;
    const p = activeProfile();
    const m = P.normalizeMedication({ name: v('med-name'), dose: v('med-dose'), schedule: v('med-schedule'), since: v('med-since') || null, source: v('med-source') });
    P.saveProfile(ls(), { ...p, medicationList: [...p.medicationList, m] });
    UI.medOpen = false;
  },
  'med-toggle': (el) => {
    const p = activeProfile();
    P.saveProfile(ls(), { ...p, medicationList: p.medicationList.map((m) => (m.id === el.dataset.id ? { ...m, active: !m.active } : m)) });
  },
  'med-del': (el) => {
    const p = activeProfile();
    if (!confirm('Dieses Medikament aus der Liste löschen? (Für „nicht mehr genommen“ besser „Abgesetzt“ tippen.)')) return;
    P.saveProfile(ls(), { ...p, medicationList: p.medicationList.filter((m) => m.id !== el.dataset.id) });
  },
  'pf-delete': () => {
    const p = activeProfile();
    if (!confirm(`Profil „${p.name}“ mit allen Laborwerten löschen? (Mit Sync auch auf den anderen Geräten.)`)) return;
    P.removeProfile(ls(), p.id);
  },
  'pf-export': () => {
    const p = activeProfile();
    download(`henda-profil-${slug(p.name)}.json`, JSON.stringify(P.makeBundle(p, activeLabs(), { days: P.daysOf(ls(), p.id), genbericht: P.geneReportOf(ls(),p.id), dna: P.dnaOf(ls(), p.id), body: P.bodyOf(ls(), p.id), herkunft: P.originOf(ls(), p.id), ...P.findingsOf(ls(), p.id) }), null, 2));
  },
  'pf-csv': () => {
    const p = activeProfile();
    download(`henda-labor-${slug(p.name)}.csv`, L.exportCSV(activeLabs()), 'text/csv');
  },
  'lab-open': (el) => {
    UI.marker = el.dataset.key;
    APP.go('marker');
  },
};

export function rememberOpen(el) {
  if (el.matches?.('[data-med-details]')) UI.medOpen = el.open;
}

/** Eingaben im Profilformular. */
export function onChange(el) {
  const key = el.dataset.pf;
  if (!key) return false;
  const p = activeProfile();
  let v = el.type === 'checkbox' ? el.checked : el.value;
  if (['heightCm', 'weightKg'].includes(key)) v = v === '' ? null : Number(String(v).replace(',', '.'));
  if (key === 'ageYears') v = v === '' ? null : Math.round(Number(v));
  if (key === 'birthday') v = v || null;
  const next = { ...p, [key]: v };
  P.saveProfile(ls(), next);
  APP.onProfileChange?.(P.active(ls()), key);
  return true;
}

export async function importFile(kind, file) {
  const targetProfileID = activeProfile().id;
  try {
    const text = await file.text();
    if (activeProfile().id !== targetProfileID) throw new Error('Profil während des Imports gewechselt. Bitte Datei im gewünschten Profil erneut öffnen.');
    if (kind === 'labcsv') {
      const p = activeProfile();
      const r = L.parseCSV(text);
      if (!r.entries.length) throw new Error(r.skipped.length ? `Keine Werte gelesen. Zeile ${r.skipped[0].line}: ${r.skipped[0].reason}` : 'Keine Werte in der Datei.');
      const m = P.upsertLabs(ls(), p.id, r.entries);
      if (!m.ok) throw new Error('Speicher voll – Werte nicht gespeichert.');
      const markers = new Set(r.entries.map((e) => e.key)).size;
      const daysN = new Set(r.entries.map((e) => e.date)).size;
      const skip = r.skipped.length ? `\n${r.skipped.length} Zeilen übersprungen, z. B. Zeile ${r.skipped[0].line}: ${r.skipped[0].reason}.` : '';
      UI.msg = { ok: true, text: `${file.name}: ${r.entries.length} Werte (${markers} Marker, ${daysN} Tage) für ${p.name} – ${m.added} neu, ${m.updated} aktualisiert.${skip}` };
    } else {
      const bundle = P.parseBundle(text);
      const r = P.importBundle(ls(), bundle);
      P.setActive(ls(), r.id);
      APP.go('profil');
      UI.msg = { ok: true, text: r.text };
    }
  } catch (e) {
    UI.msg = { ok: false, text: e.message };
  }
  APP.render();
}

export const PARENTS = { profil: 'koerper', labor: 'koerper', marker: 'labor' };
