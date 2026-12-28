// Ansicht „Körper“: Importe, Empfehlungen, Frühwarnung, Schlafrhythmus, Belastung,
// Gewohnheits-Check, Blutwerte, Körperwerte und Gen-Profil. Alles bleibt auf dem Gerät.

import * as store from './store.js';
import * as P from './profiles.js';
import * as H from './health.js';
import * as I from './insights.js';
import { defaultMaxHR, dayKey } from './core.js';
import { listZip } from './unzip.js';

const esc = (s) => String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]);
const today = () => {
  const d = new Date();
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
};
const fmt = (v, d = 0) => (Number.isFinite(v) ? v.toLocaleString('de-DE', { maximumFractionDigits: d, minimumFractionDigits: d }) : '–');
const dateDE = (k) => (k ? `${k.slice(8, 10)}.${k.slice(5, 7)}.${k.slice(0, 4)}` : '');

const UI = { log: [], busy: false, open: {} };

const BADGE = {
  Befund: 'background:rgba(47,214,115,.14);color:var(--green)',
  Gene: 'background:rgba(155,140,255,.16);color:#b9adff',
  Vermutung: 'background:rgba(138,151,165,.18);color:var(--muted)',
};
const PRIO = { 1: '#EF5350', 2: '#F5C542', 3: '#4A9DFF' };
const FLAG = { gut: 'var(--green)', neutral: 'var(--muted)', achtung: '#F5C542', unbekannt: 'var(--muted)', hoch: '#EF5350', niedrig: '#F5C542', grenzwertig: '#F5C542', ok: 'var(--green)' };
const badge = (t, style) => `<span class="pill" style="${style};font-size:10px;padding:2px 8px">${esc(t)}</span>`;

export function context(settings) {
  const profile = P.active(localStorage);
  const isDevice = profile.isThisDevice;
  const data = isDevice ? store.health.data() : { days: {}, workouts: [], journal: [] };
  const dna = P.dnaOf(localStorage, profile.id);
  const labEntries = P.labsOf(localStorage, profile.id);
  const body = P.bodyOf(localStorage, profile.id);
  const labs = H.latestLabs(labEntries);
  const days = isDevice ? I.mergeDays(data.days, store.google.days(), I.mergeDays(P.dayValuesOf(localStorage, profile.id), {}, store.apple.days())) : P.dayValuesOf(localStorage, profile.id);
  const scopedSettings = isDevice ? settings : { ...settings, age: P.age(profile), sex: profile.sex, heightCm: profile.heightCm, weightKg: profile.weightKg, restingHR: null, maxHR: null, pal: 1.55 };
  return { data, dna, labEntries, labs, body, days, settings: scopedSettings, profile, isDevice };
}

// ---------- Abschnitte ----------

function cardImport(ctx) {
  const n = Object.keys(ctx.data.days).length;
  return `<section class="card stack" style="gap:10px">
    <h2 class="sec" style="margin:0">Daten importieren</h2>
    <div class="small muted">WHOOP-Export (ZIP oder die CSV-Dateien) und DNA-Rohdaten (AncestryDNA, 23andMe, MyHeritage – ZIP oder TXT/CSV). Alles wird <b>nur auf diesem Gerät</b> ausgewertet und gespeichert; von der DNA nur die ${H.DNA_PANEL.length} ausgewerteten Stellen.</div>
    <label class="btn primary block" style="position:relative">${UI.busy ? 'Lese Dateien …' : 'Dateien wählen'}<input type="file" multiple accept=".zip,.csv,.txt,text/csv,text/plain,application/zip" data-import="health" style="position:absolute;inset:0;opacity:0" ${UI.busy ? 'disabled' : ''}></label>
    <div class="tiny muted">Gespeichert: ${n} Nächte · ${ctx.data.workouts.length} Trainings · ${ctx.data.journal.length} Logbuch-Antworten · DNA: ${ctx.dna ? `${esc(ctx.dna.format)}, ${Object.keys(ctx.dna.genotypes).length} Stellen` : 'keine'}.</div>
    ${UI.log.length ? `<div class="small">${UI.log.map((l) => `<div style="margin:3px 0;color:${l.ok ? 'var(--text)' : '#ff9c99'}">${esc(l.text)}</div>`).join('')}</div>` : ''}
  </section>`;
}

