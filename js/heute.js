// Ansichten „Heute“ (Bereitschaft, Tagesempfehlung, Schlaf, Check-in, Wochenbericht),
// „Trends“ (30/90 Tage) und „Arztbericht“ (zum Ausdrucken). Alles bleibt auf dem Gerät.

import * as C from './core.js';
import * as store from './store.js';
import * as H from './health.js';
import * as I from './insights.js';
import * as PR from './profiles.js';
import * as BV from './beschwerdenview.js';
import * as KK from './koerperkarte.js';

const esc = (s) => String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]);
const fin = Number.isFinite;
const fmt = (v, d = 0) => (fin(v) ? v.toLocaleString('de-DE', { maximumFractionDigits: d, minimumFractionDigits: d }) : '–');
const dateDE = (k, year = false) => (k ? `${k.slice(8, 10)}.${k.slice(5, 7)}.${year ? k.slice(0, 4) : ''}` : '');
const signed = (v, d = 0) => (fin(v) ? `${v > 0 ? '+' : v < 0 ? '−' : '±'}${fmt(Math.abs(v), d)}` : '–');

const UI = { ciDay: null, range: 30, ciOpen: null };

/** Auf-/Zuklappen des Check-ins merken (nur für diese Sitzung). */
export function rememberOpen(el) {
  if (el?.dataset?.openHeute === 'ci') UI.ciOpen = el.open;
}

const ICON = {
  trend: `<svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M3 17l6-6 4 4 8-8"/><path d="M15 7h6v6"/></svg>`,
  doc: `<svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" aria-hidden="true"><path d="M6 3h9l3 3v15H6z"/><path d="M9 11h6M9 15h6M9 7h3"/></svg>`,
  run: `<svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" aria-hidden="true"><circle cx="14" cy="4" r="2"/><path d="M5 21l4-6 3 2 1-5 4 3h3M9 15l-2-4 5-2 2 3"/></svg>`,
  wind: `<svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" aria-hidden="true"><path d="M3 8h11a3 3 0 1 0-3-3M3 12h15a3 3 0 1 1-3 3M3 16h8"/></svg>`,
  moon: `<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="#9B8CFF" stroke-width="2" stroke-linecap="round" aria-hidden="true"><path d="M20 14.5A8 8 0 1 1 9.5 4a6.5 6.5 0 0 0 10.5 10.5z"/></svg>`,
  back: `<svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" aria-hidden="true"><path d="M15 5l-7 7 7 7"/></svg>`,
  print: `<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linejoin="round" aria-hidden="true"><path d="M7 9V3h10v6M7 17H4v-7h16v7h-3M7 14h10v7H7z"/></svg>`,
};

export const backButton = (view, label) => `<button class="backbtn noprint" data-act="go" data-view="${view}">${ICON.back}${esc(label)}</button>`;

// ---------- Daten ----------

export function context(settings, profile) {
  const today = C.dayKey(Date.now());
  const selected = PR.active(localStorage);
  const device = selected.isThisDevice;
  if (!device) {
    settings = { ...settings, age: PR.age(selected), sex: selected.sex, weightKg: selected.weightKg, heightCm: selected.heightCm };
    profile = { age: PR.age(selected), restingHR: null, maxHR: null };
  }
  const data = device ? store.health.data() : { days: {}, workouts: [], journal: [] };
  const days = device ? I.mergeDays(data.days, store.google.days(), I.mergeDays(PR.dayValuesOf(localStorage, selected.id), {}, store.apple.days())) : PR.dayValuesOf(localStorage, selected.id);
  const sessions = device ? store.sessions.all() : [];
  const items = I.trainingItems(data.workouts, sessions, C.dayKey);
  const age = Number(settings.age) || 30;
  const goal = Number(String(settings.sleepGoalH ?? '').replace(',', '.'));
  const sleepNeed = goal > 3 && goal < 13 ? Math.round(goal * 60) : I.baseSleepNeed(age);
  const r = I.readiness(days, today, { sleepNeed });
  const warningRaw = H.earlyWarning(days);
  const lastWarnKey = warningRaw.nights?.at(-1)?.key;
  const warningFresh = lastWarnKey && I.dayNum(today) - I.dayNum(lastWarnKey) <= 1;
  const warning = warningRaw.status !== 'zu-wenig-daten' && warningFresh ? warningRaw : null;
  const acwr = I.acwr(items, today);
  const form = I.fitnessFatigue(items, today);
  const loadToday = items.filter((x) => x.date === today).reduce((s, x) => s + x.load, 0);
  const sleep = I.sleepPlan(days, today, { age, goalMin: sleepNeed, loadToday });
  const plan = I.dailyPlan({ readiness: r, warning, acwr: acwr?.ratio, form, profile });
  return { today, data, days, sessions, items, r, warning, warningRaw, acwr, form, sleep, plan, settings, profile, sleepNeed };
}

/** Kurzfassung für den Coach. */
export function coachSummary(settings, profile) {
  const x = context(settings, profile);
  return { readiness: x.r, plan: x.plan, sleep: x.sleep, form: x.form, acwr: x.acwr };
}

// ---------- Bausteine ----------

