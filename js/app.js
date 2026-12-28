// Henda – Web-App (früher „Vital Cockpit“). Oberfläche und Ablauf; die Rechnungen stehen in core.js.

import * as C from './core.js';
import * as Native from './nativeui.js';
import { TABS } from './ui.js';
import * as store from './store.js';
import { HeartRateLink, bluetoothAvailable } from './ble.js';
import { PulsoidLink, cleanToken } from './pulsoid.js';
import * as K from './koerper.js';
import * as Hx from './heute.js';
import * as L from './laufband.js';
import * as In from './insights.js';
import * as G from './google.js';
import { SUGGESTIONS, rulesAnswer, askClaude, askGemini } from './coach.js';
import * as A from './apple.js';
import { CONFIG } from './config.js';
import { authorizeUrl as pulsoidAuthorizeUrl, tokenFromRedirect } from './pulsoid.js';
import * as PV from './plusview.js';
import * as SU from './syncui.js';
import * as PF from './profilview.js';
import * as CH from './chart.js';
import * as V5 from './v05.js';
import * as KK from './koerperkarte.js';
import { interpretDNA } from './health.js';
import * as PR from './profiles.js';
import * as HK from './herkunft.js';
import * as BV from './beschwerdenview.js';
import { renderForProfile } from './profile-scope.js';

// ---------- Hilfen ----------

const $ = (sel) => document.querySelector(sel);
const esc = (s) => String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]);

const I = {
  heart: (c = '#EF5350', s = 18, cls = '') => `<svg class="${cls}" width="${s}" height="${s}" viewBox="0 0 24 24" fill="${c}" aria-hidden="true"><path d="M12 21s-7.5-4.6-9.6-9.3A5.4 5.4 0 0 1 12 6.1a5.4 5.4 0 0 1 9.6 5.6C19.5 16.4 12 21 12 21z"/></svg>`,
  wave: (c) => `<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="${c}" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M2 12h4l2-6 4 12 2-6h8"/></svg>`,
  hrv: `<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="#9B8CFF" stroke-width="2" stroke-linecap="round" aria-hidden="true"><path d="M3 12c2-5 4-5 6 0s4 5 6 0 4-5 6 0"/></svg>`,
  sensor: `<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="#F2F2F2" stroke-width="2" stroke-linecap="round" aria-hidden="true"><circle cx="12" cy="12" r="1.5"/><path d="M8.5 8.5a5 5 0 0 0 0 7M15.5 8.5a5 5 0 0 1 0 7M5.6 5.6a9 9 0 0 0 0 12.8M18.4 5.6a9 9 0 0 1 0 12.8"/></svg>`,
  cal: `<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="#4A9DFF" stroke-width="2" aria-hidden="true"><rect x="3" y="5" width="18" height="16" rx="2"/><path d="M3 10h18M8 3v4M16 3v4"/></svg>`,
  play: `<svg width="16" height="16" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true"><path d="M8 5l11 7-11 7z"/></svg>`,
  run: `<svg width="26" height="26" viewBox="0 0 24 24" fill="none" stroke="#F2F2F2" stroke-width="2" stroke-linecap="round" aria-hidden="true"><circle cx="14" cy="4" r="2"/><path d="M5 21l4-6 3 2 1-5 4 3h3M9 15l-2-4 5-2 2 3"/></svg>`,
  wind: `<svg width="26" height="26" viewBox="0 0 24 24" fill="none" stroke="#F2F2F2" stroke-width="2" stroke-linecap="round" aria-hidden="true"><path d="M3 8h11a3 3 0 1 0-3-3M3 12h15a3 3 0 1 1-3 3M3 16h8"/></svg>`,
  timer: `<svg width="26" height="26" viewBox="0 0 24 24" fill="none" stroke="#F2F2F2" stroke-width="2" stroke-linecap="round" aria-hidden="true"><circle cx="12" cy="13" r="8"/><path d="M12 9v4l2.5 2.5M10 2h4"/></svg>`,
  left: `<svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" aria-hidden="true"><path d="M15 5l-7 7 7 7"/></svg>`,
  right: `<svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" aria-hidden="true"><path d="M9 5l7 7-7 7"/></svg>`,
  up: `<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M12 19V5M6 11l6-6 6 6"/></svg>`,
  trash: `<svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" aria-hidden="true"><path d="M4 7h16M10 11v6M14 11v6M6 7l1 13h10l1-13M9 7V4h6v3"/></svg>`,
};

// ---------- Zustand ----------

const S = {
  view: 'heute',
  prevView: null,
  tread: null, // Laufband: {start, kmh, incline, segments, samples, workEnd}
  treadDone: null,
  restCache: null,
  settings: store.settings.get(),
  bpm: null,
  lastAt: 0,
  contact: null,
  recent: [], // [{t,bpm}] letzte 60 min (live oder Simulation)
  pending: [], // echte Proben, noch nicht als Minuten gespeichert
  rr: [],
  rmssd: null,
  hasRR: false,
  simulating: false,
  simTarget: 72,
  session: null, // {kind,title,start,acc,simulated}
  lastFinished: null,
  events: [],
  chartMinutes: 5,
  stressDay: C.dayKey(Date.now()),
  breath: { mode: 'setup', pattern: 0, minutes: 3, start: 0, startBpm: null, hist: [] },
  coach: { messages: store.coach.all(), busy: false, error: '', draft: '' },
  googleBusy: false,
  googleLog: store.google.meta().log || [],
  alert: null,
  lastAlertAt: 0,
  highSince: null,
  refCache: null,
  wakeLock: null,
  backupMsg: null,
  appleMsg: null,
  touchAt: 0, // letzter Fingerdruck (Sekunden-Neuzeichnen kurz aussetzen, damit kein Tipp verloren geht)
};

const link = new HeartRateLink();
const relay = new PulsoidLink();
/** Aktive Pulsquelle: Pulsoid-Brücke, sobald sie benutzt wird, sonst Bluetooth. */
const source = () => (relay.state !== 'idle' ? relay : link);

// ---------- Ableitungen ----------

function googleDays() {
  return store.google.days();
}

/** Öffentliche Client-IDs: eigene Eingabe unter „Mehr“, sonst die der geteilten Seite (config.js). */
const googleClientId = () => (S.settings.googleClientId || CONFIG.googleClientId || '').trim();
const pulsoidClientId = () => (S.settings.pulsoidClientId || CONFIG.pulsoidClientId || '').trim();
/** Adresse dieser Seite ohne index.html und ohne #… – so muss sie bei Pulsoid eingetragen sein. */
const appUrl = () => `${location.origin}${location.pathname.replace(/index\.html$/, '')}`;

/** Ruhepuls: Median der letzten 7 Nächte (WHOOP-Import oder Google), sonst Einstellung. 60 s zwischengespeichert. */
function restingInfo() {
  if (S.restCache && Date.now() - S.restCache.at < 60000) return S.restCache.info;
  const days = In.mergeDays(store.health.data().days, googleDays(), store.apple.days());
  const keys = Object.keys(days).filter((k) => typeof days[k].rhr === 'number').sort().slice(-7);
  const values = keys.map((k) => days[k].rhr);
  const info = values.length
    ? { value: Math.round(C.percentile(values, 0.5)), source: `Median aus ${values.length} Nächten (Import/Google)` }
    : { value: Number(S.settings.restingHR) || 60, source: 'deine Eingabe unter „Mehr“' };
  S.restCache = { at: Date.now(), info };
  return info;
}

function profile() {
  return { ...C.profileFrom(S.settings), restingHR: restingInfo().value };
}

const hasSignal = () => Date.now() - S.lastAt < 10000;

function dayMinutes(key) {
  const own = store.minutes.day(key);
  const g = [...(store.apple.minutes()[key] || []), ...(googleDays()[key]?.hrMinutes || [])];
  if (!g.length) return own;
  const map = new Map(g.map(([m, b]) => [m, b]));
  own.forEach((s) => map.set(Math.floor(s.t / 60000), s.bpm)); // eigene Live-Werte haben Vorrang
  return [...map.entries()].sort((a, b) => a[0] - b[0]).map(([m, bpm]) => ({ t: m * 60000, bpm }));
}

function dayMinutesWithPending(key) {
  const base = dayMinutes(key);
  if (key !== C.dayKey(Date.now()) || !S.pending.length) return base;
  const map = new Map(base.map((s) => [Math.floor(s.t / 60000), s.bpm]));
  C.toMinutes(S.pending).forEach((s) => map.set(Math.floor(s.t / 60000), s.bpm));
  return [...map.entries()].sort((a, b) => a[0] - b[0]).map(([m, bpm]) => ({ t: m * 60000, bpm }));
}

function extrasFor(key) {
  const g = googleDays()[key] || {};
  const sessions = store.sessions.all().filter((s) => C.dayKey(s.start) === key);
  return { sessions, sleep: g.sleep || [] };
}

function reference() {
  if (S.refCache && Date.now() - S.refCache.at < 5 * 60000) return S.refCache.ref;
  const today = C.dayKey(Date.now());
  const p = profile();
  const days = store.minutes
    .keys()
    .filter((k) => k < today)
    .slice(-14)
    .map((k) => ({ minutes: dayMinutes(k), restingHR: googleDays()[k]?.restingHR ?? null, ...extrasFor(k) }));
  const ref = C.personalReference(days, p);
  S.refCache = { at: Date.now(), ref };
  return ref;
}

function analyze(key) {
  const p = profile();
  const g = googleDays()[key];
  const prof = g?.restingHR ? { ...p, restingHR: g.restingHR } : p;
  return C.analyzeDay(dayMinutesWithPending(key), prof, reference(), extrasFor(key));
}

function liveStress() {
  if (!hasSignal()) return null;
  return C.liveStress(S.recent, Date.now(), profile(), reference());
}

// ---------- Ereignisse, Speicher ----------

function log(text, color = '#F2F2F2') {
  S.events.unshift({ t: Date.now(), text, color });
  S.events = S.events.slice(0, 30);
}

let lastZone;
let zoneCandidate;
let zoneSince = 0;
let lastBand;
let bandCandidate;
let bandSince = 0;

/** Meldet Zonenwechsel nach 20 s und Stresswechsel nach 60 s Stabilität. */
function trackChanges(bpm) {
  const p = profile();
  const z = C.zone(bpm, p);
  const now = Date.now();
  if (z !== lastZone) {
    if (zoneCandidate !== z) {
      zoneCandidate = z;
      zoneSince = now;
    }
    if (lastZone === undefined || now - zoneSince >= 20000) {
      lastZone = z;
      zoneCandidate = undefined;
      log(`Zone ${C.zoneLabel(z)} · ${Math.round(bpm)} bpm`, z === null ? '#8A97A5' : C.ZONE_COLORS[z]);
    }
  } else zoneCandidate = undefined;

  const ls = C.liveStress(S.recent, now, p, reference());
  if (ls.kind !== 'value') return;
  const band = C.stressBand(ls.value);
  if (band !== lastBand) {
    if (bandCandidate !== band) {
      bandCandidate = band;
      bandSince = now;
    }
    if (now - bandSince >= 60000) {
      lastBand = band;
      bandCandidate = undefined;
      log(`Stress jetzt ${C.BAND_LABEL[band].toLowerCase()} (${C.dec(ls.value)})`, C.stressColor(ls.value));
    }
  } else bandCandidate = undefined;
}

function ingest(bpm, t, { simulated = false, rr = [], contact = null } = {}) {
  S.bpm = bpm;
  S.lastAt = t;
  S.contact = contact;
  S.recent.push({ t, bpm });
  const cutoff = t - 60 * 60000;
  while (S.recent.length && S.recent[0].t < cutoff) S.recent.shift();
  if (!simulated) S.pending.push({ t, bpm });
  if (rr.length) {
    S.hasRR = true;
    S.rr = S.rr.concat(C.cleanRR(rr, S.rr.length ? S.rr[S.rr.length - 1] : null)).slice(-120);
    S.rmssd = C.rmssd(S.rr.slice(-60));
  }
  if (S.session) C.accumulate(S.session.acc, bpm, t, profile());
  if (S.tread) S.tread.samples.push({ t, bpm });
  if (S.view === 'atmen' && S.breath.mode === 'running') S.breath.hist.push(bpm);
  trackChanges(bpm);
  checkAlert(bpm, t);
}

function flushMinutes() {
  if (!S.pending.length) return;
  const byDay = {};
  for (const s of S.pending) (byDay[C.dayKey(s.t)] = byDay[C.dayKey(s.t)] || []).push(s);
  // Die laufende Minute bleibt offen, bis sie vorbei ist.
  const currentMinute = Math.floor(Date.now() / 60000);
  const keep = S.pending.filter((s) => Math.floor(s.t / 60000) === currentMinute);
  for (const [key, list] of Object.entries(byDay)) {
    const done = list.filter((s) => Math.floor(s.t / 60000) !== currentMinute);
    if (done.length) store.minutes.add(key, C.toMinutes(done));
  }
  S.pending = keep;
  S.refCache = null;
}

// ---------- Alarm ----------

function beep() {
  try {
    const ctx = new (window.AudioContext || window.webkitAudioContext)();
    const o = ctx.createOscillator();
    const g = ctx.createGain();
    o.frequency.value = 880;
    g.gain.value = 0.15;
    o.connect(g).connect(ctx.destination);
    o.start();
    o.stop(ctx.currentTime + 0.35);
  } catch {
    // ohne Ton
  }
}

function checkAlert(bpm, t) {
  if (!S.settings.highHRAlert || S.session?.kind === 'workout') {
    S.highSince = null;
    return;
  }
  if (bpm >= Number(S.settings.highHRThreshold)) {
    if (!S.highSince) S.highSince = t;
    if (t - S.highSince >= 30000 && t - S.lastAlertAt > 30 * 60000) {
      S.lastAlertAt = t;
      S.alert = `Puls seit 30 Sekunden über ${S.settings.highHRThreshold} bpm (jetzt ${Math.round(bpm)}) – ohne laufendes Workout.`;
      log(`Hinweis: hoher Puls ${Math.round(bpm)} bpm`, '#EF5350');
      beep();
    }
  } else S.highSince = null;
}

// ---------- Bildschirm anlassen ----------

async function updateWakeLock() {
  const want = S.settings.keepScreenOn && (source().state === 'connected' || S.simulating) && document.visibilityState === 'visible';
  try {
    if (want && !S.wakeLock && 'wakeLock' in navigator) {
      S.wakeLock = await navigator.wakeLock.request('screen');
      S.wakeLock.addEventListener('release', () => (S.wakeLock = null));
    } else if (!want && S.wakeLock) {
      await S.wakeLock.release();
      S.wakeLock = null;
    }
  } catch {
    S.wakeLock = null;
  }
}

