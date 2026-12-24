// Apple Health → Henda über einen iOS-Kurzbefehl.
// Ehrlich: Eine Webseite kann Apple Health NICHT selbst lesen (das erlaubt Apple nur
// echten Apps). Der Kurzbefehl „Henda Sync“ liest die Werte auf dem iPhone und gibt sie
// als Text an diese Seite weiter (über die Adresse oder die Zwischenablage).
//
// Textformat, eine Zeile je Messwert (Trenner ; oder Tab):
//   typ;start;wert[;ende[;quelle]]
// typ:   rhr, hrv, hr, steps, sleep, vo2, resp, spo2, walkhr, temp, weight, energy
//        (deutsche Namen wie „Ruhepuls“ oder „Schritte“ gehen auch)
// start/ende: ISO 8601 (empfohlen) oder deutsch „13.12.2026, 07:12“
// wert:  Zahl (Komma oder Punkt; Einheiten dahinter werden ignoriert),
//        bei sleep die Schlafphase („Kern“, „Tief“, „REM“, „Wach“, „Im Bett“, „Schlafend“)
// Reine Rechenfunktionen ohne Browser-Zugriff – testbar mit node --test.

import { dayKey } from './core.js';

const fin = Number.isFinite;
const median = (xs) => {
  const a = xs.filter(fin).sort((x, y) => x - y);
  if (!a.length) return null;
  const m = a.length >> 1;
  return a.length % 2 ? a[m] : (a[m - 1] + a[m]) / 2;
};

const TYPES = {
  rhr: ['rhr', 'ruhepuls', 'ruheherzfrequenz', 'restingheartrate'],
  hrv: ['hrv', 'sdnn', 'herzfrequenzvariabilität', 'herzfrequenzvariabilitaet', 'heartratevariability'],
  hr: ['hr', 'puls', 'herzfrequenz', 'heartrate'],
  steps: ['steps', 'schritte'],
  sleep: ['sleep', 'schlaf', 'schlafanalyse', 'sleepanalysis'],
  vo2: ['vo2', 'vo2max', 'cardiofitness', 'cardiofitness'],
  resp: ['resp', 'atemfrequenz', 'respiratoryrate'],
  spo2: ['spo2', 'blutsauerstoff', 'sauerstoffsättigung', 'oxygensaturation'],
  walkhr: ['walkhr', 'gehpuls', 'gehherzfrequenz', 'walkingheartrate', 'durchschnittlichegehherzfrequenz'],
  temp: ['temp', 'handgelenktemperatur', 'wristtemperature', 'handgelenktemperaturbeimschlafen'],
  weight: ['weight', 'gewicht', 'körpergewicht', 'koerpergewicht', 'bodymass'],
  energy: ['energy', 'kcal', 'aktiveenergie', 'activeenergy'],
};
const TYPE_OF = Object.fromEntries(Object.entries(TYPES).flatMap(([k, names]) => names.map((n) => [n, k])));
const normName = (s) => String(s || '').toLowerCase().replace(/[^a-zäöüß0-9]/g, '');

const MONTHS = { jan: 1, feb: 2, mär: 3, mar: 3, mrz: 3, apr: 4, mai: 5, may: 5, jun: 6, jul: 7, aug: 8, sep: 9, okt: 10, oct: 10, nov: 11, dez: 12, dec: 12 };

/** Datum aus ISO oder deutscher Schreibweise → Millisekunden (lokale Zeit) oder null. */
export function parseWhen(input) {
  const s = String(input || '').trim();
  if (!s) return null;
  if (/^\d{4}-\d{2}-\d{2}/.test(s)) {
    const t = Date.parse(s.replace(' ', 'T'));
    return fin(t) ? t : null;
  }
  let m = s.match(/^(\d{1,2})\.(\d{1,2})\.(\d{2,4})(?:[,\s]+(?:um\s+)?(\d{1,2}):(\d{2})(?::(\d{2}))?)?/);
  if (!m) {
    const n = s.match(/^(\d{1,2})\.?\s+([A-Za-zäÄ]{3})[a-zä]*\.?\s+(\d{4})(?:[,\s]+(?:um\s+)?(\d{1,2}):(\d{2})(?::(\d{2}))?)?/);
    if (!n) return null;
    const mon = MONTHS[n[2].toLowerCase()];
    if (!mon) return null;
    m = [n[0], n[1], String(mon), n[3], n[4], n[5], n[6]];
  }
  let y = Number(m[3]);
  if (y < 100) y += 2000;
  const d = new Date(y, Number(m[2]) - 1, Number(m[1]), Number(m[4] || 0), Number(m[5] || 0), Number(m[6] || 0));
  return fin(d.getTime()) ? d.getTime() : null;
}

