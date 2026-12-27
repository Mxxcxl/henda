// Seite „Beschwerden“: eintragen, Rückblick auf heute/gestern/vorgestern, Vergleich, Weglass-Test.
// Rechenlogik: beschwerden.js. Alles bleibt im Speicher des Browsers, nichts geht an eine KI.
import * as B from './beschwerden.js';
import { DATA } from './beschwerden-daten.js';
import * as store from './store.js';
import * as PR from './profiles.js';
import * as P from './plus.js';
import { interpretDNA } from './health.js';
import { esc, fmt, icon } from './ui.js';

let APP = { render: () => {}, go: () => {}, days: () => ({}), planned: () => [] };
const fresh = () => ({ profile: null, draft: null, detail: null, add: null, edit: null, allKinds: false, allList: false, note: '' });
const UI = fresh();
export function setup(app) { APP = { ...APP, ...app }; }
export function onNavigate() { Object.assign(UI, fresh()); }

const fin = Number.isFinite;
const today = () => B.dayKey(Date.now());
const TR = B.TRIGGERS;
const LEVEL = Object.fromEntries(DATA.levels.map((l) => [l.value, l.label]));
const SLOT = Object.fromEntries(DATA.slots.map((s) => [s.key, s]));
const labelOf = (c) => B.kindInfo(c.kind, c.label).label;
const clock = (ms) => new Date(ms).toLocaleTimeString('de-DE', { hour: '2-digit', minute: '2-digit' });
const shortDate = (key) => new Date(B.at(key, 720)).toLocaleDateString('de-DE', { day: 'numeric', month: 'short' });
const pct = (v) => `${Math.round(v * 100)} %`;
const uid = () => PR.uuid();
function dayName(key) {
  const ago = B.distance(key, today());
  if (ago === 0) return 'Heute';
  if (ago === 1) return 'Gestern';
  if (ago === 2) return 'Vorgestern';
  return new Date(B.at(key, 720)).toLocaleDateString('de-DE', { weekday: 'long', day: 'numeric', month: 'long' });
}
function before(hours) {
  if (hours < 0.75) return 'kurz vorher';
  if (hours < 36) return `${Math.round(hours)} Std. vorher`;
  return `${Math.round(hours / 24)} Tage vorher`;
}
const plural = (n, one, many) => `${n} ${n === 1 ? one : many}`;

/** Auswertung nur neu rechnen, wenn sich Einträge geändert haben. */
let cache = { key: '', value: null };
function data() {
  const id = PR.activeId(localStorage);
  if (UI.profile !== id) Object.assign(UI, fresh(), { profile: id });
  const food = store.nutrition.all();
  const showGood = store.complaintView.get().good;
  const complaints = store.complaints.all().filter((c) => showGood || !B.isGood(c.kind));
  const key = `${id}|${today()}|${new Date().getHours()}|${JSON.stringify(complaints)}|${JSON.stringify(food)}`;
  if (cache.key !== key) cache = { key, value: { food, complaints, showGood, sick: complaints.filter((c) => !B.isGood(c.kind)), ...B.analyze(food, complaints) } };
  return { ...cache.value, tests: store.foodTests.all() };
}

// ---------- Eintragen ----------

const toInput = (ms) => { const d = new Date(ms); return `${String(d.getHours()).padStart(2, '0')}:${String(d.getMinutes()).padStart(2, '0')}`; };
/** Schlaf und Schritte je Tag, nur für die Person, der das Gerät gehört. */
const bodyValues = () => {
  const days = Object.entries(APP.days());
  return { sleep: Object.fromEntries(days.map(([k, v]) => [k, v?.sleepMin ?? v?.mainSleepMinutes])), steps: Object.fromEntries(days.map(([k, v]) => [k, v?.steps])) };
};
const draftFor = (kind, label = null) => ({ id: null, kind, label, level: 2, date: today(), time: toInput(Date.now()), around: [], note: '' });

function warning(kind) {
  const w = DATA.warnings[B.kindInfo(kind).warn];
  if (!w) return '';
  return `<div class="banner ${w.emergency ? 'err' : 'warn'} bs-warn" role="note"><b>${esc(w.title)}</b><p>${esc(w.text)}</p></div>`;
}

function pickCard(d) {
  const used = d.kinds.map((k) => k.kind);
  const last = (kind) => [...d.complaints].reverse().find((c) => c.kind === kind)?.label;
  const keys = [...new Set([...used, ...DATA.complaints.map((c) => c.key)])];
  const shown = UI.allKinds ? keys : keys.slice(0, Math.max(8, Math.min(used.length, 12)));
  return `<section class="card stack bs-pick"><h2>Wie geht es dir?</h2>
    ${d.showGood ? `<div><div class="bs-label">Gut</div><div class="chips wrap">${DATA.good.map((g) => `<button class="press bs-good" data-act="bs-kind" data-kind="${g.key}">${esc(g.label)}</button>`).join('')}</div></div>` : ''}
    <div>${d.showGood ? '<div class="bs-label">Nicht so gut</div>' : ''}<div class="chips wrap">${shown.map((k) => `<button class="press" data-act="bs-kind" data-kind="${esc(k)}">${esc(B.kindInfo(k, last(k)).label)}</button>`).join('')}<button class="press bs-more" data-act="bs-kinds" aria-expanded="${UI.allKinds}">${UI.allKinds ? 'Weniger' : 'Mehr …'}</button></div></div>
    <form class="row" data-form="bs-custom"><input class="inp" id="bs-custom" name="text" maxlength="60" placeholder="Andere Beschwerde" aria-label="Andere Beschwerde"><button class="btn press" type="submit">Weiter</button></form>
  </section>`;
}

