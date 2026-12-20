// Ansichten für den Gleichstand mit der iPhone-App 0.5: Henda-Alter, Schlaf-Detail, Schlafplaner,
// Essensplan, KI fragen. Rechenlogik: hendaage.js, sleep05.js, meals.js, ki.js, labs.js.

import * as P from './profiles.js';
import * as L from './labs.js';
import * as H from './hendaage.js';
import * as S from './sleep05.js';
import * as M from './meals.js';
import * as K from './ki.js';
import * as CH from './chart.js';
import { askGeminiWith } from './coach.js';

const esc = (s) => String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]);
const fin = Number.isFinite;
const de = (v, d = 0) => (fin(v) ? v.toLocaleString('de-DE', { minimumFractionDigits: d, maximumFractionDigits: d }) : '–');
const hm = (min) => (fin(min) ? `${Math.floor(Math.round(min) / 60)}:${String(Math.round(min) % 60).padStart(2, '0')}` : '–');
const dateDE = (k) => (k ? `${k.slice(8, 10)}.${k.slice(5, 7)}.${k.slice(0, 4)}` : '');
const clock = (t) => new Date(t).toLocaleTimeString('de-DE', { hour: '2-digit', minute: '2-digit' });
const ls = () => localStorage;
const DAY = 86400000;
const today = () => {
  const d = new Date();
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
};

const UI = { night: null, ki: { busy: false, error: '', draft: '' } };
let APP = {
  render: () => {}, go: () => {}, chips: () => '', days: () => ({}), google: () => ({}), hrBetween: () => [], settings: () => ({}),
  workouts: () => [], body: () => [], treadmill: () => [], strainToday: () => null, dnaFindings: () => [], restingHR: () => 60, maxHR: () => 190,
};
export function setup(app) {
  APP = { ...APP, ...app };
}

const profile = () => P.active(ls());
const isDevice = () => profile()?.isThisDevice;
const sessionsOf = (key) => S.sessionsFor(key, APP.days(), APP.google());
const notDevice = (what) =>
  `<section class="card small muted">${esc(what)} brauchen Messwerte einer Uhr. Die gibt es nur für das Profil „auf diesem Gerät“ (${esc(P.profiles(ls()).find((p) => p.isThisDevice)?.name || 'Ich')}). Für ${esc(profile().name)} zählen Laborwerte, Gen-Daten und Angaben – siehe Laborwerte und Essensplan.</section>`;

// ---------- Henda-Alter ----------

const mean = (xs) => (xs.length ? xs.reduce((a, b) => a + b, 0) / xs.length : null);

/** Eingangswerte als Schnitt über `windowDays` Tage bis heute (nur Profil „auf diesem Gerät“). */
export function ageInputs(windowDays) {
  const days = APP.days();
  const end = today();
  const keys = Array.from({ length: windowDays }, (_, i) => S.addDays(end, -i));
  const vals = (f) => keys.map((k) => days[k]?.[f]).filter(fin);
  const sleep = vals('sleepMin');
  const steps = vals('steps');
  const rhr = vals('rhr');
  // Regularität: 14-Tage-Werte alle 14 Tage über den Zeitraum gemittelt.
  const regs = [];
  for (let o = 0; o + 14 <= windowDays; o += 14) {
    const r = S.regularity(sessionsOf, S.addDays(end, -o));
    if (r !== null) regs.push(r);
  }
  // Pulszonen aus Minutenwerten (Live, Apple, Google): Minuten pro Woche über Tage mit Pulsdaten.
  let z13 = 0;
  let z45 = 0;
  let hrDays = 0;
  for (const k of keys) {
    const list = APP.hrDay(k);
    // Nur Tage mit echtem Tagespuls zählen (≥ 6 h Werte zwischen 6 und 23 Uhr) – reine Nachtwerte
    // würden sonst „0 Minuten Training“ vortäuschen.
    if (list.filter((x) => {
      const h = new Date(x.t).getHours();
      return h >= 6 && h < 23;
    }).length < 360) continue;
    hrDays++;
    const z = H.zoneMinutes(list.map((x) => x.bpm), APP.restingHR(), APP.maxHR());
    z13 += z.z13;
    z45 += z.z45;
  }
  const first = keys.at(-1);
  const workouts = APP.workouts().filter((w) => w.date >= first && w.date <= end);
  const strength = workouts.filter((w) => H.isStrength(w.name) && fin(w.minutes));
  const vo2Days = keys.map((k) => days[k]?.vo2max).filter(fin);
  const tm = APP.treadmill().filter((t) => fin(t.vo2) && t.start >= Date.now() - windowDays * DAY);
  const fat = APP.body().filter((b) => fin(b.bodyFat)).sort((a, b) => (a.date < b.date ? -1 : 1)).at(-1);
  return {
    inputs: {
      regularity: mean(regs),
      sleepHours: sleep.length >= 3 ? mean(sleep) / 60 : null,
      zone13Minutes: hrDays >= 7 ? (z13 * 7) / hrDays : null,
      zone45Minutes: hrDays >= 7 ? (z45 * 7) / hrDays : null,
      strengthMinutes: workouts.length ? (strength.reduce((a, w) => a + w.minutes, 0) * 7) / windowDays : null,
      steps: steps.length >= 3 ? mean(steps) : null,
      vo2max: vo2Days.length ? vo2Days[0] : tm.length ? tm[0].vo2 : null,
      restingHR: rhr.length >= 3 ? mean(rhr) : null,
      leanPercent: fat ? 100 - fat.bodyFat : null,
    },
    info: { nights: sleep.length, hrDays, workouts: workouts.length },
  };
}