function ring(score, color, size = 168) {
  const r = size / 2 - 12;
  const c = 2 * Math.PI * r;
  const f = fin(score) ? Math.max(0.01, Math.min(1, score / 100)) : 0;
  return `<svg width="${size}" height="${size}" viewBox="0 0 ${size} ${size}" aria-hidden="true">
    <circle cx="${size / 2}" cy="${size / 2}" r="${r}" fill="none" stroke="#1f2833" stroke-width="12"/>
    ${f ? `<circle cx="${size / 2}" cy="${size / 2}" r="${r}" fill="none" stroke="${color}" stroke-width="12" stroke-linecap="round" stroke-dasharray="${(c * f).toFixed(1)} ${c.toFixed(1)}" transform="rotate(-90 ${size / 2} ${size / 2})" style="filter:drop-shadow(0 0 6px ${color}66)"/>` : ''}
  </svg>`;
}

const meter = (score, color) => `<div class="meter"><div style="width:${Math.max(3, Math.min(100, score)).toFixed(0)}%;background:${color}"></div></div>`;

function heroReadiness(x) {
  const r = x.r;
  if (!r) {
    return `<section class="card hero stack" style="gap:10px">
      <h2 class="sec" style="margin:0">Bereitschaft</h2>
      <div class="small">Für deinen Tageswert brauche ich mindestens 4 Nächte mit Ruhepuls oder HRV.</div>
      <div class="grid2"><button class="btn" data-act="go" data-view="koerper">WHOOP-Export importieren</button><button class="btn" data-act="go" data-view="mehr">Apple Health / Google</button></div>
      <div class="tiny muted">Der Fitbit Air allein liefert der Web-App keine Nachtwerte – die kommen aus Google Health, Apple Health (Kurzbefehl) oder einem Import.</div>
    </section>`;
  }
  const color = I.BAND_COLOR[r.band];
  const parts = r.parts.map((p) => {
    const val = p.key === 'sleep' ? `${C.hm(p.value)} h` : `${fmt(p.value)} ${p.unit}`;
    const base = p.key === 'sleep' ? `Bedarf ${C.hm(p.baseline)} h` : `Ø ${fmt(p.baseline)}`;
    const pc = p.score >= 67 ? '#2FD673' : p.score >= 34 ? '#F5C542' : '#EF5350';
    return `<div class="part"><div class="between small"><span>${esc(p.label)}</span><span class="num"><b>${val}</b> <span class="muted">${base}</span></span></div>${meter(p.score, pc)}</div>`;
  }).join('');
  return `<section class="card hero">
    <div class="between" style="align-items:flex-start"><h2 class="sec" style="margin:0">Bereitschaft</h2><span class="tiny muted">Nacht zum ${dateDE(r.key)}</span></div>
    <div class="hero-ring">${ring(r.score, color)}<div class="hero-num"><span class="num" style="font-size:50px;font-weight:800;line-height:1">${r.score}</span><span style="color:${color};font-weight:700;font-size:13px;letter-spacing:1px">${esc(I.BAND_TEXT[r.band]).toUpperCase()}</span></div></div>
    <div class="stack" style="gap:10px">${parts}</div>
    ${r.penalty ? '<div class="small" style="color:#F5C542;margin-top:8px">Atemfrequenz erhöht (−10 Punkte) – mögliches frühes Infektzeichen.</div>' : ''}
    ${r.stale ? `<div class="banner warn" style="margin-top:10px">Das ist die neueste Nacht, die ich habe (${dateDE(r.key, true)}). Für heute: Apple-Health-Kurzbefehl ausführen, Google unter „Mehr“ laden oder neuen WHOOP-Export importieren.</div>` : ''}
    ${r.provisional ? `<div class="tiny" style="color:var(--yellow);margin-top:8px">Vorläufig: dein Vergleichswert beruht erst auf ${r.baselineN} Nächten (verlässlicher ab 14).</div>` : ''}
    <div class="tiny muted" style="margin-top:8px">Eigene Formel: HRV 45 %, Ruhepuls 25 %, Schlaf 30 % – je gegen deine eigenen 28 Nächte davor. Nicht identisch mit WHOOPs Erholung.</div>
  </section>`;
}

const LEVEL_COLOR = { pause: '#EF5350', locker: '#4A9DFF', moderat: '#F5C542', hart: '#2FD673', offen: '#8A97A5' };

function planCard(x) {
  const p = x.plan;
  const f = x.form;
  return `<section class="card stack" style="gap:10px;border-left:4px solid ${LEVEL_COLOR[p.level]}">
    <div class="between"><h2 class="sec" style="margin:0">Training heute</h2>${p.hr ? `<span class="pill" style="background:${LEVEL_COLOR[p.level]}22;color:${LEVEL_COLOR[p.level]}">${p.hr[0]}–${p.hr[1]} bpm</span>` : ''}</div>
    <div style="font-size:19px;font-weight:700">${esc(p.title)}</div>
    <div class="small">${esc(p.text)}</div>
    ${p.reasons.length ? `<div class="tiny muted">Grund: ${esc(p.reasons.join(' · '))}</div>` : ''}
    ${f && f.verdict !== 'zu-wenig-daten' ? `<div class="tiny muted">Form: ${esc(I.FORM_TEXT[f.verdict])}${f.verdict === 'veraltet' ? '' : ` (${signed(f.tsbPct)} %)`}</div>` : ''}
    <div class="grid2"><button class="btn" data-act="go" data-view="laufband">${ICON.run} Laufband-Monitor</button><button class="btn" data-act="go" data-view="atmen">${ICON.wind} Atemübung</button></div>
  </section>`;
}