/** Erste Zahl im Text (deutsches Komma erlaubt) oder null. */
export function parseNumber(input) {
  const m = String(input ?? '').replace(/ /g, ' ').match(/-?\d+(?:[.,]\d+)?/);
  return m ? Number(m[0].replace(',', '.')) : null;
}

/** Schlafphase → deep | rem | core | asleep | awake | inbed | null */
export function sleepStage(input) {
  const s = normName(input);
  if (!s) return null;
  if (/tief|deep/.test(s)) return 'deep';
  if (/rem/.test(s)) return 'rem';
  if (/kern|core|leicht|light/.test(s)) return 'core';
  if (/wach|awake/.test(s)) return 'awake';
  if (/bett|inbed/.test(s)) return 'inbed';
  if (/schlaf|asleep|unspecified|nichtangegeben/.test(s)) return 'asleep';
  return null;
}

const minutesOfDay = (ms) => {
  const d = new Date(ms);
  return d.getHours() * 60 + d.getMinutes();
};

/** Nacht-Zuordnung: Tag des Aufwachens. Nickerchen (Ende 12–18 Uhr) zählen nicht. */
const nightKey = (end) => {
  const h = new Date(end).getHours();
  if (h >= 12 && h < 18) return null;
  return dayKey(end + 6 * 3600000);
};

/**
 * Text aus dem Kurzbefehl → {days:{Datum:{rhr,hrvSdnn,steps,…}}, minutes:{Datum:[[minute,bpm]]}, lines, used, skipped, from, to}
 * Schritte/Energie: je Tag zählt nur die Quelle mit der größten Summe (iPhone und Uhr zählen sonst doppelt).
 * Schlaf: je Nacht die Quelle mit den meisten Schlafminuten (Uhr statt iPhone-Bettzeit).
 */