export function hendaAge() {
  const p = profile();
  const chrono = P.exactAge(p);
  if (chrono === null) return null;
  if (!p.isThisDevice) return { result: H.compute(chrono, p.sex, {}), pace: null, info: null, chrono };
  const six = ageInputs(182);
  const recent = ageInputs(30);
  return { result: H.compute(chrono, p.sex, six.inputs), pace: H.pace(chrono, p.sex, six.inputs, recent.inputs), info: six.info, chrono };
}

export function viewAlter() {
  const p = profile();
  const r = hendaAge();
  if (!r) return `<div class="title-row"><h1>Henda-Alter</h1></div>${APP.chips()}<section class="card small muted">Für ${esc(p.name)} fehlt Geburtsdatum oder Alter (unter „Profile …“ eintragen).</section>`;
  const res = r.result;
  const delta = res.deltaYears;
  const tone = delta <= -1 ? 'var(--green)' : delta >= 1 ? 'var(--red)' : 'var(--text)';
  return `<div class="title-row"><h1>Henda-Alter</h1></div>
  ${APP.chips()}
  <div class="stack">
    <section class="card stack center-card" style="gap:6px;text-align:center">
      <div class="tiny muted">${esc(p.name)} · Kalenderalter ${de(r.chrono, 1)}</div>
      <div><b class="num" style="font-size:64px;line-height:1">${de(res.displayAge, 1)}</b></div>
      <div class="small" style="color:${tone}">${delta >= 0 ? '+' : ''}${de(delta, 1)} Jahre ggü. Kalenderalter${res.rawAge < H.DISPLAY_FLOOR ? ' (Anzeige nie unter 18)' : ''}</div>
      ${r.pace !== null ? `<div class="small">Alterungstempo <b class="num">${de(r.pace, 2)}</b> Jahre pro Jahr <span class="tiny muted">(30-Tage-Werte, 1,0 = normal)</span></div>` : ''}
      <div class="tiny muted">${res.availableCount} von 9 Werten vorhanden${r.info ? ` · ${r.info.nights} Nächte, ${r.info.hrDays} Tage mit Tagespuls (für Pulszonen ≥ 7 nötig), ${r.info.workouts} Trainings in 6 Monaten` : ''}</div>
    </section>
    ${!p.isThisDevice ? notDevice('Die 9 Werte des Henda-Alters') : ''}
    <section class="card stack" style="gap:0">
      <h2 class="sec">Die 9 Werte (6-Monats-Schnitt)</h2>
      ${res.factors.map((f) => `<div style="padding:9px 0;border-top:1px solid var(--stroke)">
        <div class="between"><b class="small">${esc(f.label)}</b><span class="num small" style="color:${!f.available ? 'var(--muted)' : f.years < -0.05 ? 'var(--green)' : f.years > 0.05 ? 'var(--red)' : 'var(--muted)'}">${f.available ? `${f.years >= 0 ? '+' : ''}${de(f.years, 1)} J.` : 'fehlt'}</span></div>
        <div class="between tiny muted"><span>${esc(f.valueText)}</span><span>Ziel ${esc(f.targetText)}</span></div>
        ${f.available && f.years > 0.05 ? `<div class="tiny" style="margin-top:3px">${esc(f.tip)}</div>` : ''}
      </div>`).join('')}
    </section>
    <div class="tiny muted">Henda-Alter (Schätzung) = Kalenderalter + Σ Gewicht · 10 · ln(relatives Risiko) nach dem Gompertz-Gesetz. Effektgrößen aus großen Kohortenstudien (z. B. Schritte nach Paluch 2022: −12 % je 1.000 unter der Schwelle statt der zu hohen −23 % aus der Vorlage), 9 Gewichte an nur 4 Kalibrierpunkten geschätzt – das ist unterbestimmt. Fehlende Werte zählen neutral. Kein Medizinprodukt, keine Diagnose. Gleiche Formel wie in der iPhone-App.</div>
  </div>`;
}

