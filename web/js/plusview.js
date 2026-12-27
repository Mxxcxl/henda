// Henda 0.4 im Browser: Oberflächen für Training (Plan, geführte Cardio-Routinen,
// Kraft-Log), Ernährung, Wetter, Erfolge und Schlafwert. Daten bleiben im Browser;
// nur Open-Meteo (Wetter) und Open Food Facts (Lebensmittel) werden ohne Schlüssel gefragt.

import * as store from './store.js';
import * as H from './health.js';
import * as In from './insights.js';
import * as Hx from './heute.js';
import * as BV from './beschwerdenview.js';
import { noNutrition } from './beschwerden.js';
import * as P from './plus.js';
import * as PR from './profiles.js';
import * as K from './koerper.js';

const esc = (s) => String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]);
const fin = Number.isFinite;
const fmt = (v, d = 0) => (fin(v) ? v.toLocaleString('de-DE', { maximumFractionDigits: d, minimumFractionDigits: d }) : '–');
const todayKey = () => {
  const d = new Date();
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
};
const dateDE = (k) => (k ? `${k.slice(8, 10)}.${k.slice(5, 7)}.` : '');
const WD = ['M', 'D', 'M', 'D', 'F', 'S', 'S'];
const WD_LONG = ['Mo.', 'Di.', 'Mi.', 'Do.', 'Fr.', 'Sa.', 'So.'];
const clockOf = (ms) => new Date(ms).toLocaleTimeString('de-DE', { hour: '2-digit', minute: '2-digit' });
const hm = (min) => `${Math.floor(Math.round(min) / 60)}:${String(Math.round(min) % 60).padStart(2, '0')}`;
const mmss = (s) => `${Math.floor(s / 60)}:${String(Math.floor(s % 60)).padStart(2, '0')}`;

// ---------- Symbole (Linien, schwarz-weiß) ----------

const sv = (d, s = 22) => `<svg width="${s}" height="${s}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${d}</svg>`;
export const ICON = {
  run: (s) => sv('<circle cx="14" cy="4" r="2"/><path d="M5 21l4-6 3 2 1-5 4 3h3M9 15l-2-4 5-2 2 3"/>', s),
  bolt: (s) => sv('<path d="M13 2L4 14h7l-1 8 9-12h-7z"/>', s),
  gauge: (s) => sv('<path d="M4 17a8 8 0 1 1 16 0"/><path d="M12 17l4-5"/>', s),
  dumbbell: (s) => sv('<path d="M6 7v10M18 7v10M3 10v4M21 10v4M6 12h12"/>', s),
  stretch: (s) => sv('<circle cx="12" cy="4" r="2"/><path d="M4 10l8-2 8 2M12 8v6l-4 7M12 14l4 7"/>', s),
  walk: (s) => sv('<circle cx="13" cy="4" r="2"/><path d="M11 21l2-7 3 3v4M8 12l3-5 4 3 3 1"/>', s),
  bed: (s) => sv('<path d="M3 18V8M3 14h18v4M21 14v-3a3 3 0 0 0-3-3h-7v6"/><circle cx="7" cy="11" r="2"/>', s),
  fork: (s) => sv('<path d="M7 3v8M5 3v5a2 2 0 0 0 4 0V3M7 11v10M17 3c-2 2-2 6 0 8v10"/>', s),
  sun: (s) => sv('<circle cx="12" cy="12" r="4"/><path d="M12 2v2M12 20v2M2 12h2M20 12h2M5 5l1.5 1.5M17.5 17.5L19 19M5 19l1.5-1.5M17.5 6.5L19 5"/>', s),
  moon: (s) => sv('<path d="M20 14.5A8 8 0 1 1 9.5 4a6.5 6.5 0 0 0 10.5 10.5z"/>', s),
  partly: (s) => sv('<path d="M8 4v1M3.5 7.5l.8.6M3 12h1"/><path d="M6 12a3 3 0 0 1 5-2.2"/><path d="M8 19h10a3.5 3.5 0 0 0 0-7 5 5 0 0 0-9.6 1.5A2.8 2.8 0 0 0 8 19z"/>', s),
  cloud: (s) => sv('<path d="M7 18h11a4 4 0 0 0 0-8 6 6 0 0 0-11.5 2A3 3 0 0 0 7 18z"/>', s),
  fog: (s) => sv('<path d="M4 10h16M3 14h18M6 18h12"/>', s),
  rain: (s) => sv('<path d="M7 14h11a4 4 0 0 0 0-8 6 6 0 0 0-11.5 2A3 3 0 0 0 7 14z"/><path d="M8 18l-1 3M12 18l-1 3M16 18l-1 3"/>', s),
  snow: (s) => sv('<path d="M7 14h11a4 4 0 0 0 0-8 6 6 0 0 0-11.5 2A3 3 0 0 0 7 14z"/><path d="M8 19h.01M12 20h.01M16 19h.01"/>', s),
  storm: (s) => sv('<path d="M7 14h11a4 4 0 0 0 0-8 6 6 0 0 0-11.5 2A3 3 0 0 0 7 14z"/><path d="M12 14l-2 4h4l-2 4"/>', s),
  trophy: (s) => sv('<path d="M8 4h8v5a4 4 0 0 1-8 0zM8 6H5a3 3 0 0 0 3 4M16 6h3a3 3 0 0 1-3 4M12 13v4M8 21h8M10 17h4"/>', s),
  heart: (s) => sv('<path d="M12 20s-7-4.3-8.9-8.6A4.9 4.9 0 0 1 12 6.6a4.9 4.9 0 0 1 8.9 4.8C19 15.7 12 20 12 20z"/>', s),
  book: (s) => sv('<path d="M4 4h7a3 3 0 0 1 3 3v13a2 2 0 0 0-2-2H4zM20 4h-5"/>', s),
  leaf: (s) => sv('<path d="M5 19c0-9 6-14 15-14 0 9-5 15-14 15M5 19l7-7"/>', s),
  drop: (s) => sv('<path d="M12 3s6 6.5 6 11a6 6 0 0 1-12 0c0-4.5 6-11 6-11z"/>', s),
  globe: (s) => sv('<circle cx="12" cy="12" r="8.5"/><path d="M3.5 12h17M12 3.5c3 2.6 3 14.4 0 17M12 3.5c-3 2.6-3 14.4 0 17"/>', s),
  dna: (s) => sv('<path d="M7 3c0 6 10 6 10 12s-10 6-10 6M17 3c0 6-10 6-10 12M8 7h8M8 17h8"/>', s),
  pulse: (s) => sv('<path d="M2 12h4l2-6 4 12 2-6h8"/>', s),
  arrow: (s) => sv('<path d="M7 17L17 7M8 7h9v9"/>', s),
  play: (s) => `<svg width="${s}" height="${s}" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true"><path d="M8 5l11 7-11 7z"/></svg>`,
  pause: (s) => `<svg width="${s}" height="${s}" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true"><path d="M7 5h4v14H7zM13 5h4v14h-4z"/></svg>`,
  back: (s) => sv('<path d="M11 6l-6 6 6 6M19 6l-6 6 6 6"/>', s),
  fwd: (s) => sv('<path d="M13 6l6 6-6 6M5 6l6 6-6 6"/>', s),
  voice: (s) => sv('<path d="M4 9v6h4l5 4V5L8 9zM16 9a4 4 0 0 1 0 6M19 6a8 8 0 0 1 0 12"/>', s),
  mute: (s) => sv('<path d="M4 9v6h4l5 4V5L8 9zM17 9l5 6M22 9l-5 6"/>', s),
  pin: (s) => sv('<path d="M12 21s7-6.2 7-12a7 7 0 0 0-14 0c0 5.8 7 12 7 12z"/><circle cx="12" cy="9" r="2.5"/>', s),
  trash: (s) => sv('<path d="M4 7h16M10 11v6M14 11v6M6 7l1 13h10l1-13M9 7V4h6v3"/>', s),
  plus: (s) => sv('<path d="M12 5v14M5 12h14"/>', s),
  check: (s) => sv('<path d="M5 12l5 5 9-11"/>', s),
};
const icon = (name, s = 22) => (ICON[name] || ICON.cloud)(s);

// ---------- Anbindung an die App ----------

let APP = { bpm: () => null, render: () => {}, go: () => {}, profile: () => ({ maxHR: 190, restingHR: 60, age: 30 }), settings: () => ({}), log: () => {} };
/** Wird einmal von app.js aufgerufen. */
export function setup(app) {
  APP = { ...APP, ...app };
}

const UI = {
  selDay: null,
  food: { day: null, query: '', results: [], busy: false, error: '', pick: null, grams: 100, manual: false, hints: [], code: '' },
  wx: { busy: false, error: '', query: '', places: [], searching: false },
  sleepOpen: null,
  strength: null, // {routineId, rows:{exId:[{weight,reps,done}]}, note}
};