function cardRecs(ctx) {
  const recs = H.recommendations({ labs: ctx.labs, dna: ctx.dna, body: ctx.body, days: ctx.days, workouts: ctx.data.workouts, journal: ctx.data.journal, settings: ctx.settings, today: today() });
  if (!recs.length) {
    return `<section class="card"><h2 class="sec">Deine Empfehlungen</h2><div class="small muted">Noch keine. Importiere WHOOP- oder DNA-Daten, trag Blutwerte oder dein Gewicht ein – dann erscheinen hier priorisierte Hinweise.</div></section>`;
  }
  return `<section class="card stack" style="gap:6px">
    <h2 class="sec" style="margin:0">Deine Empfehlungen</h2>
    <div class="tiny muted">Sortiert nach Nutzen. <b>Befund</b> = gemessen · <b>Gene</b> = Veranlagung (macht etwas wahrscheinlicher, nicht sicher) · <b>Vermutung</b> = plausibel, nicht belegt. Keine Diagnose.</div>
    ${recs.map((r) => `<div style="border-left:3px solid ${PRIO[r.prio]};padding:6px 0 6px 10px;margin-top:6px">
      <div class="row" style="gap:6px;flex-wrap:wrap"><b style="font-size:14px">${esc(r.title)}</b></div>
      <div class="row" style="gap:6px;margin:4px 0">${badge(r.kind, BADGE[r.kind])}${badge(`Evidenz ${r.evidence}`, BADGE.Vermutung)}</div>
      <div class="small">${esc(r.text)}</div></div>`).join('')}
  </section>`;
}

function cardWarning(ctx) {
  const w = H.earlyWarning(ctx.days);
  const head = { warnung: ['Warnung', 'live'], achtung: ['Achtung', 'warn'], ok: ['Unauffällig', 'ok'], 'zu-wenig-daten': ['Zu wenig Daten', 'warn'] }[w.status];
  const last = w.nights.at(-1);
  return `<section class="card stack" style="gap:8px">
    <div class="between"><h2 class="sec" style="margin:0">Infekt- & Überlastungs-Frühwarnung</h2><span class="pill ${head[1]}">${head[0]}</span></div>
    ${w.status === 'zu-wenig-daten'
      ? `<div class="small muted">Braucht mindestens ${w.needed} Nächte mit Ruhepuls/HRV (WHOOP-Import oder Google). Verglichen wird jede Nacht mit deinem eigenen Schnitt der 28 Nächte davor.</div>`
      : `<div class="small">${w.status === 'warnung' ? 'Zwei Nächte in Folge mit mehreren auffälligen Werten. Das passt oft zu einem beginnenden Infekt oder Übertraining: heute locker, viel schlafen, trinken.' : w.status === 'achtung' ? 'Letzte Nacht mehrere auffällige Werte. Beobachten, heute eher locker.' : 'Keine Nacht mit mehreren auffälligen Werten.'}</div>
        ${last ? `<div class="tiny muted">Letzte Nacht (${dateDE(last.key)}): ${last.signals.length ? last.signals.map((s) => `${esc(s.label)} ${s.delta > 0 ? '+' : ''}${fmt(s.delta, s.key === 'rhr' ? 0 : 1)} ${esc(s.unit)} (Schnitt ${fmt(s.baseline, 1)})`).join(' · ') : 'alles im eigenen Normalbereich'}.</div>` : ''}
        <div class="tiny muted">Signale: Ruhepuls hoch, HRV runter, Atemfrequenz hoch, Hauttemperatur hoch – je gegen deinen 28-Nächte-Median. Hinweis, keine Diagnose.</div>`}
  </section>`;
}

