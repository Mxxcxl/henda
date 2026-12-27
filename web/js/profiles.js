import { cleanDays, webDays, heartSamples } from './profile-days.js';
// Profile (Ich, Vater, Mutter, …) – Speicher und Profil-Datei wie in der iPhone-App 0.5
// (Core/Profiles/PersonProfile.swift, ProfileStore.swift). Laborlogik: labs.js.
//
// Speicher (localStorage):
//   vc.profiles        Liste von PersonProfile ohne isThisDevice (wird synchronisiert)
//   vc.labs            Liste von LabEntry + profileId (wird synchronisiert)
//   vc.dna             {profileId: DNAImport} für andere Personen (wird synchronisiert)
//   vc.herkunft        {profileId: Herkunft aus der DNA} (wird wie vc.dna synchronisiert, wenn Sync an ist)
//   vc.befunde         {profileId: {findings, links, scans}} für die Körperfigur (nur dieses Gerät)
//   vc.profile.device  id des Profils „auf diesem Gerät“ (nur dieses Gerät)
//   vc.profile.active  gerade gezeigtes Profil (nur dieses Gerät)

import * as L from './labs.js';
import { normalizeOrigin } from './herkunft.js';

const PREFIX = 'vc.';
const isObj = (v) => v !== null && typeof v === 'object' && !Array.isArray(v);
const fin = Number.isFinite;

export const DEVICE_ID = 'ich';

export const GOALS = {
  loseWeight: 'Abnehmen', buildMuscle: 'Muskeln aufbauen', bloodSugar: 'Blutzucker senken', cholesterol: 'Cholesterin senken',
  bloodPressure: 'Blutdruck senken', liver: 'Leber entlasten', kidney: 'Niere schonen', sleep: 'Besser schlafen',
  endurance: 'Ausdauer', longevity: 'Gesund älter werden', energy: 'Mehr Energie',
};
export const DIETS = { omnivore: 'Alles', flexitarian: 'Wenig Fleisch', pescetarian: 'Fisch, kein Fleisch', vegetarian: 'Vegetarisch', vegan: 'Vegan' };
export const ALLERGENS = {
  gluten: 'Gluten', milk: 'Milch/Laktose', egg: 'Ei', nuts: 'Schalenfrüchte (Nüsse)', peanut: 'Erdnuss', fish: 'Fisch',
  shellfish: 'Krebstiere/Muscheln', soy: 'Soja', celery: 'Sellerie', mustard: 'Senf', sesame: 'Sesam', pork: 'Schwein (kein Allergen, aber oft gemieden)',
};
export const CONDITIONS = {
  reflux: 'Reflux (Sodbrennen)', gastritis: 'Gastritis', diverticulosis: 'Divertikulose', fattyLiver: 'Fettleber', sleepApnea: 'Schlafapnoe',
  atrialFibrillation: 'Vorhofflimmern', hypertension: 'Bluthochdruck', gout: 'Gicht', kidneyDisease: 'Nierenerkrankung', diabetes: 'Diabetes',
  hypercholesterolemia: 'Erhöhtes Cholesterin',
};
export const RESTRICTIONS = { shoulder: 'Schulter', knee: 'Knie', back: 'Rücken', hip: 'Hüfte', wrist: 'Handgelenk' };
/** Was beim Training zu meiden ist (allgemein, ersetzt keine ärztliche Freigabe) – wie BodyRestriction.avoidText. */
export const RESTRICTION_AVOID = {
  shoulder: 'keine Überkopf-Übungen, kein Bankdrücken, keine Klimmzüge – Beine, Rumpf und lockere Ausdauer gehen meist',
  knee: 'keine tiefen Kniebeugen, Sprünge und Bergabläufe – Rad, Schwimmen und Gerätetraining mit kleinem Winkel gehen meist',
  back: 'kein schweres Heben mit rundem Rücken, keine Sit-ups – Gehen, Schwimmen, Rumpfstabilität gehen meist',
  hip: 'keine tiefen Ausfallschritte und Sprünge – Rad und Schwimmen gehen meist',
  wrist: 'keine Liegestütze/Planks auf der Hand – Fäuste oder Unterarme, Maschinen gehen meist',
};