/** Gemeinsamer Kontext aus Bereitschaft, Belastung, Schlaf, Genen und Blutwerten. */
function ctx() {
  const scoped = K.context(APP.settings());
  const settings = scoped.settings;
  const profile = scoped.isDevice ? APP.profile() : { age: PR.age(scoped.profile), restingHR: null, maxHR: null };
  const x = Hx.context(settings, profile);
  const dna = scoped.dna;
  const findings = dna ? H.interpretDNA(dna.genotypes) : [];
  const genes = P.geneProfile(findings);
  const labs = H.latestLabs(scoped.labEntries);
  const w = Number(settings.weightKg);
  const h = Number(settings.heightCm) / 100;
  const bmi = w > 0 && h > 0 ? w / (h * h) : null;
  return { ...x, genes, labs, bmi, profile, settings, hasDNA: Boolean(dna) };
}

// ---------- Effekte ----------

/** Kleines Konfetti in Schwarz-Weiß, ohne Bibliothek. */
export function confetti() {
  if (matchMedia('(prefers-reduced-motion: reduce)').matches) return;
  const box = document.createElement('div');
  box.className = 'confetti';
  for (let i = 0; i < 70; i++) {
    const p = document.createElement('i');
    p.style.left = `${Math.random() * 100}%`;
    p.style.animationDelay = `${Math.random() * 0.4}s`;
    p.style.animationDuration = `${1.6 + Math.random() * 1.4}s`;
    p.style.setProperty('--dx', `${(Math.random() - 0.5) * 160}px`);
    p.style.setProperty('--r', `${Math.random() * 720 - 360}deg`);
    p.style.opacity = String(0.5 + Math.random() * 0.5);
    box.appendChild(p);
  }
  document.body.appendChild(box);
  setTimeout(() => box.remove(), 3600);
}

const buzz = (ms) => {
  try {
    navigator.vibrate?.(ms);
  } catch {
    // iPhone kennt das nicht.
  }
};

function ring(fraction, { size = 120, stroke = 10, label = '', sub = '', color = '#F2F2F2' } = {}) {
  const r = (size - stroke) / 2;
  const c = 2 * Math.PI * r;
  const f = Math.max(0, Math.min(1, fin(fraction) ? fraction : 0));
  return `<div class="pring" style="width:${size}px;height:${size}px">
    <svg width="${size}" height="${size}" viewBox="0 0 ${size} ${size}" aria-hidden="true">
      <circle cx="${size / 2}" cy="${size / 2}" r="${r}" fill="none" stroke="rgba(255,255,255,.08)" stroke-width="${stroke}"/>
      <circle class="ring-arc" cx="${size / 2}" cy="${size / 2}" r="${r}" fill="none" stroke="${color}" stroke-width="${stroke}" stroke-linecap="round"
        stroke-dasharray="${c.toFixed(1)}" stroke-dashoffset="${(c * (1 - f)).toFixed(1)}" style="--c:${c.toFixed(1)}" transform="rotate(-90 ${size / 2} ${size / 2})"/>
    </svg>
    <div class="pring-in"><div class="num pring-v">${label}</div>${sub ? `<div class="tiny muted">${sub}</div>` : ''}</div>
  </div>`;
}

// ---------- Hub (oben auf „Körper“) ----------

export function hub() {
  const tiles = [
    ['labor', 'Laborwerte', 'Verlauf & Vergleich', 'pulse'],
    ['alter', 'Henda-Alter', '9 Werte, Tempo', 'trophy'],
    ['schlafdetail', 'Schlaf im Detail', 'Phasen, Puls, Zoom', 'moon'],
    ['schlafplan', 'Schlafplaner', 'Bedarf & Bettzeit', 'moon'],
    ['herkunft', 'Herkunft', 'Karte, Vater, Mutter', 'globe'],
    ['essen', 'Essensplan', 'Nach Laborwerten', 'fork'],
    ['ki', 'KI fragen', 'Gemini mit Profil', 'pulse'],
    ['training', 'Training', 'Plan & Intervalle', 'run'],
    ['ernaehrung', 'Ernährung', 'Essen & Ziele', 'fork'],
    ['schlaf', 'Schlafwert', 'Nacht & Bedarf', 'moon'],
    ['wetter', 'Wetter', 'Sonne, Luft, Pollen', 'sun'],
    ['erfolge', 'Erfolge', 'Serien & Abzeichen', 'trophy'],
    ['trends', 'Trends', 'HRV, Puls, Schlaf', 'pulse'],
  ];
  return `<div class="hub">${tiles.map(([v, t, d, i]) => `<button class="hub-tile press" data-act="go" data-view="${v}">
      <span class="hub-ic">${icon(i, 20)}</span><span class="hub-arrow">${icon('arrow', 14)}</span>
      <span class="hub-t">${t}</span><span class="hub-d">${d}</span></button>`).join('')}</div>`;
}

// ---------- Training ----------

function trainingData() {
  return store.training.get();
}

function planFor(c, t) {
  return P.weekPlan({
    goal: t.goal, daysPerWeek: t.daysPerWeek, todayKey: c.today, recoveryScore: c.r?.score ?? null,
    loadRatio: c.acwr?.ratio ?? null, bmi: c.bmi, maxHR: c.profile.maxHR, genes: c.genes,
  });
}

export function viewTraining() {
  const c = ctx();
  const t = trainingData();
  const week = planFor(c, t);
  const today = week.find((d) => d.key === c.today) || week[0];
  const sel = week.find((d) => d.key === (UI.selDay || c.today)) || today;
  const k = P.KIND[today.kind];
  const routine = k.routine ? P.routineById(k.routine) : null;
  const strengthId = today.kind === 'strengthA' ? 'full-a' : today.kind === 'strengthB' ? 'full-b' : null;
  const history = [
    ...t.cardio.map((x) => ({ kind: 'cardio', id: x.id, date: x.date, title: x.title, detail: `${mmss(x.seconds)} min${fin(x.avgHR) ? ` · Ø ${Math.round(x.avgHR)} bpm` : ''}${fin(x.inZone) ? ` · ${Math.round(x.inZone * 100)} % im Bereich` : ''}` })),
    ...t.sessions.map((x) => ({ kind: 'strength', id: x.id, date: x.date, title: x.name, detail: `${((n) => `${n} ${n === 1 ? 'Satz' : 'Sätze'}`)(x.exercises.reduce((a, e) => a + e.sets.length, 0))} · ${fmt(P.volume(x))} kg bewegt` })),
  ].sort((a, b) => b.date - a.date).slice(0, 12);

  return `<div class="title-row"><h1>Training</h1></div>
  <div class="stack">
    <section class="card stack hero-card" style="gap:12px">
      <h2 class="sec" style="margin:0">Heute</h2>
      <div class="row" style="gap:14px"><span class="disc">${icon(k.icon, 30)}</span>
        <div><div class="big-t">${esc(k.title)}</div>${today.minutes ? `<div class="small muted">${today.minutes} min${today.hr ? ` · ${today.hr[0]}–${today.hr[1]} bpm` : ''}</div>` : ''}</div></div>
      ${today.notes.map((n) => `<div class="small muted">✦ ${esc(n)}</div>`).join('')}
      ${routine ? `<button class="btn primary block press" data-act="pl-start" data-id="${routine.id}">${icon('play', 18)} ${esc(routine.title)} starten</button>` : ''}
      ${strengthId ? `<button class="btn primary block press" data-act="st-open" data-id="${strengthId}">${icon('dumbbell', 18)} Kraft eintragen</button>` : ''}
    </section>

    <section class="card stack" style="gap:12px">
      <h2 class="sec" style="margin:0">Dein Ziel</h2>
      <div class="seg pill-seg" role="group" aria-label="Ziel">${P.GOALS.map((g) => `<button data-act="tr-goal" data-id="${g.id}" aria-pressed="${t.goal === g.id}">${g.label}</button>`).join('')}</div>
      <div class="between"><span>Trainingstage pro Woche</span>
        <span class="row"><button class="round-btn press" data-act="tr-days" data-d="-1" aria-label="Weniger">−</button><b class="num" style="font-size:20px;min-width:22px;text-align:center">${t.daysPerWeek}</b><button class="round-btn press" data-act="tr-days" data-d="1" aria-label="Mehr">+</button></span></div>
    </section>

    <section class="card stack" style="gap:12px">
      <h2 class="sec" style="margin:0">Deine Woche</h2>
      <div class="week">${week.map((d, i) => `<button class="wk press ${d.key === sel.key ? 'sel' : ''} ${d.key === c.today ? 'today' : ''}" data-act="tr-day" data-key="${d.key}">
        <span class="tiny">${WD[i]}</span>${icon(P.KIND[d.kind].icon, 18)}<span class="tiny num">${d.minutes ? `${d.minutes}′` : '–'}</span></button>`).join('')}</div>
      <div><b>${WD_LONG[P.weekdayIndex(sel.key)]} ${dateDE(sel.key)} · ${esc(P.KIND[sel.kind].title)}</b>${sel.adjusted ? ' <span class="pill warn">angepasst</span>' : ''}</div>
      ${sel.notes.map((n) => `<div class="small muted">• ${esc(n)}</div>`).join('')}
      <div class="tiny muted">Der Plan passt sich täglich an Bereitschaft, Belastung, Körpergewicht und Gene an. Pulsbereiche aus deinem Maximalpuls (${c.profile.maxHR} bpm).${c.genes.hasData ? '' : ' Mit DNA-Datei (unter „Körper“) berücksichtigt er auch deine Gene.'}</div>
    </section>

    <section class="card stack" style="gap:10px">
      <h2 class="sec" style="margin:0">Cardio-Routinen</h2>
      <div class="grid2">${P.ROUTINES.map((r) => `<button class="routine press" data-act="pl-start" data-id="${r.id}">
        <span class="stripe">${r.steps.map((s) => `<i class="${s.kind}" style="flex:${s.seconds}"></i>`).join('')}</span>
        <span class="t">${esc(r.title)}</span><span class="tiny muted">${esc(r.subtitle)}</span></button>`).join('')}</div>
      <div class="tiny muted">Mit Sprachansage und Live-Puls (über Pulsoid, Bluetooth oder Simulation unter „Live“).</div>
    </section>

    <section class="card stack" style="gap:8px">
      <h2 class="sec" style="margin:0">Krafttraining</h2>
      ${P.STRENGTH_DEFAULTS.map((r) => `<button class="choice press" data-act="st-open" data-id="${r.id}">${icon('dumbbell', 22)}<span style="flex:1"><span class="t">${esc(r.name)}</span><br><span class="d">${r.exercises.map((e) => esc(e.name)).join(' · ')}</span></span>${icon('arrow', 16)}</button>`).join('')}
    </section>

    ${history.length ? `<section class="card stack" style="gap:6px">
      <h2 class="sec" style="margin:0">Verlauf</h2>
      ${history.map((h) => `<div class="between hist"><span><b>${esc(h.title)}</b><br><span class="tiny muted">${new Date(h.date).toLocaleDateString('de-DE', { weekday: 'short', day: '2-digit', month: '2-digit' })} · ${esc(h.detail)}</span></span>
        <button class="iconbtn" data-act="tr-del" data-kind="${h.kind}" data-id="${esc(h.id)}" aria-label="Löschen">${icon('trash', 18)}</button></div>`).join('')}
    </section>` : ''}
  </div>`;
}