// ---------- Simulation ----------

let simTimer = null;
function startSimulation() {
  S.simulating = true;
  log('Simulation gestartet – Werte werden nicht gespeichert', '#F5C542');
  let t = 0;
  let bpm = 72;
  simTimer = setInterval(() => {
    t += 1;
    let target = 72 + (Math.floor(t / 40) % 4 === 3 ? 10 : 0);
    let k = 0.15;
    if (S.tread) {
      const p = profile();
      const res = Math.max(20, p.maxHR - p.restingHR);
      const seg = S.tread.workEnd ? null : S.tread.segments.at(-1);
      if (seg && seg.kmh > 0.5) {
        const mins = (Date.now() - seg.start) / 60000;
        target = p.restingHR + res * Math.min(0.95, 0.08 + 0.06 * L.flatKmh(seg.kmh, seg.incline)) + 0.15 * mins;
        k = 1 / 25;
      } else {
        target = p.restingHR + 22;
        k = 1 / 40;
      }
    } else if (S.session) {
      const m = (Date.now() - S.session.start) / 60000;
      const warm = Math.min(1, m / 1.5);
      target = 60 + 40 * warm + (Math.floor((Date.now() - S.session.start) / 30000) % 2 === 0 ? 55 : 30) * warm;
    }
    bpm += (target - bpm) * k + (Math.random() * 2.4 - 1.2);
    ingest(Math.round(bpm), Date.now(), { simulated: true });
  }, 1000);
  updateWakeLock();
}

function stopSimulation() {
  clearInterval(simTimer);
  simTimer = null;
  S.simulating = false;
  S.recent = [];
  S.bpm = null;
  S.lastAt = 0;
  if (S.session?.simulated) S.session = null;
  S.tread = null;
  log('Simulation beendet', '#8A97A5');
  updateWakeLock();
}

// ---------- Sitzungen ----------

function startSession(kind, title) {
  const titles = { workout: 'Workout', free: 'Freie Messung', breathing: 'Atemübung' };
  S.session = { kind, title: title || titles[kind], start: Date.now(), acc: C.newAccumulator(), simulated: S.simulating };
  log(`${S.session.title} gestartet`, '#4A9DFF');
}

function stopSession(save) {
  const s = S.session;
  if (!s) return null;
  S.session = null;
  const seconds = C.accTrackedSeconds(s.acc);
  if (!save) {
    log(`${s.title} verworfen`, '#8A97A5');
    return null;
  }
  if (s.simulated) {
    log(`${s.title} beendet – Simulation, nicht gesichert`, '#F5C542');
    S.lastFinished = { ...summary(s), saved: false, reason: 'Simulation' };
    return S.lastFinished;
  }
  if (seconds < 30) {
    log(`${s.title} zu kurz – nicht gesichert`, '#F5C542');
    S.lastFinished = { ...summary(s), saved: false, reason: 'kürzer als 30 Sekunden' };
    return S.lastFinished;
  }
  const out = summary(s);
  store.sessions.add(out);
  S.lastFinished = { ...out, saved: true };
  log(`${s.title} gesichert · ${Math.round(out.minutes)} min`, '#4A9DFF');
  return S.lastFinished;
}

function summary(s) {
  return {
    id: `${s.kind}-${s.start}`,
    kind: s.kind,
    title: s.title,
    start: s.start,
    end: Date.now(),
    minutes: C.accTrackedSeconds(s.acc) / 60,
    avg: C.accAverage(s.acc),
    peak: s.acc.peak,
    min: s.acc.min,
    kcal: s.acc.kcal,
    strain: C.accStrain(s.acc),
    zoneMinutes: s.acc.zoneSeconds.map((x) => x / 60),
  };
}

// ---------- Diagramme ----------

function lineChart(samples, { w = 326, h = 150, rest = null, color = '#EF5350' } = {}) {
  if (samples.length < 2) return `<div class="small muted" style="height:${h}px;display:flex;align-items:center;justify-content:center">Noch keine Werte in diesem Zeitraum.</div>`;
  const vals = samples.map((s) => s.bpm);
  const lo = Math.max(30, Math.min(...vals, rest ?? Infinity) - 6);
  const hi = Math.max(...vals, (rest ?? 0) + 10) + 6;
  const t0 = samples[0].t;
  const span = Math.max(1, samples[samples.length - 1].t - t0);
  const x = (t) => ((t - t0) / span) * w;
  const y = (v) => h - ((v - lo) / (hi - lo)) * h;
  const pts = samples.map((s) => `${x(s.t).toFixed(1)},${y(s.bpm).toFixed(1)}`).join(' ');
  const restLine = rest ? `<line x1="0" y1="${y(rest).toFixed(1)}" x2="${w}" y2="${y(rest).toFixed(1)}" stroke="#8A97A5" stroke-opacity=".6" stroke-dasharray="4 4"/>` : '';
  return `<svg width="100%" viewBox="0 0 ${w} ${h}" preserveAspectRatio="none" role="img" aria-label="Pulsverlauf" style="display:block;height:${h}px">
    <line x1="0" y1="${h / 4}" x2="${w}" y2="${h / 4}" stroke="#232D38"/><line x1="0" y1="${h / 2}" x2="${w}" y2="${h / 2}" stroke="#232D38"/><line x1="0" y1="${(3 * h) / 4}" x2="${w}" y2="${(3 * h) / 4}" stroke="#232D38"/>
    ${restLine}
    <polygon points="0,${h} ${pts} ${w},${h}" fill="${color}" fill-opacity=".18"/>
    <polyline points="${pts}" fill="none" stroke="${color}" stroke-width="2" stroke-linejoin="round" vector-effect="non-scaling-stroke"/>
  </svg>`;
}

function arc(cx, cy, r, a0, a1) {
  const rad = Math.PI / 180;
  const p = (a) => `${(cx + r * Math.cos(a * rad)).toFixed(1)} ${(cy + r * Math.sin(a * rad)).toFixed(1)}`;
  return `M${p(a0)} A${r} ${r} 0 ${a1 - a0 > 180 ? 1 : 0} 1 ${p(a1)}`;
}

function gauge(value) {
  const v = value === null ? 0 : value;
  const a1 = 150 + 240 * Math.max(0.01, Math.min(1, v / 3));
  const rad = Math.PI / 180;
  const knob = value === null ? '' : `<circle cx="${(115 + 100 * Math.cos(a1 * rad)).toFixed(1)}" cy="${(115 + 100 * Math.sin(a1 * rad)).toFixed(1)}" r="11" fill="#F0F4F8" stroke="#0B0F14" stroke-width="3"/>`;
  return `<svg width="230" height="230" viewBox="0 0 230 230" aria-hidden="true">
    <defs><linearGradient id="sg" x1="0" y1="0" x2="1" y2="0"><stop offset="0" stop-color="#2FD673"/><stop offset=".5" stop-color="#F5C542"/><stop offset="1" stop-color="#EF5350"/></linearGradient></defs>
    <path d="${arc(115, 115, 100, 150, 390)}" fill="none" stroke="#232D38" stroke-width="16" stroke-linecap="round"/>
    ${value === null ? '' : `<path d="${arc(115, 115, 100, 150, a1)}" fill="none" stroke="url(#sg)" stroke-width="16" stroke-linecap="round"/>`}
    ${knob}
    <text x="28" y="196" fill="#8A97A5" font-size="12" text-anchor="middle">0</text><text x="202" y="196" fill="#8A97A5" font-size="12" text-anchor="middle">3</text>
  </svg>`;
}

function stressTimeline(day, key) {
  const W = 296;
  const dayStart = new Date(`${key}T00:00:00`).getTime();
  const isToday = key === C.dayKey(Date.now());
  const dayEnd = isToday ? Math.max(Date.now(), dayStart + 3 * 3600000) : dayStart + 86400000;
  const span = dayEnd - dayStart;
  const x = (t) => ((t - dayStart) / span) * W;
  const y = (v) => 150 - (v / 3) * 144;
  const bw = Math.max(0.6, (5 * 60000 * W) / span);
  let bars = '';
  let blocks = '';
  for (const p of day.points) {
    if (p.state === 'stress' && p.value !== null) {
      const top = y(Math.max(0.04, p.value));
      bars += `<rect x="${x(p.t).toFixed(1)}" y="${top.toFixed(1)}" width="${bw.toFixed(2)}" height="${(150 - top).toFixed(1)}" fill="${C.stressColor(p.value)}" fill-opacity=".85"/>`;
    } else {
      blocks += `<rect x="${x(p.t).toFixed(1)}" y="160" width="${bw.toFixed(2)}" height="15" fill="${p.state === 'sleep' ? '#9B8CFF' : '#4A9DFF'}" fill-opacity=".75"/>`;
    }
  }
  let grid = '';
  const hours = span / 3600000;
  const step = hours > 12 ? 6 : 3;
  for (let h = 0; h * 3600000 <= span; h += step) {
    const xx = x(dayStart + h * 3600000);
    grid += `<line x1="${xx.toFixed(1)}" y1="0" x2="${xx.toFixed(1)}" y2="186" stroke="#232D38" stroke-opacity=".6"/><text x="${xx.toFixed(1)}" y="204" fill="#8A97A5" font-size="10" text-anchor="${h === 0 ? 'start' : 'middle'}">${String(h).padStart(2, '0')}:00</text>`;
  }
  return `<svg width="100%" viewBox="0 0 326 210" role="img" aria-label="Stressverlauf des Tages" style="display:block">
    ${grid}
    <line x1="0" y1="102" x2="${W}" y2="102" stroke="#3A4553" stroke-dasharray="3 3"/><line x1="0" y1="54" x2="${W}" y2="54" stroke="#3A4553" stroke-dasharray="3 3"/>
    <text x="302" y="154" fill="#8A97A5" font-size="10">0,0</text><text x="302" y="106" fill="#8A97A5" font-size="10">1,0</text><text x="302" y="58" fill="#8A97A5" font-size="10">2,0</text><text x="302" y="12" fill="#8A97A5" font-size="10">3,0</text>
    ${bars}${blocks}
  </svg>
  <div class="row tiny muted" style="flex-wrap:wrap;gap:6px 12px;margin-top:6px">
    <span class="row" style="gap:4px"><span class="dot" style="border-radius:2px;background:#2FD673"></span>Niedrig</span>
    <span class="row" style="gap:4px"><span class="dot" style="border-radius:2px;background:#F5C542"></span>Mittel</span>
    <span class="row" style="gap:4px"><span class="dot" style="border-radius:2px;background:#EF5350"></span>Hoch</span>
    <span class="row" style="gap:4px"><span class="dot" style="border-radius:2px;background:#9B8CFF"></span>Schlaf</span>
    <span class="row" style="gap:4px"><span class="dot" style="border-radius:2px;background:#4A9DFF"></span>Aktivität</span>
  </div>`;
}

// ---------- Ansichten ----------

function connectionCard() {
  const L = source();
  const st = L.state;
  if (S.simulating) {
    return `<div class="banner warn">Simulation läuft: Die Pulswerte sind erfunden und werden nicht gespeichert. <button class="btn" style="margin-top:8px;min-height:36px" data-act="sim-stop">Simulation beenden</button></div>`;
  }
  if (st === 'connected') {
    const waiting = !hasSignal();
    return `<div class="between"><span class="pill ok">Verbunden · ${esc(L.name)}</span><button class="btn" style="min-height:36px" data-act="disconnect">Trennen</button></div>
      ${waiting ? `<div class="banner warn" style="margin-top:10px">${L === relay ? 'Mit Pulsoid verbunden, aber seit über 10 Sekunden kein Puls. Ist die Pulsoid-App offen und mit dem Fitbit Air verbunden? Ist „Herzfrequenz teilen“ in der Google-Health-App an?' : 'Verbunden, aber seit über 10 Sekunden kein Puls. Ist „Herzfrequenz teilen“ in der Google-Health-App noch an?'}</div>` : ''}`;
  }
  if (st === 'connecting' || st === 'reconnecting' || st === 'choosing') {
    const t = st === 'choosing' ? 'Gerät auswählen …' : st === 'connecting' ? 'Verbinde …' : `Verbindung verloren – neuer Versuch … ${esc(L.error)}`;
    return `<div class="between"><span class="pill warn">${t}</span><button class="btn" style="min-height:36px" data-act="disconnect">Abbrechen</button></div>`;
  }
  const noBle = !bluetoothAvailable();
  const err = relay.error || link.error;
  const hasToken = Boolean(S.settings.pulsoidToken);
  const canLogin = Boolean(pulsoidClientId());
  const pulsoidBox = `<div class="stack" style="gap:8px">
      ${hasToken
        ? `<button class="btn ${noBle ? 'primary' : ''} block" data-act="pulsoid-connect">${I.play} Live-Puls über Pulsoid</button>`
        : canLogin
          ? `<button class="btn ${noBle ? 'primary' : ''} block" data-act="pulsoid-login">${I.play} Mit Pulsoid anmelden</button>`
          : ''}
      ${hasToken && canLogin ? '<button class="btn block" style="min-height:36px" data-act="pulsoid-login">Bei Pulsoid neu anmelden</button>' : ''}
      <details ${!canLogin && !hasToken ? 'open' : ''}><summary class="small muted">Token selbst einfügen</summary>
        <div class="stack" style="gap:8px;margin-top:8px">
          <label class="field">Pulsoid-Token<input type="password" autocomplete="off" spellcheck="false" data-set="pulsoidToken" value="${esc(S.settings.pulsoidToken)}" placeholder="Token einfügen"></label>
          <button class="btn block" data-act="pulsoid-connect">Mit diesem Token verbinden</button>
          ${canLogin ? `<a class="small" href="${esc(pulsoidAuthorizeUrl(pulsoidClientId(), appUrl(), 'copy', true))}" target="_blank" rel="noopener">Token bei Pulsoid anzeigen lassen (kostenlos, zum Kopieren)</a>` : ''}
          <div class="tiny muted">Falls der Rücksprung nach der Anmeldung nicht klappt (z. B. in der Home-Bildschirm-App): Link oben öffnen, anmelden, angezeigten Token kopieren, hier einfügen. Tokens von pulsoid.net/ui/keys gehen nur mit Pulsoid-Abo (BRO).</div>
        </div>
      </details>
      <div class="tiny muted">Die kostenlose App <b>Pulsoid</b> verbindet sich per Bluetooth mit dem Fitbit Air (oder der Apple Watch) und reicht den Puls in Echtzeit über das Internet an diese Seite weiter. Der Puls läuft dabei über Pulsoids Server; HRV gibt es so nicht live.</div>
    </div>`;
  return `<div class="stack" style="gap:10px">
    ${err ? `<div class="banner err">${esc(err)}</div>` : ''}
    ${noBle
      ? `${pulsoidBox}`
      : `<button class="btn primary block" data-act="connect">${I.play} Fitbit Air verbinden</button>
    <div class="tiny muted">Vorher in der Google-Health-App: Verbindungen → Fitbit Air → „Herzfrequenz teilen“ einschalten und das Band in die Nähe halten.</div>
    <details><summary class="small muted">Oder über die Pulsoid-App</summary>${pulsoidBox}</details>`}
    <button class="btn block" data-act="sim-start">Ohne Gerät ausprobieren (Simulation)</button>
  </div>`;
}