function cardSleep(ctx) {
  const r = H.sleepRhythm(ctx.days);
  if (!r) return '';
  return `<section class="card stack" style="gap:8px">
    <h2 class="sec" style="margin:0">Schlafrhythmus (${r.nights} Nächte)</h2>
    <div class="grid3">
      <div class="stat"><div class="v num">${H.clockFromMinutes(r.onsetMedian)}</div><div class="l">Einschlafen (Median)</div></div>
      <div class="stat"><div class="v num">${Number.isFinite(r.wakeMedian) ? H.clockFromMinutes(r.wakeMedian) : '–'}</div><div class="l">Aufwachen</div></div>
      <div class="stat"><div class="v num">±${fmt(r.onsetSd / 60, 1)} h</div><div class="l">Schwankung</div></div>
    </div>
    ${Number.isFinite(r.consistency) ? `<div class="small">WHOOP-Schlafbeständigkeit: <b>${fmt(r.consistency)} %</b>${r.consistency < 70 ? ' – unregelmäßig. Feste Aufstehzeit ist der stärkste Hebel.' : ''}</div>` : ''}
    ${Number.isFinite(r.socialJetlag) && Math.abs(r.socialJetlag) >= 30 ? `<div class="small">Wochenend-Verschiebung („sozialer Jetlag“): ${fmt(r.socialJetlag / 60, 1)} h.</div>` : ''}
    ${r.onsetMedian > 90 ? '<div class="small">Dein Einschlafen liegt sehr spät. Jeden Tag 15–30 min früher, morgens Tageslicht, hartes Training ≥3 h vor dem Schlafen.</div>' : ''}
  </section>`;
}

function cardLoad(ctx) {
  const l = H.trainingLoad(ctx.data.workouts, today());
  if (!l) return '';
  const label = { 'zu-wenig-daten': 'Noch zu wenig Daten (braucht 3–4 Wochen)', wenig: 'Weniger als sonst', gut: 'Im grünen Bereich', erhoeht: 'Erhöht', hoch: 'Zu schnell gesteigert' }[l.verdict];
  return `<section class="card stack" style="gap:8px">
    <h2 class="sec" style="margin:0">Belastungssteuerung (ACWR)</h2>
    <div class="grid3">
      <div class="stat"><div class="v num">${fmt(l.acute)}</div><div class="l">7 Tage</div></div>
      <div class="stat"><div class="v num">${fmt(l.chronic)}</div><div class="l">Ø Woche (28 T.)</div></div>
      <div class="stat"><div class="v num">${l.ratio === null ? '–' : fmt(l.ratio, 2)}</div><div class="l">Verhältnis</div></div>
    </div>
    <div class="small"><b>${label}.</b> Grün: 0,8–1,3. Über 1,5 steigt das Verletzungsrisiko.</div>
    ${l.lateHard ? `<div class="small">${l.lateHard} harte Einheiten endeten nach 22 Uhr – das verschiebt den Schlaf.</div>` : ''}
    <div class="tiny muted">Belastung = Minuten × Pulszone (Edwards-TRIMP) aus deinen importierten Trainings.</div>
  </section>`;
}