// ---------- Geführte Cardio-Routine ----------

const PL = { routine: null, start: 0, pausedAt: null, offset: 0, lastIndex: -1, voice: true, hr: [], inZone: 0, rated: 0, done: false, saved: false, wake: null, beeped: -1 };

function elapsed() {
  if (!PL.routine) return 0;
  const now = PL.pausedAt ?? Date.now();
  return Math.max(0, (now - PL.start) / 1000 + PL.offset);
}

function say(text) {
  if (!PL.voice || !('speechSynthesis' in window)) return;
  try {
    const u = new SpeechSynthesisUtterance(text);
    u.lang = 'de-DE';
    u.rate = 1.02;
    speechSynthesis.cancel();
    speechSynthesis.speak(u);
  } catch {
    // Sprachausgabe nicht verfügbar.
  }
}

function announce(i) {
  const s = PL.routine.steps[i];
  const max = APP.profile().maxHR;
  const [lo, hi] = P.stepRange(s, max);
  const dur = s.seconds >= 60 ? `${Math.round(s.seconds / 60)} Minuten` : `${s.seconds} Sekunden`;
  say(`${P.STEP_LABEL[s.kind]}, ${dur}. Puls ${lo} bis ${hi}.`);
}

async function wake(on) {
  try {
    if (on && !PL.wake && 'wakeLock' in navigator) PL.wake = await navigator.wakeLock.request('screen');
    if (!on && PL.wake) {
      await PL.wake.release();
      PL.wake = null;
    }
  } catch {
    PL.wake = null;
  }
}

function startPlayer(id) {
  const r = P.routineById(id);
  if (!r) return;
  Object.assign(PL, { routine: r, start: Date.now(), pausedAt: null, offset: 0, lastIndex: -1, hr: [], inZone: 0, rated: 0, done: false, saved: false, beeped: -1 });
  wake(true);
  APP.go('player');
}

function savePlayer() {
  if (PL.saved || !PL.routine) return;
  const secs = Math.round(Math.min(elapsed(), P.totalSeconds(PL.routine)));
  PL.saved = true;
  if (secs < 60) return;
  const t = trainingData();
  const avg = PL.hr.length ? PL.hr.reduce((a, b) => a + b, 0) / PL.hr.length : null;
  t.cardio = [{ id: `c-${Date.now()}`, date: Date.now(), routineId: PL.routine.id, title: PL.routine.title, seconds: secs, avgHR: avg, inZone: PL.rated ? PL.inZone / PL.rated : null }, ...t.cardio].slice(0, 400);
  store.training.save(t);
  APP.log?.(`${PL.routine.title} gesichert`);
}

/** Jede Sekunde aus app.js: Ansagen, Pulsbereich zählen, Ende erkennen. */
export function tick() {
  if (!PL.routine || PL.done || PL.pausedAt) return;
  const e = elapsed();
  const pos = P.position(PL.routine, e);
  if (!pos) {
    PL.done = true;
    say('Geschafft. Stark gemacht!');
    buzz([60, 40, 60]);
    savePlayer();
    wake(false);
    confetti();
    return;
  }
  if (pos.index !== PL.lastIndex) {
    PL.lastIndex = pos.index;
    announce(pos.index);
    buzz(80);
  }
  if (pos.remaining <= 3 && pos.remaining >= 1 && PL.beeped !== pos.index * 10 + pos.remaining) {
    PL.beeped = pos.index * 10 + pos.remaining;
    buzz(30);
  }
  const bpm = APP.bpm();
  if (fin(bpm)) {
    PL.hr.push(bpm);
    const step = PL.routine.steps[pos.index];
    if (step.kind === 'work') {
      const [lo, hi] = P.stepRange(step, APP.profile().maxHR);
      PL.rated++;
      if (bpm >= lo && bpm <= hi) PL.inZone++;
    }
  }
}