// ---------- Schlaf-Detail ----------

function nightsAvailable() {
  const days = APP.days();
  const google = APP.google();
  const keys = new Set([...Object.keys(days), ...Object.keys(google)]);
  return [...keys].filter((k) => sessionsOf(k).length).sort().reverse();
}

const LEVEL = { awake: 0, rem: 1, light: 2, asleep: 2, deep: 3, unknown: 2 };

export function viewSchlafDetail() {
  if (!isDevice()) return `<div class="title-row"><h1>Schlaf im Detail</h1></div>${APP.chips()}${notDevice('Schlafdetails')}`;
  const nights = nightsAvailable();
  if (!nights.length) {
    return `<div class="title-row"><h1>Schlaf im Detail</h1></div>${APP.chips()}<section class="card small muted">Noch keine Schlafdaten. Phasen (Wach/REM/Leicht/Tief) liefert der Apple-Health-Kurzbefehl; Google Health und WHOOP-Import liefern nur Beginn, Ende und Dauer.</section>`;
  }
  const key = nights.includes(UI.night) ? UI.night : nights[0];
  const all = sessionsOf(key);
  const { main, naps } = S.classify(all);
  const sess = main || all[0];
  const d = S.detail(sess, APP.hrBetween(sess.start - 30 * 60000, sess.end + 30 * 60000), !main);
  const c7 = S.comparison(7, key, sessionsOf, (s) => APP.hrBetween(s.start, s.end));
  const c30 = S.comparison(30, key, sessionsOf, (s) => APP.hrBetween(s.start, s.end));
  const x = [sess.start, sess.end];
  const stageAt = (t) => d.hypnogram.find((s) => t >= s.start && t < s.end)?.stage;
  const hrPts = d.heartRate.map((h) => ({ x: h.t, y: h.bpm }));
  const ticks = (a, b) => {
    const out = [];
    const step = b - a > 6 * 3600000 ? 2 * 3600000 : b - a > 2 * 3600000 ? 3600000 : 30 * 60000;
    for (let t = Math.ceil(a / step) * step; t <= b; t += step) out.push({ x: t, label: clock(t) });
    return out;
  };
  const read = (t) => {
    const st = stageAt(t);
    const hr = hrPts.length ? CH.nearest(hrPts, t) : null;
    return `<b>${clock(t)}</b>${st ? ` · <span style="color:${S.STAGE_COLOR[st]}">${S.STAGE_LABEL[st]}</span>` : ''}${hr && Math.abs(hr.x - t) < 5 * 60000 ? ` · <b>${Math.round(hr.y)}</b> bpm` : ''}`;
  };
  const hyp = CH.render({
    id: `hyp-${key}`, group: `night-${key}`, label: 'Hypnogramm', height: 150, x, zoom: true, minSpan: 20 * 60000,
    levels: ['Wach', 'REM', 'Leicht', 'Tief'],
    steps: d.hypnogram.map((s) => ({ x0: s.start, x1: s.end, level: LEVEL[s.stage] ?? 2, color: S.STAGE_COLOR[s.stage] })),
    xTicks: ticks, readout: read, hint: d.hasStages ? 'Antippen/ziehen: Uhrzeit, Phase, Puls · zwei Finger oder + / − zum Zoomen' : 'Ohne Phasen (Quelle liefert nur Beginn/Ende)',
  });
  const hrChart = hrPts.length
    ? CH.render({ id: `hr-${key}`, group: `night-${key}`, label: 'Puls der Nacht', height: 130, x, zoom: true, minSpan: 20 * 60000, lines: [{ pts: hrPts, color: '#ef5350', width: 1.6, gap: 10 * 60000, maxSnap: 5 * 60000 }], xTicks: ticks, readout: read })
    : '<div class="tiny muted">Kein Puls aus dieser Nacht gespeichert (Apple-Puls nur 14 Tage, Live-Puls nur, wenn die Seite nachts offen war).</div>';
  const cmp = (label, v, c, fmt) => `<div class="between small" style="padding:6px 0;border-top:1px solid var(--stroke)"><span>${label}</span><span class="num">${fmt(v)}${c7 && c ? ` <span class="tiny muted">· 7 T. ${fmt(c[0])} · 30 T. ${c30 ? fmt(c[1]) : '–'}</span>` : ''}</span></div>`;
  const pct = (v) => (fin(v) ? `${de(v * 100, 0)} %` : '–');
  const share = (st) => [c7?.[`${st}Share`] ?? null, c30?.[`${st}Share`] ?? null];
  const idx = nights.indexOf(key);
  return `<div class="title-row"><h1>Schlaf im Detail</h1></div>
  <div class="stack">
    <section class="card stack" style="gap:8px">
      <div class="between">
        <button class="btn" style="min-height:36px" data-act="night" data-key="${esc(nights[idx + 1] || '')}" ${nights[idx + 1] ? '' : 'disabled'} aria-label="Nacht davor">◀</button>
        <div style="text-align:center"><b>Nacht zum ${dateDE(key)}</b><div class="tiny muted">${clock(sess.start)}–${clock(sess.end)} · ${esc(sess.source)}${!main ? ' · Nickerchen' : ''}</div></div>
        <button class="btn" style="min-height:36px" data-act="night" data-key="${esc(nights[idx - 1] || '')}" ${idx > 0 ? '' : 'disabled'} aria-label="Nacht danach">▶</button>
      </div>
      ${hyp}
      ${hrChart}
      <div class="row tiny" style="gap:10px;flex-wrap:wrap">${['awake', 'rem', 'light', 'deep'].map((s) => `<span><span class="sync-dot" style="background:${S.STAGE_COLOR[s]}"></span> ${S.STAGE_LABEL[s]}</span>`).join('')}</div>
    </section>
    <section class="card stack" style="gap:0">
      <h2 class="sec">Kennzahlen${c7 ? ` <span class="tiny muted" style="text-transform:none;letter-spacing:0">(Vergleich Ø 7 / 30 Tage davor)</span>` : ''}</h2>
      ${cmp('Schlafzeit', d.asleepMinutes, c7 ? [c7.asleepMinutes, c30?.asleepMinutes] : null, (v) => `${hm(v)} h`)}
      ${cmp('Zeit im Bett', d.inBedMinutes, null, (v) => `${hm(v)} h`)}
      ${cmp('Effizienz', d.efficiency, c7 ? [c7.efficiency, c30?.efficiency] : null, (v) => (fin(v) ? `${de(v, 0)} %` : '–'))}
      ${cmp('Einschlafdauer', d.latencyMinutes, c7 ? [c7.latencyMinutes, c30?.latencyMinutes] : null, (v) => (fin(v) ? `${de(v, 0)} min` : '–'))}
      ${cmp('Aufwachen (≥ 3 min)', d.hasStages ? d.wakeEvents.length : null, c7 ? [c7.wakeEvents, c30?.wakeEvents] : null, (v) => (fin(v) ? de(v, v % 1 ? 1 : 0) : '–'))}
      ${cmp('Wach nach Einschlafen', d.wasoMinutes, null, (v) => (fin(v) ? `${de(v, 0)} min` : '–'))}
      ${d.hasStages ? ['deep', 'rem', 'light'].map((st) => cmp(`Anteil ${S.STAGE_LABEL[st]}`, d.stageShares[st], share(st), pct)).join('') : ''}
      ${cmp('Puls Ø / tiefster (5 min)', d.avgHR, c7 ? [c7.avgHR, c30?.avgHR] : null, (v) => (fin(v) ? `${de(v, 0)}${fin(d.minHR) && v === d.avgHR ? ` / ${de(d.minHR, 0)}` : ''} bpm` : '–'))}
    </section>
    ${d.wakeEvents.length ? `<section class="card stack" style="gap:4px"><h2 class="sec" style="margin:0">Aufwachen</h2>${d.wakeEvents.map((w) => `<div class="between small"><span>${clock(w.start)}–${clock(w.end)}</span><span class="num">${de(w.minutes, 0)} min</span></div>`).join('')}</section>` : ''}
    ${naps.length ? `<section class="card stack" style="gap:4px"><h2 class="sec" style="margin:0">Nickerchen</h2>${naps.map((n) => `<div class="between small"><span>${clock(n.start)}–${clock(n.end)}</span><span class="num">${hm(n.minutesAsleep)} h</span></div>`).join('')}<div class="tiny muted">Regel wie in der App: unter 1 h immer Nickerchen; ab 1 h Hauptschlaf, wenn die Mitte zwischen 20 und 10 Uhr liegt.</div></section>` : ''}
    <div class="tiny muted">Uhren schätzen Schlafphasen nur grob (Abweichung zum Schlaflabor oft 20–30 %). Kein Medizinprodukt.</div>
  </div>`;
}