function goodDraftCard() {
  const f = UI.draft;
  const reasons = DATA.goodReasons.filter((c) => f.kind !== 'gutschlaf' || c.key !== 'ausgeschlafen');
  return `<section class="card stack bs-draft"><div class="between"><h2>${esc(B.kindInfo(f.kind).label)}</h2><button class="circle-tool" data-act="bs-cancel" aria-label="Schließen">${icon('close')}</button></div>
    <div><div class="bs-label">Welcher Tag?</div><div class="chips wrap">${[0, 1, 2].map((n) => { const k = B.addDays(today(), -n); return `<button class="press" data-act="bs-on" data-v="${k}" aria-pressed="${f.date === k}">${dayName(k)}</button>`; }).join('')}</div>
      <label class="field" style="margin-top:8px">Anderer Tag<input type="date" id="bs-date" data-bs="date" value="${f.date}" max="${today()}"></label></div>
    <div><div class="bs-label">Woran könnte es liegen? <span class="muted">(freiwillig)</span></div><div class="chips wrap">${reasons.map((c) => `<button class="press" data-act="bs-around" data-v="${c.key}" aria-pressed="${f.around.includes(c.key)}">${esc(c.label)}</button>`).join('')}</div></div>
    <label class="field">Notiz<input type="text" id="bs-note" data-bs="note" maxlength="200" value="${esc(f.note)}" placeholder="z. B. früh im Bett, Spaziergang am Abend"></label>
    ${UI.note ? `<p class="small error-text">${esc(UI.note)}</p>` : ''}
    <button class="btn primary block press" data-act="bs-save">${f.id ? 'Speichern' : 'Speichern und ansehen'}</button>
  </section>`;
}

function draftCard() {
  const f = UI.draft;
  if (B.isGood(f.kind)) return goodDraftCard();
  return `<section class="card stack bs-draft"><div class="between"><h2>${esc(B.kindInfo(f.kind, f.label).label)}</h2><button class="circle-tool" data-act="bs-cancel" aria-label="Schließen">${icon('close')}</button></div>
    ${warning(f.kind)}
    <div><div class="bs-label">Wie stark?</div><div class="seg">${DATA.levels.map((l) => `<button data-act="bs-level" data-v="${l.value}" aria-pressed="${f.level === l.value}">${l.label}</button>`).join('')}</div></div>
    <div><div class="bs-label">Seit wann?</div><div class="chips wrap">${[['0', 'Jetzt'], ['60', 'Vor 1 Std.'], ['180', 'Vor 3 Std.'], ['360', 'Vor 6 Std.']].map(([m, t]) => `<button class="press" data-act="bs-ago" data-m="${m}">${t}</button>`).join('')}</div>
      <div class="grid2" style="margin-top:8px"><label class="field">Tag<input type="date" id="bs-date" data-bs="date" value="${f.date}" max="${today()}"></label><label class="field">Uhrzeit<input type="time" id="bs-time" data-bs="time" value="${f.time}"></label></div></div>
    <div><div class="bs-label">Was war sonst noch? <span class="muted">(freiwillig)</span></div><div class="chips wrap">${DATA.circumstances.map((c) => `<button class="press" data-act="bs-around" data-v="${c.key}" aria-pressed="${f.around.includes(c.key)}">${esc(c.label)}</button>`).join('')}</div></div>
    <label class="field">Notiz<input type="text" id="bs-note" data-bs="note" maxlength="200" value="${esc(f.note)}" placeholder="z. B. linke Seite, nach dem Sport"></label>
    ${UI.note ? `<p class="small error-text">${esc(UI.note)}</p>` : ''}
    <button class="btn primary block press" data-act="bs-save">${f.id ? 'Speichern' : 'Speichern und Essen ansehen'}</button>
  </section>`;
}

// ---------- Rückblick ----------

function triggerChips(set, hot = new Set(), mark = 'hot') {
  return [...set].map((k) => `<span class="bs-chip ${hot.has(k) ? mark : ''}">${esc(TR[k].short)}</span>`).join('');
}

function likelyCard(d, c) {
  const list = B.likely(d.items, c, d.complaints);
  const kind = d.kinds.find((k) => k.kind === c.kind);
  if (!list.length) {
    return `<section class="card"><h2>Kommt am ehesten infrage</h2><p class="small muted">${B.lookback(d.items, c).some((x) => x.eaten.length) ? 'Im passenden Zeitraum ist nichts Typisches dabei. Mit jedem weiteren Eintrag wird der Vergleich besser.' : 'Für die Zeit davor ist noch kein Essen eingetragen. Trag unten nach, woran du dich erinnerst.'}</p></section>`;
  }
  return `<section class="card"><h2>Kommt am ehesten infrage</h2><div class="bs-likely">${list.map((x) => {
    const row = kind?.rows.find((r) => r.key === x.key);
    const why = x.verdict === 'strong' || x.verdict === 'suspect'
      ? `Bei dir auffällig: War es dabei, folgte die Beschwerde an ${row.a} von ${row.with} Tagen, sonst an ${row.b} von ${row.without}.`
      : [x.typical ? 'Allgemein ein bekannter Auslöser.' : '', x.cases >= 2 ? `Kam vor ${x.before} von ${x.cases} deiner Einträge vor.` : ''].filter(Boolean).join(' ');
    return `<div><div class="between"><b>${esc(TR[x.key].label)}</b>${badge(x.verdict)}</div><div class="small">${esc(x.foods.join(', '))} · ${before(x.hours)}</div><div class="small muted">${esc(why)}</div></div>`;
  }).join('')}</div></section>`;
}
/** Was bei diesem guten Tag geholfen haben könnte: nur Gemessenes, selbst Angegebenes und eigene Auffälligkeiten. */
function helpedCard(d, c) {
  const body = B.goodDay(c.date, bodyValues());
  const kind = d.good.find((k) => k.kind === c.kind);
  const eaten = new Set(B.lookback(d.items, c).flatMap((x) => x.eaten.filter((y) => y.inWindow).flatMap((y) => [...y.item.set])));
  const helped = (kind?.rows || []).filter((r) => (r.verdict === 'strong' || r.verdict === 'suspect') && eaten.has(r.key));
  const without = B.avoided(d, c);
  const lines = [];
  // Nur was wirklich über dem eigenen Schnitt lag, kann geholfen haben.
  if (body.sleep && body.sleep.value - body.sleep.usual >= 15) lines.push(['Schlaf davor', `${dur(body.sleep.value)}. Dein Schnitt in den vier Wochen davor: ${dur(body.sleep.usual)}.`]);
  if (body.steps && body.steps.value - body.steps.usual >= 1000) lines.push(['Bewegung am Vortag', `${steps(body.steps.value)} Schritte. Dein Schnitt: ${steps(body.steps.usual)}.`]);
  for (const r of helped) lines.push([TR[r.key].label, `War dabei. An ${r.a} von ${r.with} Tagen damit ging es dir gut, sonst an ${r.b} von ${r.without}.`]);
  if (without.length) lines.push([`Ohne ${without.map((k) => TR[k].short).join(', ')}`, 'Danach hattest du sonst öfter Beschwerden.']);
  return `<section class="card"><h2>Was geholfen haben könnte</h2>${lines.length ? `<div class="bs-likely">${lines.map(([a, b]) => `<div><b>${esc(a)}</b><div class="small muted">${esc(b)}</div></div>`).join('')}</div>` : '<p class="small muted">Dazu weiß Henda noch zu wenig. Trag unten nach, was du gegessen hast. Ab drei guten Tagen vergleicht Henda sie mit den anderen.</p>'}</section>`;
}
const steps = (n) => Math.round(n).toLocaleString('de-DE');
function badge(verdict) {
  if (verdict === 'strong') return '<span class="pill live">Starker Verdacht</span>';
  if (verdict === 'suspect') return '<span class="pill warn">Verdacht</span>';
  return '';
}