export function viewPlayer() {
  if (!PL.routine) return `<div class="card small muted">Keine Routine gestartet. <button class="btn block" data-act="go" data-view="training">Zum Training</button></div>`;
  const r = PL.routine;
  const max = APP.profile().maxHR;
  const total = P.totalSeconds(r);
  const e = Math.min(elapsed(), total);
  const pos = P.position(r, e);
  if (PL.done || !pos) {
    const avg = PL.hr.length ? Math.round(PL.hr.reduce((a, b) => a + b, 0) / PL.hr.length) : null;
    return `<div class="title-row"><h1>${esc(r.title)}</h1></div>
    <section class="card stack center-card" style="gap:14px">
      ${ring(1, { size: 170, stroke: 12, label: icon('check', 46), sub: 'Geschafft' })}
      <div class="grid3">
        <div class="stat"><div class="v num">${mmss(total)}</div><div class="l">Dauer</div></div>
        <div class="stat"><div class="v num">${avg ?? '–'}</div><div class="l">Ø bpm</div></div>
        <div class="stat"><div class="v num">${PL.rated ? `${Math.round((PL.inZone / PL.rated) * 100)} %` : '–'}</div><div class="l">im Bereich</div></div>
      </div>
      <div class="tiny muted">${avg ? 'Gesichert unter Training → Verlauf.' : 'Ohne Live-Puls gesichert (nur Dauer). Puls kommt über „Live“.'}</div>
      <button class="btn primary block press" data-act="pl-close">Fertig</button>
    </section>`;
  }
  const s = r.steps[pos.index];
  const range = P.stepRange(s, max);
  const bpm = APP.bpm();
  const hint = P.zoneHint(bpm, range);
  const next = r.steps[pos.index + 1];
  const frac = 1 - pos.remaining / s.seconds;
  return `<div class="title-row"><h1 style="font-size:26px">${esc(r.title)}</h1><span class="tiny muted num">${mmss(e)} / ${mmss(total)}</span></div>
  <div class="stack">
    <div class="stripe big">${r.steps.map((st, i) => `<i class="${st.kind} ${i < pos.index ? 'past' : i === pos.index ? 'now' : ''}" style="flex:${st.seconds}"></i>`).join('')}</div>
    <section class="card stack center-card player ${s.kind}" style="gap:12px">
      <div class="pill-step">${P.STEP_LABEL[s.kind]}${s.kind === 'work' ? ` ${r.steps.slice(0, pos.index + 1).filter((x) => x.kind === 'work').length}/${r.steps.filter((x) => x.kind === 'work').length}` : ''}</div>
      ${ring(frac, { size: 230, stroke: 14, label: `<span style="font-size:56px;font-weight:700">${mmss(pos.remaining)}</span>`, sub: `Ziel ${range[0]}–${range[1]} bpm` })}
      <div class="row" style="justify-content:center;gap:10px">${fin(bpm) ? `<span class="beat">${icon('heart', 22)}</span><span class="num" style="font-size:34px;font-weight:700">${Math.round(bpm)}</span><span class="muted">bpm</span>` : '<span class="small muted">Kein Live-Puls – verbinde unter „Live“ (Pulsoid, Bluetooth).</span>'}</div>
      ${hint ? `<div class="hint ${hint.kind}">${hint.text}</div>` : ''}
      ${next ? `<div class="tiny muted">Danach: ${P.STEP_LABEL[next.kind]} ${next.seconds >= 60 ? `${Math.round(next.seconds / 60)} min` : `${next.seconds} s`}</div>` : '<div class="tiny muted">Letzter Abschnitt</div>'}
    </section>
    <div class="ctrl">
      <button class="round-btn big press" data-act="pl-skip" data-d="-1" aria-label="Zurück">${icon('back', 22)}</button>
      <button class="round-btn huge press" data-act="pl-pause" aria-label="${PL.pausedAt ? 'Weiter' : 'Pause'}">${PL.pausedAt ? icon('play', 30) : icon('pause', 30)}</button>
      <button class="round-btn big press" data-act="pl-skip" data-d="1" aria-label="Weiter">${icon('fwd', 22)}</button>
    </div>
    <div class="grid2"><button class="btn press" data-act="pl-voice">${PL.voice ? icon('voice', 18) : icon('mute', 18)} Ansage ${PL.voice ? 'an' : 'aus'}</button><button class="btn danger press" data-act="pl-stop">Beenden</button></div>
  </div>`;
}

// ---------- Kraft ----------

function openStrength(id) {
  const routine = P.STRENGTH_DEFAULTS.find((r) => r.id === id);
  if (!routine) return;
  const t = trainingData();
  const rows = {};
  for (const ex of routine.exercises) {
    const sug = P.suggestion(ex, t.sessions);
    rows[ex.id] = Array.from({ length: ex.sets }, () => ({ weight: sug ? sug.weight : '', reps: ex.reps, done: false }));
  }
  UI.strength = { routineId: id, rows, note: '' };
  APP.go('kraft');
}

export function viewKraft() {
  const st = UI.strength;
  const routine = st && P.STRENGTH_DEFAULTS.find((r) => r.id === st.routineId);
  if (!routine) return `<div class="card small muted">Keine Kraft-Einheit geöffnet. <button class="btn block" data-act="go" data-view="training">Zum Training</button></div>`;
  const t = trainingData();
  return `<div class="title-row"><h1>${esc(routine.name)}</h1></div>
  <div class="stack">
    <div class="small muted">${esc(routine.note)} Hake jeden geschafften Satz ab – gespeichert werden nur abgehakte.</div>
    ${routine.exercises.map((ex) => {
      const last = P.lastLog(ex.id, t.sessions);
      const sug = P.suggestion(ex, t.sessions);
      return `<section class="card stack" style="gap:8px">
        <div class="between"><b>${esc(ex.name)}</b><span class="tiny muted">${ex.sets}×${ex.reps}</span></div>
        ${last ? `<div class="tiny muted">Letztes Mal: ${last.sets.map((s) => `${fmt(s.weight, 1)}×${s.reps}`).join(', ')}${sug ? ` · ${esc(sug.reason)}` : ''}</div>` : '<div class="tiny muted">Erstes Mal – Gewicht so wählen, dass 1–2 Wiederholungen Reserve bleiben.</div>'}
        ${st.rows[ex.id].map((row, i) => `<div class="setrow"><span class="tiny muted" style="width:44px">Satz ${i + 1}</span>
          <label class="mini"><input id="w-${ex.id}-${i}" type="number" inputmode="decimal" step="0.5" min="0" data-st="w" data-ex="${ex.id}" data-i="${i}" value="${esc(row.weight)}"><span>kg</span></label>
          <label class="mini"><input id="r-${ex.id}-${i}" type="number" inputmode="numeric" min="0" data-st="r" data-ex="${ex.id}" data-i="${i}" value="${esc(row.reps)}"><span>Wdh.</span></label>
          <button class="settick press ${row.done ? 'on' : ''}" data-act="st-done" data-ex="${ex.id}" data-i="${i}" aria-pressed="${row.done}" aria-label="Satz geschafft">${icon('check', 18)}</button></div>`).join('')}
        <label class="field">Technik-Notiz<input id="n-${ex.id}" type="text" data-st="note" data-ex="${ex.id}" value="${esc(t.notes[ex.id] ?? ex.note)}" placeholder="z. B. Griffbreite, Sitzhöhe"></label>
      </section>`;
    }).join('')}
    <label class="field">Notiz zur Einheit<input id="st-note" type="text" data-st="session" value="${esc(st.note)}" placeholder="Wie lief’s?"></label>
    <button class="btn primary block press" data-act="st-save">Einheit sichern</button>
  </div>`;
}

// ---------- Ernährung ----------

function foodDay() {
  return UI.food.day || todayKey();
}

/** Uhrzeit des Eintrags: gewählt, sonst jetzt (heute) bzw. 12 Uhr (früherer Tag). */
function foodTime(day) {
  if (UI.food.time) return new Date(`${day}T${UI.food.time}:00`).getTime();
  return day === todayKey() ? Date.now() : new Date(`${day}T12:00:00`).getTime();
}
const timeField = () => `<label class="field">Uhrzeit<input id="food-time" type="time" data-food="time" value="${UI.food.time || clockOf(foodTime(foodDay()))}"></label>`;

function caffeineCutoff(c) {
  if (!fin(c.sleep?.bedtime)) return null;
  return (((c.sleep.bedtime - c.genes.caffeineHoursBeforeBed * 60) % 1440) + 1440) % 1440;
}