/** Medikament wie MedicationEntry: {id, name, dose, schedule, since?, source, active}. */
export function normalizeMedication(m = {}) {
  const str = (v) => (typeof v === 'string' ? v : '');
  return {
    id: str(m.id) || uuid(), name: str(m.name), dose: str(m.dose), schedule: str(m.schedule),
    since: /^\d{4}-\d{2}-\d{2}$/.test(m.since || '') ? m.since : null, source: str(m.source), active: m.active !== false,
  };
}
export function medicationText(m) {
  let t = [m.name, m.dose, m.schedule].filter(Boolean).join(' ');
  const extra = [];
  if (m.since) extra.push(`seit ${m.since}`);
  if (m.source) extra.push(m.source);
  if (!m.active) extra.push('abgesetzt');
  if (extra.length) t += ` (${extra.join(', ')})`;
  return t;
}
/** Medikamente als Text: feste Liste (aktive zuerst) plus Freitext – wie PersonProfile.medicationsText. */
export function medicationsText(p) {
  const list = (p.medicationList || []).slice().sort((a, b) => (a.active && !b.active ? -1 : !a.active && b.active ? 1 : 0)).map(medicationText);
  return [...list, p.medications || ''].filter(Boolean).join('\n');
}

export const SEXES = { male: 'männlich', female: 'weiblich', unspecified: 'keine Angabe' };

// ---------- Speicher ----------

function read(storage, key, fallback) {
  try {
    const raw = storage.getItem(PREFIX + key);
    return raw === null ? fallback : JSON.parse(raw);
  } catch {
    return fallback;
  }
}
function write(storage, key, value) {
  try {
    storage.setItem(PREFIX + key, JSON.stringify(value));
    if (typeof window !== 'undefined' && typeof CustomEvent === 'function') window.dispatchEvent(new CustomEvent('vc-changed', { detail: key }));
    return true;
  } catch {
    return false;
  }
}

export function uuid() {
  if (globalThis.crypto?.randomUUID) return globalThis.crypto.randomUUID().toUpperCase();
  const b = globalThis.crypto.getRandomValues(new Uint8Array(16));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  const h = Array.from(b, (x) => x.toString(16).padStart(2, '0')).join('');
  return `${h.slice(0, 8)}-${h.slice(8, 12)}-${h.slice(12, 16)}-${h.slice(16, 20)}-${h.slice(20)}`.toUpperCase();
}

/** PersonProfile mit Standardwerten (tolerant wie der Swift-Decoder). */
export function normalizeProfile(p = {}) {
  const arr = (v, allowed) => (Array.isArray(v) ? v.filter((x) => x in allowed) : []);
  const str = (v) => (typeof v === 'string' ? v : '');
  const num = (v) => (v === null || v === undefined || v === '' ? null : fin(Number(v)) ? Number(v) : null);
  return {
    id: str(p.id) || uuid(),
    name: str(p.name) || 'Profil',
    birthday: /^\d{4}-\d{2}-\d{2}$/.test(p.birthday || '') ? p.birthday : null,
    ageYears: Number.isInteger(p.ageYears) ? p.ageYears : null,
    sex: ['male', 'female', 'unspecified'].includes(p.sex) ? p.sex : 'unspecified',
    heightCm: num(p.heightCm),
    weightKg: num(p.weightKg),
    goals: arr(p.goals, GOALS),
    goalNote: str(p.goalNote),
    diagnoses: str(p.diagnoses),
    medications: str(p.medications),
    allergiesNote: str(p.allergiesNote),
    avoid: arr(p.avoid, ALLERGENS),
    diet: p.diet in DIETS ? p.diet : 'omnivore',
    foodLikes: str(p.foodLikes),
    foodDislikes: str(p.foodDislikes),
    notes: str(p.notes),
    conditions: arr(p.conditions, CONDITIONS),
    restrictions: arr(p.restrictions, RESTRICTIONS),
    medicationList: Array.isArray(p.medicationList) ? p.medicationList.filter(isObj).map(normalizeMedication) : [],
    aiSharing: p.aiSharing === true,
    createdAt: typeof p.createdAt === 'string' && !Number.isNaN(Date.parse(p.createdAt)) ? p.createdAt : new Date().toISOString(),
  };
}