// ---------- Schlafplaner ----------

export function planner() {
  const s = APP.settings();
  const p = profile();
  const age = P.age(p) ?? (Number(s.age) || 30);
  const goal = parseFloat(String(s.sleepGoalH || '').replace(',', '.'));
  const base = fin(goal) && goal > 3 ? goal * 60 : age < 18 ? 540 : age < 65 ? 480 : 450;
  const end = today();
  const days = APP.days();
  const last7 = Array.from({ length: 7 }, (_, i) => days[S.addDays(end, -i)]?.sleepMin).filter(fin);
  const debt = last7.length >= 3 ? Math.max(0, last7.reduce((a, m) => a + (base - m), 0)) : 0;
  const mains = [];
  for (let i = 14; i >= 0; i--) {
    const m = S.classify(sessionsOf(S.addDays(end, -i))).main;
    if (m) mains.push(m);
  }
  const naps = S.classify(sessionsOf(end)).naps.reduce((a, n) => a + n.minutesAsleep, 0);
  const fixed = /^(\d{1,2}):(\d{2})$/.exec(s.sleepWakeFixed || '');
  return S.plan({
    baseNeedMinutes: base, debtMinutes: debt, strainToday: APP.strainToday() ?? 0, napMinutesToday: naps, recentMainSleeps: mains,
    fixedWakeMinutes: fixed ? Number(fixed[1]) * 60 + Number(fixed[2]) : null, regularity: S.regularity(sessionsOf, end),
  });
}