function addForm(key, d) {
  const a = UI.add;
  const planned = APP.planned(key).filter((m) => !d.items.some((x) => x.day === key && x.name.toLowerCase() === m.name.toLowerCase()) && (!a.slot || a.slot === 'snack' || m.slot === a.slot));
  const known = B.frequentFoods(d.food).filter((n) => !planned.some((m) => m.name === n));
  return `<form class="card2 stack bs-add" data-form="bs-add"><div class="between"><b>${esc(a.slot ? SLOT[a.slot].label : 'Nachtragen')}</b><button type="button" class="circle-tool" data-act="bs-add-close" aria-label="Schließen">${icon('close', 18)}</button></div>
    ${planned.length ? `<div><div class="bs-label">Stand im Essensplan. Gegessen?</div><div class="chips wrap">${planned.map((m) => `<button type="button" class="press" data-act="bs-add-plan" data-slot="${m.slot}">${esc(m.name)}</button>`).join('')}</div></div>` : ''}
    ${known.length ? `<div><div class="bs-label">Isst du oft</div><div class="chips wrap">${known.map((n) => `<button type="button" class="press" data-act="bs-add-known" data-name="${esc(n)}">${esc(n)}</button>`).join('')}</div></div>` : ''}
    <label class="field">Was war es?<input type="text" id="bs-food" data-bs-add="name" maxlength="120" value="${esc(a.name)}" placeholder="z. B. Döner mit Knoblauchsoße, Cola"></label>
    <label class="field">Ungefähre Uhrzeit<input type="time" id="bs-food-time" data-bs-add="time" value="${a.time}"></label>
    <button class="btn primary block press" type="submit">Nachtragen</button>
    <div class="tiny muted">Je genauer der Name, desto besser erkennt Henda, was drin war. Kalorien brauchst du hier nicht.</div></form>`;
}

function editForm(item) {
  return `<div class="card2 stack bs-edit"><div class="bs-label">Was war drin? Antippen zum Ändern.</div><div class="chips wrap">${DATA.triggers.filter((t) => !t.pattern).map((t) => `<button class="press" data-act="bs-trigger" data-id="${esc(item.e.id)}" data-key="${t.key}" aria-pressed="${item.set.has(t.key)}">${esc(t.short)}</button>`).join('')}</div>
    <div class="grid2"><button class="btn danger press" data-act="bs-food-del" data-id="${esc(item.e.id)}">Löschen</button><button class="btn press" data-act="bs-edit" data-id="">Fertig</button></div></div>`;
}

function detail(d, c) {
  const good = B.isGood(c.kind);
  const hot = new Set(good ? d.good.find((k) => k.kind === c.kind)?.rows.filter((r) => r.verdict === 'strong' || r.verdict === 'suspect').map((r) => r.key) : B.likely(d.items, c, d.complaints).map((x) => x.key));
  const info = B.kindInfo(c.kind, c.label);
  const around = (c.around || []).map((k) => (good ? DATA.goodReasons : DATA.circumstances).find((x) => x.key === k)?.label).filter(Boolean);
  const days = B.lookback(d.items, c);
  return `<div class="title-row" data-back="bs-close"><h1>Rückblick</h1></div><div class="stack bs">
    <section class="card"><div class="between"><h2>${esc(info.label)}</h2>${good ? '' : `<span class="pill ${c.level === 3 ? 'live' : c.level === 2 ? 'warn' : 'ok'}">${LEVEL[c.level] || ''}</span>`}</div>
      <p class="small">${dayName(c.date)}${good ? '' : `, ${clock(c.time)} Uhr`}${around.length ? ` · ${esc(around.join(', '))}` : ''}${c.note ? `<br><span class="muted">${esc(c.note)}</span>` : ''}</p>
      <div class="grid2"><button class="btn press" data-act="bs-change" data-id="${esc(c.id)}">Ändern</button><button class="btn danger press" data-act="bs-del" data-id="${esc(c.id)}">Löschen</button></div></section>
    ${warning(c.kind)}
    ${good ? helpedCard(d, c) : likelyCard(d, c)}
    ${days.map((x) => `<section class="card bs-day"><div class="between"><h2>${x.ago === 0 ? (c.date === today() ? 'Heute' : dayName(c.date)) : x.ago === 1 ? (c.date === today() ? 'Gestern' : 'Am Tag davor') : c.date === today() ? 'Vorgestern' : 'Zwei Tage davor'}</h2><button class="text-button" data-act="bs-add" data-key="${x.key}">${icon('plus', 15)} Nachtragen</button></div>
      ${UI.add?.key === x.key ? addForm(x.key, d) : ''}
      ${x.eaten.map((y) => `<div class="bs-food ${y.inWindow ? 'near' : ''}"><button data-act="bs-edit" data-id="${esc(y.item.e.id)}" aria-expanded="${UI.edit === y.item.e.id}"><span class="bs-time num">${clock(y.item.t)}</span><span class="bs-main"><b>${esc(y.item.name)}</b><span class="tiny muted">${before(y.hours)}</span><span class="bs-chips">${triggerChips(y.item.set, y.inWindow ? hot : new Set(), good ? 'good' : 'hot')}</span></span>${icon('next', 14)}</button>${UI.edit === y.item.e.id ? editForm(y.item) : ''}</div>`).join('')}
      ${x.missing.map((slot) => `<button class="bs-missing" data-act="bs-add" data-key="${x.key}" data-slot="${slot}"><span>${SLOT[slot].label}: nichts eingetragen</span><b>Nachtragen</b></button>`).join('')}
      ${!x.eaten.length && !x.missing.length ? '<p class="small muted">Nichts eingetragen.</p>' : ''}
    </section>`).join('')}
    <p class="tiny muted">Hervorgehoben ist, was in den letzten ${info.hours} Stunden davor lag. ${good ? 'Mit dieser Zeit vergleicht Henda gute und andere Tage.' : `So lange kann ${info.custom ? 'Essen bei Beschwerden' : `Essen bei „${esc(info.label)}“`} grob nachwirken.`} ${esc(DATA.disclaimer)}</p>
  </div>`;
}