export function viewErnaehrung({ targetKcal = null } = {}) {
  const c = ctx();
  const day = foodDay();
  const all = store.nutrition.all();
  const entries = all.filter((e) => e.date === day).sort((a, b) => a.time - b.time);
  const tot = P.totals(entries);
  const s = c.settings;
  const energy = In.energy({ weightKg: Number(s.weightKg), heightCm: Number(s.heightCm), age: Number(s.age), sex: s.sex, pal: Number(s.pal) || 1.55 });
  const tg = P.nutritionTargets(energy, c.bmi);
  const f = UI.food;
  const cut = caffeineCutoff(c);
  const geneLines = [];
  if (c.genes.hasData) {
    if (cut !== null) geneLines.push(`Koffein bis ${hm(cut)} Uhr${c.genes.caffeine === 'slow' ? ' (CYP1A2: langsamer Abbau)' : ''}.`);
    if (c.genes.lactose === 'maybeIntolerant') geneLines.push('LCT: Milch evtl. schlecht vertragen – beobachte Blähbauch.');
    if ((c.genes.omega3Conversion ?? 0) >= 1) geneLines.push(`FADS1: 2× Fisch pro Woche zählt für dich doppelt (diese Woche ${P.fishMeals(all, day)}/2).`);
    if (c.genes.alcoholFlush) geneLines.push('ALDH2: Alkohol möglichst meiden.');
    if (c.genes.metabolicRisk) geneLines.push('Stoffwechsel-Gene: Ballaststoffe und 10 Minuten gehen nach dem Essen lohnen sich besonders.');
  }
  const kcalT = targetKcal ?? tg?.kcal;
  const prev = P.addDays(day, -1);
  const next = P.addDays(day, 1);
  const isToday = day === todayKey();
  return `<div class="title-row"><h1>Ernährung</h1></div>
  <div class="stack">
    <div class="between food-day-picker"><button class="iconbtn" data-act="nu-day" data-key="${prev}" aria-label="Vortag">‹</button><b>${isToday ? 'Heute' : new Date(`${day}T12:00:00`).toLocaleDateString('de-DE', { weekday: 'long', day: '2-digit', month: '2-digit' })}</b><button class="iconbtn" data-act="nu-day" data-key="${next}" ${isToday ? 'disabled style="opacity:.3"' : ''} aria-label="Nächster Tag">›</button></div>

    <section class="card stack center-card" style="gap:12px">
      <div class="rings3">
        <div>${ring(kcalT ? tot.kcal / kcalT : 0, { size: 110, stroke: 9, label: fmt(tot.kcal), sub: kcalT ? `/ ${fmt(kcalT)}` : '', color: '#FFB04A' })}<small class="food-ring-label">kcal</small></div>
        <div>${ring(tg ? tot.protein / tg.proteinLow : 0, { size: 88, stroke: 9, label: fmt(tot.protein), sub: tg ? `/ ${fmt(tg.proteinLow)}` : '', color: '#FFB04A' })}<small class="food-ring-label">g Protein</small></div>
        <div>${ring(tot.fiber / 30, { size: 88, stroke: 9, label: fmt(tot.fiber), sub: '/ 30', color: '#FFB04A' })}<small class="food-ring-label">g Ballaststoffe</small></div>
      </div>
      <div class="grid3 food-macros"><div><b>${fmt(tot.carbs)} g</b><span>Kohlenhydrate</span></div><div><b>${fmt(tot.fat)} g</b><span>Fett</span></div><div><b>${tg?`${fmt(tg.proteinLow)}–${fmt(tg.proteinHigh)} g`: '–'}</b><span>Protein-Ziel</span></div></div>
      <div class="tiny muted">${tg ? esc(tg.reason) : 'Für Ziele unter „Mehr“ Gewicht, Größe und Alter eintragen.'} Richtwerte, keine Laboranalyse.</div>
    </section>

    ${f.hints.length ? `<div class="banner info">${f.hints.map((h) => `<div>${esc(h)}</div>`).join('')}</div>` : ''}
    ${geneLines.length ? `<section class="card stack" style="gap:6px"><h2 class="sec" style="margin:0">${icon('dna', 14)} Aus deinen Genen</h2>${geneLines.map((l) => `<div class="small">${esc(l)}</div>`).join('')}</section>` : ''}

    <section class="card stack" style="gap:10px">
      <h2 class="sec" style="margin:0">Schnell eintragen</h2>
      <div class="chips wrap">${P.FOOD_PRESETS.map((p) => `<button class="press" data-act="nu-preset" data-id="${p.id}">${esc(p.name)}</button>`).join('')}</div>
      <form class="row" data-form="food-search" style="gap:8px"><input id="food-q" class="inp" type="search" enterkeyhint="search" placeholder="Lebensmittel oder Barcode-Nummer" value="${esc(f.query)}"><button class="btn press" type="submit">${f.busy ? '…' : 'Suchen'}</button></form>
      ${f.error ? `<div class="small" style="color:var(--red)">${esc(f.error)}</div>` : ''}
      ${f.results.length ? `<div class="stack" style="gap:6px">${f.results.slice(0, 12).map((p, i) => `<button class="choice press" data-act="nu-pick" data-i="${i}"><span style="flex:1"><span class="t">${esc(p.name)}</span><br><span class="d">${esc(p.brand || '')} · ${fmt(p.kcal100)} kcal · ${fmt(p.protein100, 1)} g Eiweiß je 100 g</span></span>${icon('plus', 18)}</button>`).join('')}</div>` : ''}
      ${f.pick ? amountPanel(f.pick) : ''}
      <button class="btn block press" data-act="nu-manual">${f.manual ? 'Eingabe schließen' : 'Von Hand eintragen'}</button>
      ${f.manual ? manualPanel() : ''}
      <div class="tiny muted">Suche über Open Food Facts (frei, ohne Konto). Barcodes: Nummer unter dem Strichcode eintippen – den Kamera-Scanner gibt es nur in der iPhone-App.</div>
    </section>

    <section class="card stack" style="gap:6px">
      <h2 class="sec" style="margin:0">Einträge</h2>
      ${entries.length ? entries.map((e) => `<div class="between hist"><span><b>${esc(e.name)}</b><br><span class="tiny muted">${clockOf(e.time)}${fin(e.grams) ? ` · ${fmt(e.grams)} g` : ''} · ${noNutrition(e) ? 'ohne Nährwerte' : `${fmt(e.kcal)} kcal · ${fmt(e.protein, 1)} g Eiweiß`}${e.tags?.length ? ` · ${e.tags.map((t) => P.FOOD_TAGS[t]).join(', ')}` : ''}</span></span>
        <button class="iconbtn" data-act="nu-del" data-id="${esc(e.id)}" aria-label="Löschen">${icon('trash', 18)}</button></div>`).join('') : '<div class="small muted">Noch nichts eingetragen.</div>'}
    </section>
  </div>`;
}

function amountPanel(p) {
  const g = UI.food.grams;
  const k = (p.kcal100 * g) / 100;
  return `<div class="card2 stack" style="gap:10px">
    <b>${esc(p.name)}${p.brand ? ` <span class="muted">(${esc(p.brand)})</span>` : ''}</b>
    <input id="food-g" type="range" min="5" max="${Math.max(500, (p.serving || 0) * 3)}" step="5" value="${g}" data-food="grams" aria-label="Gramm">
    <div class="between"><span class="num" style="font-size:22px;font-weight:700">${fmt(g)} g</span><span class="small muted">${fmt(k)} kcal · ${fmt((p.protein100 * g) / 100, 1)} g Eiweiß</span></div>
    <div class="chips">${[p.serving, 50, 100, 150, 200, 250].filter((v, i, a) => fin(v) && v > 0 && a.indexOf(v) === i).map((v) => `<button data-act="nu-grams" data-g="${v}" class="press">${v === p.serving ? `Portion ${fmt(v)} g` : `${v} g`}</button>`).join('')}</div>
    ${timeField()}
    <div class="grid2"><button class="btn press" data-act="nu-cancel">Abbrechen</button><button class="btn primary press" data-act="nu-add">Eintragen</button></div>
  </div>`;
}

function manualPanel() {
  return `<form class="card2 stack" style="gap:8px" data-form="food-manual">
    <label class="field">Name<input name="name" type="text" required placeholder="z. B. Pasta mit Tomatensoße"></label>
    <div class="grid2">
      <label class="field">kcal<input name="kcal" type="number" inputmode="decimal" min="0" required></label>
      <label class="field">Eiweiß g<input name="protein" type="number" inputmode="decimal" min="0" value="0"></label>
      <label class="field">Kohlenhydrate g<input name="carbs" type="number" inputmode="decimal" min="0" value="0"></label>
      <label class="field">Fett g<input name="fat" type="number" inputmode="decimal" min="0" value="0"></label>
      <label class="field">Ballaststoffe g<input name="fiber" type="number" inputmode="decimal" min="0"></label>
      ${timeField()}
    </div>
    <div class="chips wrap">${Object.entries(P.FOOD_TAGS).map(([k, v]) => `<label class="chip-check"><input type="checkbox" name="tag" value="${k}"><span>${v}</span></label>`).join('')}</div>
    <button class="btn primary block press" type="submit">Eintragen</button>
  </form>`;
}

function addEntry(entry) {
  const c = ctx();
  const all = store.nutrition.all();
  all.push(entry);
  store.nutrition.save(all);
  UI.food.hints = [...BV.hintsFor(entry), ...P.geneFoodHints(entry, c.genes, { caffeineCutoffMin: caffeineCutoff(c), fishThisWeek: P.fishMeals(all, entry.date) })];
  UI.food.time = null;
  UI.food.pick = null;
  buzz(20);
}

async function searchFood(query) {
  const f = UI.food;
  f.query = query.trim();
  if (!f.query) return;
  f.busy = true;
  f.error = '';
  f.results = [];
  f.pick = null;
  APP.render();
  try {
    const digits = f.query.replace(/\D/g, '');
    if (digits.length >= 8 && digits.length === f.query.replace(/[\s-]/g, '').length) {
      const res = await fetch(P.offProductUrl(digits));
      const json = await res.json().catch(() => ({}));
      const p = P.parseOFFProduct(json);
      if (p) {
        f.pick = p;
        f.grams = p.serving || 100;
      } else f.error = 'Diesen Barcode kennt Open Food Facts nicht (oder ohne Nährwerte).';
    } else {
      const res = await fetch(P.offSearchUrl(f.query));
      if (!res.ok) throw new Error(`HTTP ${res.status}`);
      f.results = P.parseOFFSearch(await res.json());
      if (!f.results.length) f.error = 'Nichts gefunden. Anders schreiben oder von Hand eintragen.';
    }
  } catch (e) {
    f.error = `Suche fehlgeschlagen (${e.message || 'kein Netz'}).`;
  }
  f.busy = false;
}