function viewLive() {
  const p = profile();
  const live = hasSignal() && S.bpm !== null;
  const bpm = live ? Math.round(S.bpm) : null;
  const z = live ? C.zone(S.bpm, p) : null;
  const zColor = z === null ? '#8A97A5' : C.ZONE_COLORS[z];
  const segs = C.ZONE_COLORS.map((c, i) => `<div class="${live && i === z ? 'on' : ''}" style="background:${c}"></div>`).join('');
  const range = z === null ? `Ruhe: unter ${C.zoneRange(0, p)[0]} bpm` : `${C.zoneLabel(z)}: ${C.zoneRange(z, p).join('–')} bpm`;
  const ls = liveStress();
  let stressLine = 'Live-Stress: braucht eine Minute Puls.';
  let stressCol = '#8A97A5';
  if (ls?.kind === 'measuring') stressLine = `Live-Stress: misst noch (${ls.secondsLeft} s).`;
  else if (ls?.kind === 'moving') stressLine = 'Live-Stress: Bewegung erkannt – zählt nicht als Stress.';
  else if (ls?.kind === 'value') {
    stressLine = `Live-Stress ${C.dec(ls.value)} von 3 · ${C.BAND_LABEL[C.stressBand(ls.value)]}`;
    stressCol = C.stressColor(ls.value);
  }
  const diff = bpm !== null ? bpm - p.restingHR : null;
  const today = googleDays()[C.dayKey(Date.now())];
  const meta = store.google.meta();
  const googleLine = today
    ? `Heute laut Google (Stand ${meta.lastSync ? C.clock(meta.lastSync) : '–'}): ${[today.steps ? `${today.steps.toLocaleString('de-DE')} Schritte` : null, today.restingHR ? `Ruhepuls ${Math.round(today.restingHR)}` : null, today.hrv ? `HRV ${Math.round(today.hrv)} ms` : null, today.mainSleepMinutes ? `Schlaf ${C.hm(today.mainSleepMinutes)} h` : null].filter(Boolean).join(' · ') || 'noch keine Werte'}`
    : 'Tageswerte von Google: noch nicht geladen (unter „Mehr“).';

  const windowSamples = S.recent.filter((s) => s.t >= Date.now() - S.chartMinutes * 60000);
  const vals = windowSamples.map((s) => s.bpm);
  const stats = vals.length ? { avg: Math.round(C.mean(vals)), min: Math.min(...vals), max: Math.max(...vals) } : null;

  const sess = S.session;
  let sessionCard;
  if (sess && sess.kind !== 'breathing') {
    const sec = Math.floor((Date.now() - sess.start) / 1000);
    const mm = String(Math.floor(sec / 60)).padStart(2, '0');
    const ss = String(sec % 60).padStart(2, '0');
    const avg = C.accAverage(sess.acc);
    sessionCard = `<section class="card stack" style="gap:12px">
      <h2 class="sec" style="margin:0">${esc(sess.title)}${sess.simulated ? ' · Simulation' : ''}</h2>
      <span class="num" style="font-size:40px;font-weight:700">${mm}:${ss}</span>
      <div class="grid4">
        <div class="stat"><div class="v">${avg ? Math.round(avg) : '–'}</div><div class="l">Ø Puls</div></div>
        <div class="stat"><div class="v">${sess.acc.peak ? Math.round(sess.acc.peak) : '–'}</div><div class="l">Max</div></div>
        <div class="stat"><div class="v">${Math.round(sess.acc.kcal)}</div><div class="l">kcal</div></div>
        <div class="stat"><div class="v" style="color:#4A9DFF">${C.dec(C.accStrain(sess.acc))}</div><div class="l">Belastung</div></div>
      </div>
      ${S.tread ? '<button class="btn primary block" data-act="go" data-view="laufband">Laufband-Monitor öffnen</button>' : '<div class="grid2"><button class="btn danger" data-act="session-discard">Verwerfen</button><button class="btn primary" data-act="session-save">Beenden &amp; sichern</button></div>'}
      <div class="tiny muted">Wichtig: Eine Webseite misst nur, solange sie offen und der Bildschirm an ist. Sperrst du das iPhone, entsteht eine Lücke.</div>
    </section>`;
  } else {
    const lf = S.lastFinished;
    sessionCard = `<section class="card stack" style="gap:10px">
      <h2 class="sec" style="margin:0 0 4px">Sitzung starten</h2>
      ${lf ? `<div class="banner ${lf.saved ? 'info' : 'warn'}">${esc(lf.title)}: ${Math.round(lf.minutes)} min, Ø ${lf.avg ? Math.round(lf.avg) : '–'} bpm, ${Math.round(lf.kcal)} kcal, Belastung ${C.dec(lf.strain)}${lf.saved ? ' – gesichert.' : ` – nicht gesichert (${esc(lf.reason)}).`}</div>` : ''}
      <button class="choice" data-act="go" data-view="laufband">${I.run}<span style="flex:1"><span class="t">Laufband-Monitor</span><br><span class="d">Tempo, Drift, Anlaufzeit, Erholungspuls, Form-Check</span></span>${I.play}</button>
      <button class="choice" data-act="session-start" data-kind="workout" ${live ? '' : 'disabled'}>${I.run}<span style="flex:1"><span class="t">Workout</span><br><span class="d">Zonen, Kalorien, Belastung live</span></span>${I.play}</button>
      <button class="choice" data-act="go" data-view="atmen">${I.wind}<span style="flex:1"><span class="t">Atemübung</span><br><span class="d">Geführt, mit Live-Puls-Rückmeldung</span></span>${I.play}</button>
      <button class="choice" data-act="session-start" data-kind="free" ${live ? '' : 'disabled'}>${I.timer}<span style="flex:1"><span class="t">Freie Messung</span><br><span class="d">z. B. Meeting, Sauna, Arbeit</span></span>${I.play}</button>
      ${live ? '' : '<div class="tiny muted">Workout und Freie Messung brauchen Live-Puls.</div>'}
    </section>`;
  }

  const recentSessions = store.sessions.all().slice(0, 5);
  return `<div class="title-row"><h1>Live</h1>${S.simulating ? '<span class="pill warn">Simulation</span>' : ''}</div>
  <div class="stack">
    <section class="card">${connectionCard()}</section>
    <section class="card stack" style="gap:12px">
      <div class="between">${I.heart('#EF5350', 34, live ? 'beat' : '')}<div style="text-align:right"><div style="font-size:12px;font-weight:700;letter-spacing:1.1px;color:${zColor}">${live ? C.zoneLabel(z).toUpperCase() : 'KEIN SIGNAL'}</div><div class="tiny muted">${live ? `Echtzeit · ${esc(S.simulating ? 'Simulation' : source().name)}` : 'warte auf Puls'}</div></div></div>
      <div class="big-bpm"><span class="n num">${bpm ?? '–'}</span><span class="u">bpm</span></div>
      <div class="zones">${segs}</div>
      <div class="between tiny muted"><span>${p.restingHR} bpm</span><span style="color:${zColor}">${live ? range : ''}</span><span>${p.maxHR} bpm</span></div>
    </section>
    <section class="card">
      <h2 class="sec">Gerade jetzt</h2>
      <div class="line">${I.heart('#EF5350')}<span>${bpm !== null ? `Puls ${bpm} bpm · ${diff >= 0 ? '+' : '−'}${Math.abs(diff)} zu deinem Ruhepuls (${p.restingHR}).` : 'Kein Live-Puls.'}</span></div>
      <div class="line">${I.wave(stressCol)}<span>${stressLine}</span></div>
      <div class="line">${I.hrv}<span>${S.hasRR ? `Live-HRV (RMSSD): ${S.rmssd ? `${Math.round(S.rmssd)} ms` : 'misst noch'}` : 'Live-HRV: dein Sensor sendet keine Schlagabstände (beim Fitbit Air normal).'}</span></div>
      ${S.contact === false ? `<div class="line">${I.sensor}<span>Kein Hautkontakt gemeldet – Band enger tragen.</span></div>` : ''}
      <div class="divider"></div>
      <div class="line">${I.cal}<span>${googleLine}</span></div>
      <button class="btn block" style="justify-content:space-between;background:none;padding:0;color:var(--teal);font-weight:600;min-height:36px" data-act="go" data-view="stress"><span>Stress-Monitor öffnen</span>${I.right}</button>
    </section>
    <section class="card stack" style="gap:12px">
      <h2 class="sec" style="margin:0">Pulsverlauf live</h2>
      <div class="seg" role="group" aria-label="Zeitraum">${[5, 10, 30, 60].map((m) => `<button data-act="chart" data-min="${m}" aria-pressed="${S.chartMinutes === m}">${m} min</button>`).join('')}</div>
      ${lineChart(windowSamples, { rest: p.restingHR })}
      <div class="grid3"><div class="stat"><div class="v">${stats?.avg ?? '–'}</div><div class="l">Ø</div></div><div class="stat"><div class="v">${stats?.min ?? '–'}</div><div class="l">Min</div></div><div class="stat"><div class="v">${stats?.max ?? '–'}</div><div class="l">Max</div></div></div>
    </section>
    ${sessionCard}
    <section class="card ticker">
      <h2 class="sec">Was gerade passiert</h2>
      ${S.events.length ? S.events.slice(0, 12).map((e) => `<div><span class="tm">${C.clock(e.t)}</span><span class="dot" style="background:${e.color}"></span><span>${esc(e.text)}</span></div>`).join('') : '<div class="small muted">Noch nichts – verbinde den Fitbit Air.</div>'}
    </section>
    ${recentSessions.length ? `<section class="card"><h2 class="sec">Letzte Sitzungen</h2>${recentSessions.map((s) => `<div class="between small" style="margin:8px 0"><span>${esc(s.title)} · ${new Date(s.start).toLocaleDateString('de-DE', { day: 'numeric', month: 'short' })} ${C.clock(s.start)} · ${Math.round(s.minutes)} min</span><span class="muted">Ø ${s.avg ? Math.round(s.avg) : '–'} · ${C.dec(s.strain)}</span></div>`).join('')}</section>` : ''}
  </div>`;
}

function viewStress() {
  const key = S.stressDay;
  const today = C.dayKey(Date.now());
  const isToday = key === today;
  const day = analyze(key);
  const ls = isToday ? liveStress() : null;
  const liveValue = ls?.kind === 'value' ? ls.value : null;
  const value = liveValue ?? (isToday ? day?.current?.value ?? null : day?.average ?? null);
  let update = 'Keine Werte';
  if (liveValue !== null) update = 'Live aus den letzten 2 Minuten · Echtzeit';
  else if (isToday && day?.current) update = `Letzte Aktualisierung: ${C.clock(day.current.t + 5 * 60000)}`;
  else if (day?.average !== null && day?.average !== undefined) update = `Durchschnitt der wachen Ruhephasen: ${C.dec(day.average)}`;
  const ref = reference();
  const dateLabel = new Date(`${key}T12:00:00`).toLocaleDateString('de-DE', { weekday: 'long', day: 'numeric', month: 'short' });

  let comparison = '';
  if (day) {
    const past = [];
    for (let w = 1; w <= 8; w++) {
      const k = C.dayKey(new Date(`${key}T12:00:00`).getTime() - w * 7 * 86400000);
      past.push(analyze(k));
    }
    const typical = C.typicalBandMinutes(past);
    const weekday = new Date(`${key}T12:00:00`).toLocaleDateString('de-DE', { weekday: 'long' });
    const row = (label, color, todayMin, typ) => {
      const mx = Math.max(todayMin, typ ?? 0, 60);
      return `<div class="r"><span class="lb">${label}</span><div class="track"><div class="fill" style="width:${Math.max(1, (todayMin / mx) * 100).toFixed(1)}%;background:${color}"></div>${typ !== null && typ !== undefined ? `<div class="tick" style="left:${((typ / mx) * 100).toFixed(1)}%"></div>` : ''}</div><span class="vals">${C.hm(todayMin)}${typ !== null && typ !== undefined ? `<br><span class="muted tiny">${C.hm(typ)}</span>` : ''}</span></div>`;
    };
    comparison = `<section class="card bars">
      <h2 class="sec">Tag gesamt vs. typischer ${esc(weekday)}</h2>
      ${row('Hoch', '#EF5350', day.bandMinutes.high, typical?.high)}
      ${row('Mittel', '#F5C542', day.bandMinutes.medium, typical?.medium)}
      ${row('Niedrig', '#2FD673', day.bandMinutes.low, typical?.low)}
      <div class="divider"></div>
      ${row('Schlaf', '#9B8CFF', day.sleepMinutes, null)}
      ${row('Aktivität', '#4A9DFF', day.activityMinutes, null)}
      <div class="tiny muted">${typical ? 'Heller Balken = heute, Strich = typischer Wert (Median der gleichen Wochentage, 1–8 Wochen zurück).' : 'Für den Vergleich braucht es mindestens einen gleichen Wochentag mit ≥ 4 Stunden Ruhe-Wachdaten in den letzten 8 Wochen.'}</div>
    </section>`;
  }

  return `<div class="title-row"><h1>Stress</h1></div>
  <div class="stack">
    <div class="between card" style="padding:4px 8px">
      <button class="iconbtn" data-act="day" data-delta="-1" aria-label="Vorheriger Tag">${I.left}</button>
      <span style="font-weight:600">${isToday ? 'Heute' : esc(dateLabel)}</span>
      <button class="iconbtn" data-act="day" data-delta="1" aria-label="Nächster Tag" ${isToday ? 'disabled style="opacity:.3"' : ''}>${I.right}</button>
    </div>
    <section class="card" style="display:flex;flex-direction:column;align-items:center;gap:4px">
      <div class="between" style="align-self:stretch"><span class="small muted">${isToday ? 'Heute' : esc(dateLabel)}</span>${liveValue !== null ? '<span class="pill live">LIVE</span>' : !isToday ? '<span class="pill" style="color:var(--muted);background:var(--card2)">Tagesschnitt</span>' : ''}</div>
      <div style="position:relative;width:230px;height:230px">${gauge(value)}
        <div style="position:absolute;inset:0;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:2px">
          <span class="num" style="font-size:54px;font-weight:700;line-height:1">${value === null ? '–' : C.dec(value)}</span>
          ${value === null ? '' : `<span class="num" style="font-size:15px;font-weight:700;letter-spacing:1.2px;color:${C.stressColor(value)}">${C.BAND_LABEL[C.stressBand(value)].toUpperCase()}</span>`}
        </div>
      </div>
      <span class="small muted">${update}</span>
      ${ref.isPersonal ? '' : '<span class="tiny" style="color:var(--yellow);text-align:center">Noch nicht persönlich kalibriert (braucht ≥ 3 Tage mit je ≥ 2 h ruhigem Puls).</span>'}
    </section>
    ${day ? `<section class="card"><h2 class="sec">Verlauf</h2>${stressTimeline(day, key)}</section>
    <section class="card stack" style="gap:12px"><h2 class="sec" style="margin:0">Zusammenfassung</h2><p style="margin:0;font-size:15px;line-height:1.45">${esc(C.stressSummary(day))}</p>
      <div class="grid2"><button class="btn" data-act="ask-stress">Frag den Coach</button><button class="btn" data-act="go" data-view="atmen">Atemübung</button></div></section>
    ${comparison}` : `<section class="card"><div class="small muted">Zu wenig Puls für diesen Tag (mindestens 30 Minuten). Die Werte kommen aus deinen Live-Messungen in dieser App und – falls verbunden – aus Google Health.</div></section>`}
    <section class="card"><h2 class="sec">So wird gerechnet</h2><p class="small muted" style="margin:0">Pro 5-Minuten-Fenster vergleicht die App deinen Median-Puls mit deinem Ruhepuls und skaliert den Abstand an deinen typischen ruhigen Wachphasen der letzten 14 Tage (0 = entspannt, 3 = stark erhöht). Schlaf, Workouts (plus 20 Minuten danach) und Bewegung ab 40 % deiner Herzfrequenz-Reserve zählen nicht als Stress. Ehrliche Grenzen: Der Fitbit Air liefert tagsüber nur den Puls – Koffein, Hitze, Krankheit oder ein Spaziergang ohne Workout-Eintrag erhöhen ihn ebenfalls. Das ist eine Schätzung, keine Messung von Stresshormonen und keine Diagnose.</p></section>
  </div>`;
}