function sleepCard(x) {
  const s = x.sleep;
  if (!fin(s.last)) {
    return `<section class="card"><h2 class="sec">Schlaf</h2><div class="small muted">Keine Schlafdaten aus den letzten 7 Nächten. Dein Bedarf: etwa ${C.hm(s.base)} h (Mitte der Empfehlung für dein Alter).</div></section>`;
  }
  const ratio = s.last / s.base;
  const col = ratio >= 0.95 ? '#2FD673' : ratio >= 0.8 ? '#F5C542' : '#EF5350';
  return `<section class="card stack" style="gap:10px">
    <div class="between"><h2 class="sec" style="margin:0">Schlaf</h2><span class="tiny muted">Nacht zum ${dateDE(s.lastKey)}</span></div>
    <div class="row" style="gap:14px">${ICON.moon}<div style="flex:1"><div class="between"><span class="num" style="font-size:26px;font-weight:700">${C.hm(s.last)} h</span><span class="small muted">Bedarf ${C.hm(s.base)} h</span></div>${meter(ratio * 100, col)}</div></div>
    <div class="grid3">
      <div class="stat"><div class="v num">${s.debt === null ? '–' : `${C.hm(s.debt)}`}</div><div class="l">Schuld 7 Tage</div></div>
      <div class="stat"><div class="v num">${C.hm(s.tonight)}</div><div class="l">Heute Nacht</div></div>
      <div class="stat"><div class="v num">${s.bedtime === null ? '–' : H.clockFromMinutes(s.bedtime)}</div><div class="l">Ins Bett</div></div>
    </div>
    <div class="tiny muted">${s.bedtime === null ? 'Für eine Zubettgeh-Zeit brauche ich ≥ 3 Nächte mit Aufwachzeit.' : `Ins Bett so, dass du bis zu deiner üblichen Aufwachzeit (${H.clockFromMinutes(s.wakeMedian)}) genug schläfst; 15 min zum Einschlafen eingerechnet.`} Heute Nacht = Bedarf + ¼ der Schlafschuld (max. 1 h)${s.extraLoad ? ` + ${s.extraLoad} min nach hartem Training` : ''}. Faustregel, kein Messwert.</div>
  </section>`;
}

const MOOD = ['😞', '😕', '😐', '🙂', '😄'];

function defaultCiDay() {
  return new Date().getHours() < 12 ? 'gestern' : 'heute';
}

function checkinCard(x) {
  const which = UI.ciDay || defaultCiDay();
  const date = which === 'heute' ? x.today : I.addDays(x.today, -1);
  const all = (PR.active(localStorage).isThisDevice ? store.checkins.all() : {});
  const e = all[date] || { habits: {} };
  const answered = Object.values(e.habits || {}).filter((v) => v === true || v === false).length;
  const n = Object.keys(all).length;
  const effects = I.checkinEffects(all, x.days).filter((h) => h.effects.some((f) => f.clear));
  const mood = I.moodLinks(all, x.days).filter((m) => m.clear);
  const scale = (field, label) => `<div class="between"><span class="small">${label}</span><div class="seg mood" role="group" aria-label="${label}">${MOOD.map((m, i) => `<button data-act="ci-scale" data-f="${field}" data-v="${i + 1}" aria-pressed="${e[field] === i + 1}" aria-label="${label} ${i + 1} von 5">${m}</button>`).join('')}</div></div>`;
  return `<section class="card stack" style="gap:10px">
    <div class="between"><h2 class="sec" style="margin:0">Check-in</h2><div class="seg" style="width:170px" role="group" aria-label="Tag"><button data-act="ci-day" data-d="gestern" aria-pressed="${which === 'gestern'}">Gestern</button><button data-act="ci-day" data-d="heute" aria-pressed="${which === 'heute'}">Heute</button></div></div>
    ${scale('mood', 'Stimmung')}
    ${scale('energy', 'Energie')}
    <details data-open-heute="ci" ${(UI.ciOpen ?? answered === 0) ? 'open' : ''}><summary class="small" style="color:var(--teal);padding:4px 0">Gewohnheiten · ${answered}/${I.CHECKIN.length} beantwortet</summary>
    <div class="ci-list">${I.CHECKIN.map((c) => {
      const v = e.habits?.[c.key];
      return `<div class="ci"><span class="small">${esc(c.q)}</span><span class="yn"><button data-act="ci-habit" data-k="${c.key}" data-v="1" aria-pressed="${v === true}">Ja</button><button data-act="ci-habit" data-k="${c.key}" data-v="0" aria-pressed="${v === false}">Nein</button></span></div>`;
    }).join('')}</div></details>
    <div class="tiny muted">${dateDE(date, true)}: ${answered} von ${I.CHECKIN.length} beantwortet · insgesamt ${n} Tage. Jeder Tag wird mit der folgenden Nacht verglichen; „deutlich“ erst ab je 5 Ja- und Nein-Tagen.</div>
    ${effects.length ? `<div class="divider"></div><div class="small"><b>Was bei dir messbar wirkt:</b>${effects.slice(0, 5).map((h) => `<div style="margin-top:4px">${esc(h.q)}: ${h.effects.filter((f) => f.clear).map((f) => `<span style="color:${f.good ? 'var(--green)' : '#ff9c99'}">${esc(f.label)} ${signed(f.diff, f.digits)} ${esc(f.unit)}</span>`).join(' · ')}</div>`).join('')}</div>` : ''}
    ${mood.length ? `<div class="small">${mood.map((m) => `${m.field === 'mood' ? 'Stimmung' : 'Energie'} hängt mit dem Schlaf zusammen (r = ${fmt(m.r, 2)}, ${m.n} Tage).`).join(' ')}</div>` : ''}
  </section>`;
}