function cardFitness(ctx) {
  const s = ctx.settings;
  const age = Number(s.age) || 30;
  const rhrs = Object.keys(ctx.days).sort().slice(-14).map((k) => ctx.days[k].rhr).filter(Number.isFinite);
  const rest = rhrs.length >= 3 ? H.median(rhrs) : Number(s.restingHR) || null;
  const measured = Number(s.maxHR) > 0;
  const maxHR = measured ? Number(s.maxHR) : defaultMaxHR(age);
  const uth = I.vo2maxUth(maxHR, rest);
  const runs = store.treadmill.all().filter((e) => Number.isFinite(e.vo2)).slice(0, 5);
  const tread = runs.length ? H.median(runs.map((e) => e.vo2)) : null;
  const vo2 = tread ?? uth;
  if (!vo2) return '';
  const fa = I.fitnessAge(vo2, s.sex);
  const norm = I.vo2Norm(age, s.sex);
  const items = I.trainingItems(ctx.data.workouts, store.sessions.all(), dayKey);
  const ff = I.fitnessFatigue(items, today());
  const pct = Math.round((vo2 / norm - 1) * 100);
  return `<section class="card stack" style="gap:8px">
    <h2 class="sec" style="margin:0">Fitness</h2>
    <div class="grid3">
      <div class="stat"><div class="v num">${fmt(vo2)}</div><div class="l">VO₂max (ml/kg/min)</div></div>
      <div class="stat"><div class="v num" style="color:${fa <= age ? 'var(--green)' : '#F5C542'}">${fa <= 19 ? '< 20' : fa}</div><div class="l">Fitnessalter</div></div>
      <div class="stat"><div class="v num">${pct >= 0 ? '+' : ''}${pct} %</div><div class="l">vs. Ø ${age} J.</div></div>
    </div>
    <div class="tiny muted">${tread ? `Aus ${runs.length} Laufband-Läufen (Puls gegen Tempo, ACSM-Formel).` : `Aus Ruhepuls ${fmt(rest)} und Maxpuls ${maxHR}${measured ? '' : ' (geschätzt – trag deinen gemessenen Maxpuls unter „Mehr“ ein)'} nach Uth (±10–15 %). Genauer: ein paar Läufe mit dem Laufband-Monitor.`} Vergleich: Durchschnitt gesunder Norweger (HUNT-Studie). Ein Labortest ist genauer.</div>
    ${ff ? `<div class="divider"></div><div class="grid3">
      <div class="stat"><div class="v num">${fmt(ff.ctl)}</div><div class="l">Fitness (42 T.)</div></div>
      <div class="stat"><div class="v num">${fmt(ff.atl)}</div><div class="l">Ermüdung (7 T.)</div></div>
      <div class="stat"><div class="v num">${ff.tsbPct === null || ff.verdict === 'veraltet' ? '–' : `${ff.tsbPct > 0 ? '+' : ''}${fmt(ff.tsbPct)} %`}</div><div class="l">Form</div></div>
    </div><div class="small">${esc(I.FORM_TEXT[ff.verdict])}</div>` : ''}
  </section>`;
}

function cardEnergy(ctx) {
  const s = ctx.settings;
  const lastW = [...ctx.body].filter((b) => Number.isFinite(b.weight)).sort((a, b) => a.date.localeCompare(b.date)).at(-1);
  const weightKg = lastW?.weight ?? Number(s.weightKg);
  const e = I.energy({ weightKg, heightCm: Number(s.heightCm), age: Number(s.age) || 30, sex: s.sex, pal: Number(s.pal) || 1.55 });
  if (!e) return '';
  const trend = I.weightTrend(ctx.body, today());
  const h = Number(s.heightCm) / 100;
  const lean = h && weightKg / (h * h) < 20.5;
  return `<section class="card stack" style="gap:8px">
    <h2 class="sec" style="margin:0">Energie & Protein</h2>
    <label class="field">Alltag & Sport<select data-set="pal">${I.PAL.map((p) => `<option value="${p.v}" ${Number(s.pal) === p.v ? 'selected' : ''}>${esc(p.label)}</option>`).join('')}</select></label>
    <div class="grid3">
      <div class="stat"><div class="v num">${fmt(e.bmr)}</div><div class="l">Grundumsatz</div></div>
      <div class="stat"><div class="v num">${fmt(e.tdee)}</div><div class="l">Erhaltung kcal</div></div>
      <div class="stat"><div class="v num">${fmt(e.proteinLo)}–${fmt(e.proteinHi)}</div><div class="l">Protein g/Tag</div></div>
    </div>
    <div class="small">${lean ? `Bei deinem Gewicht: mindestens <b>${fmt(e.tdee)} kcal</b> (Erhaltung), für Muskelaufbau eher <b>${fmt(e.gain)} kcal</b>. Ein Defizit ist nicht sinnvoll.` : `Erhalten: ~${fmt(e.tdee)} kcal · Aufbau: ~${fmt(e.gain)} kcal · Abnehmen: ~${fmt(e.cut)} kcal.`} Fett mindestens ${fmt(e.fatMin)} g/Tag.</div>
    ${trend ? `<div class="small">Dein Gewicht (${trend.n} Messungen, ${trend.spanDays} Tage): <b>${trend.perWeek > 0 ? '+' : ''}${fmt(trend.perWeek, 2)} kg/Woche</b> ≈ ${trend.kcalPerDay < 0 ? `${fmt(-trend.kcalPerDay)} kcal/Tag unter` : `${fmt(trend.kcalPerDay)} kcal/Tag über`} deinem Bedarf.${lean && trend.perWeek < -0.2 ? ' <span style="color:#F5C542">Du nimmst weiter ab – mehr essen.</span>' : ''}</div>` : '<div class="tiny muted">Wiege dich 2–3× pro Woche (morgens, nüchtern): Ab 3 Messungen über ≥ 10 Tage zeigt die App, wie viel du wirklich über oder unter deinem Bedarf isst.</div>'}
    <div class="tiny muted">Formel (Mifflin-St Jeor × Aktivität) liegt bei vielen Menschen ±10 % daneben – der Gewichtstrend ist der ehrlichere Maßstab (7700 kcal ≈ 1 kg, grobe Näherung).</div>
  </section>`;
}