function viewAtmen() {
  const b = S.breath;
  const pattern = C.BREATHING_PATTERNS[b.pattern];
  if (b.mode === 'running') {
    const elapsed = (Date.now() - b.start) / 1000;
    const ph = C.breathingPhase(pattern, elapsed);
    let scale = 0.55;
    if (ph.name === 'Einatmen') scale = 0.55 + 0.45 * ph.frac;
    else if (ph.name === 'Ausatmen') scale = 1 - 0.45 * ph.frac;
    else scale = ph.index === 1 ? 1 : 0.55;
    const left = Math.max(0, b.minutes * 60 - elapsed);
    const hist = b.hist.slice(-120).map((v, i) => ({ t: i * 1000, bpm: v }));
    return `<div class="title-row"><h1>Atmen</h1></div>
    <div class="stack">
      <div class="breath"><div class="ring"></div><div class="fill" style="transform:scale(${scale.toFixed(3)})"></div><div class="label"><div style="font-size:26px;font-weight:700">${ph.name}</div><div class="num" style="font-size:44px;font-weight:700">${Math.ceil(ph.left)}</div></div></div>
      <div class="small muted" style="text-align:center">noch ${Math.floor(left / 60)}:${String(Math.floor(left % 60)).padStart(2, '0')} · Atemzug ${ph.cycle + 1}</div>
      <section class="card stack" style="gap:8px">
        <div class="row">${I.heart()}<span class="num" style="font-size:30px;font-weight:700">${hasSignal() ? Math.round(S.bpm) : '–'}</span><span class="small muted">bpm</span></div>
        ${hasSignal() ? lineChart(hist, { h: 60 }) : '<div class="small muted">Kein Live-Puls: Die Übung führt dich trotzdem, aufgezeichnet wird aber nichts.</div>'}
        <div class="tiny muted">Steigt der Puls beim Einatmen und fällt beim Ausatmen, wirkt die Übung.</div>
      </section>
      <button class="btn block" data-act="breath-stop">Beenden</button>
    </div>`;
  }
  if (b.mode === 'done') {
    const f = S.lastFinished;
    return `<div class="title-row"><h1>Atmen</h1></div>
    <div class="stack">
      <section class="card stack" style="gap:10px;text-align:center"><div style="font-size:26px;font-weight:700">Geschafft</div>
        ${b.startBpm && b.endBpm ? `<div class="grid3" style="text-align:left"><div class="stat"><div class="v">${b.duration}</div><div class="l">Dauer</div></div><div class="stat"><div class="v">${b.startBpm}</div><div class="l">Puls Anfang</div></div><div class="stat"><div class="v" style="color:var(--green)">${b.endBpm}</div><div class="l">Puls Ende</div></div></div>` : '<div class="small muted">Ohne Live-Puls gibt es keinen Vergleich.</div>'}
        ${f && f.kind === 'breathing' && !f.saved ? `<div class="banner warn">Nicht gesichert: ${esc(f.reason)}.</div>` : ''}
        <div class="tiny muted">HRV-Vergleich nur mit einem Sensor, der Schlagabstände sendet (z. B. Brustgurt).</div>
      </section>
      <button class="btn primary block" data-act="breath-reset">Fertig</button>
    </div>`;
  }
  return `<div class="title-row"><h1>Atmen</h1></div>
  <div class="stack">
    <section class="card stack" style="gap:10px"><h2 class="sec" style="margin:0 0 2px">Muster</h2>
      ${C.BREATHING_PATTERNS.map((pt, i) => `<button class="choice ${i === b.pattern ? 'sel' : ''}" data-act="breath-pattern" data-i="${i}" aria-pressed="${i === b.pattern}"><span style="flex:1"><span class="t">${pt.title}</span><br><span class="d">${pt.detail}</span></span></button>`).join('')}
    </section>
    <section class="card stack" style="gap:10px"><h2 class="sec" style="margin:0">Dauer</h2>
      <div class="seg" role="group" aria-label="Dauer">${[2, 3, 5, 10].map((m) => `<button data-act="breath-min" data-min="${m}" aria-pressed="${b.minutes === m}">${m} min</button>`).join('')}</div>
    </section>
    ${hasSignal() ? '' : '<div class="banner warn">Kein Live-Puls: Die Übung führt dich trotzdem, aufgezeichnet wird aber nichts.</div>'}
    <button class="btn primary block" style="min-height:50px;font-size:17px" data-act="breath-start">${I.play} Starten</button>
    <div class="small muted">Langsames Atmen mit langer Ausatmung aktiviert den Parasympathikus. Das ist kein medizinisches Verfahren; bei Schwindel normal weiteratmen.</div>
  </div>`;
}

function viewCoach() {
  const c = S.coach;
  const engine = S.settings.geminiKey ? `Gemini (${esc(S.settings.geminiModel || CONFIG.geminiModel)})` : S.settings.claudeKey ? 'Claude (API)' : 'Offline-Regeln';
  return `<div class="title-row"><h1>Coach</h1><button class="iconbtn" data-act="coach-clear" aria-label="Verlauf löschen">${I.trash}</button></div>
  <div class="stack">
    <section class="card small"><b>Antworten zu deinen eigenen Daten</b><br><span class="muted">${S.settings.geminiKey ? 'Gemini über deinen eigenen Google-AI-Studio-Schlüssel. Deine Frage und eine Zusammenfassung deiner Kennzahlen gehen dafür an Google.' : S.settings.claudeKey ? 'Claude über deinen eigenen API-Schlüssel. Deine Frage und eine Zusammenfassung deiner Kennzahlen gehen dafür an Anthropic. Ist das Hauptmodell nicht verfügbar oder lehnt ab, darf Anthropic ein Ausweichmodell nutzen.' : 'Offline-Coach mit festen Regeln aus deinen Kennzahlen – ohne KI, ohne Internet. Für freie Antworten: kostenlosen Gemini-Schlüssel unter „Mehr“ eintragen.'}</span><br><span class="tiny muted">Kein Ersatz für ärztlichen Rat. Bei Brustschmerz, Atemnot oder Ohnmacht sofort den Notruf (112) wählen.</span></section>
    <div class="chat" id="chat">
      ${c.messages.map((m) => `<div style="display:flex;flex-direction:column;align-items:${m.role === 'user' ? 'flex-end' : 'flex-start'}"><div class="bubble ${m.role === 'user' ? 'me' : 'bot'}">${esc(m.text)}</div><div class="meta">${C.clock(m.t)}${m.engine ? ` · ${esc(m.engine)}` : ''}</div></div>`).join('')}
      ${c.busy ? '<div class="small muted">Coach denkt nach …</div>' : ''}
      ${c.error ? `<div class="banner err">${esc(c.error)}</div>` : ''}
    </div>
    <div class="chips">${SUGGESTIONS.map((s, i) => `<button data-act="coach-suggest" data-i="${i}">${esc(s)}</button>`).join('')}</div>
    <form class="composer" data-form="coach"><input id="coach-input" type="text" placeholder="Frag etwas zu Training, Schlaf, Stress …" aria-label="Frage an den Coach" value="${esc(c.draft)}" autocomplete="off"><button class="send" type="submit" aria-label="Senden">${I.up}</button></form>
    <div class="tiny muted">Engine: ${engine}</div>
  </div>`;
}

// ---------- Laufband-Monitor ----------

const round1 = (v) => Math.round(v * 10) / 10;
const de1 = (v) => (Number.isFinite(v) ? C.dec(v, 1) : '–');

function speedControls(kmh, incline) {
  return `<div class="stack" style="gap:8px">
    <div class="speed"><button data-act="tread-speed" data-d="-0.5" aria-label="Tempo minus 0,5">−0,5</button><button data-act="tread-speed" data-d="-0.1" aria-label="Tempo minus 0,1">−0,1</button>
      <div class="val"><div class="num" style="font-size:32px;font-weight:800;line-height:1">${de1(kmh)}</div><div class="tiny muted">km/h · ${L.pace(kmh)} min/km</div></div>
      <button data-act="tread-speed" data-d="0.1" aria-label="Tempo plus 0,1">+0,1</button><button data-act="tread-speed" data-d="0.5" aria-label="Tempo plus 0,5">+0,5</button></div>
    <div class="speed"><span></span><button data-act="tread-incline" data-d="-0.5" aria-label="Steigung minus 0,5">−</button>
      <div class="val"><div class="num" style="font-size:22px;font-weight:700">${de1(incline)} %</div><div class="tiny muted">Steigung</div></div>
      <button data-act="tread-incline" data-d="0.5" aria-label="Steigung plus 0,5">+</button><span></span></div>
  </div>`;
}

function treadSummary(d) {
  const r = d.rep;
  const effBest = r.efficiency.length ? r.efficiency.reduce((a, b) => (b.mpb > a.mpb ? b : a)) : null;
  const rows = [
    ['Strecke', `${C.dec(r.distanceKm, 2)} km`],
    ['Dauer', `${Math.round(d.minutes)} min`],
    ['Ø Puls', d.avg ? `${Math.round(d.avg)} bpm` : '–'],
    ['Herz-Drift', r.drift ? `${r.drift.percent >= 0 ? '+' : '−'}${C.dec(Math.abs(r.drift.percent), 1)} % (${r.drift.rating})` : 'braucht ≥ 13 min gleiches Tempo'],
    ['Anlaufzeit τ', r.meanTau ? `${Math.round(r.meanTau)} s` : r.kinetics.length ? `${Math.round(r.kinetics.at(-1).tau)} s (vorläufig)` : 'braucht Tempowechsel ≥ +0,8 km/h'],
    ['Erholungspuls 1 min', r.recovery?.drop60 != null ? `−${Math.round(r.recovery.drop60)} bpm (${r.recovery.rating})` : 'nicht gemessen'],
    ['Erholungspuls 2 min', r.recovery?.drop120 != null ? `−${Math.round(r.recovery.drop120)} bpm` : '–'],
    ['Effizienz', effBest ? `${C.dec(effBest.mpb, 2)} m/Schlag bei ${de1(effBest.kmh)} km/h` : 'braucht Abschnitte ≥ 4 min'],
    ['VO₂max (Schätzung)', d.vo2 ? `~${Math.round(d.vo2)} ml/kg/min` : '–'],
  ];
  return `<section class="card stack" style="gap:8px">
    <div class="between"><h2 class="sec" style="margin:0">Letzter Lauf</h2><span class="pill ${d.saved ? 'ok' : 'warn'}">${d.saved ? 'gesichert' : `nicht gesichert${d.reason ? ` (${esc(d.reason)})` : ''}`}</span></div>
    ${rows.map(([a, b]) => `<div class="between small"><span class="muted">${a}</span><span class="num" style="text-align:right">${esc(b)}</span></div>`).join('')}
    ${d.fc ? `<div class="banner info">${esc(d.fc.text)}</div>` : ''}
  </section>`;
}

