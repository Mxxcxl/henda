// Google Health API (v4) direkt aus dem Browser – EXPERIMENTELL.
// Anmeldung über Google Identity Services (Token-Client, ohne Client-Secret):
// Der Zugang gilt etwa eine Stunde, danach erneut „Mit Google verbinden“.
// Ob Google den Abruf aus dem Browser erlaubt (CORS), ist nicht geprüft –
// schlägt es fehl, zeigt die App den Fehler und alles andere läuft weiter.

import { dayKey, toMinutes } from './core.js';

const BASE = 'https://health.googleapis.com/v4';
export const SCOPES = [
  'https://www.googleapis.com/auth/googlehealth.activity_and_fitness.readonly',
  'https://www.googleapis.com/auth/googlehealth.health_metrics_and_measurements.readonly',
  'https://www.googleapis.com/auth/googlehealth.sleep.readonly',
  'https://www.googleapis.com/auth/googlehealth.profile.readonly',
];

let token = null; // {value, expires}
try {
  token = JSON.parse(sessionStorage.getItem('vc.google.token') || 'null');
} catch {
  token = null;
}

export const isSignedIn = () => Boolean(token && token.expires > Date.now() + 60000);
export const tokenExpires = () => (token ? token.expires : null);

export function signOut() {
  if (token && window.google?.accounts?.oauth2) window.google.accounts.oauth2.revoke(token.value, () => {});
  token = null;
  sessionStorage.removeItem('vc.google.token');
}

function loadGIS() {
  if (window.google?.accounts?.oauth2) return Promise.resolve();
  return new Promise((resolve, reject) => {
    const s = document.createElement('script');
    s.src = 'https://accounts.google.com/gsi/client';
    s.async = true;
    s.onload = () => resolve();
    s.onerror = () => reject(new Error('Google-Anmeldung konnte nicht geladen werden (keine Verbindung?).'));
    document.head.appendChild(s);
  });
}

/** Muss aus einem Tippen heraus aufgerufen werden (Pop-up-Regel). */
export async function signIn(clientId) {
  if (!clientId) throw new Error('Zuerst die OAuth-Client-ID unter „Google Health“ eintragen.');
  await loadGIS();
  return new Promise((resolve, reject) => {
    const client = window.google.accounts.oauth2.initTokenClient({
      client_id: clientId.trim(),
      scope: SCOPES.join(' '),
      callback: (resp) => {
        if (resp.error) {
          reject(new Error(`Google: ${resp.error_description || resp.error}`));
          return;
        }
        token = { value: resp.access_token, expires: Date.now() + Number(resp.expires_in || 3600) * 1000 };
        sessionStorage.setItem('vc.google.token', JSON.stringify(token));
        resolve();
      },
      error_callback: (err) => reject(new Error(`Google-Anmeldung abgebrochen (${err?.type || 'unbekannt'}).`)),
    });
    client.requestAccessToken({ prompt: '' });
  });
}

// ---------- Abruf ----------

const snake = (camel) => camel.replace(/[A-Z]/g, (c) => `_${c.toLowerCase()}`);
const pad = (n) => String(n).padStart(2, '0');
const civilDate = (d) => dayKey(d);
const physical = (d) => new Date(d).toISOString().replace(/\.\d{3}Z$/, 'Z');

let lastRequest = 0;
const workingVariant = {};

async function getJSON(path, params) {
  if (!isSignedIn()) throw new Error('Nicht mit Google verbunden (oder Zugang abgelaufen).');
  const wait = lastRequest + 250 - Date.now();
  if (wait > 0) await new Promise((r) => setTimeout(r, wait));
  lastRequest = Date.now();
  const url = `${BASE}${path}?${new URLSearchParams(params)}`;
  let res;
  try {
    res = await fetch(url, { headers: { Authorization: `Bearer ${token.value}` } });
  } catch (e) {
    const err = new Error('Abruf blockiert – vermutlich erlaubt Google den Zugriff direkt aus dem Browser nicht (CORS) oder es gibt keine Verbindung.');
    err.status = 0;
    throw err;
  }
  const text = await res.text();
  if (!res.ok) {
    let message = text.slice(0, 300);
    try {
      message = JSON.parse(text).error?.message || message;
    } catch {
      // Text bleibt
    }
    const err = new Error(`HTTP ${res.status}: ${message}`);
    err.status = res.status;
    throw err;
  }
  return text ? JSON.parse(text) : {};
}