function cardHabits(ctx) {
  const list = H.habitEffects(ctx.data.journal, ctx.days);
  if (!list.length) return '';
  const clear = list.filter((h) => h.effects.some((e) => e.clear));
  const pending = list.filter((h) => !h.effects.some((e) => e.clear));
  const row = (h) => `<div style="margin:8px 0"><div class="small"><b>${esc(h.q)}</b> <span class="muted">(ja ${h.nYes}, nein ${h.nNo})</span></div>
    <div class="tiny">${h.effects.filter((e) => e.clear).map((e) => `<span style="color:${e.good ? 'var(--green)' : '#ff9c99'}">${esc(e.label)} ${e.diff > 0 ? '+' : ''}${fmt(e.diff, e.key === 'hrv' || e.key === 'deepMin' ? 0 : 1)} ${esc(e.unit)}</span>`).join(' · ')}</div></div>`;
  return `<section class="card stack" style="gap:6px">
    <h2 class="sec" style="margin:0">Gewohnheits-Check</h2>
    <div class="tiny muted">Logbuch-Antwort eines Tages gegen die Werte der folgenden Nacht. „Deutlich“ erst ab je 5 Ja- und Nein-Tagen und klarem Unterschied (|t| ≥ 2). Zusammenhang, nicht Beweis.</div>
    ${clear.length ? clear.map(row).join('') : `<div class="small">Noch kein deutlicher Zusammenhang. Beantworte das WHOOP-Logbuch weiter täglich und importiere später neu.</div>`}
    ${pending.length ? `<details><summary class="tiny muted">${pending.length} Fragen noch ohne klares Ergebnis</summary><div class="tiny muted">${pending.slice(0, 40).map((h) => `${esc(h.q)} (ja ${h.nYes}/nein ${h.nNo})`).join('<br>')}</div></details>` : ''}
  </section>`;
}