// ---------- Übersicht ----------

const bar = (value, cls) => `<i class="bs-bar"><i class="${cls}" style="width:${Math.max(2, Math.round(value * 100))}%"></i></i>`;

function suspectCard(r, d) {
  const isFood = Boolean(r.name);
  const t = TR[r.key];
  const title = isFood ? r.name : t.label;
  const running = d.tests.find((x) => !x.stopped && x.trigger === r.key && x.kind === r.kind);
  const lct = r.key === 'milk' && lactoseGene();
  return `<article class="bs-suspect"><div class="between"><b>${esc(title)}</b>${badge(r.verdict)}</div>
    <div class="small">${esc(kindLabel(d, r.kind))}${fin(r.delay) ? ` · meist ${before(r.delay).replace(' vorher', ' danach')}` : ''}</div>
    <div class="bs-compare"><span>War dabei</span>${bar(r.rateWith, 'bad')}<b class="num">${r.a} von ${r.with} Tagen</b><span>War nicht dabei</span>${bar(r.rateWithout, 'calm')}<b class="num">${r.b} von ${r.without} Tagen</b></div>
    ${r.foods?.length ? `<div class="small muted">Dabei gegessen: ${esc(r.foods.map((f) => f.name).join(', '))}</div>` : ''}
    ${r.together?.length ? `<div class="small bs-note">War fast immer gleichzeitig dabei: ${esc(r.together.map((k) => TR[k].short).join(', '))}. Welches davon es ist, zeigt nur einzelnes Weglassen.</div>` : ''}
    ${r.along?.length ? `<div class="small muted">Fiel auch auf, aber nicht an Tagen ohne ${esc(t.short)}: ${esc(r.along.map((k) => TR[k].short).join(', '))}.</div>` : ''}
    ${lct ? '<div class="small">Passt zu deinem Gentest: Er deutet auf Laktoseintoleranz hin (LCT).</div>' : ''}
    ${isFood ? '' : `<div class="small muted">${esc(t.next || DATA.defaultNext)}</div>`}
    ${isFood ? '' : running ? '<div class="small">Weglass-Test läuft.</div>' : `<button class="btn block press" data-act="bs-test" data-trigger="${r.key}" data-kind="${esc(r.kind)}">14 Tage weglassen und vergleichen</button>`}</article>`;
}
const kindLabel = (d, kind) => B.kindInfo(kind, [...d.complaints].reverse().find((c) => c.kind === kind)?.label).label;
function lactoseGene() {
  const dna = PR.dnaOf(localStorage, PR.activeId(localStorage));
  return dna?.genotypes ? P.geneProfile(interpretDNA(dna.genotypes)).lactose === 'maybeIntolerant' : false;
}

const TEST_TEXT = {
  better: (s, name) => `Ohne ${name} hattest du an ${s.during} statt ${s.before} Tagen Beschwerden. Iss es jetzt bewusst wieder: Kommt die Beschwerde zurück, ist der Verdacht gut begründet.`,
  same: (s, name) => `Kein klarer Unterschied: vorher an ${s.before} Tagen, ohne ${name} an ${s.during}. Es liegt wohl nicht oder nicht allein daran. Du musst es nicht meiden.`,
  rare: (s) => `Die Beschwerde kam vorher nur an ${plural(s.before, 'Tag', 'Tagen')} vor. Das ist zu selten für einen Vergleich.`,
  gaps: () => 'Zu wenige Tage mit Einträgen, deshalb kein Ergebnis. Trag beim nächsten Versuch an den meisten Tagen etwas ein.',
  broken: (s, name) => `An ${s.slips.length} Tagen war doch ${name} dabei. So lässt sich nichts ablesen.`,
};

const dayOf = (s) => (s.day < 1 ? 'startet morgen' : `Tag ${s.day} von ${s.days}`);
function testCards(d) {
  return d.tests.filter((t) => !t.stopped && TR[t.trigger]).map((t) => {
    const s = B.testState(t, d.items, d.complaints, today());
    const name = TR[t.trigger].short;
    const label = kindLabel(d, t.kind);
    return `<section class="card bs-test"><div class="between"><h2>Test ohne ${esc(name)}</h2><span class="small muted">${s.finished ? 'fertig' : dayOf(s)}</span></div>
      ${s.finished ? `<p>${esc(TEST_TEXT[s.verdict](s, name))}</p>` : `${bar(s.day / s.days, 'calm')}<p class="small">${esc(label)}: bisher an ${plural(s.during, 'Tag', 'Tagen')}. In den 14 Tagen davor: ${s.before}.</p>${s.slips.length ? `<p class="small bs-note">An ${plural(s.slips.length, 'Tag', 'Tagen')} war doch ${esc(name)} dabei (${s.slips.map(shortDate).join(', ')}).</p>` : ''}<p class="tiny muted">Trag Essen und Beschwerden weiter ein, sonst fehlt der Vergleich.</p>`}
      <button class="btn block press" data-act="bs-test-stop" data-id="${esc(t.id)}">${s.finished ? 'Abschließen' : 'Test beenden'}</button></section>`;
  }).join('');
}