async function fetchPaginated(type, filter, reconcile) {
  const out = [];
  let pageToken = null;
  let pages = 0;
  do {
    const params = { filter, pageSize: '1000' };
    if (pageToken) params.pageToken = pageToken;
    const json = await getJSON(`/users/me/dataTypes/${type}/dataPoints${reconcile ? ':reconcile' : ''}`, params);
    out.push(...(json.dataPoints || json.data_points || []));
    pageToken = json.nextPageToken || null;
    pages += 1;
  } while (pageToken && pages < 60);
  return out;
}

/** Probiert reconcile → list → list nur mit Startfilter (wie die iPhone-App). */
async function fetchRaw(type, payloadKey, filterField, start, end, format) {
  const field = `${snake(payloadKey)}.${filterField}`;
  const fmt = format === 'date' ? civilDate : physical;
  const range = `${field} >= "${fmt(start)}" AND ${field} <= "${fmt(end)}"`;
  const from = `${field} >= "${fmt(start)}"`;
  const variants = workingVariant[type] ? [workingVariant[type]] : ['reconcile', 'list', 'from'];
  let lastError = null;
  for (const v of variants) {
    try {
      const points = await fetchPaginated(type, v === 'from' ? from : range, v === 'reconcile');
      workingVariant[type] = v;
      return points;
    } catch (e) {
      if (e.status === 400 || e.status === 404) {
        lastError = e;
        continue;
      }
      throw e;
    }
  }
  throw lastError || new Error('Kein Lesepfad funktionierte.');
}

/** Tolerante Suche nach dem ersten passenden Schlüssel (Breitensuche, Tiefe 4). */
export function findKey(obj, keys) {
  for (const key of keys) {
    const queue = [[obj, 0]];
    while (queue.length) {
      const [cur, level] = queue.shift();
      if (level > 4 || cur === null || typeof cur !== 'object') continue;
      if (!Array.isArray(cur) && key in cur) return cur[key];
      const values = Array.isArray(cur) ? cur.slice(0, 20) : Object.values(cur);
      for (const v of values) queue.push([v, level + 1]);
    }
  }
  return undefined;
}

const num = (v) => (typeof v === 'number' ? v : typeof v === 'string' && v !== '' && !Number.isNaN(Number(v)) ? Number(v) : null);

function civil(v) {
  if (typeof v === 'string' && v.length >= 10) return v.slice(0, 10);
  if (v && typeof v === 'object' && v.year) return `${v.year}-${pad(v.month)}-${pad(v.day)}`;
  return null;
}

function toDate(v) {
  if (typeof v !== 'string') return null;
  const t = Date.parse(v);
  return Number.isNaN(t) ? null : t;
}

async function daily(type, payloadKey, valueKeys, start, end) {
  const points = await fetchRaw(type, payloadKey, 'date', start, end, 'date');
  const out = {};
  for (const p of points) {
    const payload = p[payloadKey] || p;
    const value = num(findKey(payload, valueKeys));
    if (value === null) continue;
    let key = civil(findKey(payload, ['date']));
    if (!key) {
      const t = toDate(findKey(payload, ['physicalTime', 'startTime']));
      if (t) key = dayKey(t);
    }
    if (key) out[key] = value;
  }
  return out;
}