// ---------- Wetter ----------

async function loadWeather(place, force = false) {
  const w = store.weather.get();
  if (!place) return;
  if (!force && w.report && w.place && w.place.lat === place.lat && w.place.lon === place.lon && Date.now() - w.report.fetchedAt < 30 * 60000) return;
  UI.wx.busy = true;
  UI.wx.error = '';
  APP.render();
  try {
    const [fr, ar] = await Promise.all([fetch(P.forecastUrl(place)), fetch(P.airUrl(place)).catch(() => null)]);
    if (!fr.ok) throw new Error(`HTTP ${fr.status}`);
    const report = P.parseForecast(await fr.json(), place);
    if (!report) throw new Error('Antwort unlesbar');
    if (ar && ar.ok) report.air = P.parseAir(await ar.json().catch(() => null));
    store.weather.save({ place, report });
  } catch (e) {
    UI.wx.error = `Wetter nicht geladen (${e.message || 'kein Netz'}).`;
  }
  UI.wx.busy = false;
  APP.render();
}

export function viewWetter() {
  const w = store.weather.get();
  const r = w.report;
  const x = UI.wx;
  if (w.place && (!r || Date.now() - r.fetchedAt > 30 * 60000) && !x.busy && !x.error) setTimeout(() => loadWeather(w.place), 0);
  const c = ctx();
  const vitD = c.labs.vitd?.value;
  const todayPlan = planFor(c, trainingData()).find((d) => d.key === c.today);
  const advice = P.weatherAdvice(r, { vitDLow: fin(vitD) && vitD < 30, plannedHard: Boolean(todayPlan && P.KIND[todayPlan.kind].hard) });
  const best = P.bestTrainingHour(r);
  const search = `<section class="card stack" style="gap:8px">
      <form class="row" data-form="wx-search" style="gap:8px"><input id="wx-q" class="inp" type="search" enterkeyhint="search" placeholder="Ort suchen" value="${esc(x.query)}"><button class="btn press" type="submit">${x.searching ? '…' : 'Suchen'}</button></form>
      <button class="btn block press" data-act="wx-locate">${icon('pin', 18)} Ungefährer Standort</button>
      ${x.places.map((p, i) => `<button class="choice press" data-act="wx-place" data-i="${i}"><span style="flex:1"><span class="t">${esc(p.name)}</span><br><span class="d">${esc(p.country)}</span></span></button>`).join('')}
    </section>`;
  if (!w.place || !r) {
    return `<div class="title-row"><h1>Wetter</h1></div><div class="stack">
      ${x.busy ? '<div class="card small muted">Lade …</div>' : ''}${x.error ? `<div class="banner err">${esc(x.error)}</div>` : ''}
      <div class="small muted">Wähle einen Ort. Er bleibt nur in diesem Browser gespeichert; Open-Meteo bekommt nur die Koordinaten.</div>${search}</div>`;
  }
  const now = Date.now();
  const hours = r.hours.filter((h) => h.t >= now - 3600000).slice(0, 24);
  const lo = Math.min(...r.days.map((d) => d.low));
  const hi = Math.max(...r.days.map((d) => d.high));
  const span = Math.max(1, hi - lo);
  const air = r.air;
  return `<div class="title-row"><h1>Wetter</h1><button class="iconbtn" data-act="wx-refresh" aria-label="Neu laden">↻</button></div>
  <div class="stack">
    ${x.error ? `<div class="banner err">${esc(x.error)}</div>` : ''}
    <section class="card stack center-card wx-hero" style="gap:6px">
      <div class="small muted">${icon('pin', 14)} ${esc(w.place.name)}</div>
      <div class="wx-ic float">${icon(P.weatherIcon(r.code, r.isDay), 64)}</div>
      <div class="num" style="font-size:64px;font-weight:300;line-height:1">${fmt(r.temp)}°</div>
      <div>${esc(P.weatherText(r.code))}${fin(r.feels) ? ` · gefühlt ${fmt(r.feels)}°` : ''}</div>
      <div class="tiny muted">Luftfeuchte ${fmt(r.humidity)} % · Wind ${fmt(r.wind)} km/h · UV ${fmt(r.uv, 1)} · Stand ${clockOf(r.fetchedAt)}</div>
    </section>
    ${best ? `<section class="card row" style="gap:14px"><span class="disc">${icon('run', 26)}</span><div><div class="tiny muted">BESTE TRAININGSZEIT HEUTE</div><b style="font-size:20px">${String(best.hour).padStart(2, '0')}:00 Uhr</b><div class="small muted">${fmt(best.feels ?? best.temp)}° gefühlt · ${fmt(best.rain ?? 0)} % Regen${todayPlan ? ` · geplant: ${esc(P.KIND[todayPlan.kind].title)}` : ''}</div></div></section>` : ''}
    ${advice.length ? `<section class="card stack" style="gap:8px"><h2 class="sec" style="margin:0">Für dich heute</h2>${advice.map((a) => `<div><b>${esc(a.title)}</b><div class="small muted">${esc(a.text)}</div></div>`).join('')}</section>` : ''}
    <section class="card stack" style="gap:8px"><h2 class="sec" style="margin:0">24 Stunden</h2>
      <div class="hours">${hours.map((h) => `<div class="hr ${best && h.t === best.t ? 'best' : ''}"><span class="tiny muted">${String(h.hour).padStart(2, '0')}</span>${icon(P.weatherIcon(h.code, h.isDay), 20)}<b class="num">${fmt(h.temp)}°</b><span class="tiny muted">${fin(h.rain) && h.rain >= 20 ? `${fmt(h.rain)} %` : '&nbsp;'}</span></div>`).join('')}</div>
    </section>
    <section class="card stack" style="gap:8px"><h2 class="sec" style="margin:0">${r.days.length} Tage</h2>
      ${r.days.map((d, i) => `<div class="dayrow"><span style="width:44px">${i === 0 ? 'Heute' : WD_LONG[P.weekdayIndex(d.date)]}</span>${icon(P.weatherIcon(d.code), 20)}<span class="num muted" style="width:34px;text-align:right">${fmt(d.low)}°</span>
        <span class="bar"><i style="left:${((d.low - lo) / span) * 100}%;right:${100 - ((d.high - lo) / span) * 100}%"></i></span><span class="num" style="width:34px">${fmt(d.high)}°</span></div>`).join('')}
    </section>
    ${air ? `<section class="card stack" style="gap:6px"><h2 class="sec" style="margin:0">Luft & Pollen</h2>
      <div class="grid3"><div class="stat"><div class="v num">${fmt(air.aqi)}</div><div class="l">Luftindex (EU)</div></div><div class="stat"><div class="v num">${fmt(air.pm25, 1)}</div><div class="l">Feinstaub PM2,5</div></div><div class="stat"><div class="v num">${fmt(air.maxPollen)}</div><div class="l">Pollen (max.)</div></div></div>
      <div class="tiny muted">Pollen nur für Europa, Körner/m³. Luftindex: bis 40 gut, über 60 schlecht.</div></section>` : ''}
    <details class="card"><summary class="small">Ort ändern</summary><div style="margin-top:10px">${search}</div></details>
    <div class="tiny muted" style="text-align:center">Wetterdaten: Open-Meteo.com (CC BY 4.0)</div>
  </div>`;
}

async function searchPlace(q) {
  UI.wx.query = q.trim();
  if (!UI.wx.query) return;
  UI.wx.searching = true;
  APP.render();
  try {
    const res = await fetch(P.geocodeUrl(UI.wx.query));
    UI.wx.places = P.parseGeocode(await res.json());
    if (!UI.wx.places.length) UI.wx.error = 'Ort nicht gefunden.';
    else UI.wx.error = '';
  } catch {
    UI.wx.error = 'Ortssuche fehlgeschlagen (kein Netz?).';
  }
  UI.wx.searching = false;
}

// ---------- Erfolge ----------

function achievementInputs(c) {
  const t = trainingData();
  const days = c.days || {};
  const need = c.sleepNeed || 480;
  const sleepScoreByDay = {};
  const stepsByDay = {};
  let greenDays = 0;
  for (const [k, d] of Object.entries(days)) {
    const s = P.sleepScore(d, need);
    if (s) sleepScoreByDay[k] = s.score;
    if (fin(d.steps)) stepsByDay[k] = d.steps;
  }
  const series = In.readinessSeries(days, { sleepNeed: need }) || [];
  greenDays = series.filter((x) => x && In.bandOf(x.v) === 'gruen').length;
  const ci = PR.active(localStorage).isThisDevice ? store.checkins.all() : {};
  return {
    today: c.today, sleepScoreByDay, stepsByDay,
    checkinDays: Object.keys(ci).filter((k) => Object.values(ci[k] || {}).some((v) => v !== null && v !== undefined && v !== '')),
    nutritionDays: [...new Set(store.nutrition.all().map((e) => e.date))],
    strengthSessions: t.sessions.length, cardioSessions: t.cardio.length,
    intervalSessions: t.cardio.filter((x) => ['norwegian-4x4', '30-30', 'pyramid', 'quick-20'].includes(x.routineId)).length,
    labCount: Object.keys(c.labs || {}).length, hasDNA: c.hasDNA, greenDays, liveSessions: PR.active(localStorage).isThisDevice ? store.sessions.all().length : 0,
  };
}