function cardLabs(ctx) {
  const rows = H.LABS.filter((l) => ctx.labs[l.key]).map((l) => {
    const e = ctx.labs[l.key];
    const st = l.check(e.value);
    return `<div class="between" style="margin:6px 0"><span class="small">${esc(l.label)}<br><span class="tiny muted">Ref. ${esc(l.ref)} · ${dateDE(e.date)}</span></span><span class="num" style="text-align:right;color:${FLAG[st]}">${fmt(e.value, 2).replace(/,00$/, '')} ${esc(l.unit)}<br><span class="tiny">${esc(st)}</span></span></div>`;
  });
  return `<section class="card stack" style="gap:8px">
    <h2 class="sec" style="margin:0">Blutwerte</h2>
    ${rows.length ? rows.join('') : '<div class="small muted">Noch keine Werte eingetragen.</div>'}
    <details ${UI.open.labs ? 'open' : ''} data-open="labs"><summary class="small" style="color:var(--teal)">Werte eintragen</summary>
      <div class="stack" style="gap:8px;margin-top:10px">
        <label class="field">Datum der Blutabnahme<input type="date" id="lab-date" value="${today()}"></label>
        <div class="grid2">${H.LABS.map((l) => `<label class="field">${esc(l.label)} (${esc(l.unit)})<input type="text" inputmode="decimal" data-lab="${l.key}" placeholder="–"></label>`).join('')}</div>
        <button class="btn primary block" data-act="lab-save">Speichern</button>
        <div class="tiny muted">Einheiten wie auf deinem Laborblatt. Lp(a) in mg/dl (falls nmol/l: durch ca. 2,2 teilen).</div>
      </div>
    </details>
    ${ctx.labEntries.length ? `<details><summary class="tiny muted">Alle ${ctx.labEntries.length} Einträge</summary>${[...ctx.labEntries].reverse().map((e) => {
      const l = H.LABS.find((x) => x.key === e.key);
      return `<div class="between tiny" style="margin:4px 0"><span>${dateDE(e.date)} · ${esc(l?.label || e.key)}: ${fmt(e.value, 2)} ${esc(l?.unit || '')}</span><button class="btn" style="min-height:28px;padding:0 10px" data-act="lab-del" data-id="${esc(e.id)}">Löschen</button></div>`;
    }).join('')}</details>` : ''}
  </section>`;
}

function cardBody(ctx) {
  const list = [...ctx.body].sort((a, b) => a.date.localeCompare(b.date));
  const h = Number(ctx.settings.heightCm) / 100;
  const last = list.at(-1);
  const first = list[0];
  return `<section class="card stack" style="gap:8px">
    <h2 class="sec" style="margin:0">Gewicht & Taille</h2>
    ${last ? `<div class="grid3">
      <div class="stat"><div class="v num">${fmt(last.weight, 1)}</div><div class="l">kg (${dateDE(last.date)})</div></div>
      <div class="stat"><div class="v num">${h && last.weight ? fmt(last.weight / (h * h), 1) : '–'}</div><div class="l">BMI</div></div>
      <div class="stat"><div class="v num">${Number.isFinite(last.waist) ? fmt(last.waist, 1) : '–'}</div><div class="l">Taille cm</div></div>
    </div>
    ${first !== last && Number.isFinite(first.weight) ? `<div class="small">Seit ${dateDE(first.date)}: ${last.weight - first.weight > 0 ? '+' : ''}${fmt(last.weight - first.weight, 1)} kg.</div>` : ''}
    ${Number.isFinite(last.waist) && h ? `<div class="small">Taille/Größe: <b>${fmt(last.waist / (h * 100), 2)}</b> (unter 0,5 = gut für Herz und Stoffwechsel).</div>` : ''}` : '<div class="small muted">Noch keine Einträge.</div>'}
    <details ${UI.open.body ? 'open' : ''} data-open="body"><summary class="small" style="color:var(--teal)">Messung eintragen</summary>
      <div class="stack" style="gap:8px;margin-top:10px">
        <div class="grid2">
          <label class="field">Datum<input type="date" id="body-date" value="${today()}"></label>
          <label class="field">Gewicht (kg)<input type="text" inputmode="decimal" id="body-weight"></label>
          <label class="field">Taille, Nabelhöhe (cm)<input type="text" inputmode="decimal" id="body-waist"></label>
          <label class="field">Körperfett Waage (%)<input type="text" inputmode="decimal" id="body-fat"></label>
        </div>
        <button class="btn primary block" data-act="body-save">Speichern</button>
        <div class="tiny muted">Taille 1× pro Woche morgens nüchtern messen – verlässlicher als das Körperfett der Waage (das schwankt um mehrere Prozent).</div>
      </div>
    </details>
    ${list.length ? `<details><summary class="tiny muted">Alle ${list.length} Messungen</summary>${[...list].reverse().map((b) => `<div class="between tiny" style="margin:4px 0"><span>${dateDE(b.date)} · ${fmt(b.weight, 1)} kg${Number.isFinite(b.waist) ? ` · ${fmt(b.waist, 1)} cm` : ''}${Number.isFinite(b.bodyFat) ? ` · ${fmt(b.bodyFat, 1)} %` : ''}</span><button class="btn" style="min-height:28px;padding:0 10px" data-act="body-del" data-id="${esc(b.id)}">Löschen</button></div>`).join('')}</details>` : ''}
  </section>`;
}