export function viewSchlafplan() {
  if (!isDevice()) return `<div class="title-row"><h1>Schlafplaner</h1></div>${APP.chips()}${notDevice('Der Schlafplaner und seine Werte')}`;
  const pl = planner();
  const s = APP.settings();
  const part = (label, v, sign = '+') => (v ? `<div class="between small"><span>${label}</span><span class="num">${sign}${de(v, 0)} min</span></div>` : '');
  return `<div class="title-row"><h1>Schlafplaner</h1></div>
  <div class="stack">
    <section class="card stack" style="gap:8px">
      <h2 class="sec" style="margin:0">Heute Nacht</h2>
      <div class="between"><span class="small">Schlafbedarf</span><b class="num" style="font-size:30px">${hm(pl.needMinutes)} h</b></div>
      ${pl.bedWindow ? `<div class="between"><span class="small">Ins Bett</span><b class="num" style="font-size:22px">${S.clock(pl.bedWindow[0])}–${S.clock(pl.bedWindow[1])}</b></div>` : '<div class="small muted">Für eine Zubettgeh-Zeit braucht es mindestens 3 Nächte mit Aufwachzeit oder eine feste Weckzeit.</div>'}
      ${pl.wakeWindow ? `<div class="between"><span class="small">Aufstehen${pl.wakeIsFixed ? ' (Wecker)' : ' (gewohnt)'}</span><b class="num" style="font-size:22px">${S.clock(pl.wakeWindow[0])}–${S.clock(pl.wakeWindow[1])}</b></div>` : ''}
      <div class="stack" style="gap:2px;margin-top:4px">
        <div class="between small"><span>Grundbedarf</span><span class="num">${de(pl.baseMinutes, 0)} min</span></div>
        ${part(`30 % der Schlafschuld (${de(pl.debtMinutes, 0)} min, 7 Nächte)`, pl.debtAddMinutes)}
        ${part('Belastung heute', pl.strainAddMinutes)}
        ${part('Nickerchen heute', pl.napCreditMinutes, '−')}
        <div class="between small"><span>Einschlafdauer${pl.nightsUsed >= 3 ? ' (Median)' : ' (Annahme)'}</span><span class="num">${de(pl.latencyMinutes, 0)} min</span></div>
      </div>
      <label class="field">Feste Weckzeit (leer = gewohnte Zeit)<input type="time" data-set="sleepWakeFixed" value="${esc(s.sleepWakeFixed || '')}"></label>
    </section>
    <section class="card stack" style="gap:6px">
      <h2 class="sec" style="margin:0">Regelmäßigkeit (14 Tage)</h2>
      ${fin(pl.regularity) ? `<div class="between"><b class="num" style="font-size:26px">${de(pl.regularity, 0)} %</b><span class="small">${S.regularityLabel(pl.regularity)}</span></div>` : '<div class="small muted">Braucht mindestens 3 aufeinanderfolgende Tagespaare mit Schlafdaten.</div>'}
      ${fin(pl.bedSpreadMinutes) ? `<div class="tiny muted">Streuung Zubettgehen ±${de(pl.bedSpreadMinutes, 0)} min, Aufstehen ±${de(pl.wakeSpreadMinutes, 0)} min (${pl.nightsUsed} Nächte).</div>` : ''}
      <div class="tiny muted">Näherung an den Sleep Regularity Index über die Überlappung der Schlafzeiten aufeinanderfolgender Tage (15-min-Raster). Ab 70 % zählt es für das Henda-Alter als regelmäßig.</div>
    </section>
    <section class="card stack" style="gap:8px">
      <h2 class="sec" style="margin:0">Erinnerung</h2>
      <div class="small muted">Eine Webseite kann auf dem iPhone keine Erinnerung im Hintergrund schicken. Stattdessen: Termin für den Kalender, täglich 30 min vor dem Zubettgeh-Fenster.</div>
      <button class="btn" data-act="sleep-ics" ${pl.bedWindow ? '' : 'disabled'}>Kalender-Erinnerung (.ics)</button>
    </section>
    <div class="tiny muted">Bedarf = Grundbedarf + 30 % der Schlafschuld + bis 45 min bei hoher Belastung − Nickerchen (höchstens 90 min). Gleiche Regeln wie in der iPhone-App; Faustregeln, keine Messung.</div>
  </div>`;
}