function weekCard(x) {
  const w = I.weeklyReport(x.days, x.today, x.items);
  if (!w.rows.length && !w.training.count && !w.training.prevCount) return '';
  const row = (r) => {
    const val = r.key === 'sleepMin' ? `${C.hm(r.now)} h` : r.key === 'steps' ? fmt(r.now) : `${fmt(r.now, r.digits)} ${r.unit}`;
    const d = r.diff === null ? '' : r.key === 'sleepMin' ? `${r.diff >= 0 ? '+' : '−'}${Math.round(Math.abs(r.diff))} min` : `${signed(r.diff, r.digits)}`;
    const col = r.good === null ? 'var(--muted)' : r.good ? 'var(--green)' : '#ff9c99';
    return `<div class="between small" style="margin:6px 0"><span>${esc(r.label)}</span><span class="num">${val} <span style="color:${col};display:inline-block;min-width:64px;text-align:right">${d ? `${r.diff > 0 ? '▲' : r.diff < 0 ? '▼' : ''} ${d}` : 'neu'}</span></span></div>`;
  };
  return `<section class="card">
    <h2 class="sec">Diese Woche vs. letzte</h2>
    ${w.rows.map(row).join('')}
    <div class="between small" style="margin:6px 0"><span>Trainings</span><span class="num">${w.training.count} · Last ${fmt(w.training.load)} <span class="muted">(vorher ${w.training.prevCount} · ${fmt(w.training.prevLoad)})</span></span></div>
    <div class="tiny muted">Mittel der letzten 7 Tage gegen die 7 davor. Grün = in die gute Richtung.</div>
  </section>`;
}

function recsCard(x) {
  const labs = H.latestLabs(PR.labsOf(localStorage, PR.active(localStorage).id));
  const recs = H.recommendations({ labs, dna: PR.dnaOf(localStorage, PR.active(localStorage).id), body: PR.bodyOf(localStorage, PR.active(localStorage).id), days: x.days, workouts: x.data.workouts, journal: x.data.journal, settings: x.settings, today: x.today });
  if (!recs.length) return '';
  const color = { 1: '#EF5350', 2: '#F5C542', 3: '#4A9DFF' };
  return `<section class="card stack" style="gap:8px">
    <h2 class="sec" style="margin:0">Deine wichtigsten Punkte</h2>
    ${recs.slice(0, 3).map((r) => `<div style="border-left:3px solid ${color[r.prio]};padding:2px 0 2px 10px"><div class="small"><b>${esc(r.title)}</b></div><div class="tiny muted">${esc(r.kind)} · Evidenz ${esc(r.evidence)}</div></div>`).join('')}
    <button class="btn" data-act="go" data-view="koerper">Alle ${recs.length} im Körper-Tab</button>
  </section>`;
}

export function legacyHome(settings, profile) {
  const x = context(settings, profile);
  const dateLabel = new Date().toLocaleDateString('de-DE', { weekday: 'long', day: 'numeric', month: 'long' });
  return `<div class="title-row"><div><div class="eyebrow">${esc(dateLabel)}</div><h1>Heute</h1></div><button class="iconbtn" data-act="go" data-view="trends" aria-label="Trends öffnen">${ICON.trend}</button></div>
  <div class="stack">
    ${heroReadiness(x)}
    ${planCard(x)}
    ${sleepCard(x)}
    ${checkinCard(x)}
    ${weekCard(x)}
    ${recsCard(x)}
    <div class="qa">
      <button data-act="go" data-view="trends">${ICON.trend}<span>Trends</span></button>
      <button data-act="go" data-view="bericht">${ICON.doc}<span>Arztbericht</span></button>
      <button data-act="go" data-view="laufband">${ICON.run}<span>Laufband</span></button>
      <button data-act="go" data-view="atmen">${ICON.wind}<span>Atmen</span></button>
    </div>
  </div>`;
}

// ---------- Trends ----------