function viewLaufband() {
  const p = profile();
  const tr = S.tread;
  const live = hasSignal() && S.bpm !== null;
  const bpm = live ? Math.round(S.bpm) : null;
  if (!tr) {
    const history = store.treadmill.all().slice(0, 8);
    return `<div class="title-row"><h1>Laufband</h1></div>
    <div class="stack">
      ${S.treadDone ? treadSummary(S.treadDone) : ''}
      ${live ? '' : `<section class="card">${connectionCard()}</section>`}
      <section class="card stack" style="gap:12px">
        <h2 class="sec" style="margin:0">Starttempo</h2>
        ${speedControls(Number(S.settings.treadKmh) || 8, Number(S.settings.treadIncline) || 0)}
        <button class="btn primary block" style="min-height:52px;font-size:17px" data-act="tread-start" ${live && !S.session ? '' : 'disabled'}>${I.play} Lauf starten</button>
        ${!live ? '<div class="tiny muted">Braucht Live-Puls (oben verbinden oder die Simulation starten).</div>' : S.session ? '<div class="tiny muted">Erst die laufende Sitzung auf „Live“ beenden.</div>' : ''}
        <div class="tiny muted">Die App kennt das Laufband-Tempo nicht von selbst: Tippe bei jeder Änderung auf + oder −. Für den Form-Check immer gleich beginnen (z. B. 5 min mit ${de1(Number(S.settings.treadKmh) || 8)} km/h) – dann vergleicht die App deinen Puls in Minute 4–5 mit früheren Läufen.</div>
      </section>
      ${history.length ? `<section class="card"><h2 class="sec">Frühere Läufe</h2>${history.map((h) => `<div class="between small" style="margin:7px 0"><span>${new Date(h.start).toLocaleDateString('de-DE', { day: 'numeric', month: 'short' })} · ${C.dec(h.distanceKm || 0, 1)} km</span><span class="muted num" style="text-align:right">${h.driftPct != null ? `Drift ${C.dec(h.driftPct, 1)} %` : ''}${h.tau ? ` · τ ${Math.round(h.tau)} s` : ''}${h.hrr60 != null ? ` · HRR ${Math.round(h.hrr60)}` : ''}${h.vo2 ? ` · VO₂ ${Math.round(h.vo2)}` : ''}</span></div>`).join('')}</section>` : ''}
      <section class="card"><h2 class="sec">Was gemessen wird</h2><div class="small muted" style="line-height:1.5"><b>Anlaufzeit τ</b>: wie schnell dein Puls nach dem Schnellerstellen nachzieht (kürzer = fitter). <b>Herz-Drift</b>: Anstieg bei gleichem Tempo (unter 5 % = aerob stabil). <b>Meter pro Schlag</b>: Laufökonomie. <b>Erholungspuls</b>: Abfall 1 und 2 min nach Belastungsende (unter 12 Schlägen auffällig niedrig). <b>Form-Check</b>: Puls beim immer gleichen Aufwärmen. Alles aus dem Puls geschätzt – Tendenzen zum Vergleich mit dir selbst, keine Diagnose.</div></section>
    </div>`;
  }

  const now = Date.now();
  const samples5 = L.bin5s(tr.samples);
  const sec = Math.floor((now - tr.start) / 1000);
  const mmss = (x) => `${Math.floor(x / 60)}:${String(Math.floor(x % 60)).padStart(2, '0')}`;
  const z = bpm !== null ? C.zone(bpm, p) : null;
  const zColor = z === null ? '#8A97A5' : C.ZONE_COLORS[z];
  const dist = L.distanceKm(tr.segments, tr.workEnd ?? now);
  const trend = L.hrTrend(tr.samples, now, 90);
  const lb = tr.workEnd ? null : L.liveBlock(samples5, tr.segments, now);
  const kin = L.kinetics(samples5, tr.segments, tr.workEnd ?? now);
  const lastKin = kin.at(-1);
  const fv = L.formCheckValue({ start: tr.start, end: now, workEnd: tr.workEnd, samples: samples5, segments: tr.segments });
  const fc = fv ? L.formCheck(fv, store.treadmill.all().map((e) => e.form).filter(Boolean)) : null;
  let trendText = 'misst …';
  let trendCol = 'var(--muted)';
  if (trend !== null) {
    if (trend > 3) [trendText, trendCol] = [`steigt (+${Math.round(trend)}/min)`, '#FF9F4A'];
    else if (trend < -3) [trendText, trendCol] = [`fällt (${Math.round(trend)}/min)`, '#4A9DFF'];
    else [trendText, trendCol] = [lb && lb.sec > 150 ? 'eingependelt' : 'stabil', '#2FD673'];
  }
  let recovery = '';
  if (tr.workEnd) {
    const since = (now - tr.workEnd) / 1000;
    const peak = (() => {
      const v = tr.samples.filter((s) => s.t >= tr.workEnd - 15000 && s.t < tr.workEnd).map((s) => s.bpm);
      return v.length ? C.mean(v) : null;
    })();
    const rec = L.recovery(samples5, tr.workEnd);
    recovery = `<section class="card stack" style="gap:10px;text-align:center">
      <h2 class="sec" style="margin:0">Erholungspuls</h2>
      <div class="num" style="font-size:44px;font-weight:800">${mmss(Math.max(0, 120 - since))}</div>
      <div class="small">Stillstehen oder langsam gehen. ${peak && bpm ? `Seit Belastungsende <b>−${Math.max(0, Math.round(peak - bpm))} bpm</b>.` : ''}</div>
      <div class="grid2"><div class="stat"><div class="v num">${rec?.drop60 != null ? `−${Math.round(rec.drop60)}` : '…'}</div><div class="l">nach 1 min</div></div><div class="stat"><div class="v num">${rec?.drop120 != null ? `−${Math.round(rec.drop120)}` : '…'}</div><div class="l">nach 2 min</div></div></div>
    </section>`;
  }
  return `<div class="title-row"><h1>Laufband</h1>${S.simulating ? '<span class="pill warn">Simulation</span>' : '<span class="pill live">LIVE</span>'}</div>
  <div class="stack">
    <section class="card">
      <div class="tread-big">
        <div><div class="num" style="font-size:24px;font-weight:700">${mmss(sec)}</div><div class="tiny muted">Zeit</div></div>
        <div><div class="num" style="font-size:52px;font-weight:800;line-height:1;color:${zColor}">${bpm ?? '–'}</div><div class="tiny" style="color:${zColor}">${bpm !== null ? esc(C.zoneLabel(z)) : 'kein Puls'}</div></div>
        <div><div class="num" style="font-size:24px;font-weight:700">${C.dec(dist, 2)}</div><div class="tiny muted">km</div></div>
      </div>
      <div class="between small" style="margin-top:10px"><span class="muted">Puls-Trend</span><span style="color:${trendCol};font-weight:600">${trendText}</span></div>
    </section>
    ${tr.workEnd ? recovery : `<section class="card">${speedControls(tr.kmh, tr.incline)}</section>`}
    ${lb ? `<section class="card"><h2 class="sec">Dieser Abschnitt · ${mmss(lb.sec)}</h2><div class="grid3">
      <div class="stat"><div class="v num">${lb.avg ? Math.round(lb.avg) : '…'}</div><div class="l">Ø Puls ab Min. 2</div></div>
      <div class="stat"><div class="v num">${lb.mpb ? C.dec(lb.mpb, 2) : '…'}</div><div class="l">Meter/Schlag</div></div>
      <div class="stat"><div class="v num" style="color:${lb.drift ? (lb.drift.percent < 5 ? '#2FD673' : lb.drift.percent < 10 ? '#F5C542' : '#EF5350') : 'inherit'}">${lb.drift ? `${lb.drift.percent < 0 ? '−' : ''}${C.dec(Math.abs(lb.drift.percent), 1)} %` : '…'}</div><div class="l">Drift ${lb.drift ? '' : '(ab 13 min)'}</div></div>
    </div></section>` : ''}
    ${lastKin ? `<section class="card small"><b>Anlaufzeit</b> beim Wechsel ${de1(lastKin.fromKmh)} → ${de1(lastKin.toKmh)} km/h: <b>${Math.round(lastKin.tau)} s</b>${lastKin.provisional ? ' (vorläufig, Abschnitt noch kurz)' : ''}. Kürzer = Kreislauf passt sich schneller an.</section>` : ''}
    ${fc ? `<section class="card small"><b>Form-Check</b> (Minute 4–5 bei ${de1(fc.kmh)} km/h: ${Math.round(fc.bpm)} bpm): ${esc(fc.text)}</section>` : ''}
    ${tr.workEnd
      ? '<div class="grid2"><button class="btn danger" data-act="tread-discard">Verwerfen</button><button class="btn primary" data-act="tread-save">Fertig &amp; sichern</button></div>'
      : `<button class="btn primary block" style="min-height:52px" data-act="tread-cooldown">Belastung beenden → Erholungspuls messen</button>
    <div class="grid2"><button class="btn danger" data-act="tread-discard">Verwerfen</button><button class="btn" data-act="tread-save">Ohne Erholung sichern</button></div>`}
    <div class="tiny muted">Bildschirm anlassen: Sperrst du das iPhone, pausiert die Messung.</div>
  </div>`;
}

function changeTread(patch) {
  const tr = S.tread;
  if (!tr || tr.workEnd) return;
  Object.assign(tr, patch);
  const now = Date.now();
  const last = tr.segments.at(-1);
  if (now - last.start < 4000) Object.assign(last, { kmh: tr.kmh, incline: tr.incline });
  else tr.segments.push({ start: now, kmh: tr.kmh, incline: tr.incline });
}

function finishTread(save) {
  const tr = S.tread;
  if (!tr) return;
  const end = Date.now();
  const samples = L.bin5s(tr.samples);
  const rep = L.report({ samples, segments: tr.segments, workEnd: tr.workEnd, end });
  const form = L.formCheckValue({ start: tr.start, end, workEnd: tr.workEnd, samples, segments: tr.segments });
  const fc = form ? L.formCheck(form, store.treadmill.all().map((e) => e.form).filter(Boolean)) : null;
  const p = profile();
  const vo2s = rep.efficiency.map((e) => In.vo2FromTreadmill(e.kmh, e.incline, e.bpm, p.restingHR, p.maxHR)).filter(Number.isFinite);
  const vo2 = vo2s.length ? C.percentile(vo2s, 0.5) : null;
  const result = stopSession(save);
  const first = tr.segments[0];
  S.settings = store.settings.set({ treadKmh: first.kmh, treadIncline: first.incline });
  if (save && result?.saved) {
    const best = rep.efficiency.length ? Math.max(...rep.efficiency.map((e) => e.mpb)) : null;
    store.treadmill.add({ id: result.id, start: tr.start, end, distanceKm: rep.distanceKm, form, driftPct: rep.drift?.percent ?? null, tau: rep.meanTau, hrr60: rep.recovery?.drop60 ?? null, mpb: best, vo2, segments: tr.segments });
  }
  S.treadDone = save ? { rep, fc, vo2, minutes: (end - tr.start) / 60000, avg: result?.avg ?? null, saved: Boolean(result?.saved), reason: result?.reason } : null;
  S.tread = null;
}

/** Markenzeichen: weißes H, der Querbalken ist ein Herzschlag. */
const LOGO = `<svg class="logo" viewBox="0 0 512 512" aria-hidden="true"><rect width="512" height="512" rx="112" fill="#000"/><rect x="112" y="108" width="84" height="296" rx="12" fill="#fff"/><rect x="316" y="108" width="84" height="296" rx="12" fill="#fff"/><path d="M190 256H230L248 177.6L270 299L286 256H322" fill="none" stroke="#fff" stroke-width="28" stroke-miterlimit="20"/></svg>`;

async function restoreBackup(file) {
  try {
    if (file.size > 25 * 1024 * 1024) throw new Error('Datei ist zu groß für eine Sicherung dieser App.');
    let data;
    try {
      data = JSON.parse(await file.text());
    } catch {
      throw new Error('Die Datei ist kein lesbares JSON.');
    }
    if (data?.format === PR.BUNDLE_FORMAT) { await PF.importFile('profilefile', file); go('profil'); return; }
    if (!confirm('Sicherung einlesen? Gleichnamige Einträge auf diesem Gerät werden ersetzt.')) return;
    const r = store.importAll(data);
    S.settings = store.settings.get();
    S.refCache = null;
    S.restCache = null;
    S.backupMsg = r.failed.length
      ? { ok: false, text: `${r.written} von ${r.total} Einträgen übernommen. Nicht gespeichert (Speicher voll?): ${r.failed.slice(0, 4).join(', ')}${r.failed.length > 4 ? ' …' : ''}` }
      : { ok: true, text: `Sicherung übernommen: ${r.written} Einträge.` };
  } catch (e) {
    S.backupMsg = { ok: false, text: e.message };
  }
}