function icsFor(bedMinutes) {
  const m = ((Math.round(bedMinutes - 30 - 15) % 1440) + 1440) % 1440;
  const d = new Date();
  const pad = (n) => String(n).padStart(2, '0');
  const dt = `${d.getFullYear()}${pad(d.getMonth() + 1)}${pad(d.getDate())}T${pad(Math.floor(m / 60))}${pad(m % 60)}00`;
  return ['BEGIN:VCALENDAR', 'VERSION:2.0', 'PRODID:-//Henda//Schlafplaner//DE', 'BEGIN:VEVENT', `UID:henda-schlaf-${Date.now()}@henda`, `DTSTAMP:${new Date().toISOString().replace(/[-:]/g, '').replace(/\.\d{3}/, '')}`, `DTSTART:${dt}`, 'DURATION:PT15M', 'RRULE:FREQ=DAILY', 'SUMMARY:Henda: bald ins Bett', 'DESCRIPTION:In 30 Minuten beginnt dein Zubettgeh-Fenster (Henda-Schlafplaner).', 'BEGIN:VALARM', 'TRIGGER:PT0M', 'ACTION:DISPLAY', 'DESCRIPTION:Bald ins Bett', 'END:VALARM', 'END:VEVENT', 'END:VCALENDAR'].join('\r\n');
}

// ---------- Essensplan ----------

export function mealContext() {
  const p = profile();
  // Regeln rechnen in Katalog-Einheiten (z. B. Vitamin D in nmol/l → ng/ml), wie die App.
  const labs = L.latestCanonical(P.labsOf(ls(), p.id));
  const findings = APP.dnaFindings(p.id);
  const s = APP.settings();
  const body = P.bodyOf(ls(), p.id);
  const weights = body.filter((b) => fin(b.weight));
  const bp = [...body].reverse().find((b) => fin(b.systolic));
  return {
    profile: p, labs, genes: findings.length ? M.genesFrom(findings) : undefined,
    weightKg: weights.length ? weights.at(-1).weight : p.weightKg, heightCm: p.heightCm, age: P.age(p) ?? undefined,
    pal: Number(s.pal) || 1.55, strainToday: p.isThisDevice ? APP.strainToday() : null, systolic: bp ? bp.systolic : null,
  };
}