/** Alter am Stichtag: aus dem Geburtsdatum, sonst ageYears. */
export function age(p, today = new Date()) {
  const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(p?.birthday || '');
  if (m) {
    let a = today.getFullYear() - Number(m[1]);
    if (today.getMonth() + 1 < Number(m[2]) || (today.getMonth() + 1 === Number(m[2]) && today.getDate() < Number(m[3]))) a -= 1;
    return a;
  }
  return Number.isInteger(p?.ageYears) ? p.ageYears : null;
}

/** Genaues Alter mit Nachkommastellen (für das Henda-Alter). */
export function exactAge(p, today = new Date()) {
  const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(p?.birthday || '');
  if (m) return (today.getTime() - new Date(Number(m[1]), Number(m[2]) - 1, Number(m[3])).getTime()) / (365.2425 * 86400000);
  return Number.isInteger(p?.ageYears) ? p.ageYears : null;
}

export const deviceId = (storage) => read(storage, 'profile.device', null);

/**
 * Profile lesen. Ohne Geräteprofil entsteht „Ich“ (id „ich“) aus den bisherigen Einstellungen –
 * Migration ohne Datenverlust; alte Blutwerte (vc.health.labs) bleiben, wo sie sind, und zählen
 * zum Geräteprofil.
 */
export function profiles(storage) {
  let list = read(storage, 'profiles', null);
  if (!Array.isArray(list)) list = [];
  list = list.filter(isObj).map(normalizeProfile);
  let dev = deviceId(storage);
  if (!dev || !list.some((p) => p.id === dev)) {
    const existing = list.find((p) => p.id === DEVICE_ID);
    if (existing) dev = existing.id;
    else {
      const s = read(storage, 'settings', {}) || {};
      const me = normalizeProfile({ id: DEVICE_ID, name: 'Ich', sex: s.sex, heightCm: Number(s.heightCm) || null, weightKg: Number(s.weightKg) || null, ageYears: Number.isInteger(Number(s.age)) && Number(s.age) > 0 ? Number(s.age) : null });
      list.unshift(me);
      write(storage, 'profiles', list);
      dev = me.id;
    }
    try {
      storage.setItem(`${PREFIX}profile.device`, JSON.stringify(dev));
    } catch {
      // egal
    }
  }
  return list.map((p) => ({ ...p, isThisDevice: p.id === dev }));
}

const strip = ({ isThisDevice, ...p }) => p;

export function saveProfile(storage, p) {
  const list = profiles(storage).map(strip);
  const next = normalizeProfile(strip(p));
  const i = list.findIndex((x) => x.id === next.id);
  if (i >= 0) list[i] = next;
  else list.push(next);
  return write(storage, 'profiles', list);
}

/** Löscht ein Profil samt Laborwerten. Das Geräteprofil kann nicht gelöscht werden. */
export function removeProfile(storage, id) {
  const list = profiles(storage);
  const p = list.find((x) => x.id === id);
  if (!p || p.isThisDevice) return false;
  write(storage, 'profiles', list.filter((x) => x.id !== id).map(strip));
  write(storage, 'labs', allLabs(storage).filter((l) => l.profileId !== id));
  const bodies = read(storage, 'bodies', {});
  if (bodies && bodies[id]) {
    delete bodies[id];
    write(storage, 'bodies', bodies);
  }
  const dna = read(storage, 'dna', {});
  if (dna && dna[id]) {
    delete dna[id];
    write(storage, 'dna', dna);
  }
  const reports=read(storage,'genberichte',{}); if(reports?.[id]){delete reports[id];write(storage,'genberichte',reports);}
  const documents = read(storage, 'documents', {}); if(documents?.[id]) { delete documents[id]; write(storage, 'documents', documents); }
  const dayProfiles = read(storage, 'profiledays', {}); if (dayProfiles?.[id]) { delete dayProfiles[id]; write(storage, 'profiledays', dayProfiles); }
  const mealplans = read(storage, 'mealplans', {});
  if (mealplans && mealplans[id]) { delete mealplans[id]; write(storage, 'mealplans', mealplans); }
  setOrigin(storage, id, null);
  setFindings(storage, id, null);
  removeComplaints(storage, id);
  if (activeId(storage) === id) setActive(storage, deviceId(storage));
  return true;
}