export function parseAppleText(text) {
  const lines = String(text || '').split(/\r?\n/).map((l) => l.trim()).filter(Boolean);
  const per = {}; // key → {rhr:[], hrv:[], …}
  const sums = {}; // key → type → source → sum
  const sleep = {}; // key → source → [{start,end,stage}]
  const naps = {}; // key → source → [{start,end,stage}]
  const hrMin = {}; // minute → [bpm]
  let used = 0;
  let skipped = 0;
  let from = Infinity;
  let to = -Infinity;
  const bucket = (k) => (per[k] ||= {});
  for (const line of lines) {
    const parts = line.split(/\t|;|\|/).map((p) => p.trim());
    const type = TYPE_OF[normName(parts[0])];
    const start = parseWhen(parts[1]);
    if (!type || start === null) {
      skipped++;
      continue;
    }
    const end = parseWhen(parts[3]) ?? start;
    const source = parts[4] || '';
    from = Math.min(from, start);
    to = Math.max(to, end);
    if (type === 'sleep') {
      const stage = sleepStage(parts[2]);
      const key = nightKey(end);
      if (stage && !key && end > start) {
        // Nickerchen (Ende 12–18 Uhr): nur für die Schlaf-Detailseite merken (Web 1.6).
        ((naps[dayKey(end)] ||= {})[source] ||= []).push({ start, end, stage });
        used++;
        continue;
      }
      if (!stage || !key || end <= start) {
        skipped++;
        continue;
      }
      ((sleep[key] ||= {})[source] ||= []).push({ start, end, stage });
      used++;
      continue;
    }
    let v = parseNumber(parts[2]);
    if (v === null) {
      skipped++;
      continue;
    }
    const key = dayKey(start);
    if (type === 'steps' || type === 'energy') {
      const t = ((sums[key] ||= {})[type] ||= {});
      t[source] = (t[source] || 0) + v;
    } else if (type === 'hr') {
      if (v < 25 || v > 250) {
        skipped++;
        continue;
      }
      (hrMin[Math.floor(start / 60000)] ||= []).push(v);
    } else {
      if (type === 'spo2' && v <= 1) v *= 100;
      (bucket(key)[type] ||= []).push(v);
    }
    used++;
  }

  const days = {};
  const day = (k) => (days[k] ||= { src: 'apple' });
  const r1 = (v) => (fin(v) ? Math.round(v * 10) / 10 : null);
  for (const [k, b] of Object.entries(per)) {
    const d = day(k);
    if (b.rhr) d.rhr = r1(median(b.rhr));
    if (b.hrv) d.hrvSdnn = r1(median(b.hrv));
    if (b.vo2) d.vo2max = r1(Math.max(...b.vo2));
    if (b.resp) d.resp = r1(median(b.resp));
    if (b.spo2) d.spo2 = r1(median(b.spo2));
    if (b.walkhr) d.walkHR = r1(median(b.walkhr));
    if (b.temp) d.wristTemp = Math.round(median(b.temp) * 100) / 100;
    if (b.weight) d.weightKg = r1(b.weight[b.weight.length - 1]);
  }
  for (const [k, t] of Object.entries(sums)) {
    const d = day(k);
    if (t.steps) d.steps = Math.round(Math.max(...Object.values(t.steps)));
    if (t.energy) d.activeKcal = Math.round(Math.max(...Object.values(t.energy)));
  }
  const ASLEEP = new Set(['deep', 'rem', 'core', 'asleep']);
  for (const [k, bySource] of Object.entries(sleep)) {
    let best = null;
    for (const segs of Object.values(bySource)) {
      const asleep = segs.filter((s) => ASLEEP.has(s.stage)).sort((a, b) => a.start - b.start);
      // Überlappungen innerhalb einer Quelle nicht doppelt zählen.
      let total = 0;
      let cursor = -Infinity;
      for (const s of asleep) {
        const st = Math.max(s.start, cursor);
        if (s.end > st) total += s.end - st;
        cursor = Math.max(cursor, s.end);
      }
      if (!best || total > best.total) best = { total, asleep, segs };
    }
    if (!best || !best.asleep.length) continue;
    const mins = (stage) => Math.round(best.segs.filter((s) => s.stage === stage).reduce((s, x) => s + (x.end - x.start), 0) / 60000);
    const d = day(k);
    d.sleepMin = Math.round(best.total / 60000);
    const hasStages = best.asleep.some((s) => s.stage !== 'asleep');
    if (hasStages) {
      d.deepMin = mins('deep');
      d.remMin = mins('rem');
    }
    d.onsetMin = minutesOfDay(best.asleep[0].start);
    d.wakeMin = minutesOfDay(Math.max(...best.asleep.map((s) => s.end)));
    // Web 1.6: Phasen der Nacht kompakt [Startminute, Endminute, Code] für Hypnogramm/Schlafdetail.
    d.sleepSegs = segCodes(best.segs);
  }
  for (const [k, bySource] of Object.entries(naps)) {
    let best = null;
    for (const segs of Object.values(bySource)) {
      const total = segs.filter((s) => ASLEEP.has(s.stage)).reduce((a, s) => a + (s.end - s.start), 0);
      if (!best || total > best.total) best = { total, segs };
    }
    if (best && best.total >= 10 * 60000) day(k).napSegs = segCodes(best.segs);
  }
  const minutes = {};
  for (const [m, list] of Object.entries(hrMin)) {
    const t = Number(m) * 60000;
    (minutes[dayKey(t)] ||= []).push([Number(m), Math.round(list.reduce((s, x) => s + x, 0) / list.length)]);
  }
  for (const list of Object.values(minutes)) list.sort((a, b) => a[0] - b[0]);
  return { days, minutes, lines: lines.length, used, skipped, from: fin(from) ? from : null, to: fin(to) ? to : null };
}

const SEG_CODE = { deep: 'd', rem: 'r', core: 'l', asleep: 's', awake: 'w', inbed: 'b' };
function segCodes(segs) {
  return segs
    .slice()
    .sort((a, b) => a.start - b.start)
    .map((s) => [Math.floor(s.start / 60000), Math.ceil(s.end / 60000), SEG_CODE[s.stage]])
    .filter((s) => s[2] && s[1] > s[0]);
}

/** Neue Apple-Tage in vorhandene einfügen (neuere Werte gewinnen je Feld). */
export function mergeAppleDays(prev = {}, next = {}) {
  const out = { ...prev };
  for (const [k, d] of Object.entries(next)) out[k] = { ...(out[k] || {}), ...d };
  return out;
}

/** Text aus der Adresse holen: #apple=… (URL-kodiert oder base64url mit Präfix b64:). */
export function textFromHash(hash) {
  const m = String(hash || '').match(/^#?apple=([\s\S]*)$/);
  if (!m) return null;
  let raw = m[1];
  try {
    raw = decodeURIComponent(raw.replace(/\+/g, '%20'));
  } catch {
    // schon dekodiert
  }
  if (raw.startsWith('b64:')) {
    const b = raw.slice(4).replace(/-/g, '+').replace(/_/g, '/');
    const bin = atob(b + '='.repeat((4 - (b.length % 4)) % 4));
    raw = new TextDecoder().decode(Uint8Array.from(bin, (c) => c.charCodeAt(0)));
  }
  return raw;
}