// ---------- Was dir guttut ----------

function goodCard(d) {
  if (!d.good.length) return '';
  const values = bodyValues();
  const reasonable = (r) => r.verdict === 'strong' || r.verdict === 'suspect';
  let found = false;
  const blocks = d.good.map((k) => {
    const label = B.kindInfo(k.kind).label;
    const n = new Set(d.complaints.filter((c) => c.kind === k.kind).map((c) => c.date)).size;
    const around = B.circumstancesOf(d.complaints, k.kind);
    const body = B.goodBody(d.complaints, k.kind, values, today());
    const more = [...k.rows.filter(reasonable).map((r) => ({ ...r, title: TR[r.key].label })), ...k.foods.map((r) => ({ ...r, title: r.name }))].slice(0, 3);
    const facts = [];
    if (body.sleep?.clear) facts.push(`${body.sleep.diff > 0 ? 'Länger' : 'Kürzer'} geschlafen: ${dur(body.sleep.with)} statt ${dur(body.sleep.without)}.`);
    if (body.steps?.clear) facts.push(`Am Vortag ${body.steps.diff > 0 ? 'mehr' : 'weniger'} bewegt: ${steps(body.steps.with)} statt ${steps(body.steps.without)} Schritte.`);
    if (facts.length || more.length || k.rare.length) found = true;
    const wait = k.needCases ? `Noch ${plural(k.needCases, 'Eintrag', 'Einträge')} mit Essen davor, dann vergleicht Henda.` : k.needControls ? `Noch ${plural(k.needControls, 'anderer Tag', 'andere Tage')} mit eingetragenem Essen, dann vergleicht Henda.` : '';
    return `<article class="bs-suspect"><div class="between"><b>${esc(label)}</b><span class="small muted num">${plural(n, 'Tag', 'Tage')}</span></div>
      ${around.length ? `<div class="small">Oft dabei: ${around.map((c) => `${esc(c.label)} (${c.n} von ${c.of})`).join(', ')}</div>` : ''}
      ${facts.map((t) => `<div class="small">${esc(t)}</div>`).join('')}
      ${more.map((r) => `<div class="small"><b>${esc(r.title)}</b></div><div class="bs-compare"><span>War dabei</span>${bar(r.rateWith, 'fine')}<b class="num">${r.a} von ${r.with} Tagen</b><span>War nicht dabei</span>${bar(r.rateWithout, 'calm')}<b class="num">${r.b} von ${r.without} Tagen</b></div>`).join('')}
      ${k.rare.map((r) => `<div class="small"><b>Seltener dabei: ${esc(TR[r.key].short)}</b></div><div class="bs-compare"><span>Ohne</span>${bar(r.b / r.without, 'fine')}<b class="num">${r.b} von ${r.without} Tagen</b><span>Mit</span>${bar(r.a / r.with, 'calm')}<b class="num">${r.a} von ${r.with} Tagen</b></div>`).join('')}
      ${wait ? `<div class="small muted">${wait}</div>` : !facts.length && !more.length && !k.rare.length ? '<div class="small muted">Beim Essen, Schlaf und bei der Bewegung sticht bisher nichts klar heraus.</div>' : ''}</article>`;
  }).join('');
  return `<section class="card stack bs-goodcard"><h2>${found ? 'Das tut dir wohl gut' : 'Deine guten Tage'}</h2>${blocks}<p class="tiny muted">Verglichen mit allen Tagen, die du nicht als gut eingetragen hast. Ein Zusammenhang ist noch kein Beweis.</p></section>`;
}

function resultCard(d) {
  const suspects = [...d.suspects, ...d.foods];
  const waiting = d.kinds.filter((k) => !k.ready);
  const ready = d.kinds.some((k) => k.ready);
  if (!d.sick.length) {
    if (d.good.length) return '';
    return `<section class="card"><h2>So findest du deine Auslöser</h2><ol class="bs-steps"><li>Trag ein, wenn dir etwas wehtut oder nicht bekommt.</li><li>Henda zeigt dir, was du an dem Tag, gestern und vorgestern gegessen hast. Vergessenes trägst du dort nach.</li><li>Ab drei Einträgen derselben Beschwerde vergleicht Henda: Was war vorher dabei, was an Tagen ohne?</li>${d.showGood ? '<li>Trag auch gute Tage ein. Dann siehst du, was dir guttut, zum Beispiel mehr Schlaf.</li>' : ''}</ol></section>`;
  }
  return `<section class="card stack"><h2>${suspects.length ? 'Das verträgst du wohl nicht' : 'Dein Vergleich'}</h2>
    ${suspects.length ? suspects.map((r) => suspectCard(r, d)).join('') : `<p class="small muted">${ready ? 'Bisher sticht nichts klar heraus. Das ist auch ein Ergebnis: Es muss nicht am Essen liegen.' : 'Noch zu wenig Einträge für einen fairen Vergleich.'}</p>`}
    ${waiting.length ? `<div class="bs-wait">${waiting.slice(0, 4).map((k) => `<div class="small"><b>${esc(kindLabel(d, k.kind))}</b>: ${k.needCases ? `noch ${plural(k.needCases, 'Eintrag', 'Einträge')} mit Essen davor` : `noch ${plural(k.needControls, 'beschwerdefreier Tag', 'beschwerdefreie Tage')} mit eingetragenem Essen`}</div>`).join('')}</div>` : ''}
    ${d.daily.length ? `<div class="small"><b>Fast täglich gegessen, deshalb nicht vergleichbar:</b> ${d.daily.slice(0, 4).map((r) => `<button class="bs-inline" data-act="bs-test" data-trigger="${r.key}" data-kind="${esc(r.kind)}">${esc(TR[r.key].short)} 14 Tage weglassen (${esc(kindLabel(d, r.kind))})</button>`).join('')}</div>` : ''}
    <p class="tiny muted">${esc(DATA.disclaimer)}</p></section>`;
}