export const allLabs = (storage) => (read(storage, 'labs', []) || []).filter((l) => isObj(l) && l.profileId && l.key && fin(l.value));

/** Laborwerte einer Person. Beim Geräteprofil zählen die älteren Blutwerte (vc.health.labs) mit. */
export function labsOf(storage, profileId) {
  const own = allLabs(storage).filter((l) => l.profileId === profileId);
  if (profileId !== deviceId(storage)) return own;
  const seen = new Set(own.map((l) => `${l.key}|${l.date}`));
  const old = (read(storage, 'health.labs', []) || [])
    .filter((e) => isObj(e) && e.key && /^\d{4}-\d{2}-\d{2}$/.test(e.date || '') && fin(Number(e.value)))
    .map((e) => ({ id: `alt-${e.id || `${e.date}-${e.key}`}`, profileId, date: e.date, key: e.key, value: Number(e.value), legacy: true }))
    .filter((e) => !seen.has(`${e.key}|${e.date}`));
  return [...own, ...old];
}

/** Laborwerte einer Person übernehmen (gleicher Schlüssel + Datum wird ersetzt). */
export function upsertLabs(storage, profileId, entries) {
  const all = allLabs(storage);
  const mine = all.filter((l) => l.profileId === profileId);
  const rest = all.filter((l) => l.profileId !== profileId);
  const r = L.upsert(mine, entries.map((e) => ({ ...e, profileId })));
  const ok = write(storage, 'labs', [...rest, ...r.list]);
  return { ...r, ok };
}

export function removeLab(storage, profileId, id) {
  return write(storage, 'labs', allLabs(storage).filter((l) => !(l.profileId === profileId && l.id === id)));
}

const BODY_FIELDS = ['weight', 'waist', 'bodyFat', 'systolic', 'diastolic', 'visceralFat', 'muscleKg', 'leanKg'];
/** BodyEntry wie in der App: {id, date, weight?, waist?, bodyFat?, systolic?, diastolic?, visceralFat?, muscleKg?, leanKg?, source?}. */
export function normalizeBody(b = {}) {
  if (!isObj(b) || !/^\d{4}-\d{2}-\d{2}$/.test(b.date || '')) return null;
  const out = { id: typeof b.id === 'string' && b.id ? b.id : uuid(), date: b.date };
  for (const f of BODY_FIELDS) if (fin(b[f])) out[f] = b[f];
  if (typeof b.source === 'string' && b.source) out.source = b.source;
  return BODY_FIELDS.some((f) => f in out) ? out : null;
}
/**
 * Körperwerte einer Person (Waage, Maßband, Blutdruck, Körperanalyse). Geräteprofil: vc.health.body
 * (dort auch die bisherigen Einträge), andere Personen: vc.bodies {profileId: [...]}.
 */
export function bodyOf(storage, profileId) {
  const list = profileId === deviceId(storage) ? read(storage, 'health.body', []) : (read(storage, 'bodies', {}) || {})[profileId];
  return (Array.isArray(list) ? list : []).filter(isObj).slice().sort((a, b) => (a.date < b.date ? -1 : a.date > b.date ? 1 : 0));
}
export function addBody(storage, profileId, entries) {
  const add = entries.map(normalizeBody).filter(Boolean);
  if (!add.length) return 0;
  const cur = bodyOf(storage, profileId);
  const ids = new Set(cur.map((b) => b.id));
  const fresh = add.filter((b) => !ids.has(b.id));
  if (!fresh.length) return 0;
  if (profileId === deviceId(storage)) write(storage, 'health.body', [...cur, ...fresh]);
  else {
    const all = read(storage, 'bodies', {}) || {};
    all[profileId] = [...cur, ...fresh];
    write(storage, 'bodies', all);
  }
  return fresh.length;
}

export function removeBody(storage, profileId, id) {
  const kept = bodyOf(storage, profileId).filter((entry) => entry.id !== id);
  if (profileId === deviceId(storage)) return write(storage, 'health.body', kept);
  const all = read(storage, 'bodies', {}) || {};
  all[profileId] = kept;
  return write(storage, 'bodies', all);
}