function cardDNA(ctx) {
  if (!ctx.dna) return '';
  const res = H.interpretDNA(ctx.dna.genotypes);
  const cats = [...new Set(res.map((r) => r.cat))];
  return `<section class="card stack" style="gap:8px">
    <h2 class="sec" style="margin:0">Gen-Profil (${esc(ctx.dna.format)})</h2>
    <div class="tiny muted">Ausgewählte, gut untersuchte Varianten. Gene zeigen Wahrscheinlichkeiten – ein gemessener Wert (z. B. im Blut) zählt immer mehr. APOE und andere Varianten fehlen auf vielen Chips.</div>
    ${cats.map((c) => `<details ${UI.open[`dna-${c}`] ? 'open' : ''} data-open="dna-${esc(c)}"><summary class="small"><b>${esc(c)}</b> <span class="muted">(${res.filter((r) => r.cat === c && r.flag === 'achtung').length} Hinweise)</span></summary>
      ${res.filter((r) => r.cat === c).map((r) => `<div style="margin:8px 0"><div class="between"><span class="small"><b>${esc(r.gene)}</b> <span class="muted num">${esc(r.rs)} ${esc(r.gt || '--')}</span></span>${badge(`Evidenz ${r.evidence}`, BADGE.Vermutung)}</div><div class="tiny" style="color:${FLAG[r.flag]}">${esc(r.text)}</div></div>`).join('')}
    </details>`).join('')}
  </section>`;
}

export function view(settings, top = '') {
  const ctx = context(settings);
  return `<div class="title-row"><h1>Körper</h1><button class="btn" style="min-height:36px" data-act="go" data-view="bericht">Arztbericht</button></div>
  ${top}
  <div class="stack">
    ${cardRecs(ctx)}
    ${cardLabs(ctx).replace('<section ', '<section id="body-labs" ')}
    ${cardBody(ctx).replace('<section ', '<section id="body-measurements" ')}
    ${ctx.isDevice ? cardFitness(ctx) : ''}
    ${ctx.isDevice ? cardEnergy(ctx) : ''}
    ${cardDNA(ctx)}
    ${ctx.isDevice ? `<details class="card native-disclosure"><summary>Weitere Auswertungen</summary><div class="stack">${cardWarning(ctx)}${cardSleep(ctx)}${cardLoad(ctx)}${cardHabits(ctx)}</div></details>` : ''}
    ${ctx.isDevice ? cardImport(ctx) : ''}
    <section class="card stack" style="gap:8px"><div class="tiny muted">Hinweise und Rechnungen sind keine Diagnose und ersetzen keinen Arzt. Alles liegt nur in diesem Browser.</div><button class="btn danger" data-act="health-clear">Körper-Daten löschen</button></section>
  </div>`;
}

// ---------- Aktionen ----------

const num = (v) => {
  const n = Number(String(v ?? '').trim().replace(',', '.'));
  return String(v ?? '').trim() === '' || !Number.isFinite(n) ? null : n;
};
const id = () => `${Date.now().toString(36)}${Math.random().toString(36).slice(2, 6)}`;