function calendarCard(d) {
  const end = today();
  const start = B.addDays(end, -27);
  const first = B.addDays(start, -((new Date(B.at(start, 720)).getDay() + 6) % 7));
  const keys = [];
  for (let k = first; k <= end; k = B.addDays(k, 1)) keys.push(k);
  const by = new Map();
  for (const c of d.complaints) by.set(c.date, [...(by.get(c.date) || []), c]);
  const logged = new Set(d.items.map((x) => x.day));
  return `<section class="card"><h2>Letzte Wochen</h2><div class="bs-cal">${['Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa', 'So'].map((x) => `<span>${x}</span>`).join('')}${keys.map((k) => {
    const list = by.get(k) || [];
    const fine = list.some((c) => B.isGood(c.kind));
    const open = list.findLast((c) => !B.isGood(c.kind)) || list.at(-1);
    const level = Math.max(0, ...list.map((c) => c.level || 0));
    return `<button ${list.length ? `data-act="bs-open" data-id="${esc(open.id)}"` : 'disabled'} class="l${level} ${fine ? (level ? 'plus' : 'fine') : ''} ${logged.has(k) ? 'logged' : ''} ${k === end ? 'is-today' : ''}" aria-label="${shortDate(k)}: ${list.length ? esc(list.map(labelOf).join(', ')) : 'nichts eingetragen'}">${Number(k.slice(-2))}</button>`;
  }).join('')}</div><div class="bs-legend tiny muted">${d.good.length ? '<span><i class="fine"></i>gut</span>' : ''}<span><i class="l1"></i>leicht</span><span><i class="l2"></i>mittel</span><span><i class="l3"></i>stark</span><span><i class="logged"></i>Essen eingetragen</span></div></section>`;
}

function frequencyCard(d) {
  const end = today();
  const { sleep } = bodyValues();
  const rows = d.kinds.map((k) => {
    const now = B.daysWith(d.complaints, k.kind, end, 28);
    const prev = B.daysWith(d.complaints, k.kind, B.addDays(end, -28), 28);
    if (!now && !prev) return '';
    const s = B.sleepBefore(k, sleep);
    const around = B.circumstancesOf(d.complaints, k.kind);
    return `<div class="bs-freq"><div class="between"><b>${esc(kindLabel(d, k.kind))}</b><span class="small num">${plural(now, 'Tag', 'Tage')} <span class="muted">(davor ${prev})</span></span></div>
      ${around.length ? `<div class="small muted">Oft dabei: ${around.map((c) => `${esc(c.label)} (${c.n} von ${c.of})`).join(', ')}</div>` : ''}
      ${s?.clear ? `<div class="small">In den Nächten davor hast du kürzer geschlafen: ${dur(s.with)} statt ${dur(s.without)}. Auch das kann der Grund sein.</div>` : ''}
      ${now >= B.OFTEN_DAYS ? '<div class="small bs-note">Das ist häufig. Sprich es beim Arzt an, der Arztbericht enthält diese Übersicht.</div>' : ''}</div>`;
  }).join('');
  return rows ? `<section class="card stack"><h2>Wie oft? <span class="muted">Letzte 28 Tage</span></h2>${rows}</section>` : '';
}
const dur = (value) => { const min = Math.round(value); return `${Math.floor(min / 60)} Std. ${min % 60} Min`; };

function listCard(d) {
  const all = [...d.complaints].reverse();
  const shown = UI.allList ? all : all.slice(0, 6);
  return `<section class="card"><h2>Deine Einträge</h2>${shown.map((c) => `<button class="bs-entry" data-act="bs-open" data-id="${esc(c.id)}"><i class="${B.isGood(c.kind) ? 'fine' : `l${c.level}`}"></i><span><b>${esc(labelOf(c))}</b><small>${dayName(c.date)}${B.isGood(c.kind) ? '' : `, ${clock(c.time)} Uhr`}</small></span>${icon('next', 14)}</button>`).join('')}${all.length > 6 ? `<button class="btn block press" data-act="bs-list">${UI.allList ? 'Weniger zeigen' : `Alle ${all.length} zeigen`}</button>` : ''}</section>`;
}

function moreCard(d) {
  return `<details class="card native-disclosure" id="bs-calm"><summary>Bisher unauffällig ${icon('next', 16)}</summary>${d.calm.length ? `<div class="bs-chips">${d.calm.map((k) => `<span class="bs-chip good">${esc(TR[k].short)}</span>`).join('')}</div><p class="small muted">Mindestens an acht Tagen gegessen, ohne dass Beschwerden häufiger waren.</p>` : '<p class="small muted">Dafür braucht Henda mehr Tage. Ein Lebensmittel erscheint hier, wenn du es an mindestens acht Tagen gegessen hast und es dir danach nicht öfter schlecht ging.</p>'}</details>
  <details class="card native-disclosure" id="bs-how"><summary>So rechnet Henda ${icon('next', 16)}</summary><div class="small stack" style="gap:8px"><p>Zu jeder Beschwerde gehört eine Zeit, in der Essen noch nachwirken kann, bei Sodbrennen 6 Stunden, bei Kopf- und Bauchschmerzen 24. Henda zählt, was in dieser Zeit gegessen wurde, und vergleicht es mit gleich langen Zeiten an Tagen ohne die Beschwerde.</p><p>Warum auch gestern und vorgestern? Der Magen braucht für eine Mahlzeit einige Stunden, der ganze Weg durch den Darm dauert oft ein bis drei Tage. Sodbrennen kommt deshalb meist vom letzten Essen, Blähungen oder Verstopfung können auch vom Vortag kommen.</p><p>Gute Tage rechnet Henda genauso, nur andersherum: Was war davor öfter oder seltener dabei als an den übrigen Tagen? Dazu kommen dein Schlaf in der Nacht davor und deine Schritte vom Vortag, falls Henda sie kennt.</p><p>Deshalb ist nicht alles verdächtig, was du sowieso ständig isst. Weil viele Lebensmittel gleichzeitig geprüft werden, können trotzdem Zufallstreffer dabei sein. Der Weglass-Test klärt das.</p><p>Was in einem Gericht steckt, erkennt Henda am Namen oder am Rezept. Stimmt etwas nicht, tippe den Eintrag im Rückblick an.</p><p>Alles wird auf diesem Gerät gerechnet. Es geht nichts an eine KI.</p></div></details>
  <label class="check bs-toggle">Beschwerden auf der Essen-Seite zeigen<input type="checkbox" data-bs-toggle="onFood" ${store.complaintView.get().onFood ? 'checked' : ''}></label>
  <label class="check bs-toggle">Gute Tage zeigen<input type="checkbox" data-bs-toggle="good" ${d.showGood ? 'checked' : ''}></label>`;
}