/** Beschwerden und Weglass-Tests einer Person löschen (Geräteprofil: ohne Zusatz im Schlüssel). */
function removeComplaints(storage, profileId) {
  const suffix = profileId === deviceId(storage) ? '' : `.${encodeURIComponent(profileId)}`;
  for (const name of ['beschwerden', 'weglasstests']) if (read(storage, name + suffix, null) !== null) write(storage, name + suffix, []);
}

export function clearPersonData(storage, profileId) {
  removeComplaints(storage, profileId);
  setOrigin(storage, profileId, null);
  setFindings(storage, profileId, null);
  write(storage, 'labs', allLabs(storage).filter((entry) => entry.profileId !== profileId));
  if (profileId === deviceId(storage)) {
    write(storage, 'health.labs', []); write(storage, 'health.body', []); write(storage, 'health.dna', null);
  } else {
    const bodies = read(storage, 'bodies', {}) || {};
    const dna = read(storage, 'dna', {}) || {};
    delete bodies[profileId]; delete dna[profileId];
    write(storage, 'bodies', bodies); write(storage, 'dna', dna);
  }
}

/** Herkunft aus der DNA (siehe herkunft.js), sonst null. */
export const originOf = (storage, profileId) => normalizeOrigin((read(storage, 'herkunft', {}) || {})[profileId]);
export function setOrigin(storage, profileId, origin) {
  const all = read(storage, 'herkunft', {}) || {};
  const next = normalizeOrigin(origin);
  if (!next && !(profileId in all)) return true;
  if (next) all[profileId] = next;
  else delete all[profileId];
  return write(storage, 'herkunft', all);
}

export function dnaOf(storage, profileId) {
  if (profileId === deviceId(storage)) return read(storage, 'health.dna', null);
  return (read(storage, 'dna', {}) || {})[profileId] || null;
}

/** Eigene Befunde und Zusammenhänge einer Person für die Körperfigur (Prüfung der Felder: koerperkarte.js). */
export function findingsOf(storage, profileId) {
  const e = (read(storage, 'befunde', {}) || {})[profileId];
  return { findings: Array.isArray(e?.findings) ? e.findings.filter(isObj) : [], links: Array.isArray(e?.links) ? e.links.filter(isObj) : [], scans: Array.isArray(e?.scans) ? e.scans.filter(isObj) : [] };
}
/** Ersetzt die Befunde einer Person ganz; null löscht sie. */
export function setFindings(storage, profileId, value) {
  const all = { ...(read(storage, 'befunde', {}) || {}) };
  if (!value && !(profileId in all)) return true;
  if (value) all[profileId] = { findings: value.findings || [], links: value.links || [], scans: value.scans || [] };
  else delete all[profileId];
  return write(storage, 'befunde', all);
}

export function activeId(storage) {
  const list = profiles(storage);
  const id = read(storage, 'profile.active', null);
  return list.some((p) => p.id === id) ? id : (list.find((p) => p.isThisDevice) || list[0]).id;
}
export function setActive(storage, id) {
  try {
    storage.setItem(`${PREFIX}profile.active`, JSON.stringify(id));
  } catch {
    // egal
  }
}
export const active = (storage) => profiles(storage).find((p) => p.id === activeId(storage));

export function geneReportOf(storage,id) { return read(storage,'genberichte',{})?.[id] || null; }
export function daysOf(storage, id) { return cleanDays(read(storage, 'profiledays', {})?.[id] || []); }
export function dayValuesOf(storage, id) { return webDays(daysOf(storage, id)); }
export function heartOf(storage, id, key) { return heartSamples(daysOf(storage, id), key); }
export function addDays(storage, id, days) {
  const all = read(storage, 'profiledays', {}) || {}, old = new Map(daysOf(storage,id).map(d=>[d.date,d]));
  let added=0;
  for(const d of cleanDays(days)) { const previous=old.get(d.date); if(!previous)added++;
    if(!previous || !previous.syncedAt || !d.syncedAt || Date.parse(d.syncedAt)>=Date.parse(previous.syncedAt)) old.set(d.date,{...previous,...d}); }
  all[id]=[...old.values()].sort((a,b)=>a.date.localeCompare(b.date));
  if(!write(storage,'profiledays',all))throw new Error('Speicher voll – Tagesdaten nicht gespeichert.');
  return added;
}