export function viewErfolge() {
  const c = ctx();
  const x = achievementInputs(c);
  const st = P.streaks(x);
  const bd = P.badges(x);
  const n = bd.filter((b) => b.unlocked).length;
  return `<div class="title-row"><h1>Erfolge</h1></div>
  <div class="stack">
    <section class="card stack center-card" style="gap:8px">${ring(n / bd.length, { size: 170, stroke: 12, label: `<span style="font-size:46px;font-weight:700">${n}</span>`, sub: `von ${bd.length}` })}<b>Abzeichen freigeschaltet</b></section>
    <section class="card stack" style="gap:4px"><h2 class="sec" style="margin:0 0 6px">Serien</h2>
      ${st.map((s) => `<div class="between hist"><span class="row"><span class="disc sm ${s.current >= 3 ? 'on' : ''}">${icon(s.icon, 18)}</span><span><b>${s.title}</b><br><span class="tiny muted">Rekord: ${s.best} ${P.unit(s.unit, s.best)}</span></span></span><span><b class="num" style="font-size:22px">${s.current}</b> <span class="tiny muted">${P.unit(s.unit, s.current)}</span></span></div>`).join('')}
      <div class="tiny muted">Eine Serie zählt bis gestern weiter, solange heute noch nichts eingetragen ist.</div>
    </section>
    <section class="card stack" style="gap:10px"><h2 class="sec" style="margin:0">Abzeichen</h2>
      <div class="badges">${bd.map((b) => `<div class="badge ${b.unlocked ? 'on' : ''}">${ring(b.progress, { size: 66, stroke: 5, label: icon(b.icon, 22) })}<b class="small">${esc(b.title)}</b><span class="tiny muted">${esc(b.detail)}</span></div>`).join('')}</div>
    </section>
  </div>`;
}

// ---------- Schlafwert ----------

export function viewSchlaf() {
  const c = ctx();
  const days = c.days || {};
  const keys = Object.keys(days).filter((k) => fin(days[k].sleepMin ?? days[k].mainSleepMinutes)).sort();
  const key = keys.at(-1);
  const need = c.sleep?.tonight || c.sleepNeed || 480;
  if (!key) {
    return `<div class="title-row"><h1>Schlafwert</h1></div><section class="card small muted">Noch keine Schlafdaten. Sie kommen aus dem WHOOP-Import (unter „Körper“) oder von Google Health (unter „Mehr“). In der iPhone-App kommen sie zusätzlich aus Apple Health.</section>`;
  }
  const d = { ...days[key], sleepMin: days[key].sleepMin ?? days[key].mainSleepMinutes };
  const s = P.sleepScore(d, c.sleepNeed || 480);
  const trend = keys.slice(-14).map((k) => ({ k, s: P.sleepScore({ ...days[k], sleepMin: days[k].sleepMin ?? days[k].mainSleepMinutes }, c.sleepNeed || 480)?.score ?? 0 }));
  const bed = c.sleep?.bedtime;
  return `<div class="title-row"><h1>Schlafwert</h1></div>
  <div class="stack">
    <section class="card stack center-card" style="gap:8px">
      <div class="tiny muted">Nacht zum ${dateDE(key)}</div>
      ${ring(s.score / 100, { size: 190, stroke: 14, label: `<span style="font-size:58px;font-weight:700">${s.score}</span>`, sub: P.RATING_LABEL[s.rating] })}
    </section>
    <div class="grid2">${s.parts.map((p) => `<button class="comp press ${UI.sleepOpen === p.key ? 'open' : ''}" data-act="sl-part" data-key="${p.key}">
      <span class="tiny muted">${esc(p.title)}</span><b>${esc(P.RATING_LABEL[p.rating])}</b><span class="bar"><i style="width:${Math.round(p.fraction * 100)}%"></i></span><span class="tiny muted num">${esc(p.value)}</span>
      ${UI.sleepOpen === p.key ? `<span class="tiny" style="margin-top:6px;text-align:left">${esc(p.text)}</span>` : ''}</button>`).join('')}</div>
    <section class="card stack" style="gap:6px"><h2 class="sec" style="margin:0">Schlafbedarf heute Nacht</h2>
      <div class="between"><b class="num" style="font-size:28px">${hm(need)} h</b>${fin(bed) ? `<span class="small">Ins Bett gegen <b>${hm(bed)}</b></span>` : ''}</div>
      <div class="tiny muted">${c.sleep?.debt ? `Schlafschuld 7 Tage: ${hm(c.sleep.debt)} h. ` : ''}Grundbedarf + ¼ der Schlafschuld + Zuschlag nach hartem Training. Faustregel, kein Messwert.</div>
    </section>
    <section class="card stack" style="gap:8px"><h2 class="sec" style="margin:0">14 Nächte</h2>
      <div class="tiny muted">Skala 40–100 · weiß = ab 85</div><div class="nbars">${trend.map((t) => `<span title="${dateDE(t.k)}: ${t.s}"><i style="height:${Math.max(4, Math.min(100, ((t.s - 40) / 60) * 100))}%" class="${t.s >= 85 ? 'hi' : ''}"></i></span>`).join('')}</div>
    </section>
    <div class="tiny muted">Ohne Puls-Samples aus der Nacht fehlen hier „Puls-Abfall“ und Einschlafzeit – die zeigt die iPhone-App mit Apple Health. Wearables schätzen Schlafphasen nur grob.</div>
  </div>`;
}

// ---------- Aktionen und Eingaben ----------