export const actions = {
  'lab-save': () => {
    const date = document.getElementById('lab-date')?.value || today();
    const add = [...document.querySelectorAll('[data-lab]')].map((el) => ({ id: id(), date, key: el.dataset.lab, value: num(el.value) })).filter((e) => e.value !== null);
    if (!add.length) return;
    P.upsertLabs(localStorage, P.activeId(localStorage), add);
    UI.open.labs = false;
  },
  'lab-del': (el) => P.removeLab(localStorage, P.activeId(localStorage), el.dataset.id),
  'body-save': () => {
    const date = document.getElementById('body-date')?.value || today();
    const e = { id: id(), date, weight: num(document.getElementById('body-weight')?.value), waist: num(document.getElementById('body-waist')?.value), bodyFat: num(document.getElementById('body-fat')?.value) };
    if (e.weight === null && e.waist === null && e.bodyFat === null) return;
    P.addBody(localStorage, P.activeId(localStorage), [e]);
    UI.open.body = false;
  },
  'body-del': (el) => P.removeBody(localStorage, P.activeId(localStorage), el.dataset.id),
  'health-clear': () => {
    const p = P.active(localStorage);
    if (!confirm(`Körper-Daten nur von ${p.name} löschen?`)) return;
    if (p.isThisDevice) store.health.clear();
    P.clearPersonData(localStorage, p.id);
    UI.log = [];
  },
};

export function rememberOpen(el) {
  if (el?.dataset?.open) UI.open[el.dataset.open] = el.open;
}

async function importText(name, text, acc) {
  const head = text.slice(0, 3000);
  if (/\.csv$/i.test(name) && /Startzeit des Zyklus|Cycle start time/i.test(head)) {
    const p = H.parseWhoopCSV(text);
    if (p.kind === 'unknown') return { ok: true, text: `${name}: übersprungen (Nickerchen/Schlaf stehen schon in den Zyklen).` };
    acc.data = H.mergeHealth(acc.data, p);
    const n = p.kind === 'cycles' ? `${Object.keys(p.days).length} Nächte` : p.kind === 'workouts' ? `${p.workouts.length} Trainings` : `${p.journal.length} Logbuch-Antworten`;
    return { ok: true, text: `${name}: ${n}` };
  }
  if (/rsid|RSID|AncestryDNA|23andMe/.test(head)) {
    const d = H.parseDNA(text);
    if (!Object.keys(d.genotypes).length) return { ok: false, text: `${name}: keine bekannten Varianten gefunden.` };
    acc.dna = { format: d.format, total: d.total, importedAt: Date.now(), genotypes: d.genotypes };
    return { ok: true, text: `${name}: ${d.format}, ${d.total.toLocaleString('de-DE')} Stellen gelesen, ${Object.keys(d.genotypes).length} ausgewertet.` };
  }
  return { ok: false, text: `${name}: Format nicht erkannt.` };
}

/** Datei-Auswahl verarbeiten; rerender wird während und nach dem Lesen aufgerufen. */
export async function importFiles(files, rerender) {
  const targetProfile = P.active(localStorage);
  if (!targetProfile.isThisDevice) {
    UI.log = [{ ok: false, text: 'Für andere Personen bitte unter Profile eine Profil-Datei oder Labor-CSV importieren.' }];
    rerender();
    return;
  }
  UI.busy = true;
  UI.log = [];
  rerender();
  const acc = { data: store.health.data(), dna: null };
  for (const f of files) {
    try {
      if (/\.zip$/i.test(f.name) || f.type === 'application/zip') {
        const entries = listZip(await f.arrayBuffer());
        for (const e of entries) {
          if (!/\.(csv|txt)$/i.test(e.name)) continue;
          UI.log.push(await importText(e.name, await e.text(), acc));
        }
      } else {
        UI.log.push(await importText(f.name, await f.text(), acc));
      }
    } catch (err) {
      UI.log.push({ ok: false, text: `${f.name}: ${err?.message || err}` });
    }
  }
  if (P.activeId(localStorage) !== targetProfile.id) {
    UI.log = [{ ok: false, text: 'Profil während des Imports gewechselt. Es wurden keine Daten einer anderen Person zugeordnet.' }];
    UI.busy = false;
    rerender();
    return;
  }
  const saved = store.health.saveData(acc.data);
  if (acc.dna) store.health.saveDna(acc.dna);
  if (!saved) UI.log.push({ ok: false, text: 'Speicher voll – bitte alte Daten löschen.' });
  UI.busy = false;
  rerender();
}