export function viewEssen() {
  const p = profile();
  const ctx = mealContext();
  const plan = M.plan(ctx, today());
  return `<div class="title-row"><h1>Essensplan</h1></div>
  ${APP.chips()}
  <div class="stack">
    <section class="card stack" style="gap:6px">
      <div class="between"><h2 class="sec" style="margin:0">Heute für ${esc(p.name)}</h2><span class="num small">${de(plan.totalKcal, 0)} / ${de(plan.targetKcal, 0)} kcal</span></div>
      <div class="tiny muted">${esc(plan.kcalNote)}. ${plan.excludedCount} von ${M.RECIPES.length} Gerichten ausgeschlossen (Ernährungsform, Allergene, Abneigungen${plan.focus.some((f) => f.kind === 'uricAcid') ? ', purinreich' : ''}).</div>
    </section>
    ${plan.focus.length ? `<section class="card stack" style="gap:8px"><h2 class="sec" style="margin:0">Schwerpunkte</h2>${plan.focus.map((f) => `<div><b class="small">${esc(f.because)}</b><div class="small">${esc(f.action)}</div>${f.doctorHint ? `<div class="small" style="color:var(--yellow)">⚠ ${esc(f.doctorHint)}</div>` : ''}</div>`).join('')}</section>` : `<section class="card small muted">Keine besonderen Schwerpunkte erkannt (keine auffälligen Laborwerte, Ziele oder Gen-Hinweise) – der Plan ist allgemein ausgewogen.</section>`}
    ${plan.meals.map((m) => `<section class="card stack" style="gap:4px">
      <div class="between"><span class="tiny muted">${M.SLOT_LABEL[m.slot]}</span><span class="tiny muted num">${de(m.kcal, 0)} kcal${m.portion !== 1 ? ` · ${de(m.portion, 2)}× Portion` : ''}</span></div>
      <b>${esc(m.recipe.name)}</b>
      <div class="tiny muted num">${de(m.protein, 0)} g Eiweiß · ${de(m.carbs, 0)} g KH · ${de(m.fat, 0)} g Fett · ${de(m.fiber, 0)} g Ballaststoffe · ${m.recipe.minutes} min</div>
      ${m.reasons.map((r) => `<div class="why">→ ${esc(r)}</div>`).join('')}
      <details><summary class="tiny muted">Zutaten (1 Portion)</summary><div class="small" style="margin-top:4px">${m.recipe.ingredients.map(esc).join(' · ')}</div></details>
    </section>`).join('')}
    <section class="card stack" style="gap:6px">
      <button class="btn" data-act="meal-ai" ${APP.settings().geminiKey ? '' : 'disabled'}>Mit KI abwandeln</button>
      <div class="tiny muted">${APP.settings().geminiKey ? 'Schickt Schwerpunkte, Begründungen (mit den genannten Laborwerten), Allergien, Vorlieben und Medikamente an Gemini.' : 'Dafür unter „Mehr → Coach“ einen Gemini-Schlüssel eintragen.'}</div>
    </section>
    <div class="tiny muted">Feste, geprüfte Rezeptliste (${M.RECIPES.length} Gerichte, gleiche wie in der iPhone-App), täglich rotierend. Nährwerte sind Schätzungen. Regeln vereinfacht nach DGE, ESC/EAS, ADA und EULAR – keine Diät-Therapie; bei Diabetes, Nierenschwäche oder Gicht mit Arzt oder Ernährungsberatung abstimmen.</div>
  </div>`;
}

// ---------- KI fragen ----------

function kiStore() {
  try {
    return JSON.parse(localStorage.getItem('vc.ki') || '{}') || {};
  } catch {
    return {};
  }
}
function kiSave(all) {
  try {
    localStorage.setItem('vc.ki', JSON.stringify(all));
    window.dispatchEvent(new CustomEvent('vc-changed', { detail: 'ki' }));
  } catch {
    // Speicher voll
  }
}

export function kiInput() {
  const p = profile();
  const extra = [];
  let sleep = null;
  let age = null;
  if (p.isThisDevice) {
    const days = APP.days();
    const keys = Array.from({ length: 30 }, (_, i) => S.addDays(today(), -i));
    const sl = keys.map((k) => days[k]?.sleepMin).filter(fin);
    const rhr = keys.map((k) => days[k]?.rhr).filter(fin);
    const steps = keys.map((k) => days[k]?.steps).filter(fin);
    if (sl.length) sleep = `Ø ${hm(mean(sl))} h Schlaf in ${sl.length} der letzten 30 Nächte`;
    const reg = S.regularity(sessionsOf, today());
    if (fin(reg)) sleep = `${sleep ? `${sleep}; ` : ''}Regelmäßigkeit ${de(reg, 0)} %`;
    if (rhr.length) extra.push(`Ruhepuls Ø ${de(mean(rhr), 0)} bpm (30 Tage)`);
    if (steps.length) extra.push(`Schritte Ø ${de(mean(steps), 0)} pro Tag (30 Tage)`);
  }
  const ha = hendaAge();
  if (ha && ha.result.availableCount) age = `Henda-Alter ${de(ha.result.displayAge, 1)} bei Kalenderalter ${de(ha.chrono, 1)}${ha.pace !== null ? `, Tempo ${de(ha.pace, 2)}` : ''} (${ha.result.availableCount}/9 Werte)`;
  const body = P.bodyOf(ls(), p.id);
  return { profile: p, labs: P.labsOf(ls(), p.id), dna: APP.dnaFindings(p.id), body, sleep, age, extra, today: today() };
}