function viewMehr() {
  const s = S.settings;
  const ri = restingInfo();
  const meta = store.google.meta();
  const signedIn = G.isSignedIn();
  const origin = location.origin;
  return `<div class="title-row"><h1>Mehr</h1></div>
  <div class="stack">
    <section class="card stack" style="gap:10px">
      <h2 class="sec" style="margin:0">Einrichten (einmalig)</h2>
      <ol class="small" style="margin:0;padding-left:18px;line-height:1.6">
        <li>Diese Seite in <b>Safari</b> öffnen → Teilen → <b>Zum Home-Bildschirm</b>. Kein Sideloading, kein Erneuern nach 7 Tagen. Updates kommen von selbst.</li>
        <li><b>Live-Puls:</b> kostenlose App <a href="https://apps.apple.com/app/id1194772720" target="_blank" rel="noopener">Pulsoid</a> laden, Konto anlegen, Fitbit Air (Google-Health-App → Verbindungen → „Herzfrequenz teilen“) oder Apple Watch verbinden → hier auf „Live“ → <b>Mit Pulsoid anmelden</b>.</li>
        <li><b>Apple Health:</b> Kurzbefehl „Henda Sync“ einrichten (unten unter „Apple Health“).</li>
        <li><b>Google Health:</b> unten „Mit Google verbinden“.</li>
        <li><b>KI-Coach:</b> kostenlosen Gemini-Schlüssel holen (unten unter „Coach“).</li>
      </ol>
      <div class="small"><b>Ohne Pulsoid, direkt per Bluetooth:</b> nur in Chrome (Android, Mac, Windows) oder auf dem iPhone im Browser Bluefy.</div>
      <div class="tiny muted">Ehrliche Grenzen einer Webseite: Sie misst nur, solange sie offen und der Bildschirm an ist. Apple Health kann sie nicht selbst lesen (das erlaubt Apple nur Apps) – dafür ist der Kurzbefehl da, er überträgt beim Ausführen, nicht dauernd. Keine Mitteilungen, Widgets oder Live-Aktivität im Hintergrund. Daten liegen nur in diesem Browser.</div>
    </section>

    <section class="card stack" style="gap:10px">
      <h2 class="sec" style="margin:0">Pulsoid (Live-Puls)</h2>
      <div class="small muted">${S.settings.pulsoidToken ? 'Angemeldet – Verbindung startest du unter „Live“.' : 'Nicht angemeldet.'}</div>
      ${CONFIG.pulsoidClientId ? '' : `<label class="field">Pulsoid-Client-ID<input type="text" autocomplete="off" spellcheck="false" data-set="pulsoidClientId" value="${esc(s.pulsoidClientId)}" placeholder="aus pulsoid.net/ui/api-clients"></label>
      <div class="tiny muted">Einmalig: auf <a href="https://pulsoid.net/ui/api-clients" target="_blank" rel="noopener">pulsoid.net/ui/api-clients</a> einen Client anlegen, als Weiterleitungs-Adresse (Redirect URI) genau <span class="num">${esc(appUrl())}</span> eintragen, Client-ID hier einfügen. Die Client-ID ist kein Geheimnis.</div>`}
      <div class="grid2"><button class="btn primary" data-act="pulsoid-login" ${pulsoidClientId() ? '' : 'disabled'}>${S.settings.pulsoidToken ? 'Neu anmelden' : 'Mit Pulsoid anmelden'}</button>${S.settings.pulsoidToken ? '<button class="btn" data-act="pulsoid-forget">Abmelden</button>' : '<span></span>'}</div>
    </section>

    <section class="card stack" style="gap:10px">
      <h2 class="sec" style="margin:0">Apple Health (Kurzbefehl)</h2>
      <div class="small muted">Der Kurzbefehl „Henda Sync“ liest auf dem iPhone Ruhepuls, HRV, Schlaf, Schritte, VO₂max, Atemfrequenz, Blutsauerstoff und Puls der letzten Tage aus Apple Health und gibt sie an Henda. Anleitung: <a href="https://github.com/Mxxcxl/henda/blob/main/docs/APPLE-HEALTH-KURZBEFEHL.md" target="_blank" rel="noopener">Kurzbefehl bauen (10 Minuten)</a>.</div>
      ${(() => { const m = store.apple.meta(); return m.lastImport ? `<div class="tiny muted">Zuletzt übernommen: ${new Date(m.lastImport).toLocaleString('de-DE')} · ${m.used} Werte · ${Object.keys(store.apple.days()).length} Tage gespeichert.</div>` : '<div class="tiny muted">Noch nichts übernommen.</div>'; })()}
      <div class="grid2"><button class="btn primary" data-act="apple-paste">Aus Zwischenablage</button><label class="btn" style="position:relative;text-align:center">Datei wählen<input type="file" accept=".txt,.csv,text/plain" data-import="apple" style="position:absolute;inset:0;opacity:0"></label></div>
      <details><summary class="small muted">Text von Hand einfügen</summary><div class="stack" style="gap:8px;margin-top:8px"><textarea id="apple-text" rows="4" style="width:100%;font:12px ui-monospace,monospace;background:var(--card2,#111);color:inherit;border:1px solid #333;border-radius:10px;padding:8px" placeholder="rhr;2026-12-13T07:00:00+01:00;54"></textarea><button class="btn" data-act="apple-text">Text übernehmen</button></div></details>
      ${S.appleMsg ? `<div class="small" style="color:${S.appleMsg.ok ? 'var(--green)' : 'var(--red)'}">${esc(S.appleMsg.text)}</div>` : ''}
      <div class="tiny muted">Ehrlich: Das ist kein Echtzeit-Abgleich. Werte kommen, wenn der Kurzbefehl läuft (von Hand oder als tägliche Automation). Zurückschreiben nach Apple Health kann eine Webseite nicht.</div>
      ${Object.keys(store.apple.days()).length ? '<button class="btn danger" style="min-height:36px" data-act="apple-clear">Apple-Werte löschen</button>' : ''}
    </section>

    <section class="card stack" style="gap:10px">
      <h2 class="sec" style="margin:0">Profil</h2>
      <div class="grid2">
        <label class="field">Alter<input type="number" inputmode="numeric" min="10" max="100" data-set="age" value="${esc(s.age)}"></label>
        <label class="field">Geschlecht<select data-set="sex"><option value="unspecified" ${s.sex === 'unspecified' ? 'selected' : ''}>keine Angabe</option><option value="male" ${s.sex === 'male' ? 'selected' : ''}>männlich</option><option value="female" ${s.sex === 'female' ? 'selected' : ''}>weiblich</option></select></label>
        <label class="field">Gewicht (kg)<input type="number" inputmode="decimal" min="30" max="250" data-set="weightKg" value="${esc(s.weightKg)}"></label>
        <label class="field">Größe (cm)<input type="number" inputmode="numeric" min="120" max="230" data-set="heightCm" value="${esc(s.heightCm)}"></label>
        <label class="field">Ruhepuls (bpm)<input type="number" inputmode="numeric" min="30" max="110" data-set="restingHR" value="${esc(s.restingHR)}"></label>
        <label class="field">Maxpuls (leer = ${C.defaultMaxHR(Number(s.age) || 30)})<input type="number" inputmode="numeric" min="120" max="230" data-set="maxHR" value="${esc(s.maxHR)}"></label>
        <label class="field">Schlafziel h (leer = ${C.hm(In.baseSleepNeed(Number(s.age) || 30))})<input type="text" inputmode="decimal" data-set="sleepGoalH" value="${esc(s.sleepGoalH)}" placeholder="z. B. 8"></label>
      </div>
      <div class="tiny muted">Maxpuls am besten selbst messen (höchster Wert bei einem harten Bergauf-Intervall). Die Formel kann um ±10 Schläge danebenliegen – das verschiebt Zonen und die VO₂max-Schätzung.</div>
      <div class="tiny muted">Verwendeter Ruhepuls: ${ri.value} bpm (${esc(ri.source)}).</div>
    </section>

    <section class="card stack" style="gap:6px">
      <h2 class="sec" style="margin:0">Live</h2>
      <label class="check">Bildschirm anlassen, solange gemessen wird<input type="checkbox" data-set="keepScreenOn" ${s.keepScreenOn ? 'checked' : ''}></label>
      <label class="check">Hinweis bei hohem Puls ohne Workout<input type="checkbox" data-set="highHRAlert" ${s.highHRAlert ? 'checked' : ''}></label>
      <label class="field">Schwelle (bpm)<input type="number" inputmode="numeric" min="90" max="220" data-set="highHRThreshold" value="${esc(s.highHRThreshold)}"></label>
      <div class="tiny muted">Der Hinweis erscheint nur, solange die Seite offen ist (Ton + Banner). Webseiten können auf dem iPhone keine Mitteilungen im Hintergrund schicken.</div>
    </section>

    <section class="card stack" style="gap:10px">
      <h2 class="sec" style="margin:0">Google Health</h2>
      <div class="small muted">Lädt Ruhepuls, HRV, Schlaf, Schritte und den heutigen Puls aus deinem Google-Konto (Fitbit-Daten). Nur lesen; Google gibt Webseiten etwa eine Stunde Zugang, danach erneut verbinden. Solange das Google-Projekt im Testmodus ist, kann sich nur anmelden, wer dort als Testnutzer eingetragen ist.</div>
      ${CONFIG.googleClientId ? '' : `<label class="field">OAuth-Client-ID<input type="text" autocomplete="off" spellcheck="false" data-set="googleClientId" value="${esc(s.googleClientId)}" placeholder="…apps.googleusercontent.com"></label>
      <div class="tiny muted">Client-ID erstellen: <a href="https://console.cloud.google.com/apis/credentials/oauthclient" target="_blank" rel="noopener">Google Cloud → OAuth-Client-ID</a> (Typ „Webanwendung“, JavaScript-Ursprung <span class="num">${esc(origin)}</span>).</div>`}
      <div class="grid2">
        <button class="btn ${signedIn ? '' : 'primary'}" data-act="google-signin" ${googleClientId() ? '' : 'disabled'}>${signedIn ? 'Neu anmelden' : 'Mit Google verbinden'}</button>
        <button class="btn" data-act="google-sync" ${signedIn && !S.googleBusy ? '' : 'disabled'}>${S.googleBusy ? 'Lädt …' : 'Jetzt laden'}</button>
      </div>
      <div class="tiny muted">${signedIn ? `Verbunden bis ${C.clock(G.tokenExpires())} (Google gibt Webseiten nur ~1 Stunde Zugang).` : 'Nicht verbunden.'} ${meta.lastSync ? `Zuletzt geladen: ${new Date(meta.lastSync).toLocaleString('de-DE')}.` : ''}</div>
      ${S.googleLog.length ? `<div class="small">${S.googleLog.map((l) => `<div class="between" style="margin:4px 0"><span>${esc(l.what)}</span><span style="color:${l.ok ? 'var(--green)' : 'var(--red)'};text-align:right">${esc(l.detail)}</span></div>`).join('')}</div>` : ''}
      ${signedIn ? '<button class="btn" data-act="google-signout">Google trennen</button>' : ''}
    </section>

    <section class="card stack" style="gap:10px">
      <h2 class="sec" style="margin:0">Coach (KI)</h2>
      <label class="field">Gemini-API-Schlüssel (kostenlos)<input type="password" autocomplete="off" spellcheck="false" data-set="geminiKey" value="${esc(s.geminiKey)}" placeholder="AIza…"></label>
      <div class="tiny muted">Schlüssel holen: <a href="https://aistudio.google.com/apikey" target="_blank" rel="noopener">aistudio.google.com/apikey</a> → mit Google anmelden → „API-Schlüssel erstellen“ → kopieren → hier einfügen. Gratis mit Tageslimit. Bleibt nur in diesem Browser und geht nur an Google. Außerhalb von EU/Schweiz/UK darf Google Gratis-Anfragen zum Training nutzen. Laut Google-Bedingungen nicht für medizinische Beratung und erst ab 18.</div>
      <label class="field">Gemini-Modell (leer = ${esc(CONFIG.geminiModel)})<input type="text" autocomplete="off" spellcheck="false" data-set="geminiModel" value="${esc(s.geminiModel)}" placeholder="${esc(CONFIG.geminiModel)}"></label>
      <details><summary class="small muted">Stattdessen Claude (kostenpflichtig)</summary>
        <label class="field" style="margin-top:8px">Claude-API-Schlüssel<input type="password" autocomplete="off" data-set="claudeKey" value="${esc(s.claudeKey)}" placeholder="sk-ant-…"></label>
        <div class="tiny muted">Wird nur genutzt, wenn kein Gemini-Schlüssel eingetragen ist oder Gemini ausfällt. Jede Frage kostet bei Anthropic Geld.</div>
      </details>
    </section>

    ${SU.card()}

    <section class="card stack" style="gap:10px">
      <h2 class="sec" style="margin:0">Daten</h2>
      <div class="small muted">Alles liegt nur in diesem Browser auf diesem Gerät: ${store.minutes.keys().length} Tage Puls, ${store.sessions.all().length} Sitzungen. Löschst du die Browserdaten (oder die Home-Bildschirm-App), ist es weg – vorher „Als Datei sichern“.</div>
      <div class="grid2"><button class="btn" data-act="export">Als Datei sichern</button><label class="btn" style="position:relative;text-align:center">Sicherung einlesen<input type="file" accept=".json,application/json" data-import="backup" style="position:absolute;inset:0;opacity:0"></label></div>
      ${S.backupMsg ? `<div class="small" style="color:${S.backupMsg.ok ? 'var(--green)' : 'var(--red)'}">${esc(S.backupMsg.text)}</div>` : ''}
      <div class="tiny muted">Einlesen ersetzt gleichnamige Einträge und lässt alles andere stehen. Schlüssel und Tokens stehen nie in der Datei.</div>
      <button class="btn danger" data-act="wipe">Alles löschen</button>
    </section>
    <div class="brand-foot">${LOGO}<div><b>Henda</b><div class="tiny muted">Web · Version ${esc(document.querySelector('meta[name=VC_VERSION]')?.content || '')}</div></div></div>
  </div>`;
}

const VIEWS = {
  heute: Native.home,
  erholung: Native.recovery,
  'apple-health':Native.appleHealth, heart:Native.heart, documents:Native.documents, 'dna-report':()=>Native.dnaOverview(), 'dna-plan':()=>Native.dnaOverview(true),
  live: viewLive,
  stress: viewStress,
  koerper: Native.body,
  figur: () => KK.viewFigur(PF.chips()),
  coach: () => PR.active(localStorage)?.isThisDevice ? viewCoach() : V5.viewKI(),
  mehr: () => Native.more(PR.active(localStorage).isThisDevice ? viewMehr() : `<div class="title-row"><h1>Mehr</h1></div>${PF.chips()}<section class="card stack"><h2>${esc(PR.active(localStorage).name)}</h2><button class="btn" data-act="go" data-view="profil">Profil und alle persönlichen Angaben</button><button class="btn" data-act="go" data-view="koerper">Alle gespeicherten Befunde und Messungen</button></section>`),
  // Unterseiten ohne eigenen Tab
  atmen: viewAtmen,
  laufband: viewLaufband,
  trends: () => Hx.viewTrends(S.settings, profile()),
  bericht: () => Hx.viewBericht(S.settings, profile()),
  training: PV.viewTraining,
  player: PV.viewPlayer,
  kraft: PV.viewKraft,
  ernaehrung: Native.food,
  wetter: PV.viewWetter,
  erfolge: PV.viewErfolge,
  schlaf: Native.sleep,
  profil: PF.viewProfil,
  labor: PF.viewLabor,
  marker: PF.viewMarker,
  alter: V5.viewAlter,
  schlafdetail: V5.viewSchlafDetail,
  schlafplan: V5.viewSchlafplan,
  essen: Native.week,
  essensplan: Native.week,
  ki: V5.viewKI,
  herkunft: HK.viewHerkunft,
  beschwerden: BV.view,
};
const TAB_IDS = TABS.map((t) => t[0]);
const PARENT = { ...PF.PARENTS, ...V5.PARENTS, ...HK.PARENTS, ...KK.PARENTS, atmen: 'stress', laufband: 'live', trends: 'heute', bericht: 'heute', training: 'koerper', player: 'koerper', kraft: 'koerper', ernaehrung: 'koerper', beschwerden: 'ernaehrung', wetter: 'koerper', erfolge: 'koerper', schlafdetail: 'schlaf', schlafplan: 'schlaf', essen: 'ernaehrung', essensplan: 'ernaehrung', live: 'mehr', coach: 'mehr', stress: 'mehr', erholung: 'heute', 'apple-health':'mehr', heart:'koerper', documents:'koerper', 'dna-report':'koerper', 'dna-plan':'koerper' };
const TAB_LABEL = { ...Object.fromEntries(TABS.map((t) => [t[0], t[1]])), labor: 'Laborwerte', profil: 'Profile' };

/** Feld im Hauptbereich, in dem gerade getippt wird (Text, Zahl, Auswahl), sonst null. */
function focusedField() {
  const a = document.activeElement;
  const main = $('#main');
  if (!a || !main || !main.contains(a) || !a.matches('input, textarea, select')) return null;
  if (a.matches('input[type=checkbox], input[type=radio], input[type=file], input[type=range], input[type=button]')) return null;
  const sel = a.id ? `#${CSS.escape(a.id)}` : a.dataset.set ? `[data-set="${a.dataset.set}"]` : null;
  if (!sel) return null;
  let start = null;
  let end = null;
  try {
    start = a.selectionStart;
    end = a.selectionEnd;
  } catch {
    // Zahlenfelder haben keine Auswahl.
  }
  return { sel, value: a.value, start, end };
}