export const actions = {
  'tr-goal': (el) => {
    const t = trainingData();
    t.goal = el.dataset.id;
    store.training.save(t);
    buzz(10);
  },
  'tr-days': (el) => {
    const t = trainingData();
    t.daysPerWeek = Math.max(2, Math.min(6, t.daysPerWeek + Number(el.dataset.d)));
    store.training.save(t);
    buzz(10);
  },
  'tr-day': (el) => {
    UI.selDay = el.dataset.key;
  },
  'tr-del': (el) => {
    if (!confirm('Diesen Eintrag löschen?')) return;
    const t = trainingData();
    if (el.dataset.kind === 'cardio') t.cardio = t.cardio.filter((x) => x.id !== el.dataset.id);
    else t.sessions = t.sessions.filter((x) => x.id !== el.dataset.id);
    store.training.save(t);
  },
  'pl-start': (el) => {
    startPlayer(el.dataset.id);
    if (PL.routine) say(`${PL.routine.title}. Los geht's.`);
  },
  'pl-pause': () => {
    if (PL.pausedAt) {
      PL.start += Date.now() - PL.pausedAt;
      PL.pausedAt = null;
      say('Weiter');
    } else {
      PL.pausedAt = Date.now();
      say('Pause');
    }
  },
  'pl-skip': (el) => {
    const pos = P.position(PL.routine, elapsed());
    if (!pos) return;
    const target = Math.max(0, Math.min(PL.routine.steps.length - 1, pos.index + Number(el.dataset.d)));
    PL.offset += P.stepStart(PL.routine, target) - elapsed();
    PL.lastIndex = -1;
  },
  'pl-voice': () => {
    PL.voice = !PL.voice;
    if (!PL.voice && 'speechSynthesis' in window) speechSynthesis.cancel();
  },
  'pl-stop': () => {
    if (!confirm('Routine beenden? Ab einer Minute wird sie gesichert.')) return;
    savePlayer();
    PL.done = true;
    wake(false);
    if ('speechSynthesis' in window) speechSynthesis.cancel();
  },
  'pl-close': () => {
    PL.routine = null;
    APP.go('training');
  },
  'st-open': (el) => openStrength(el.dataset.id),
  'st-done': (el) => {
    const row = UI.strength?.rows[el.dataset.ex]?.[Number(el.dataset.i)];
    if (row) row.done = !row.done;
    buzz(15);
  },
  'st-save': () => {
    const st = UI.strength;
    const routine = st && P.STRENGTH_DEFAULTS.find((r) => r.id === st.routineId);
    if (!routine) return;
    const exercises = routine.exercises
      .map((ex) => ({ id: ex.id, name: ex.name, sets: st.rows[ex.id].filter((r) => r.done).map((r) => ({ weight: Number(String(r.weight).replace(',', '.')) || 0, reps: Number(r.reps) || 0 })) }))
      .filter((e) => e.sets.length);
    if (!exercises.length) {
      alert('Noch kein Satz abgehakt.');
      return;
    }
    const t = trainingData();
    t.sessions = [{ id: `s-${Date.now()}`, date: Date.now(), routineId: routine.id, name: routine.name, exercises, note: st.note }, ...t.sessions].slice(0, 400);
    store.training.save(t);
    UI.strength = null;
    confetti();
    APP.go('training');
  },
  'nu-day': (el) => {
    UI.food.day = el.dataset.key > todayKey() ? todayKey() : el.dataset.key;
    UI.food.time = null;
    UI.food.hints = [];
  },
  'nu-preset': (el) => {
    const p = P.FOOD_PRESETS.find((x) => x.id === el.dataset.id);
    if (!p) return;
    UI.food.pick = p;
    UI.food.grams = p.serving || 100;
  },
  'nu-pick': (el) => {
    const p = UI.food.results[Number(el.dataset.i)];
    if (!p) return;
    UI.food.pick = p;
    UI.food.grams = p.serving || 100;
  },
  'nu-grams': (el) => (UI.food.grams = Number(el.dataset.g)),
  'nu-cancel': () => (UI.food.pick = null),
  'nu-add': () => {
    const p = UI.food.pick;
    if (!p) return;
    const day = foodDay();
    addEntry(P.foodEntry(p, UI.food.grams, day, foodTime(day)));
  },
  'nu-manual': () => (UI.food.manual = !UI.food.manual),
  'nu-del': (el) => {
    store.nutrition.save(store.nutrition.all().filter((e) => e.id !== el.dataset.id));
  },
  'wx-place': (el) => {
    const p = UI.wx.places[Number(el.dataset.i)];
    if (!p) return;
    UI.wx.places = [];
    UI.wx.query = '';
    store.weather.save({ place: p, report: null });
    loadWeather(p, true);
  },
  'wx-refresh': () => loadWeather(store.weather.get().place, true),
  'wx-locate': () => {
    if (!navigator.geolocation) {
      UI.wx.error = 'Dieser Browser gibt keinen Standort heraus.';
      return;
    }
    navigator.geolocation.getCurrentPosition(
      (pos) => {
        const p = { name: 'Mein Standort', lat: Math.round(pos.coords.latitude * 100) / 100, lon: Math.round(pos.coords.longitude * 100) / 100, country: '' };
        store.weather.save({ place: p, report: null });
        loadWeather(p, true);
      },
      () => {
        UI.wx.error = 'Standort nicht freigegeben – such den Ort einfach per Name.';
        APP.render();
      },
      { enableHighAccuracy: false, timeout: 10000, maximumAge: 3600000 },
    );
  },
  'sl-part': (el) => (UI.sleepOpen = UI.sleepOpen === el.dataset.key ? null : el.dataset.key),
};

/** Eingaben und Formulare dieses Moduls (einmal registrieren). */
export function bind() {
  document.body.addEventListener('input', (ev) => {
    const el = ev.target;
    if (el.dataset?.food === 'time') {
      UI.food.time = el.value || null;
      return;
    }
    if (el.dataset?.food === 'grams') {
      UI.food.grams = Number(el.value);
      const box = el.closest('.card2');
      const p = UI.food.pick;
      if (box && p) {
        const v = box.querySelector('.between .num');
        const m = box.querySelector('.between .muted');
        if (v) v.textContent = `${fmt(UI.food.grams)} g`;
        if (m) m.textContent = `${fmt((p.kcal100 * UI.food.grams) / 100)} kcal · ${fmt((p.protein100 * UI.food.grams) / 100, 1)} g Eiweiß`;
      }
      return;
    }
    const st = el.dataset?.st;
    if (!st || !UI.strength) return;
    if (st === 'w' || st === 'r') {
      const row = UI.strength.rows[el.dataset.ex]?.[Number(el.dataset.i)];
      if (row) row[st === 'w' ? 'weight' : 'reps'] = el.value;
    }
    if (st === 'session') UI.strength.note = el.value;
  });
  document.body.addEventListener('change', (ev) => {
    const el = ev.target;
    if (el.dataset?.st === 'note') {
      const t = trainingData();
      t.notes = { ...t.notes, [el.dataset.ex]: el.value.slice(0, 200) };
      store.training.save(t);
    }
  });
  document.body.addEventListener('submit', async (ev) => {
    const form = ev.target;
    const kind = form.dataset?.form;
    if (kind === 'food-search') {
      ev.preventDefault();
      await searchFood(form.querySelector('#food-q').value);
      APP.render();
    }
    if (kind === 'wx-search') {
      ev.preventDefault();
      await searchPlace(form.querySelector('#wx-q').value);
      APP.render();
    }
    if (kind === 'food-manual') {
      ev.preventDefault();
      const fd = new FormData(form);
      const n = (k) => {
        const v = Number(String(fd.get(k) ?? '').replace(',', '.'));
        return fin(v) && v >= 0 ? v : 0;
      };
      const name = String(fd.get('name') || '').trim();
      if (!name) return;
      const day = foodDay();
      const fiberRaw = String(fd.get('fiber') ?? '').trim();
      addEntry({
        id: `f-${Date.now()}`, date: day, time: foodTime(day), name, grams: null,
        kcal: n('kcal'), protein: n('protein'), carbs: n('carbs'), fat: n('fat'), fiber: fiberRaw ? n('fiber') : null, tags: fd.getAll('tag').map(String),
      });
      UI.food.manual = false;
      APP.render();
    }
  });
}

/** Ansichten, die jede Sekunde neu gezeichnet werden. */
export const LIVE_VIEWS = ['player'];

/** Kurzfassung für den Coach (Training, Ernährung, Wetter, Gene). */
export function coachFacts() {
  try {
    const c = ctx();
    const lines = [];
    const t = trainingData();
    const today = planFor(c, t).find((d) => d.key === c.today);
    if (today) lines.push(`Trainingsplan heute: ${P.KIND[today.kind].title}${today.hr ? ` (${today.hr[0]}–${today.hr[1]} bpm)` : ''}${today.adjusted ? ', angepasst wegen Erholung/Belastung' : ''}.`);
    const lastCardio = t.cardio[0];
    if (lastCardio) lines.push(`Letzte geführte Cardio-Einheit: ${lastCardio.title} am ${new Date(lastCardio.date).toLocaleDateString('de-DE')}.`);
    const food = store.nutrition.all().filter((e) => e.date === c.today);
    if (food.length) {
      const tot = P.totals(food);
      lines.push(`Gegessen heute (eingetragen): ${Math.round(tot.kcal)} kcal, ${Math.round(tot.protein)} g Eiweiß, ${Math.round(tot.fiber)} g Ballaststoffe.`);
    }
    if (c.genes.hasData) {
      const g = c.genes;
      const parts = [];
      if (g.caffeine !== 'unknown') parts.push(`Koffein-Abbau ${g.caffeine === 'slow' ? 'langsam' : g.caffeine === 'medium' ? 'mittel' : 'schnell'} (CYP1A2)`);
      if (g.heartGeneRisk) parts.push('erhöhtes erbliches Herzrisiko (Lp(a)/9p21)');
      if (g.metabolicRisk) parts.push('Stoffwechsel-Veranlagung (TCF7L2/FTO)');
      if (g.actn3 !== 'unknown') parts.push(`ACTN3 ${g.actn3.toUpperCase()}`);
      if (g.lactose === 'maybeIntolerant') parts.push('evtl. laktoseintolerant (LCT)');
      if (g.alcoholFlush) parts.push('ALDH2-Variante');
      if (parts.length) lines.push(`Gene (Veranlagung, keine Diagnose): ${parts.join(', ')}.`);
    }
    const flagged = Object.values(c.labs || {}).map((e) => {
      const def = H.LABS.find((l) => l.key === e.key);
      const flag = def ? def.check(e.value) : 'ok';
      return flag !== 'ok' && def ? `${def.label} ${String(e.value).replace('.', ',')} ${def.unit} (${flag}, ${e.date})` : null;
    }).filter(Boolean);
    if (flagged.length) lines.push(`Auffällige Blutwerte: ${flagged.join('; ')}.`);
    const w = store.weather.get();
    if (w.report && Date.now() - w.report.fetchedAt < 6 * 3600000) lines.push(`Wetter: ${Math.round(w.report.temp)} °C, ${P.weatherText(w.report.code)}, UV ${w.report.uv ?? '–'}.`);
    return lines.join('\n');
  } catch {
    return '';
  }
}

export const foodDayKey = () => foodDay();