// ---------- Profil-Datei „henda-profil“ ----------

export const BUNDLE_FORMAT = 'henda-profil';
export const BUNDLE_VERSION = 1;

/** Liest eine Profil-Datei der App: {profile, labs, body, dna, notes, findings, links}. findings fehlt = null. */
export function parseBundle(input) {
  let d;
  try {
    d = typeof input === 'string' ? JSON.parse(input) : input;
  } catch {
    throw new Error('Die Profil-Datei ist beschädigt oder unvollständig.');
  }
  if (!isObj(d) || typeof d.format !== 'string' || !isObj(d.profile)) throw new Error('Die Profil-Datei ist beschädigt oder unvollständig.');
  if (d.format !== BUNDLE_FORMAT) throw new Error('Das ist keine Henda-Profil-Datei.');
  const version = Number.isInteger(d.version) ? d.version : 1;
  if (version > BUNDLE_VERSION) throw new Error(`Die Profil-Datei hat Version ${version} – bitte Henda aktualisieren.`);
  const profile = normalizeProfile(d.profile);
  const labs = (Array.isArray(d.labs) ? d.labs : [])
    .filter((e) => isObj(e) && typeof e.key === 'string' && typeof e.date === 'string' && fin(e.value))
    .map((e) => L.clean({ id: String(e.id || `${e.date}-${e.key}`), date: e.date, key: e.key, value: e.value, name: e.name, group: e.group, unit: e.unit, refMin: e.refMin, refMax: e.refMax, refText: e.refText, rating: e.rating, lab: e.lab, note: e.note, display: e.display }));
  return { profile, labs, genbericht: isObj(d.genbericht)?d.genbericht:null, days: cleanDays(d.days).map(day=>({...day,...(isObj(d.webMetrics?.[day.date])?{webMetrics:d.webMetrics[day.date]}:{})})), body: Array.isArray(d.body) ? d.body : [], dna: isObj(d.dna) ? d.dna : null, notes: typeof d.notes === 'string' ? d.notes : null, herkunft: normalizeOrigin(d.herkunft),
    findings: Array.isArray(d.findings) ? d.findings.filter(isObj) : null, links: Array.isArray(d.links) ? d.links.filter(isObj) : [], scans: Array.isArray(d.scans) ? d.scans.filter(isObj) : null };
}

/** Profil-Datei erzeugen (isThisDevice und aiSharing immer false, wie in der App). */
export function makeBundle(profile, labs, { dna = null, notes = null, body = [], herkunft = null, findings = [], links = [], scans = [], days = [], genbericht = null } = {}) {
  return {
    format: BUNDLE_FORMAT,
    version: BUNDLE_VERSION,
    exportedAt: new Date().toISOString().replace(/\.\d{3}Z$/, 'Z'),
    app: 'Henda',
    profile: { ...strip(normalizeProfile(profile)), isThisDevice: false, aiSharing: false },
    labs: labs.filter((l) => !l.legacy).map(({ profileId, legacy, ...l }) => l),
    body: body.map(normalizeBody).filter(Boolean),
    ...(dna ? { dna } : {}),
    ...(genbericht ? { genbericht } : {}),
    ...(normalizeOrigin(herkunft) ? { herkunft: normalizeOrigin(herkunft) } : {}),
    ...(notes ? { notes } : {}),
    ...(findings.length ? { findings, links } : {}),
    ...(scans.length ? { scans } : {}),
    ...(days.length ? { days: cleanDays(days) } : {}),
  };
}