export function view() {
  const d = data();
  const open = UI.detail && d.complaints.find((c) => c.id === UI.detail);
  if (open && !UI.draft) return detail(d, open);
  return `<div class="title-row"><h1>Beschwerden</h1></div><div class="stack bs">
    ${UI.draft ? draftCard() : pickCard(d)}
    ${testCards(d)}
    ${resultCard(d)}
    ${goodCard(d)}
    ${d.complaints.length ? calendarCard(d) + frequencyCard(d) + listCard(d) : ''}
    ${moreCard(d)}
  </div>`;
}

/** Eine Zeile auf der Essen-Seite (abschaltbar). */
export function foodRow() {
  if (!store.complaintView.get().onFood) return '';
  const d = data();
  const test = d.tests.find((t) => !t.stopped && TR[t.trigger]);
  const state = test ? B.testState(test, d.items, d.complaints, today()) : null;
  const sub = state ? (state.finished ? `Test ohne ${TR[test.trigger].short} ist fertig` : `Test ohne ${TR[test.trigger].short}: ${dayOf(state)}`)
    : d.suspects.length ? `Verdacht: ${[...new Set(d.suspects.map((s) => TR[s.key].short))].slice(0, 3).join(', ')}` : 'Eintragen und Auslöser im Essen finden';
  return `<button class="card bs-row" data-act="go" data-view="beschwerden">${icon('ache', 24)}<span><b>Beschwerden</b><small>${esc(sub)}</small></span>${icon('next', 16)}</button>`;
}

/** Hinweise beim Eintragen von Essen. */
export function hintsFor(entry) {
  const complaints = store.complaints.all();
  const running = store.foodTests.all().find((t) => !t.stopped && t.start <= entry.date && B.testState(t, [], [], today()).verdict === 'running' && B.triggersOf(entry).includes(t.trigger));
  return [...(running ? [`Dein Test ohne ${TR[running.trigger].short} läuft, hier ist es wohl enthalten.`] : []), ...B.personalHints(entry, store.nutrition.all(), complaints)];
}

/** Abschnitt für den Arztbericht (letzte 90 Tage). */
export function reportSection() {
  const d = data();
  const since = B.addDays(today(), -89);
  const rows = d.kinds.map((k) => {
    const list = d.complaints.filter((c) => c.kind === k.kind && c.date >= since);
    if (!list.length) return '';
    const days = new Set(list.map((c) => c.date)).size;
    const strong = list.filter((c) => c.level === 3).length;
    const sus = d.suspects.filter((s) => s.kind === k.kind).slice(0, 3).map((s) => `${TR[s.key].short} (${s.a} von ${s.with} Tagen, sonst ${s.b} von ${s.without})`);
    return `<tr><td>${esc(kindLabel(d, k.kind))}</td><td>${plural(days, 'Tag', 'Tage')}${strong ? `, ${strong}-mal stark` : ''} · zuletzt ${shortDate(list.at(-1).date)}</td><td class="tiny">${sus.length ? `auffällig nach: ${esc(sus.join('; '))}` : 'kein klarer Zusammenhang mit Essen'}</td></tr>`;
  }).join('');
  return rows ? `<section class="card"><h2 class="sec">Beschwerden (letzte 90 Tage, selbst notiert)</h2><table class="rtable"><tbody>${rows}</tbody></table><div class="tiny muted">Zusammenhänge aus dem eigenen Essens-Tagebuch, keine Diagnose.</div></section>` : '';
}

// ---------- Aktionen ----------

const saveFood = (list) => store.nutrition.save(list);
function addFood(key, name, time, extra = {}) {
  const text = name.trim().replace(/\s+/g, ' ').slice(0, 120);
  if (!text) return;
  const [h, m] = (time || '12:00').split(':').map(Number);
  saveFood([...store.nutrition.all(), { id: uid(), date: key, time: B.at(key, h * 60 + m), name: text, grams: null, kcal: 0, protein: 0, carbs: 0, fat: 0, fiber: null, tags: [], ...extra }]);
  UI.add = null;
}
const openAdd = (key, slot = null) => ({ key, slot, name: '', time: toInput(B.at(key, SLOT[slot || 'snack'].minutes)) });

function saveGood(f) {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(f.date) || f.date > today()) { UI.note = 'Bitte einen Tag bis heute wählen.'; return; }
  const entry = { id: f.id || uid(), kind: f.kind, date: f.date, time: Math.min(Date.now(), B.at(f.date, B.kindInfo(f.kind).minute)), level: 0, around: f.around, note: f.note.trim() };
  // Derselbe Tag zählt nur einmal: Ein neuer Eintrag ersetzt den alten.
  store.complaints.save([...store.complaints.all().filter((c) => c.id !== entry.id && !(c.kind === entry.kind && c.date === entry.date)), entry]);
  Object.assign(UI, { draft: null, note: '', detail: entry.id, add: null, edit: null });
  window.scrollTo(0, 0);
}