export function viewKI() {
  const p = profile();
  const s = APP.settings();
  const msgs = kiStore()[p.id] || [];
  const input = kiInput();
  const secs = K.sections(input);
  return `<div class="title-row"><h1>KI fragen</h1></div>
  ${APP.chips()}
  <div class="stack">
    <section class="card stack" style="gap:6px">
      ${!s.geminiKey ? '<div class="small" style="color:var(--yellow)">Kein Gemini-Schlüssel – unter „Mehr → Coach“ eintragen (kostenlos).</div>' : ''}
      ${p.aiSharing
        ? `<div class="small">Mit jeder Frage geht das Profil von <b>${esc(p.name)}</b> an Google (Gemini) – du hast das unter „Profile“ erlaubt.</div>`
        : `<div class="small" style="color:var(--yellow)">Für ${esc(p.name)} ist das Senden des Profils aus – die KI bekommt nur deine Frage.</div><button class="btn" data-act="ki-share">Profil von ${esc(p.name)} mitschicken erlauben</button>`}
      <details><summary class="tiny muted">Was wird gesendet? (${secs.length} Abschnitte)</summary><div class="stack" style="gap:8px;margin-top:8px">${secs.map((x) => `<div><b class="tiny">${esc(x.title)}</b><pre class="tiny" style="white-space:pre-wrap;margin:2px 0 0;font:11px/1.4 ui-monospace,monospace;color:var(--muted)">${esc(x.text)}</pre></div>`).join('')}</div></details>
    </section>
    <div class="stack" id="ki-chat" style="gap:8px">${msgs.map((m) => `<div class="card small" style="white-space:pre-wrap;${m.role === 'user' ? 'background:var(--card2);margin-left:28px' : 'margin-right:12px'}">${esc(m.text)}</div>`).join('')}
      ${UI.ki.busy ? '<div class="small muted">Gemini antwortet …</div>' : ''}
      ${UI.ki.error ? `<div class="small" style="color:var(--red)">${esc(UI.ki.error)}</div>` : ''}</div>
    <form class="stack" data-form="ki" style="gap:8px">
      <textarea id="ki-input" rows="3" placeholder="z. B. Wie hat sich der Zucker von ${esc(p.name)} in den letzten Jahren entwickelt?" style="width:100%;background:var(--card2);color:inherit;border:1px solid var(--stroke);border-radius:12px;padding:10px">${esc(UI.ki.draft)}</textarea>
      <div class="grid2"><button class="btn primary" type="submit" ${s.geminiKey && !UI.ki.busy ? '' : 'disabled'}>Fragen</button><button class="btn" type="button" data-act="ki-clear" ${msgs.length ? '' : 'disabled'}>Verlauf löschen</button></div>
    </form>
    <div class="tiny muted">Gemini kann sich irren. Keine Diagnose, keine Medikamentenänderungen – das steht auch in der Anweisung an die KI. Laut Google-Bedingungen nicht für medizinische Beratung. Der Verlauf liegt je Profil auf dem Gerät (und im Sync).</div>
  </div>`;
}

export async function askKI(question) {
  const q = String(question || '').trim();
  if (!q || UI.ki.busy) return;
  const p = profile();
  const s = APP.settings();
  const all = kiStore();
  const msgs = all[p.id] || [];
  msgs.push({ role: 'user', text: q, t: Date.now() });
  all[p.id] = msgs.slice(-60);
  kiSave(all);
  UI.ki = { busy: true, error: '', draft: '' };
  APP.render();
  try {
    const system = p.aiSharing ? K.systemPrompt(kiInput()) : K.systemPromptWithoutData(today());
    const answer = await askGeminiWith(s.geminiKey, s.geminiModel || APP.defaultModel, msgs.slice(-12), system);
    msgs.push({ role: 'assistant', text: answer, t: Date.now() });
  } catch (e) {
    UI.ki.error = e.message;
  }
  all[p.id] = msgs.slice(-60);
  kiSave(all);
  UI.ki.busy = false;
  APP.render();
}

// ---------- Aktionen ----------

export const actions = {
  night: (el) => {
    if (el.dataset.key) UI.night = el.dataset.key;
  },
  'sleep-ics': () => {
    const pl = planner();
    if (!pl.bedWindow) return;
    const blob = new Blob([icsFor(pl.bedMinutes)], { type: 'text/calendar' });
    const a = document.createElement('a');
    a.href = URL.createObjectURL(blob);
    a.download = 'henda-schlaf-erinnerung.ics';
    a.click();
    setTimeout(() => URL.revokeObjectURL(a.href), 2000);
  },
  'meal-ai': () => {
    const p = profile();
    if (!p.aiSharing && !confirm(`Der Essensplan nennt Laborwerte von ${p.name}. Diese Angaben an Google (Gemini) schicken?`)) return;
    UI.ki.draft = M.aiPrompt(M.plan(mealContext(), today()), p);
    APP.go('ki');
  },
  'ki-share': () => {
    const p = profile();
    P.saveProfile(ls(), { ...p, aiSharing: true });
  },
  'ki-clear': () => {
    if (!confirm('KI-Verlauf dieses Profils löschen?')) return;
    const all = kiStore();
    delete all[profile().id];
    kiSave(all);
    UI.ki.error = '';
  },
};

export function onInput(el) {
  if (el.id === 'ki-input') UI.ki.draft = el.value;
}

export const PARENTS = { alter: 'koerper', schlafdetail: 'koerper', schlafplan: 'koerper', essen: 'koerper', ki: 'koerper' };