/** Punkte, 7-Tage-Mittel und Median über den Zeitraum als SVG. */
export function trendChart(points, { from, to, color = '#F2F2F2', label = 'Verlauf', format = (v) => fmt(v) } = {}) {
  const W = 326;
  const Hh = 118;
  const pts = points.filter((p) => p.key >= from && p.key <= to && fin(p.v));
  if (pts.length < 2) return '';
  const x0 = I.dayNum(from);
  const span = Math.max(1, I.dayNum(to) - x0);
  const vals = pts.map((p) => p.v);
  let lo = Math.min(...vals);
  let hi = Math.max(...vals);
  const pad = (hi - lo) * 0.15 || Math.abs(hi) * 0.05 || 1;
  lo -= pad;
  hi += pad;
  const X = (k) => ((I.dayNum(k) - x0) / span) * (W - 6) + 3;
  const Y = (v) => Hh - 4 - ((v - lo) / (hi - lo)) * (Hh - 12);
  const roll = I.rolling(pts, 7);
  const med = H.median(vals);
  const line = roll.map((p) => `${X(p.key).toFixed(1)},${Y(p.v).toFixed(1)}`).join(' ');
  const dots = pts.map((p) => `<circle cx="${X(p.key).toFixed(1)}" cy="${Y(p.v).toFixed(1)}" r="2.6" fill="${color}" fill-opacity=".45"/>`).join('');
  return `<svg width="100%" viewBox="0 0 ${W} ${Hh + 16}" role="img" aria-label="${esc(label)}" style="display:block">
    <line x1="0" x2="${W}" y1="${Y(med).toFixed(1)}" y2="${Y(med).toFixed(1)}" stroke="#8A97A5" stroke-opacity=".5" stroke-dasharray="4 4"/>
    ${dots}
    <polyline points="${line}" fill="none" stroke="${color}" stroke-width="2.2" stroke-linejoin="round" stroke-linecap="round"/>
    <text x="0" y="${Hh + 14}" fill="#8A97A5" font-size="10">${dateDE(from)}</text><text x="${W}" y="${Hh + 14}" fill="#8A97A5" font-size="10" text-anchor="end">${dateDE(to)}</text>
  </svg>`;
}

function loadChart(form, from, to) {
  const s = (form?.series || []).filter((p) => p.key >= from && p.key <= to);
  if (s.length < 7) return '';
  const W = 326;
  const Hh = 118;
  const x0 = I.dayNum(from);
  const span = Math.max(1, I.dayNum(to) - x0);
  const hi = Math.max(1, ...s.map((p) => Math.max(p.load, p.ctl, p.atl))) * 1.1;
  const X = (k) => ((I.dayNum(k) - x0) / span) * (W - 6) + 3;
  const Y = (v) => Hh - 2 - (v / hi) * (Hh - 8);
  const bw = Math.max(1.5, (W / span) * 0.6);
  const bars = s.filter((p) => p.load > 0).map((p) => `<rect x="${(X(p.key) - bw / 2).toFixed(1)}" y="${Y(p.load).toFixed(1)}" width="${bw.toFixed(1)}" height="${(Hh - 2 - Y(p.load)).toFixed(1)}" fill="#4A9DFF" fill-opacity=".35" rx="1"/>`).join('');
  const pl = (f, col) => `<polyline points="${s.map((p) => `${X(p.key).toFixed(1)},${Y(p[f]).toFixed(1)}`).join(' ')}" fill="none" stroke="${col}" stroke-width="2.2" stroke-linejoin="round"/>`;
  return `<svg width="100%" viewBox="0 0 ${W} ${Hh + 16}" role="img" aria-label="Trainingslast, Fitness und Ermüdung" style="display:block">${bars}${pl('ctl', '#F2F2F2')}${pl('atl', '#FF9F4A')}
    <text x="0" y="${Hh + 14}" fill="#8A97A5" font-size="10">${dateDE(from)}</text><text x="${W}" y="${Hh + 14}" fill="#8A97A5" font-size="10" text-anchor="end">${dateDE(to)}</text></svg>
    <div class="row tiny muted" style="gap:12px;margin-top:4px"><span class="row" style="gap:4px"><span class="dot" style="background:#F2F2F2"></span>Fitness (42 T.)</span><span class="row" style="gap:4px"><span class="dot" style="background:#FF9F4A"></span>Ermüdung (7 T.)</span><span class="row" style="gap:4px"><span class="dot" style="border-radius:2px;background:#4A9DFF88"></span>Tageslast</span></div>`;
}