export const actions = {
  'bs-kinds': () => { UI.allKinds = !UI.allKinds; },
  'bs-kind': (el) => { UI.note = ''; UI.draft = draftFor(el.dataset.kind, store.complaints.all().findLast((c) => c.kind === el.dataset.kind)?.label ?? null); },
  'bs-cancel': () => { UI.draft = null; UI.note = ''; },
  'bs-level': (el) => { UI.draft.level = Number(el.dataset.v); },
  'bs-ago': (el) => { const t = Date.now() - Number(el.dataset.m) * 60000; UI.draft.date = B.dayKey(t); UI.draft.time = toInput(t); },
  'bs-on': (el) => { UI.draft.date = el.dataset.v; },
  'bs-around': (el) => { const v = el.dataset.v; UI.draft.around = UI.draft.around.includes(v) ? UI.draft.around.filter((x) => x !== v) : [...UI.draft.around, v]; },
  'bs-save': () => {
    const f = UI.draft;
    if (B.isGood(f.kind)) { saveGood(f); return; }
    if (!/^\d{4}-\d{2}-\d{2}$/.test(f.date) || !/^\d{2}:\d{2}/.test(f.time)) { UI.note = 'Bitte Tag und Uhrzeit angeben.'; return; }
    const [h, m] = f.time.split(':').map(Number);
    const time = B.at(f.date, h * 60 + m);
    if (time > Date.now() + 60000) { UI.note = 'Der Zeitpunkt liegt in der Zukunft.'; return; }
    const entry = { id: f.id || uid(), kind: f.kind, date: f.date, time, level: f.level, around: f.around, note: f.note.trim() };
    if (f.label) entry.label = f.label;
    store.complaints.save([...store.complaints.all().filter((c) => c.id !== entry.id), entry]);
    Object.assign(UI, { draft: null, note: '', detail: entry.id, add: null, edit: null });
    window.scrollTo(0, 0);
  },
  'bs-open': (el) => { Object.assign(UI, { detail: el.dataset.id, add: null, edit: null, draft: null }); window.scrollTo(0, 0); },
  'bs-close': () => { UI.detail = null; window.scrollTo(0, 0); },
  'bs-change': (el) => {
    const c = store.complaints.all().find((x) => x.id === el.dataset.id);
    if (c) UI.draft = { id: c.id, kind: c.kind, label: c.label ?? null, level: c.level, date: c.date, time: toInput(c.time), around: [...(c.around || [])], note: c.note || '' };
  },
  'bs-del': (el) => {
    if (!confirm('Diesen Eintrag löschen?')) return;
    store.complaints.save(store.complaints.all().filter((c) => c.id !== el.dataset.id));
    UI.detail = null;
  },
  'bs-list': () => { UI.allList = !UI.allList; },
  'bs-add': (el) => { UI.edit = null; UI.add = openAdd(el.dataset.key, el.dataset.slot || null); },
  'bs-add-close': () => { UI.add = null; },
  'bs-add-known': (el) => addFood(UI.add.key, el.dataset.name, UI.add.time),
  'bs-add-plan': (el) => {
    const m = APP.planned(UI.add.key).find((x) => x.slot === el.dataset.slot);
    if (m) addFood(UI.add.key, m.name, toInput(B.at(UI.add.key, m.minutes)), { kcal: m.kcal, protein: m.protein, carbs: m.carbs, fat: m.fat, fiber: m.fiber });
  },
  'bs-edit': (el) => { UI.add = null; UI.edit = UI.edit === el.dataset.id ? null : el.dataset.id || null; },
  'bs-trigger': (el) => {
    saveFood(store.nutrition.all().map((e) => {
      if (e.id !== el.dataset.id) return e;
      const has = B.triggersOf(e);
      return { ...e, triggers: has.includes(el.dataset.key) ? has.filter((k) => k !== el.dataset.key) : [...has, el.dataset.key] };
    }));
  },
  'bs-food-del': (el) => { saveFood(store.nutrition.all().filter((e) => e.id !== el.dataset.id)); UI.edit = null; },
  'bs-test': (el) => {
    const t = TR[el.dataset.trigger];
    if (!t || !confirm(`14 Tage ohne „${t.label}“?\n\n${t.next || DATA.defaultNext}\n\nBei Untergewicht, Schwangerschaft, Kindern oder einer Krankheit vorher ärztlich besprechen.`)) return;
    const all = store.foodTests.all().map((x) => (x.stopped ? x : { ...x, stopped: today() }));
    store.foodTests.save([...all, { id: uid(), trigger: el.dataset.trigger, kind: el.dataset.kind, start: B.addDays(today(), 1) }]);
    window.scrollTo(0, 0);
  },
  'bs-test-stop': (el) => { store.foodTests.save(store.foodTests.all().map((t) => (t.id === el.dataset.id ? { ...t, stopped: today() } : t))); },
};

export function bind() {
  document.body.addEventListener('input', (ev) => {
    const el = ev.target;
    if (el.dataset?.bs && UI.draft) UI.draft[el.dataset.bs] = el.value;
    if (el.dataset?.bsAdd && UI.add) UI.add[el.dataset.bsAdd] = el.value;
  });
  document.body.addEventListener('change', (ev) => {
    if (ev.target.matches?.('[data-bs-toggle]')) {
      store.complaintView.save({ [ev.target.dataset.bsToggle]: ev.target.checked });
      APP.render();
    }
  });
  document.body.addEventListener('submit', (ev) => {
    const kind = ev.target.dataset?.form;
    if (kind !== 'bs-custom' && kind !== 'bs-add') return;
    ev.preventDefault();
    if (kind === 'bs-custom') {
      const text = String(new FormData(ev.target).get('text') || '').trim().replace(/\s+/g, ' ').slice(0, 60);
      if (!text) return;
      const known = [...DATA.complaints, ...DATA.good].find((c) => c.label.toLowerCase() === text.toLowerCase());
      UI.draft = known ? draftFor(known.key) : draftFor(B.customKind(text), text);
    } else if (UI.add) addFood(UI.add.key, UI.add.name, UI.add.time);
    document.activeElement?.blur?.();
    APP.render();
  });
}