/** Nicht neu zeichnen, solange getippt wird oder ein Finger gerade auf einem Knopf liegt. */
function userBusy() {
  return focusedField() !== null || Date.now() - S.touchAt < 800;
}

function render() {
  Native.prepare();
  const main = $('#main');
  const selectedProfile = PR.active(localStorage);
  const sameView = S.renderedProfileID === selectedProfile.id && S.renderedView === S.view;
  const keep = sameView ? focusedField() : null;
  const disclosureKey = (el) => el.id || el.querySelector(':scope > summary')?.textContent.trim();
  const expanded = new Set(sameView ? [...main.querySelectorAll('details[open]')].map(disclosureKey) : []);
  S.renderedProfileID = selectedProfile.id;
  S.renderedView = S.view;
  const sub = !TAB_IDS.includes(S.view);
  const up = PARENT[S.view];
  const backTo = sub ? (up && !TAB_IDS.includes(up) ? up : S.prevView && S.prevView !== S.view ? S.prevView : up) : null;
  // Animation nur beim ersten Zeichnen nach einem Seitenwechsel (das Neuzeichnen direkt danach zählt mit).
  main.classList.toggle('enter', Date.now() - (S.enterAt || 0) < 120);
  const content = renderForProfile(selectedProfile, S.view, VIEWS[S.view], () =>
    `<div class="title-row"><h1>${esc(selectedProfile.name)}</h1></div>${PF.chips()}<section class="card stack"><h2>Keine eigenen Uhr- oder Live-Daten</h2><p>Fitbit-, Apple-Health- und Live-Daten anderer Personen werden für dieses Profil nicht angezeigt oder ausgewertet. Ein Henda-/Vital-Alter wird ohne eigene Messwerte nicht berechnet.</p><button class="btn" data-act="go" data-view="koerper">Persönliche Daten anzeigen</button></section>`);
  main.innerHTML = Native.frame(S.view, content, backTo);
  main.querySelectorAll('details').forEach((el) => { if (expanded.has(disclosureKey(el))) el.open = true; });
  // Eingabe retten, falls doch neu gezeichnet wurde (z. B. Verbindungswechsel beim Tippen).
  if (keep) {
    const el = main.querySelector(keep.sel);
    if (el) {
      if (el.value !== keep.value) el.value = keep.value;
      el.focus({ preventScroll: true });
      try {
        if (keep.start !== null) el.setSelectionRange(keep.start, keep.end);
      } catch {
        // egal
      }
    }
  }
  main.insertAdjacentHTML('beforeend', Native.dialog());
  Native.mount();
  KK.mount();
  $('#alert').innerHTML = S.alert ? `<div class="banner err" role="alert">${esc(S.alert)} <button class="btn" style="min-height:32px;margin-left:8px" data-act="alert-close">OK</button></div>` : '';
  let active = sub && TAB_IDS.includes(S.prevView) ? S.prevView : S.view;
  while (!TAB_IDS.includes(active) && PARENT[active]) active = PARENT[active];
  document.querySelectorAll('nav.tabs button').forEach((b) => b.setAttribute('aria-current', b.dataset.view === active ? 'page' : 'false'));
  if (S.view === 'coach') {
    const chat = $('#chat');
    if (chat) chat.lastElementChild?.scrollIntoView({ block: 'end' });
  }
}

/** Live-Ansichten jede Sekunde neu zeichnen, Formular-Ansichten nur bei Ereignissen. */
function tick() {
  if (S.view === 'atmen' && S.breath.mode === 'running') {
    const elapsed = (Date.now() - S.breath.start) / 1000;
    if (elapsed >= S.breath.minutes * 60) finishBreathing();
  }
  if (S.tread?.workEnd && Date.now() - S.tread.workEnd >= 135000) {
    finishTread(true);
    log('Erholungspuls gemessen – Lauf gesichert', '#4A9DFF');
  }
  PV.tick();
  if (['live', 'stress', 'atmen', 'laufband', ...PV.LIVE_VIEWS].includes(S.view) && !userBusy()) render();
}

// ---------- Aktionen ----------

function go(view) {
  if (!VIEWS[view]) view = 'heute';
  if (TAB_IDS.includes(S.view) && !TAB_IDS.includes(view)) S.prevView = S.view;
  else if (TAB_IDS.includes(view)) S.prevView = null;
  if (S.view !== view) Native.onNavigate();
  S.view = view;
  if (location.hash !== `#${view}`) history.replaceState(null, '', `#${view}`);
  // Einblenden nur beim Seitenwechsel, nicht bei jedem Neuzeichnen (sonst flackern Live-Seiten).
  S.enterAt = Date.now();
  render();
  window.scrollTo(0, 0);
}

function finishBreathing() {
  const b = S.breath;
  const hist = b.hist;
  const result = S.session?.kind === 'breathing' ? stopSession(true) : null;
  const sec = Math.round((Date.now() - b.start) / 1000);
  S.breath = {
    ...b,
    mode: 'done',
    duration: `${Math.floor(sec / 60)}:${String(sec % 60).padStart(2, '0')}`,
    startBpm: hist.length ? Math.round(C.mean(hist.slice(0, 10))) : null,
    endBpm: hist.length ? Math.round(C.mean(hist.slice(-10))) : null,
  };
  if (!result) S.lastFinished = null;
  render();
}

async function sendCoach(text) {
  const question = text.trim();
  if (!question || S.coach.busy) return;
  const msgs = S.coach.messages;
  msgs.push({ role: 'user', text: question, t: Date.now() });
  S.coach.busy = true;
  S.coach.error = '';
  S.coach.draft = '';
  store.coach.save(msgs);
  render();
  const ctx = coachContext();
  let answer;
  let engine = 'Offline-Regeln';
  if (S.settings.geminiKey) {
    try {
      answer = await askGemini(S.settings.geminiKey, S.settings.geminiModel || CONFIG.geminiModel, msgs.slice(-12), ctx);
      engine = 'Gemini';
    } catch (e) {
      S.coach.error = `${e.message} – Antwort kommt deshalb ${S.settings.claudeKey ? 'von Claude oder ' : ''}vom Offline-Coach.`;
    }
  }
  if (!answer && S.settings.claudeKey) {
    try {
      answer = await askClaude(S.settings.claudeKey, msgs.slice(-12), ctx);
      engine = 'Claude';
      S.coach.error = '';
    } catch (e) {
      S.coach.error = `${e.message} – Antwort kommt deshalb vom Offline-Coach.`;
    }
  }
  if (!answer) answer = rulesAnswer(question, ctx);
  msgs.push({ role: 'assistant', text: answer, t: Date.now(), engine });
  S.coach.busy = false;
  store.coach.save(msgs);
  render();
}

function coachContext() {
  // Alle Quellen zusammen (WHOOP-Import, Apple Health, Google), im Format, das der Coach kennt.
  const merged = In.mergeDays(store.health.data().days, googleDays(), store.apple.days());
  const days = Object.fromEntries(Object.entries(merged).map(([k, d]) => [k, { restingHR: d.rhr ?? null, hrv: d.hrv ?? d.hrvSdnn ?? null, mainSleepMinutes: d.sleepMin ?? null, steps: d.steps ?? null }]));
  const keys = Object.keys(days).sort();
  const todayKey = C.dayKey(Date.now());
  const last7 = keys.filter((k) => k < todayKey).slice(-7).map((k) => days[k]);
  const avg = (f) => {
    const v = last7.map(f).filter((x) => typeof x === 'number');
    return v.length ? C.mean(v) : null;
  };
  return {
    profile: profile(),
    bpm: hasSignal() ? Math.round(S.bpm) : null,
    liveStress: liveStress(),
    day: analyze(todayKey),
    google: { today: days[todayKey] || null, avgRestingHR: avg((d) => d.restingHR), avgHrv: avg((d) => d.hrv), avgSleep: avg((d) => d.mainSleepMinutes) },
    sessionsToday: store.sessions.all().filter((s) => C.dayKey(s.start) === todayKey),
    insights: Hx.coachSummary(S.settings, profile()),
    plus: PV.coachFacts(),
  };
}

/** Text aus dem Kurzbefehl „Henda Sync“ übernehmen. */
function importApple(text, from) {
  const r = A.parseAppleText(text);
  const n = Object.keys(r.days).length;
  const nMin = Object.values(r.minutes).reduce((s, l) => s + l.length, 0);
  if (!r.used) {
    S.appleMsg = { ok: false, text: `${from}: keine Apple-Health-Werte erkannt (${r.lines} Zeilen). Läuft der Kurzbefehl „Henda Sync“ bis zum Ende?` };
    return false;
  }
  const ok = store.apple.saveDays(A.mergeAppleDays(store.apple.days(), r.days)) !== false;
  if (nMin) store.apple.addMinutes(r.minutes);
  store.apple.saveMeta({ lastImport: Date.now(), from: r.from, to: r.to, used: r.used });
  S.restCache = null;
  S.refCache = null;
  S.appleMsg = ok
    ? { ok: true, text: `Apple Health übernommen: ${r.used} Werte, ${n} Tage${nMin ? `, ${nMin} Puls-Minuten` : ''}${r.skipped ? ` (${r.skipped} Zeilen übersprungen)` : ''}.` }
    : { ok: false, text: 'Speicher voll – Apple-Werte konnten nicht gespeichert werden.' };
  return ok;
}

/** Rücksprünge auswerten: Pulsoid-Anmeldung (#access_token=…) und Kurzbefehl (#apple=…). */
function handleIncomingHash() {
  const h = location.hash;
  if (/^#apple=/.test(h)) {
    let text = '';
    try {
      text = A.textFromHash(h) || '';
    } catch {
      text = '';
    }
    history.replaceState(null, '', `${location.pathname}#mehr`);
    importApple(text, 'Kurzbefehl');
    S.view = 'mehr';
    return;
  }
  const p = tokenFromRedirect(h);
  if (!p) return;
  history.replaceState(null, '', `${location.pathname}#live`);
  S.view = 'live';
  if (String(p.state || '').startsWith('app.')) {
    // Gehört zur Henda-iPhone-App; index.html hat schon an henda://pulsoid weitergereicht.
    relay.error = 'Diese Pulsoid-Anmeldung war für die Henda-iPhone-App. Öffne Henda auf dem iPhone und tippe dort noch einmal „Mit Pulsoid anmelden“, falls sie nicht angekommen ist.';
    return;
  }
  const expected = localStorage.getItem('vc.pulsoid.state');
  localStorage.removeItem('vc.pulsoid.state');
  if (p.error) {
    relay.error = `Pulsoid-Anmeldung abgebrochen (${p.error}).`;
    return;
  }
  if (expected && p.state && p.state !== expected) {
    relay.error = 'Pulsoid-Anmeldung abgelehnt: Sicherheitsprüfung (state) passt nicht. Bitte erneut anmelden.';
    return;
  }
  S.settings = store.settings.set({ pulsoidToken: p.token });
  relay.connect(p.token);
}