/** Wie PersonProfile.merge: vorhandene Angaben nicht durch leere überschreiben. */
export function mergeProfile(mine, other) {
  const p = { ...mine };
  if (other.name) p.name = other.name;
  if (other.birthday) p.birthday = other.birthday;
  if (Number.isInteger(other.ageYears)) p.ageYears = other.ageYears;
  if (other.sex !== 'unspecified') p.sex = other.sex;
  if (fin(other.heightCm)) p.heightCm = other.heightCm;
  if (fin(other.weightKg)) p.weightKg = other.weightKg;
  if (other.goals.length) p.goals = other.goals;
  for (const k of ['goalNote', 'diagnoses', 'medications', 'allergiesNote', 'foodLikes', 'foodDislikes', 'notes']) if (other[k].trim()) p[k] = other[k];
  if (other.avoid.length) p.avoid = other.avoid;
  if (other.conditions.length) p.conditions = other.conditions;
  if (other.restrictions.length) p.restrictions = other.restrictions;
  if (other.medicationList.length) p.medicationList = other.medicationList;
  if (other.diet !== 'omnivore') p.diet = other.diet;
  return p;
}

/** Profil-Datei übernehmen: gleiches Profil (id, sonst Name) aktualisieren oder neu anlegen. */
export function importBundle(storage, bundle) {
  const list = profiles(storage);
  const name = bundle.profile.name.trim().toLowerCase();
  const matchingNames = list.filter((p) => !p.isThisDevice && p.name.trim().toLowerCase() === name);
  const birthdays=bundle.profile.birthday?list.filter(p=>!p.isThisDevice&&p.birthday===bundle.profile.birthday&&(p.sex==='unspecified'||bundle.profile.sex==='unspecified'||p.sex===bundle.profile.sex)):[];
  const existing = list.find((p) => p.id === bundle.profile.id) || (birthdays.length===1?birthdays[0]:null) || (matchingNames.length === 1 ? matchingNames[0] : null);
  let target;
  if (existing) target = mergeProfile(existing, bundle.profile);
  else {
    target = { ...bundle.profile };
    if (list.some((p) => p.id === target.id)) target.id = uuid();
  }
  saveProfile(storage, target);
  if(bundle.genbericht) { const reports=read(storage,'genberichte',{})||{};reports[target.id]=bundle.genbericht; if(!write(storage,'genberichte',reports))throw new Error('Speicher voll – DNA-Bericht nicht gespeichert.'); }
  const r = upsertLabs(storage, target.id, bundle.labs);
  const dayAdded = bundle.days?.length ? addDays(storage, target.id, bundle.days) : 0;
  const bodyAdded = addBody(storage, target.id, bundle.body || []);
  let dna = false;
  if (bundle.dna && target.id !== deviceId(storage)) {
    const all = read(storage, 'dna', {}) || {};
    all[target.id] = bundle.dna;
    write(storage, 'dna', all);
    dna = true;
  }
  if (bundle.notes && bundle.notes.trim() && !target.notes.includes(bundle.notes.trim())) {
    saveProfile(storage, { ...target, notes: target.notes ? `${target.notes}\n\n${bundle.notes.trim()}` : bundle.notes.trim() });
  }
  if (bundle.findings || bundle.scans) {
    // Nur ersetzen, was die Datei mitbringt.
    const old = findingsOf(storage, target.id);
    setFindings(storage, target.id, { findings: bundle.findings || old.findings, links: bundle.findings ? bundle.links : old.links, scans: bundle.scans || old.scans });
  }
  const parts = [existing ? `Profil „${target.name}“ aktualisiert` : `Profil „${target.name}“ angelegt`];
  if (bundle.days?.length) parts.push(`${bundle.days.length} Tagesdatensätze mit Schlaf und Puls (${dayAdded} neu)`);
  if (r.added) parts.push(`${r.added} Laborwerte neu`);
  if (r.updated) parts.push(`${r.updated} aktualisiert`);
  if (bodyAdded) parts.push(`${bodyAdded} Messungen`);
  if (dna) parts.push('Gen-Varianten');
  const herkunft = Boolean(bundle.herkunft) && setOrigin(storage, target.id, bundle.herkunft);
  if (herkunft) parts.push('Herkunft');
  else if (bundle.herkunft) parts.push('Herkunft nicht gespeichert (Speicher voll)');
  if (bundle.findings?.length) parts.push(`${bundle.findings.length} Befunde`);
  if (bundle.scans?.length) parts.push(`${bundle.scans.length} Körperanalysen`);
  return { id: target.id, created: !existing, added: r.added, updated: r.updated, bodyAdded, dayAdded, dna, herkunft, text: `${parts.join(', ')}.` };
}