export function viewTrends(settings, profile) {
  const x = context(settings, profile);
  const to = x.today;
  const from = I.addDays(to, -(UI.range - 1));
  const body = [...PR.bodyOf(localStorage, PR.active(localStorage).id)].sort((a, b) => a.date.localeCompare(b.date));
  const ci = (PR.active(localStorage).isThisDevice ? store.checkins.all() : {});
  const ciSeries = (f) => Object.keys(ci).sort().filter((k) => fin(ci[k][f])).map((k) => ({ key: k, v: ci[k][f] }));
  const list = [
    { title: 'Bereitschaft', pts: I.readinessSeries(x.days, { sleepNeed: x.sleepNeed }), color: '#F2F2F2', format: (v) => fmt(v), better: 1 },
    { title: 'HRV', pts: I.seriesOf(x.days, 'hrv', from, to), color: '#9B8CFF', unit: 'ms', format: (v) => fmt(v), better: 1 },
    { title: 'HRV (SDNN, Apple)', pts: I.seriesOf(x.days, 'hrvSdnn', from, to), color: '#9B8CFF', unit: 'ms', format: (v) => fmt(v), better: 1 },
    { title: 'VO₂max (Apple)', pts: I.seriesOf(x.days, 'vo2max', from, to), color: '#2FD673', unit: '', format: (v) => fmt(v, 1), better: 1 },
    { title: 'Ruhepuls', pts: I.seriesOf(x.days, 'rhr', from, to), color: '#EF5350', unit: 'bpm', format: (v) => fmt(v), better: -1 },
    { title: 'Schlaf', pts: I.seriesOf(x.days, 'sleepMin', from, to), color: '#4A9DFF', unit: 'h', format: (v) => C.hm(v), better: 1 },
    { title: 'Atemfrequenz', pts: I.seriesOf(x.days, 'resp', from, to), color: '#F2F2F2', unit: '/min', format: (v) => fmt(v, 1), better: -1 },
    { title: 'Schritte', pts: I.seriesOf(x.days, 'steps', from, to), color: '#2FD673', unit: '', format: (v) => fmt(v), better: 1 },
    { title: 'Gewicht', pts: body.filter((b) => fin(b.weight)).map((b) => ({ key: b.date, v: b.weight })), color: '#F5C542', unit: 'kg', format: (v) => fmt(v, 1), better: 0 },
    { title: 'Taille', pts: body.filter((b) => fin(b.waist)).map((b) => ({ key: b.date, v: b.waist })), color: '#FF9F4A', unit: 'cm', format: (v) => fmt(v, 1), better: 0 },
    { title: 'Stimmung (1–5)', pts: ciSeries('mood'), color: '#F5C542', unit: '', format: (v) => fmt(v, 1), better: 1 },
  ];
  const cards = [];
  const empty = [];
  for (const t of list) {
    const svg = trendChart(t.pts, { from, to, color: t.color, label: t.title, format: t.format });
    if (!svg) {
      empty.push(t.title);
      continue;
    }
    const inRange = t.pts.filter((p) => p.key >= from && p.key <= to);
    const last = inRange.at(-1);
    const med = H.median(inRange.map((p) => p.v));
    cards.push(`<section class="card"><div class="between" style="align-items:baseline"><h2 class="sec" style="margin:0">${esc(t.title)}</h2><span class="small"><b class="num">${esc(t.format(last.v))}${t.unit && t.unit !== 'h' ? ` ${esc(t.unit)}` : t.unit === 'h' ? ' h' : ''}</b> <span class="muted">am ${dateDE(last.key)}</span></span></div>${svg}<div class="tiny muted">${inRange.length} Werte · Punkte = Tage, Linie = 7-Tage-Mittel, gestrichelt = Median (${esc(t.format(med))}).</div></section>`);
  }
  const lc = loadChart(x.form, from, to);
  return `<div class="title-row"><h1>Trends</h1></div>
  <div class="stack">
    <div class="seg" role="group" aria-label="Zeitraum">${[14, 30, 90, 365].map((d) => `<button data-act="trend-range" data-d="${d}" aria-pressed="${UI.range === d}">${d === 365 ? '1 Jahr' : `${d} Tage`}</button>`).join('')}</div>
    ${cards.join('')}
    ${lc ? `<section class="card"><h2 class="sec">Trainingslast & Form</h2>${lc}<div class="tiny muted" style="margin-top:6px">Last = TRIMP (Minuten × Pulszone) aus WHOOP-Trainings und App-Workouts. Fitness = 42-Tage-, Ermüdung = 7-Tage-Mittel (Banister-Modell). ${x.form?.verdict ? esc(I.FORM_TEXT[x.form.verdict]) : ''}</div></section>` : ''}
    ${empty.length ? `<div class="tiny muted">Noch keine Daten in diesem Zeitraum: ${esc(empty.join(', '))}.</div>` : ''}
  </div>`;
}

// ---------- Arztbericht ----------

function doctorQuestions({ labs, dnaRes, bmi, fat, journal, warning }) {
  const v = (k) => labs[k]?.value;
  const g = (rs) => dnaRes.find((d) => d.rs === rs);
  const q = [];
  if (v('lpa') >= 50) q.push(`Lp(a) ${fmt(v('lpa'), 1)} mg/dl: Welches LDL-Ziel ist für mich sinnvoll? Sollte ApoB gemessen werden? Sollten Eltern/Geschwister Lp(a) bestimmen lassen?`);
  if (v('ldl') >= 116) q.push(`LDL ${fmt(v('ldl'))} mg/dl: Reicht eine Ernährungsumstellung, und wann kontrollieren wir erneut?`);
  if (v('vitd') > 80) q.push(`Vitamin D ${fmt(v('vitd'), 1)} ng/ml: Ergänzung reduzieren oder pausieren?`);
  if (v('tsh') > 2.5 && v('tsh') <= 4.25) q.push(`TSH ${fmt(v('tsh'), 2)} im oberen Normbereich: Kontrolle sinnvoll?`);
  if ((fin(bmi) && bmi < 20) || (fin(fat) && fat < 11)) q.push(`Nach starker Gewichtsabnahme jetzt BMI ${fmt(bmi, 1)}${fin(fat) ? ` / Körperfett ${fmt(fat, 1)} % (Waage)` : ''}: Blutbild, Hormone, Ernährungsberatung sinnvoll?`);
  if ((g('rs4149056')?.copies ?? 0) >= 1) q.push('Gentest (Verbraucherchip) zeigt SLCO1B1*5: Falls je ein Statin nötig wird – Simvastatin meiden bzw. niedrig dosieren?');
  if ((g('rs6025')?.copies ?? 0) >= 1 || (g('rs1799963')?.copies ?? 0) >= 1) q.push('Gentest zeigt eine Thrombose-Variante (F5/F2): klinisch bestätigen lassen?');
  if ((g('rs1800562')?.copies ?? 0) >= 2) q.push('Gentest zeigt HFE C282Y doppelt: Eisenstatus (Ferritin, Transferrinsättigung) prüfen?');
  if ((g('rs4244285')?.copies ?? 0) >= 1) q.push('Gentest zeigt CYP2C19*2: relevant bei Clopidogrel und einigen Antidepressiva.');
  const sad = (journal || []).filter((j) => /depressiv|deprimiert|depressed/i.test(j.q)).slice(-14);
  if (sad.filter((j) => j.yes).length >= 2) q.push('Stimmung laut Tagebuch öfter gedrückt – ansprechen.');
  if (warning?.status === 'warnung') q.push('Uhr/Ring zeigt seit 2 Nächten erhöhten Ruhepuls bzw. niedrige HRV.');
  const missing = ['apob', 'hba1c', 'ferritin', 'b12', 'crp'].filter((k) => !labs[k]);
  if (missing.length) q.push(`Beim nächsten Bluttest mitbestimmen: ${H.LABS.filter((l) => missing.includes(l.key)).map((l) => l.label).join(', ')}?`);
  return q;
}