const actions = {
  go: (el) => go(el.dataset.view),
  connect: async () => {
    if (S.simulating) stopSimulation();
    relay.disconnect(true);
    await link.choose();
  },
  'pulsoid-login': () => {
    const id = pulsoidClientId();
    if (!id) {
      relay.error = 'Zuerst unter „Mehr → Pulsoid“ die Client-ID eintragen.';
      return;
    }
    const state = Array.from(crypto.getRandomValues(new Uint8Array(12)), (b) => b.toString(16).padStart(2, '0')).join('');
    localStorage.setItem('vc.pulsoid.state', state);
    location.href = pulsoidAuthorizeUrl(id, appUrl(), state);
  },
  'apple-paste': async () => {
    let text = '';
    try {
      text = await navigator.clipboard.readText();
    } catch {
      S.appleMsg = { ok: false, text: 'Der Browser hat die Zwischenablage nicht freigegeben. Text unten ins Feld einfügen und „Text übernehmen“ tippen.' };
      return;
    }
    importApple(text, 'Zwischenablage');
  },
  'apple-text': () => importApple(document.getElementById('apple-text')?.value || '', 'Textfeld'),
  'pulsoid-forget': () => {
    relay.disconnect();
    S.settings = store.settings.set({ pulsoidToken: '' });
  },
  'apple-clear': () => {
    if (!confirm('Alle Apple-Health-Werte auf diesem Gerät löschen? (In Apple Health selbst bleibt alles.)')) return;
    store.apple.clear();
    S.restCache = null;
    S.appleMsg = { ok: true, text: 'Apple-Health-Werte gelöscht.' };
  },
  'pulsoid-connect': async () => {
    if (S.simulating) stopSimulation();
    const input = document.querySelector('[data-set="pulsoidToken"]');
    const token = cleanToken(input ? input.value : S.settings.pulsoidToken);
    if (token !== S.settings.pulsoidToken) S.settings = store.settings.set({ pulsoidToken: token });
    link.disconnect();
    await relay.connect(S.settings.pulsoidToken);
  },
  disconnect: () => {
    relay.disconnect();
    link.disconnect();
  },
  'sim-start': () => startSimulation(),
  'sim-stop': () => stopSimulation(),
  chart: (el) => (S.chartMinutes = Number(el.dataset.min)),
  'session-start': (el) => startSession(el.dataset.kind),
  'session-save': () => stopSession(true),
  'session-discard': () => stopSession(false),
  day: (el) => {
    const d = new Date(`${S.stressDay}T12:00:00`).getTime() + Number(el.dataset.delta) * 86400000;
    const k = C.dayKey(d);
    if (k <= C.dayKey(Date.now())) S.stressDay = k;
  },
  'ask-stress': () => {
    go('coach');
    sendCoach('Warum ist mein Stress hoch?');
  },
  'breath-pattern': (el) => (S.breath.pattern = Number(el.dataset.i)),
  'breath-min': (el) => (S.breath.minutes = Number(el.dataset.min)),
  'breath-start': () => {
    S.breath = { ...S.breath, mode: 'running', start: Date.now(), hist: [] };
    if (hasSignal() && !S.session) startSession('breathing');
  },
  'breath-stop': () => finishBreathing(),
  'breath-reset': () => (S.breath = { ...S.breath, mode: 'setup', hist: [] }),
  'coach-suggest': (el) => sendCoach(SUGGESTIONS[Number(el.dataset.i)]),
  'coach-clear': () => {
    if (!confirm('Gesamten Coach-Verlauf löschen?')) return;
    S.coach.messages = [];
    S.coach.error = '';
    store.coach.save([]);
  },
  'google-signin': async () => {
    try {
      await G.signIn(googleClientId());
      await actions['google-sync']();
    } catch (e) {
      S.googleLog = [{ what: 'Anmeldung', ok: false, detail: e.message }];
    }
  },
  'google-sync': async () => {
    S.googleBusy = true;
    render();
    try {
      const { days, log: entries } = await G.sync(store.google.days());
      store.google.saveDays(days);
      store.google.saveMeta({ lastSync: Date.now(), log: entries });
      S.googleLog = entries;
      S.refCache = null;
    } catch (e) {
      S.googleLog = [{ what: 'Laden', ok: false, detail: e.message }];
    }
    S.googleBusy = false;
  },
  'google-signout': () => G.signOut(),
  export: async () => {
    const name = `henda-sicherung-${C.dayKey(Date.now())}.json`;
    const blob = new Blob([JSON.stringify(store.exportAll(), null, 2)], { type: 'application/json' });
    // iPhone/iPad: Teilen-Menü („In Dateien sichern“) ist in Home-Bildschirm-Apps zuverlässiger als ein Download.
    const file = typeof File === 'function' ? new File([blob], name, { type: 'application/json' }) : null;
    if (file && matchMedia('(pointer: coarse)').matches && navigator.canShare?.({ files: [file] })) {
      try {
        await navigator.share({ files: [file], title: 'Henda-Sicherung' });
        S.backupMsg = { ok: true, text: 'Sicherung erstellt. Prüfe in der Dateien-App, dass sie dort liegt.' };
        return;
      } catch (e) {
        if (e?.name === 'AbortError') return;
      }
    }
    const a = document.createElement('a');
    a.href = URL.createObjectURL(blob);
    a.download = name;
    a.click();
    setTimeout(() => URL.revokeObjectURL(a.href), 2000);
  },
  wipe: () => {
    if (!confirm('Wirklich alle Daten dieser Web-App auf diesem Gerät löschen? Das lässt sich nicht rückgängig machen. Der Sync wird dabei ausgeschaltet; was in Google Drive liegt, bleibt dort (unter „Sync & Backup“ löschbar, solange Sync an ist).')) return;
    store.wipeAll();
    S.settings = store.settings.get();
    S.coach.messages = [];
    S.googleLog = [];
    S.refCache = null;
  },
  'alert-close': () => (S.alert = null),
  'tread-start': () => {
    if (!hasSignal() || S.session) return;
    const now = Date.now();
    const kmh = Number(S.settings.treadKmh) || 8;
    const incline = Number(S.settings.treadIncline) || 0;
    startSession('workout', 'Laufband');
    S.tread = { start: now, kmh, incline, segments: [{ start: now, kmh, incline }], samples: [], workEnd: null };
    S.treadDone = null;
  },
  'tread-speed': (el) => {
    const d = Number(el.dataset.d);
    if (!S.tread) {
      S.settings = store.settings.set({ treadKmh: C.clamp(round1((Number(S.settings.treadKmh) || 8) + d), 1, 25) });
      return;
    }
    changeTread({ kmh: C.clamp(round1(S.tread.kmh + d), 0, 25) });
  },
  'tread-incline': (el) => {
    const d = Number(el.dataset.d);
    if (!S.tread) {
      S.settings = store.settings.set({ treadIncline: C.clamp(round1((Number(S.settings.treadIncline) || 0) + d), 0, 15) });
      return;
    }
    changeTread({ incline: C.clamp(round1(S.tread.incline + d), 0, 15) });
  },
  'tread-cooldown': () => {
    const tr = S.tread;
    if (!tr || tr.workEnd) return;
    tr.workEnd = Date.now();
    tr.segments.push({ start: tr.workEnd, kmh: 0, incline: tr.incline });
    tr.kmh = 0;
    log('Belastung beendet – Erholungspuls läuft 2 min', '#4A9DFF');
  },
  'tread-save': () => finishTread(true),
  'tread-discard': () => {
    if (!confirm('Diesen Lauf verwerfen?')) return;
    finishTread(false);
  },
  ...K.actions,
  ...Hx.actions,
  ...PV.actions,
  ...SU.actions,
  ...PF.actions,
  ...V5.actions,
  ...HK.actions,
  ...KK.actions,
  ...BV.actions,
  ...Native.actions,
};

function bind() {
  document.addEventListener('pointerdown', () => (S.touchAt = Date.now()), true);
  document.body.addEventListener('click', async (ev) => {
    const el = ev.target.closest('[data-act]');
    if (!el || el.disabled) return;
    const fn = actions[el.dataset.act];
    if (!fn) return;
    ev.preventDefault();
    await fn(el);
    render();
  });
  // Antippbare Flächen ohne <button> (SVG-Figur, Karten) auch per Tastatur bedienen.
  document.body.addEventListener('keydown', (ev) => {
    if (ev.key !== 'Enter' && ev.key !== ' ') return;
    const el = ev.target.closest?.('[role="button"][data-act]');
    if (!el || el !== ev.target) return;
    ev.preventDefault();
    el.dispatchEvent(new MouseEvent('click', { bubbles: true, cancelable: true }));
  });
  document.body.addEventListener('change', (ev) => {
    const pf = ev.target.closest('[data-pf]');
    if (pf) {
      PF.onChange(pf);
      if (pf.type === 'checkbox' || pf.tagName === 'SELECT' || pf.type === 'date') render();
      return;
    }
    const el = ev.target.closest('[data-set]');
    if (!el) return;
    const key = el.dataset.set;
    const value = el.type === 'checkbox' ? el.checked : el.value;
    S.settings = store.settings.set({ [key]: value });
    S.refCache = null;
    S.restCache = null;
    if (key === 'keepScreenOn') updateWakeLock();
    if (key === 'googleClientId') G.prepare(googleClientId());
    if (el.type === 'checkbox' || el.tagName === 'SELECT' || ['googleClientId', 'pulsoidClientId', 'geminiKey', 'claudeKey'].includes(key)) render();
  });
  document.body.addEventListener('change', async (ev) => {
    const el = ev.target.closest('input[data-import]');
    if (!el || !el.files?.length) return;
    const files = [...el.files];
    el.value = '';
    if (el.dataset.import === 'apple') {
      try {
        importApple(await files[0].text(), files[0].name);
      } catch (e) {
        S.appleMsg = { ok: false, text: e.message };
      }
      render();
      return;
    }
    if (el.dataset.import === 'labcsv' || el.dataset.import === 'profilefile') {
      await PF.importFile(el.dataset.import, files[0]);
      return;
    }
    if (el.dataset.import === 'syncfile') {
      await SU.importFile(files[0]);
      return;
    }
    if (el.dataset.import === 'backup') {
      await restoreBackup(files[0]);
      render();
      return;
    }
    K.importFiles(files, () => {
      S.restCache = null;
      S.refCache = null;
      render();
    });
  });
  document.body.addEventListener(
    'toggle',
    (ev) => {
      K.rememberOpen(ev.target);
      Hx.rememberOpen(ev.target);
      SU.rememberOpen(ev.target);
      PF.rememberOpen(ev.target);
    },
    true,
  );
  document.body.addEventListener('input', (ev) => {
    if (ev.target.dataset?.set === 'pulsoidToken') S.settings = store.settings.set({ pulsoidToken: cleanToken(ev.target.value) });
    if (ev.target.id === 'coach-input') S.coach.draft = ev.target.value;
    V5.onInput(ev.target);
    if (ev.target.id === 'doctor-notes') store.notes.set(ev.target.value);
  });
  document.body.addEventListener('submit', async (ev) => {
    if (/^sync-/.test(ev.target.dataset.form || '')) {
      ev.preventDefault();
      await SU.submit(ev.target);
      render();
      return;
    }
    if (ev.target.dataset.form === 'ki') {
      ev.preventDefault();
      V5.askKI(document.getElementById('ki-input')?.value || '');
      return;
    }
    if (ev.target.dataset.form !== 'coach') return;
    ev.preventDefault();
    sendCoach($('#coach-input').value);
  });
  document.querySelector('nav.tabs').addEventListener('click', (ev) => {
    const b = ev.target.closest('button[data-view]');
    if (b) go(b.dataset.view);
  });
  window.addEventListener('hashchange', () => {
    if (/^#(apple=|.*access_token=|.*error=)/.test(location.hash)) {
      handleIncomingHash();
      render();
      return;
    }
    const v = location.hash.slice(1);
    if (VIEWS[v] && v !== S.view) go(v);
  });
  document.addEventListener('visibilitychange', () => {
    if (document.visibilityState === 'hidden') flushMinutes();
    updateWakeLock();
  });
  window.addEventListener('pagehide', flushMinutes);

  for (const src of [link, relay]) {
    src.addEventListener('measurement', (e) => {
      const m = e.detail;
      ingest(m.bpm, m.t, { rr: m.rrMs, contact: m.sensorContact });
    });
    src.addEventListener('state', (e) => {
      const { state, error } = e.detail;
      if (state === 'connected') log(`Puls-Signal von ${src.name}`, '#4A9DFF');
      if (state === 'reconnecting') log('Verbindung verloren – neuer Versuch', '#F5C542');
      if (state === 'error') log(error, '#EF5350');
      updateWakeLock();
      render();
    });
  }
}

/** Das Profil „auf diesem Gerät“ speist weiter die bisherigen Einstellungen (Alter, Geschlecht, Größe, Gewicht). */
function profileToSettings(p, key) {
  if (!p?.isThisDevice) return;
  const patch = {};
  if (key === 'sex') patch.sex = p.sex;
  if (key === 'heightCm' && p.heightCm) patch.heightCm = p.heightCm;
  if (key === 'weightKg' && p.weightKg) patch.weightKg = p.weightKg;
  if (key === 'ageYears' && p.ageYears > 0) patch.age = p.ageYears;
  if (key === 'birthday') {
    const d = /^(\d{4})-(\d{2})-(\d{2})$/.exec(p.birthday || '');
    if (d) {
      const now = new Date();
      let age = now.getFullYear() - Number(d[1]);
      if (now.getMonth() + 1 < Number(d[2]) || (now.getMonth() + 1 === Number(d[2]) && now.getDate() < Number(d[3]))) age -= 1;
      if (age > 0 && age < 120) patch.age = age;
    }
  }
  if (Object.keys(patch).length) {
    S.settings = store.settings.set(patch);
    S.refCache = null;
    S.restCache = null;
  }
}

/** Neu zeichnen, sobald niemand tippt oder tippt (für Ergebnisse, die später ankommen). */
let renderTimer = null;
function renderSoon() {
  clearTimeout(renderTimer);
  if (userBusy()) renderTimer = setTimeout(renderSoon, 500);
  else render();
}

/** Nach einem Sync, der lokale Daten geändert hat: Zwischenstände neu laden. */
function reloadFromStorage() {
  S.settings = store.settings.get();
  S.coach.messages = store.coach.all();
  S.refCache = null;
  S.restCache = null;
  renderSoon();
}

function init() {
  $('#tabs').innerHTML = TABS.map(([v, label, icon]) => `<button data-view="${v}" aria-current="false">${icon}${label}</button>`).join('');
  const v = location.hash.slice(1);
  if (VIEWS[v]) S.view = v;
  handleIncomingHash();
  if (!TAB_IDS.includes(S.view)) S.prevView = PARENT[S.view];
  PV.setup({
    bpm: () => (hasSignal() && S.bpm !== null ? S.bpm : null),
    render,
    go,
    profile,
    settings: () => S.settings,
    log: (t) => log(t, '#F2F2F2'),
  });
  PF.setup({ render, go, onProfileChange: profileToSettings, onSwitch: () => { S.refCache = null; HK.resetView(); } });
  HK.setup({ chips: () => PF.chips(), current: () => { const p = PR.active(localStorage); return { name: p.name, data: PR.originOf(localStorage, p.id) }; }, remove: () => PR.setOrigin(localStorage, PR.active(localStorage).id, null) });
  KK.setup({ render, go, pulse: (p) => (p.isThisDevice ? S.bpm || restingInfo().value : null), openMarker: (key) => PF.actions['lab-open']({ dataset: { key } }) });
  CH.bind(document);
  V5.setup({
    render: renderSoon,
    go,
    chips: () => PF.chips(),
    days: () => Hx.context(S.settings, profile()).days,
    google: () => PR.active(localStorage).isThisDevice ? googleDays() : {},
    hrDay: (key) => PR.heartOf(localStorage, PR.activeId(localStorage), key).length ? PR.heartOf(localStorage, PR.activeId(localStorage), key) : PR.active(localStorage).isThisDevice ? dayMinutes(key) : [],
    hrBetween: (a, b) => {
      const keys = new Set([C.dayKey(a), C.dayKey(b)]);
      return [...keys].flatMap((k) => PR.heartOf(localStorage, PR.activeId(localStorage), k).length ? PR.heartOf(localStorage, PR.activeId(localStorage), k) : PR.active(localStorage).isThisDevice ? dayMinutes(k) : []).filter((x) => x.t >= a && x.t <= b).sort((x, y) => x.t - y.t);
    },
    settings: () => S.settings,
    workouts: () => store.health.data().workouts || [],
    body: () => store.health.body(),
    treadmill: () => store.treadmill.all(),
    strainToday: () => {
      const list = dayMinutesWithPending(C.dayKey(Date.now()));
      if (list.length < 30) return null;
      const acc = C.newAccumulator();
      const p = profile();
      list.forEach((s) => C.accumulate(acc, s.bpm, s.t, p));
      return C.accStrain(acc);
    },
    dnaFindings: (pid) => {
      const dna = PR.dnaOf(localStorage, pid);
      return dna?.genotypes ? interpretDNA(dna.genotypes) : [];
    },
    restingHR: () => restingInfo().value,
    maxHR: () => profile().maxHR,
    defaultModel: CONFIG.geminiModel,
  });
  Native.setup({ settings: () => S.settings, profile, render, go, analyze, parent: () => S.prevView || PARENT[S.view] || 'heute' });
  Native.bind();
  BV.setup({ render, go, days: () => (PR.active(localStorage).isThisDevice ? Hx.context(S.settings, profile()).days : {}), planned: Native.plannedFor });
  BV.bind();
  SU.setup({ render: renderSoon, onData: reloadFromStorage, clientId: googleClientId });
  bind();
  PV.bind();
  S.enterAt = Date.now();
  render();
  G.prepare(googleClientId());
  setInterval(tick, 1000);
  setInterval(flushMinutes, 60000);
  if ('serviceWorker' in navigator && location.protocol === 'https:') {
    navigator.serviceWorker.register('./sw.js').catch(() => {});
  }
}

init();