async function samples(type, payloadKey, valueKeys, start, end, filterField = 'sample_time.physical_time') {
  const points = await fetchRaw(type, payloadKey, filterField, start, end, 'physical');
  const out = [];
  for (const p of points) {
    const payload = p[payloadKey] || p;
    const value = num(findKey(payload, valueKeys));
    const t = toDate(findKey(payload, ['physicalTime', 'startTime', 'time', 'endTime']));
    if (value !== null && t !== null && t >= start && t < end) out.push({ t, value });
  }
  return out.sort((a, b) => a.t - b.t);
}

export function parseSleep(point) {
  const payload = point.sleep || point;
  const interval = payload.interval || {};
  const start = toDate(interval.startTime) ?? toDate(findKey(payload, ['startTime']));
  const end = toDate(interval.endTime) ?? toDate(findKey(payload, ['endTime']));
  if (!start || !end || end <= start) return null;
  const summary = payload.summary || {};
  let asleep = num(findKey(summary, ['minutesAsleep', 'totalMinutesAsleep']));
  if (asleep === null) asleep = ((end - start) / 60000) * 0.92;
  return { start, end, minutesAsleep: asleep, isMain: Boolean(payload.isMainSleep) };
}

/**
 * Lädt die letzten 14 Tage. Jeder Teil einzeln: Ein Fehler stoppt die anderen
 * nicht. Ergebnis: {days, log:[{what, ok, detail}]}.
 */
export async function sync(previousDays = {}) {
  const end = Date.now();
  const start = end - 14 * 86400000;
  const days = { ...previousDays };
  const log = [];
  const day = (key) => (days[key] = days[key] || {});

  const step = async (what, fn) => {
    try {
      const detail = await fn();
      log.push({ what, ok: true, detail });
    } catch (e) {
      log.push({ what, ok: false, detail: e.message });
    }
  };

  await step('Ruhepuls', async () => {
    const values = await daily('daily-resting-heart-rate', 'dailyRestingHeartRate', ['beatsPerMinute', 'bpm', 'value'], start, end);
    Object.entries(values).forEach(([k, v]) => (day(k).restingHR = v));
    return `${Object.keys(values).length} Tage`;
  });
  await step('HRV', async () => {
    const values = await daily('daily-heart-rate-variability', 'dailyHeartRateVariability', ['rmssdMilliseconds', 'rmssd', 'milliseconds', 'value'], start, end);
    Object.entries(values).forEach(([k, v]) => (day(k).hrv = v));
    return `${Object.keys(values).length} Tage`;
  });
  await step('Schritte', async () => {
    const list = await samples('steps', 'steps', ['count', 'steps', 'value'], start, end, 'interval.start_time');
    const byDay = {};
    list.forEach((s) => (byDay[dayKey(s.t)] = (byDay[dayKey(s.t)] || 0) + s.value));
    Object.entries(byDay).forEach(([k, v]) => (day(k).steps = Math.round(v)));
    return `${Object.keys(byDay).length} Tage`;
  });
  await step('Schlaf', async () => {
    const points = await fetchRaw('sleep', 'sleep', 'interval.end_time', start, end, 'physical');
    const sessions = points.map(parseSleep).filter(Boolean);
    for (const s of sessions) {
      const d = day(dayKey(s.end));
      d.sleep = (d.sleep || []).filter((x) => x.start !== s.start).concat([{ start: s.start, end: s.end }]);
      d.sleepMinutes = (d.sleep || []).reduce((a, x) => a + (x.end - x.start) / 60000, 0);
      if (s.isMain || !d.mainSleepMinutes) d.mainSleepMinutes = s.minutesAsleep;
    }
    return `${sessions.length} Nächte`;
  });
  await step('Puls heute', async () => {
    const midnight = new Date();
    midnight.setHours(0, 0, 0, 0);
    const list = await samples('heart-rate', 'heartRate', ['beatsPerMinute', 'bpm', 'value'], midnight.getTime(), end);
    const minutes = toMinutes(list.map((s) => ({ t: s.t, bpm: s.value })));
    day(dayKey(end)).hrMinutes = minutes.map((m) => [Math.floor(m.t / 60000), m.bpm]);
    return `${minutes.length} Minuten`;
  });
  return { days, log };
}