export function viewBericht(settings, profile) {
  const x = context(settings, profile);
  const labEntries = PR.labsOf(localStorage, PR.active(localStorage).id);
  const labs = H.latestLabs(labEntries);
  const body = [...PR.bodyOf(localStorage, PR.active(localStorage).id)].sort((a, b) => a.date.localeCompare(b.date));
  const lastW = [...body].reverse().find((b) => fin(b.weight));
  const lastWaist = [...body].reverse().find((b) => fin(b.waist));
  const lastFat = [...body].reverse().find((b) => fin(b.bodyFat));
  const h = Number(settings.heightCm) / 100;
  const bmi = lastW && h ? lastW.weight / (h * h) : null;
  const dna = PR.dnaOf(localStorage, PR.active(localStorage).id);
  const dnaRes = dna ? H.interpretDNA(dna.genotypes) : [];
  const keys28 = Object.keys(x.days).filter((k) => I.dayNum(x.today) - I.dayNum(k) < 28 && k <= x.today);
  const stat = (f) => {
    const v = keys28.map((k) => x.days[k][f]).filter(fin);
    return v.length ? { med: H.median(v), min: Math.min(...v), max: Math.max(...v), n: v.length } : null;
  };
  const rhr = stat('rhr');
  const hrv = stat('hrv');
  const sdnn = stat('hrvSdnn');
  const sl = stat('sleepMin');
  const resp = stat('resp');
  const rhythm = H.sleepRhythm(x.days);
  const vo2 = I.vo2maxUth(Number(settings.maxHR) || C.defaultMaxHR(Number(settings.age) || 30), rhr?.med);
  const sex = { male: 'männlich', female: 'weiblich' }[settings.sex] || 'keine Angabe';
  const labRows = H.LABS.filter((l) => labs[l.key]).map((l) => {
    const e = labs[l.key];
    const st = l.check(e.value);
    return `<tr><td>${esc(l.label)}<div class="tiny">Ref. ${esc(l.ref)}</div></td><td class="num"><b>${fmt(e.value, 2).replace(/,00$/, '')}</b> ${esc(l.unit)}<div class="tiny ${st === 'ok' ? '' : 'flag'}">${esc(st)}</div></td><td class="tiny">${dateDE(e.date, true)}</td></tr>`;
  });
  const geneRows = dnaRes.filter((d) => d.flag === 'achtung' || ['rs10455872', 'rs3798220', 'rs6025', 'rs1799963', 'rs4149056', 'rs1800562'].includes(d.rs)).map((d) => `<tr><td>${esc(d.gene)}</td><td class="num">${esc(d.rs)} ${esc(d.gt || '--')}</td><td>${esc(d.text)}</td></tr>`);
  const qs = doctorQuestions({ labs, dnaRes, bmi, fat: lastFat?.bodyFat, journal: x.data.journal, warning: x.warning });
  return `<div class="report">
    <div class="title-row"><div><div class="eyebrow">Stand ${dateDE(x.today, true)}</div><h1>Arztbericht</h1></div><button class="btn primary noprint" style="white-space:nowrap;min-height:40px" data-act="print">${ICON.print} PDF</button></div>
    <div class="small muted" style="margin-bottom:12px">Selbst zusammengestellt mit der App Henda aus eigenen Messungen (Tracker, Waage) und abgetippten Laborwerten. Originalbefunde bitte mitbringen. Gentest = Verbraucherchip, nicht klinisch validiert.</div>
    <section class="card"><h2 class="sec">Basisdaten</h2><table class="rtable"><tbody>
      <tr><td>Alter / Geschlecht</td><td>${esc(settings.age)} Jahre · ${esc(sex)}</td></tr>
      <tr><td>Größe</td><td>${fmt(Number(settings.heightCm))} cm</td></tr>
      <tr><td>Gewicht</td><td>${lastW ? `${fmt(lastW.weight, 1)} kg (${dateDE(lastW.date, true)})${body.length > 1 && fin(body[0].weight) && body[0] !== lastW ? ` · seit ${dateDE(body[0].date, true)} ${signed(lastW.weight - body[0].weight, 1)} kg` : ''}` : '–'}</td></tr>
      <tr><td>BMI</td><td>${fmt(bmi, 1)}</td></tr>
      <tr><td>Taille</td><td>${lastWaist ? `${fmt(lastWaist.waist, 1)} cm · Taille/Größe ${fmt(lastWaist.waist / (h * 100), 2)}` : '–'}</td></tr>
      ${lastFat ? `<tr><td>Körperfett (Waage, ungenau)</td><td>${fmt(lastFat.bodyFat, 1)} %</td></tr>` : ''}
    </tbody></table></section>
    ${KK.reportSection()}
    ${BV.reportSection()}
    <section class="card"><h2 class="sec">Blutwerte</h2>${labRows.length ? `<table class="rtable"><thead><tr><th>Wert</th><th>Ergebnis</th><th>Datum</th></tr></thead><tbody>${labRows.join('')}</tbody></table>` : '<div class="small muted">Keine eingetragen (Körper → Blutwerte).</div>'}</section>
    <section class="card"><h2 class="sec">Vitalwerte (letzte 28 Tage, Tracker)</h2><table class="rtable"><tbody>
      <tr><td>Ruhepuls</td><td>${rhr ? `Median ${fmt(rhr.med)} bpm (${fmt(rhr.min)}–${fmt(rhr.max)}, ${rhr.n} Nächte)` : '–'}</td></tr>
      <tr><td>HRV (RMSSD)</td><td>${hrv ? `Median ${fmt(hrv.med)} ms (${fmt(hrv.min)}–${fmt(hrv.max)})` : '–'}</td></tr>
      ${sdnn ? `<tr><td>HRV (SDNN, Apple Watch)</td><td>Median ${fmt(sdnn.med)} ms (${fmt(sdnn.min)}–${fmt(sdnn.max)})</td></tr>` : ''}
      <tr><td>Schlafdauer</td><td>${sl ? `Median ${C.hm(sl.med)} h (${C.hm(sl.min)}–${C.hm(sl.max)})` : '–'}</td></tr>
      <tr><td>Einschlafen</td><td>${rhythm ? `Median ${H.clockFromMinutes(rhythm.onsetMedian)} Uhr${fin(rhythm.consistency) ? ` · Regelmäßigkeit ${fmt(rhythm.consistency)} %` : ''}` : '–'}</td></tr>
      <tr><td>Atemfrequenz nachts</td><td>${resp ? `Median ${fmt(resp.med, 1)} /min` : '–'}</td></tr>
      <tr><td>Training</td><td>${x.acwr ? `${x.items.filter((i) => I.dayNum(x.today) - I.dayNum(i.date) < 28).length} Einheiten in 28 Tagen${fin(x.acwr.ratio) ? ` · Belastungsverhältnis ${fmt(x.acwr.ratio, 2)}` : ''}` : '–'}</td></tr>
      <tr><td>VO₂max (Schätzung)</td><td>${vo2 ? `~${fmt(vo2)} ml/kg/min (Uth-Formel, ±10–15 %)` : '–'}</td></tr>
    </tbody></table></section>
    ${geneRows.length ? `<section class="card"><h2 class="sec">Genetische Hinweise (${esc(dna.format)})</h2><table class="rtable"><tbody>${geneRows.join('')}</tbody></table><div class="tiny muted">APOE ist auf diesem Chip nicht enthalten.</div></section>` : ''}
    <section class="card"><h2 class="sec">Fragen an Ärztin/Arzt</h2>${qs.length ? `<ol class="small" style="margin:0;padding-left:18px;line-height:1.55">${qs.map((q) => `<li>${esc(q)}</li>`).join('')}</ol>` : '<div class="small muted">Keine automatischen Fragen.</div>'}
      <label class="field" style="margin-top:10px">Eigene Notizen (bleiben auf dem Gerät)<textarea id="doctor-notes" rows="4" placeholder="z. B. Beschwerden, Medikamente, Fragen">${esc(store.notes.get())}</textarea></label>
      <div class="print-notes">${esc(store.notes.get())}</div>
    </section>
    <div class="tiny muted">Hinweis: Kein ärztlicher Befund. Schätzwerte (VO₂max, Körperfett) sind ungenau.</div>
  </div>`;
}

// ---------- Aktionen ----------

export const actions = {
  'ci-day': (el) => {
    UI.ciDay = el.dataset.d;
    UI.ciOpen = null;
  },
  'ci-scale': (el) => {
    const date = (UI.ciDay || defaultCiDay()) === 'heute' ? C.dayKey(Date.now()) : I.addDays(C.dayKey(Date.now()), -1);
    const cur = (PR.active(localStorage).isThisDevice ? store.checkins.all() : {})[date] || {};
    const v = Number(el.dataset.v);
    store.checkins.set(date, { [el.dataset.f]: cur[el.dataset.f] === v ? null : v });
  },
  'ci-habit': (el) => {
    const date = (UI.ciDay || defaultCiDay()) === 'heute' ? C.dayKey(Date.now()) : I.addDays(C.dayKey(Date.now()), -1);
    const cur = (PR.active(localStorage).isThisDevice ? store.checkins.all() : {})[date] || { habits: {} };
    const v = el.dataset.v === '1';
    UI.ciOpen = true; // beim Beantworten offen lassen
    const habits = { ...(cur.habits || {}) };
    if (habits[el.dataset.k] === v) delete habits[el.dataset.k];
    else habits[el.dataset.k] = v;
    store.checkins.set(date, { habits });
  },
  'trend-range': (el) => (UI.range = Number(el.dataset.d)),
  print: () => window.print(),
};

export const viewHeute = legacyHome;
export function readinessCard(settings, profile) { return heroReadiness(context(settings, profile)); }
