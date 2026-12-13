// Gesundheitsprofil: lokale Importe (WHOOP-Export, DNA-Rohdaten), Frühwarnsystem,
// Gewohnheits-Check, Schlafrhythmus, Belastung (ACWR) und priorisierte Empfehlungen.
// Reine Rechenfunktionen ohne Browser-Zugriff – testbar mit node --test.
// Alle Daten bleiben auf dem Gerät; hier stehen keine persönlichen Werte.

// ---------- Hilfen ----------

export const median = (xs) => {
  const a = xs.filter(Number.isFinite).sort((x, y) => x - y);
  if (!a.length) return null;
  const m = a.length >> 1;
  return a.length % 2 ? a[m] : (a[m - 1] + a[m]) / 2;
};
const mean = (xs) => (xs.length ? xs.reduce((s, x) => s + x, 0) / xs.length : null);
const variance = (xs) => {
  if (xs.length < 2) return 0;
  const m = mean(xs);
  return xs.reduce((s, x) => s + (x - m) ** 2, 0) / (xs.length - 1);
};
const num = (v) => {
  if (v === undefined || v === null) return null;
  const s = String(v).trim().replace(',', '.');
  if (s === '') return null;
  const n = Number(s);
  return Number.isFinite(n) ? n : null;
};
const pad = (n) => String(n).padStart(2, '0');
export const clockFromMinutes = (m) => {
  const x = ((Math.round(m) % 1440) + 1440) % 1440;
  return `${pad(Math.floor(x / 60))}:${pad(x % 60)}`;
};

/** CSV mit Anführungszeichen, Kommas und Zeilenumbrüchen in Feldern. */
export function parseCSV(text) {
  const rows = [];
  let row = [];
  let field = '';
  let q = false;
  const s = String(text).replace(/^﻿/, '');
  for (let i = 0; i < s.length; i++) {
    const c = s[i];
    if (q) {
      if (c === '"' && s[i + 1] === '"') {
        field += '"';
        i++;
      } else if (c === '"') q = false;
      else field += c;
    } else if (c === '"') q = true;
    else if (c === ',') {
      row.push(field);
      field = '';
    } else if (c === '\n' || c === '\r') {
      if (c === '\r' && s[i + 1] === '\n') i++;
      row.push(field);
      field = '';
      if (row.length > 1 || row[0] !== '') rows.push(row);
      row = [];
    } else field += c;
  }
  if (field !== '' || row.length) {
    row.push(field);
    if (row.length > 1 || row[0] !== '') rows.push(row);
  }
  return rows;
}

// ---------- WHOOP-Export ----------

const COLS = {
  cycleStart: /^(startzeit des zyklus|cycle start time)/i,
  cycleEnd: /^(endzeit des zyklus|cycle end time)/i,
  recovery: /erholungswert|recovery score/i,
  rhr: /ruheherzfrequenz|resting heart rate/i,
  hrv: /herzfrequenzvariabilit|heart rate variability/i,
  skin: /hauttemperatur|skin temp/i,
  spo2: /blutsauerstoff|blood oxygen/i,
  strain: /^(tagesbelastung|day strain)/i,
  onset: /^(beginn des schlafs|sleep onset)/i,
  wake: /^(beginn des aufwachens|wake onset)/i,
  resp: /atemfrequenz|respiratory rate/i,
  sleepMin: /^(schlafdauer|asleep duration)/i,
  deep: /tiefschlaf|deep \(sws\)/i,
  rem: /rem-schlaf|rem duration/i,
  consistency: /schlafbeständigkeit|sleep consistency/i,
  wStart: /^(startzeit des trainings|workout start time)/i,
  wEnd: /^(endzeit des trainings|workout end time)/i,
  wDur: /^(dauer \(min|duration \(min)/i,
  wName: /^(name der aktivität|activity name)/i,
  wStrain: /^(aktivitätsbelastung|activity strain)/i,
  wAvg: /^(durchschnittliche hf|average hr)/i,
  wMax: /^(max hf|max hr)/i,
  question: /^(fragetext|question text)/i,
  answer: /^(beantwortet mit ja|answered yes)/i,
};

function columns(header) {
  const idx = {};
  header.forEach((h, i) => {
    for (const [k, re] of Object.entries(COLS)) if (idx[k] === undefined && re.test(h.trim())) idx[k] = i;
    const z = h.match(/(?:hf-zone|hr zone)\s*(\d)/i);
    if (z) idx[`z${z[1]}`] = i;
  });
  return idx;
}

/** WHOOP-Zeit „2026-08-31 04:51:19“ (Ortszeit) → Text unverändert, Datum, Minuten seit Mitternacht. */
const whoopTime = (s) => {
  const m = String(s || '').match(/^(\d{4}-\d{2}-\d{2})[ T](\d{2}):(\d{2})/);
  return m ? { raw: String(s).trim(), date: m[1], minutes: Number(m[2]) * 60 + Number(m[3]) } : null;
};

/**
 * Liest eine WHOOP-CSV (deutsch oder englisch). Ergebnis je nach Datei:
 * {kind:'cycles', days:{key:{…}}} | {kind:'workouts', workouts:[…]} | {kind:'journal', journal:[…]} | {kind:'unknown'}
 */
export function parseWhoopCSV(text) {
  const rows = parseCSV(text);
  if (rows.length < 2) return { kind: 'unknown', rows: 0 };
  const c = columns(rows[0]);
  const body = rows.slice(1);
  const get = (r, k) => (c[k] === undefined ? undefined : r[c[k]]);
  if (c.question !== undefined && c.answer !== undefined) {
    const journal = body
      .map((r) => ({ cycleStart: get(r, 'cycleStart')?.trim() || '', cycleEnd: get(r, 'cycleEnd')?.trim() || '', q: (get(r, 'question') || '').trim(), yes: /^(true|ja|yes|1)$/i.test((get(r, 'answer') || '').trim()) }))
      .filter((j) => j.cycleStart && j.q);
    return { kind: 'journal', journal };
  }
  if (c.wStart !== undefined) {
    const workouts = body
      .map((r) => {
        const st = whoopTime(get(r, 'wStart'));
        if (!st) return null;
        const zones = [1, 2, 3, 4, 5].map((i) => num(get(r, `z${i}`)) ?? 0);
        return { start: st.raw, date: st.date, end: whoopTime(get(r, 'wEnd'))?.raw || '', endMinutes: whoopTime(get(r, 'wEnd'))?.minutes ?? null, minutes: num(get(r, 'wDur')), name: (get(r, 'wName') || '').trim(), strain: num(get(r, 'wStrain')), avgHR: num(get(r, 'wAvg')), maxHR: num(get(r, 'wMax')), zones };
      })
      .filter(Boolean);
    return { kind: 'workouts', workouts };
  }
  if (c.rhr !== undefined || c.recovery !== undefined) {
    const days = {};
    for (const r of body) {
      const wake = whoopTime(get(r, 'wake'));
      const start = whoopTime(get(r, 'cycleStart'));
      const key = wake?.date || start?.date;
      if (!key) continue;
      const onset = whoopTime(get(r, 'onset'));
      const d = {
        cycleStart: start?.raw || '',
        recovery: num(get(r, 'recovery')),
        rhr: num(get(r, 'rhr')),
        hrv: num(get(r, 'hrv')),
        skin: num(get(r, 'skin')),
        spo2: num(get(r, 'spo2')),
        strain: num(get(r, 'strain')),
        resp: num(get(r, 'resp')),
        sleepMin: num(get(r, 'sleepMin')),
        deepMin: num(get(r, 'deep')),
        remMin: num(get(r, 'rem')),
        consistency: num(get(r, 'consistency')),
        onset: onset?.raw || '',
        onsetMin: onset?.minutes ?? null,
        wakeMin: wake?.minutes ?? null,
      };
      const filled = Object.values(d).filter((v) => v !== null && v !== '').length;
      if (filled > 1) days[key] = { ...(days[key] || {}), ...d, src: 'whoop' };
    }
    return { kind: 'cycles', days };
  }
  return { kind: 'unknown', rows: body.length };
}

/** Neue Importe idempotent zusammenführen. */
export function mergeHealth(prev, parsed) {
  const next = { days: { ...(prev.days || {}) }, workouts: [...(prev.workouts || [])], journal: [...(prev.journal || [])] };
  if (parsed.kind === 'cycles') for (const [k, d] of Object.entries(parsed.days)) next.days[k] = { ...(next.days[k] || {}), ...d };
  if (parsed.kind === 'workouts') {
    const map = new Map(next.workouts.map((w) => [w.start, w]));
    for (const w of parsed.workouts) map.set(w.start, w);
    next.workouts = [...map.values()].sort((a, b) => a.start.localeCompare(b.start));
  }
  if (parsed.kind === 'journal') {
    const map = new Map(next.journal.map((j) => [`${j.cycleStart}|${j.q}`, j]));
    for (const j of parsed.journal) map.set(`${j.cycleStart}|${j.q}`, j);
    next.journal = [...map.values()];
  }
  return next;
}

// ---------- DNA ----------

/**
 * Kuratierte Varianten (Build 37, Plus-Strang). `alt` ist das Allel, dessen Kopien gezählt werden.
 * texts[n] = Aussage bei n Kopien von `alt`. evidence: stark | mittel | schwach.
 * minCopies: ab so vielen Kopien „achtung“ (Standard 1; 2 bei Varianten, die einfach meist bedeutungslos sind).
 */
export const DNA_PANEL = [
  { rs: 'rs10455872', chr: '6', pos: 161010118, gene: 'LPA', cat: 'Herz', ref: 'A', alt: 'G', evidence: 'mittel', kind: 'risk', texts: ['Keine Kopie der häufigsten Lp(a)-Risikovariante. Lp(a) kann trotzdem hoch sein (KIV-2-Wiederholungen misst kein Chip) – nur der Blutwert zählt.', 'Eine Kopie: Lp(a) im Schnitt deutlich höher. Lp(a) einmal messen lassen.', 'Zwei Kopien: Lp(a) meist stark erhöht. Lp(a) messen lassen.'] },
  { rs: 'rs3798220', chr: '6', pos: 160961137, gene: 'LPA', cat: 'Herz', ref: 'T', alt: 'C', evidence: 'mittel', kind: 'risk', texts: ['Keine Kopie dieser Lp(a)-Variante.', 'Eine Kopie: Lp(a) im Schnitt höher. Lp(a) messen lassen.', 'Zwei Kopien: Lp(a) meist hoch. Lp(a) messen lassen.'] },
  { rs: 'rs10757274', chr: '9', pos: 22096055, gene: '9p21', cat: 'Herz', ref: 'A', alt: 'G', evidence: 'mittel', kind: 'risk', texts: ['Keine Kopie der häufigen Herz-Risikovariante.', 'Eine Kopie (sehr häufig): Herzrisiko grob +15–30 %.', 'Zwei Kopien (jeder Vierte): Herzrisiko grob +30–60 %. Allein klein – andere Risikofaktoren niedrig halten.'] },
  { rs: 'rs12740374', chr: '1', pos: 109817590, gene: 'SORT1', cat: 'Herz', ref: 'G', alt: 'T', evidence: 'mittel', kind: 'good', texts: ['Keine LDL-senkende Variante.', 'Eine Kopie, die LDL eher senkt – günstig.', 'Zwei Kopien, die LDL eher senken – günstig.'] },
  { rs: 'rs6511720', chr: '19', pos: 11202306, gene: 'LDLR', cat: 'Herz', ref: 'G', alt: 'T', evidence: 'mittel', kind: 'good', texts: ['Keine LDL-senkende LDLR-Variante.', 'Eine Kopie, die LDL eher senkt – günstig.', 'Zwei Kopien, die LDL eher senken – günstig.'] },
  { rs: 'rs662799', chr: '11', pos: 116663707, gene: 'APOA5', cat: 'Herz', ref: 'A', alt: 'G', evidence: 'mittel', kind: 'risk', texts: ['Keine Neigung zu hohen Triglyceriden durch APOA5.', 'Eine Kopie: Triglyceride im Schnitt etwas höher.', 'Zwei Kopien: Triglyceride im Schnitt höher – Zucker und Alkohol knapp halten.'] },
  { rs: 'rs6025', chr: '1', pos: 169519049, gene: 'F5 (Faktor-V-Leiden)', cat: 'Herz', ref: 'C', alt: 'T', evidence: 'stark', kind: 'risk', texts: ['Kein Faktor-V-Leiden.', 'Faktor-V-Leiden (eine Kopie): Thromboserisiko erhöht – Arzt informieren (z. B. vor Operationen, langen Flügen).', 'Faktor-V-Leiden (zwei Kopien): Thromboserisiko stark erhöht – mit Arzt besprechen.'] },
  { rs: 'rs1799963', chr: '11', pos: 46761055, gene: 'F2 (Prothrombin)', cat: 'Herz', ref: 'G', alt: 'A', evidence: 'stark', kind: 'risk', texts: ['Keine Prothrombin-Mutation.', 'Prothrombin-Mutation (eine Kopie): Thromboserisiko erhöht – Arzt informieren.', 'Prothrombin-Mutation (zwei Kopien) – mit Arzt besprechen.'] },
  { rs: 'rs1800562', chr: '6', pos: 26093141, gene: 'HFE C282Y', minCopies: 2, cat: 'Nährstoffe', ref: 'G', alt: 'A', evidence: 'stark', kind: 'risk', texts: ['Keine Veranlagung zu Eisenüberladung (C282Y).', 'Träger von C282Y: meist harmlos, Ferritin gelegentlich messen.', 'C282Y zweifach: Risiko für Eisenüberladung (Hämochromatose) – Ferritin und Transferrinsättigung messen lassen.'] },
  { rs: 'rs1799945', chr: '6', pos: 26091179, gene: 'HFE H63D', minCopies: 2, cat: 'Nährstoffe', ref: 'C', alt: 'G', evidence: 'mittel', kind: 'risk', texts: ['Kein H63D.', 'Träger von H63D: meist ohne Bedeutung.', 'H63D zweifach: leicht höhere Eisenwerte möglich – Ferritin messen.'] },
  { rs: 'rs1801133', chr: '1', pos: 11856378, gene: 'MTHFR C677T', minCopies: 2, cat: 'Nährstoffe', ref: 'G', alt: 'A', evidence: 'mittel', kind: 'risk', texts: ['MTHFR 677 normal – kein Methylfolat nötig.', 'Eine Kopie 677T: Enzym etwas langsamer, mit normaler Folatzufuhr ohne Bedeutung.', 'Zwei Kopien 677T: Homocystein kann steigen – Folat (Blattgemüse, Hülsenfrüchte) und B12 im Blick, Homocystein messen.'] },
  { rs: 'rs1801131', chr: '1', pos: 11854476, gene: 'MTHFR A1298C', minCopies: 2, cat: 'Nährstoffe', ref: 'T', alt: 'G', evidence: 'schwach', kind: 'risk', texts: ['MTHFR 1298 normal.', 'Eine Kopie 1298C: praktisch ohne Bedeutung.', 'Zwei Kopien 1298C: geringe Wirkung.'] },
  { rs: 'rs601338', chr: '19', pos: 49206674, gene: 'FUT2', cat: 'Nährstoffe', ref: 'G', alt: 'A', evidence: 'schwach', kind: 'info', texts: ['„Secretor“: B12 im Schnitt etwas niedriger – B12 gelegentlich mitmessen.', '„Secretor“ (Träger): ohne Besonderheit.', '„Non-Secretor“: B12-Spiegel im Schnitt eher höher.'] },
  { rs: 'rs2282679', chr: '4', pos: 72608383, gene: 'GC', minCopies: 2, cat: 'Nährstoffe', ref: 'T', alt: 'G', evidence: 'mittel', kind: 'risk', texts: ['Keine Variante für niedrigeres Vitamin D.', 'Eine Kopie: Vitamin D im Schnitt etwas niedriger – der Messwert zählt.', 'Zwei Kopien: Vitamin D im Schnitt niedriger – messen lassen.'] },
  { rs: 'rs174537', chr: '11', pos: 61552680, gene: 'FADS1', cat: 'Nährstoffe', ref: 'G', alt: 'T', evidence: 'mittel', kind: 'risk', texts: ['Gute Umwandlung von Pflanzen-Omega-3.', 'Etwas geringere Umwandlung von Pflanzen-Omega-3 – Fisch hilft.', 'Geringere Umwandlung von Pflanzen-Omega-3 (Lein, Walnuss) in EPA/DHA – lieber Fisch oder Fisch-/Algenöl.'] },
  { rs: 'rs12934922', chr: '16', pos: 81301694, gene: 'BCO1', minCopies: 2, cat: 'Nährstoffe', ref: 'A', alt: 'T', evidence: 'schwach', kind: 'risk', texts: ['Normale Umwandlung von Beta-Carotin.', 'Etwas geringere Umwandlung von Beta-Carotin in Vitamin A – Eier/Milch liefern es fertig.', 'Geringere Umwandlung von Beta-Carotin – Vitamin A auch aus Eiern/Milch.'] },
  { rs: 'rs4988235', chr: '2', pos: 136608646, gene: 'LCT', cat: 'Nährstoffe', ref: 'G', alt: 'A', evidence: 'mittel', kind: 'good', texts: ['Keine europäische Variante für Laktose-Verträglichkeit. Laktoseintoleranz möglich (bei anderer Herkunft erfasst der Chip nicht alle Varianten) – auf den Bauch hören.', 'Laktose wird wahrscheinlich vertragen.', 'Laktose wird wahrscheinlich vertragen.'] },
  { rs: 'rs2187668', chr: '6', pos: 32605884, gene: 'HLA-DQ2.5', cat: 'Nährstoffe', ref: 'C', alt: 'T', evidence: 'mittel', kind: 'risk', texts: ['DQ2.5-Marker negativ – zusammen mit negativem DQ8 ist Zöliakie sehr unwahrscheinlich.', 'DQ2.5-Marker positiv: Zöliakie möglich (die meisten Träger haben keine). Nur bei Beschwerden testen.', 'DQ2.5-Marker doppelt: Zöliakie möglich. Nur bei Beschwerden testen.'] },
  { rs: 'rs7454108', chr: '6', pos: 32681483, gene: 'HLA-DQ8', cat: 'Nährstoffe', ref: 'T', alt: 'C', evidence: 'mittel', kind: 'risk', texts: ['DQ8-Marker negativ.', 'DQ8-Marker positiv: Zöliakie möglich, aber selten.', 'DQ8-Marker doppelt: Zöliakie möglich.'] },
  { rs: 'rs671', chr: '12', pos: 112241766, gene: 'ALDH2', cat: 'Nährstoffe', ref: 'G', alt: 'A', evidence: 'stark', kind: 'risk', texts: ['Normaler Alkoholabbau.', 'Alkohol-Flush: Alkohol besonders meiden (Speiseröhrenkrebs-Risiko).', 'Starker Alkohol-Flush: Alkohol meiden.'] },
  { rs: 'rs762551', chr: '15', pos: 75041917, gene: 'CYP1A2', cat: 'Schlaf', ref: 'A', alt: 'C', evidence: 'schwach', kind: 'risk', texts: ['Schneller Koffeinabbau.', 'Mittlerer bis langsamer Koffeinabbau – Koffein nur bis mittags.', 'Langsamer Koffeinabbau – Koffein nur morgens.'] },
  { rs: 'rs1801260', chr: '4', pos: 56301369, gene: 'CLOCK', cat: 'Schlaf', ref: 'A', alt: 'G', evidence: 'schwach', kind: 'info', texts: ['Kein Hinweis auf Abendtyp durch diesen Marker.', 'Leichte Neigung zum Abendtyp (schwacher Effekt).', 'Neigung zum Abendtyp (schwacher Effekt).'] },
  { rs: 'rs9939609', chr: '16', pos: 53820527, gene: 'FTO', cat: 'Stoffwechsel', ref: 'T', alt: 'A', evidence: 'mittel', kind: 'risk', texts: ['Keine FTO-Risikovariante – günstig fürs Gewicht.', 'Eine FTO-Risikokopie: im Schnitt ~1,5 kg mehr; Bewegung hebt den Effekt großteils auf.', 'Zwei FTO-Risikokopien: im Schnitt ~3 kg mehr; Bewegung hebt den Effekt großteils auf.'] },
  { rs: 'rs17782313', chr: '18', pos: 57851097, gene: 'MC4R', cat: 'Stoffwechsel', ref: 'T', alt: 'C', evidence: 'schwach', kind: 'risk', texts: ['Keine MC4R-Appetitvariante.', 'Eine Kopie: etwas mehr Appetit/Snacken möglich.', 'Zwei Kopien: mehr Appetit und Snacken möglich – feste Mahlzeiten, Protein, Ballaststoffe.'] },
  { rs: 'rs7903146', chr: '10', pos: 114758349, gene: 'TCF7L2', cat: 'Stoffwechsel', ref: 'C', alt: 'T', evidence: 'mittel', kind: 'risk', texts: ['Keine TCF7L2-Diabetesvariante.', 'Eine Kopie: Typ-2-Diabetes-Risiko ~1,4-fach – Muskeln und Bewegung schützen, HbA1c gelegentlich messen.', 'Zwei Kopien: Typ-2-Diabetes-Risiko ~2-fach – HbA1c regelmäßig messen.'] },
  { rs: 'rs1815739', chr: '11', pos: 66328095, gene: 'ACTN3', cat: 'Sport', ref: 'C', alt: 'T', evidence: 'schwach', kind: 'info', texts: ['ACTN3 RR: „Kraft-/Sprint-Variante“.', 'ACTN3 RX: gemischt.', 'ACTN3 XX: kein Alpha-Actinin-3 – eher Ausdauer; nach Bergab-/Negativtraining mehr Erholung einplanen.'] },
  { rs: 'rs17602729', chr: '1', pos: 115236057, gene: 'AMPD1', minCopies: 2, cat: 'Sport', ref: 'G', alt: 'A', evidence: 'mittel', kind: 'risk', texts: ['AMPD1 normal.', 'AMPD1-Träger: meist ohne Bedeutung.', 'AMPD1-Mangel möglich: früher müde/Krämpfe bei harter Belastung.'] },
  { rs: 'rs4149056', chr: '12', pos: 21331549, gene: 'SLCO1B1', cat: 'Medikamente', ref: 'T', alt: 'C', evidence: 'stark', kind: 'risk', texts: ['Normale Statin-Verträglichkeit (SLCO1B1).', 'Eine Kopie *5: mit Simvastatin mehr Muskelbeschwerden – Arzt: max. 20 mg oder anderes Statin.', 'Zwei Kopien *5: Simvastatin meiden – Arzt informieren.'] },
  { rs: 'rs4244285', chr: '10', pos: 96541616, gene: 'CYP2C19*2', cat: 'Medikamente', ref: 'G', alt: 'A', evidence: 'stark', kind: 'risk', texts: ['CYP2C19*2 nicht vorhanden.', 'CYP2C19*2 einfach: Clopidogrel wirkt schwächer – Arzt informieren.', 'CYP2C19*2 doppelt: Clopidogrel wirkt kaum – Arzt informieren.'] },
];

const COMP = { A: 'T', T: 'A', C: 'G', G: 'C' };

/**
 * DNA-Rohdaten (AncestryDNA, 23andMe, MyHeritage-CSV) → {format, total, genotypes:{rs:'AG'}}.
 * Gespeichert werden nur die Varianten des Panels, nicht die ganze Datei.
 */
export function parseDNA(text, panel = DNA_PANEL) {
  const byRs = new Map(panel.map((p) => [p.rs, p]));
  const byPos = new Map(panel.map((p) => [`${p.chr}:${p.pos}`, p]));
  const genotypes = {};
  let total = 0;
  let format = 'unbekannt';
  const s = String(text);
  if (/AncestryDNA/i.test(s.slice(0, 500))) format = 'AncestryDNA';
  else if (/23andMe/i.test(s.slice(0, 2000))) format = '23andMe';
  else if (/MyHeritage|RSID,CHROMOSOME/i.test(s.slice(0, 2000))) format = 'MyHeritage/FTDNA';
  let start = 0;
  while (start < s.length) {
    let end = s.indexOf('\n', start);
    if (end < 0) end = s.length;
    const line = s.slice(start, end).replace(/\r$/, '');
    start = end + 1;
    if (!line || line[0] === '#') continue;
    const p = line.includes('\t') ? line.split('\t') : line.split(',').map((x) => x.replace(/"/g, '').trim());
    if (p.length < 4 || /^rsid$/i.test(p[0])) continue;
    total++;
    const hit = byRs.get(p[0]) || byPos.get(`${p[1]}:${p[2]}`);
    if (!hit) continue;
    const gt = (p.length >= 5 ? p[3] + p[4] : p[3]).toUpperCase();
    if (!/^[ACGT]{2}$/.test(gt)) continue;
    genotypes[hit.rs] = gt;
  }
  return { format, total, genotypes };
}

/** Kopien des gezählten Allels; dreht den Strang, wenn eindeutig nötig. null = nicht bestimmbar. */
export function altCopies(gt, entry) {
  if (!gt || gt.length !== 2) return null;
  const ok = new Set([entry.ref, entry.alt]);
  let g = gt.split('');
  const palin = COMP[entry.ref] === entry.alt;
  if (!g.every((a) => ok.has(a))) {
    if (palin) return null;
    g = g.map((a) => COMP[a]);
    if (!g.every((a) => ok.has(a))) return null;
  }
  return g.filter((a) => a === entry.alt).length;
}

/** Panel mit Ergebnis: [{…entry, gt, copies, text, flag}] – flag: gut | neutral | achtung | unbekannt. */
export function interpretDNA(genotypes, panel = DNA_PANEL) {
  return panel.map((e) => {
    const gt = genotypes?.[e.rs] || null;
    const copies = gt ? altCopies(gt, e) : null;
    if (copies === null) return { ...e, gt, copies, text: gt ? 'Nicht eindeutig lesbar.' : 'Nicht auf dem Chip.', flag: 'unbekannt' };
    const flag = e.kind === 'good' ? (copies > 0 ? 'gut' : 'neutral') : e.kind === 'risk' ? (copies >= (e.minCopies || 1) ? 'achtung' : copies > 0 ? 'neutral' : 'gut') : 'neutral';
    return { ...e, gt, copies, text: e.texts[copies], flag };
  });
}

// ---------- Blutwerte ----------

export const LABS = [
  { key: 'lpa', label: 'Lipoprotein(a)', unit: 'mg/dl', ref: '< 30', check: (v) => (v >= 50 ? 'hoch' : v >= 30 ? 'grenzwertig' : 'ok') },
  { key: 'ldl', label: 'LDL-Cholesterin', unit: 'mg/dl', ref: '< 116 (Ziel bei niedrigem Risiko)', check: (v) => (v >= 160 ? 'hoch' : v >= 116 ? 'grenzwertig' : 'ok') },
  { key: 'hdl', label: 'HDL-Cholesterin', unit: 'mg/dl', ref: '> 40', check: (v) => (v < 40 ? 'niedrig' : v < 45 ? 'grenzwertig' : 'ok') },
  { key: 'tg', label: 'Triglyceride', unit: 'mg/dl', ref: '< 150', check: (v) => (v >= 150 ? 'hoch' : 'ok') },
  { key: 'apob', label: 'ApoB', unit: 'mg/dl', ref: '< 100', check: (v) => (v >= 100 ? 'hoch' : v >= 80 ? 'grenzwertig' : 'ok') },
  { key: 'glucose', label: 'Nüchternzucker', unit: 'mg/dl', ref: '70–99', check: (v) => (v >= 100 ? 'hoch' : v < 70 ? 'niedrig' : 'ok') },
  { key: 'hba1c', label: 'HbA1c', unit: '%', ref: '< 5,7', check: (v) => (v >= 5.7 ? 'hoch' : 'ok') },
  { key: 'vitd', label: 'Vitamin D (25-OH)', unit: 'ng/ml', ref: '30–80', check: (v) => (v > 100 ? 'hoch' : v > 80 ? 'grenzwertig' : v < 20 ? 'niedrig' : v < 30 ? 'grenzwertig' : 'ok') },
  { key: 'b12', label: 'Vitamin B12', unit: 'pg/ml', ref: '> 300', check: (v) => (v < 200 ? 'niedrig' : v < 300 ? 'grenzwertig' : 'ok') },
  { key: 'ferritin', label: 'Ferritin', unit: 'ng/ml', ref: '30–300', check: (v) => (v < 30 ? 'niedrig' : v > 300 ? 'hoch' : 'ok') },
  { key: 'tsh', label: 'TSH', unit: 'mIU/l', ref: '0,2–4,25', check: (v) => (v > 4.25 ? 'hoch' : v < 0.2 ? 'niedrig' : 'ok') },
  { key: 'testo', label: 'Testosteron', unit: 'ng/ml', ref: '2,5–9,5 (Mann)', check: (v) => (v < 2.5 ? 'niedrig' : 'ok') },
  { key: 'crp', label: 'hs-CRP', unit: 'mg/l', ref: '< 1', check: (v) => (v >= 3 ? 'hoch' : v >= 1 ? 'grenzwertig' : 'ok') },
  { key: 'homocystein', label: 'Homocystein', unit: 'µmol/l', ref: '< 10', check: (v) => (v >= 15 ? 'hoch' : v >= 10 ? 'grenzwertig' : 'ok') },
  { key: 'folat', label: 'Folsäure (Serum)', unit: 'ng/ml', ref: '> 5,4', check: (v) => (v < 3 ? 'niedrig' : v < 5.4 ? 'grenzwertig' : 'ok') },
  { key: 'holotc', label: 'Holo-Transcobalamin (aktives B12)', unit: 'pmol/l', ref: '> 50', check: (v) => (v < 35 ? 'niedrig' : v < 50 ? 'grenzwertig' : 'ok') },
  { key: 'tsat', label: 'Transferrinsättigung', unit: '%', ref: '20–45', check: (v) => (v > 50 ? 'hoch' : v > 45 ? 'grenzwertig' : v < 16 ? 'niedrig' : v < 20 ? 'grenzwertig' : 'ok') },
  { key: 'hb', label: 'Hämoglobin', unit: 'g/dl', ref: '12–17,5 (je nach Geschlecht)', check: (v) => (v < 12 ? 'niedrig' : v > 17.5 ? 'hoch' : 'ok') },
  { key: 'insulin', label: 'Nüchtern-Insulin', unit: 'µU/ml', ref: '< 10', check: (v) => (v >= 15 ? 'hoch' : v >= 10 ? 'grenzwertig' : 'ok') },
  { key: 'omega3', label: 'Omega-3-Index', unit: '%', ref: '> 8', check: (v) => (v < 4 ? 'niedrig' : v < 8 ? 'grenzwertig' : 'ok') },
  { key: 'alt', label: 'GPT (ALT)', unit: 'U/l', ref: '< 45', check: (v) => (v >= 70 ? 'hoch' : v >= 45 ? 'grenzwertig' : 'ok') },
  { key: 'harnsaeure', label: 'Harnsäure', unit: 'mg/dl', ref: '< 7', check: (v) => (v >= 8 ? 'hoch' : v >= 7 ? 'grenzwertig' : 'ok') },
  { key: 'magnesium', label: 'Magnesium', unit: 'mmol/l', ref: '0,75–1,05', check: (v) => (v < 0.7 ? 'niedrig' : v < 0.75 ? 'grenzwertig' : v > 1.05 ? 'hoch' : 'ok') },
];

/** Neuester Wert je Blutwert aus [{date, key, value}]. */
export function latestLabs(entries) {
  const out = {};
  for (const e of [...(entries || [])].sort((a, b) => a.date.localeCompare(b.date))) if (Number.isFinite(e.value)) out[e.key] = e;
  return out;
}

// ---------- Frühwarnsystem ----------

const SIGNALS = [
  { key: 'rhr', label: 'Ruhepuls', dir: 1, minSd: 1.5, minDelta: 3, unit: 'bpm' },
  { key: 'hrv', label: 'HRV', dir: -1, minSdRel: 0.06, minDeltaRel: 0.1, unit: 'ms' },
  { key: 'resp', label: 'Atemfrequenz', dir: 1, minSd: 0.3, minDelta: 0.5, unit: '/min' },
  { key: 'skin', label: 'Hauttemperatur', dir: 1, minSd: 0.2, minDelta: 0.4, unit: '°C' },
];

/**
 * Vergleicht jede der letzten Nächte mit dem eigenen Median der 28 Nächte davor (robust: MAD).
 * Status: warnung (2 Nächte in Folge ≥2 Signale), achtung (letzte Nacht ≥2 Signale), ok, zu-wenig-daten.
 */
export function earlyWarning(days, { lookback = 28, minBaseline = 7, recent = 7 } = {}) {
  const keys = Object.keys(days || {}).sort();
  const nights = [];
  for (let i = Math.max(0, keys.length - recent); i < keys.length; i++) {
    const day = days[keys[i]];
    const base = keys.slice(Math.max(0, i - lookback), i).map((k) => days[k]);
    const signals = [];
    let tested = 0;
    for (const s of SIGNALS) {
      const v = day?.[s.key];
      const hist = base.map((d) => d?.[s.key]).filter(Number.isFinite);
      if (!Number.isFinite(v) || hist.length < minBaseline) continue;
      tested++;
      const m = median(hist);
      const mad = median(hist.map((x) => Math.abs(x - m))) * 1.4826;
      const sd = Math.max(mad, s.minSd ?? 0, (s.minSdRel ?? 0) * m);
      const delta = v - m;
      const minDelta = s.minDelta ?? (s.minDeltaRel ?? 0) * m;
      if (s.dir * delta >= minDelta && (s.dir * delta) / sd >= 1.5) signals.push({ key: s.key, label: s.label, value: v, baseline: m, delta, unit: s.unit });
    }
    if (tested) nights.push({ key: keys[i], signals, tested });
  }
  if (!nights.length) return { status: 'zu-wenig-daten', nights: [], needed: minBaseline + 1 };
  const flagged = nights.map((n) => n.signals.length >= 2);
  const last = flagged.length - 1;
  const status = flagged[last] && flagged[last - 1] ? 'warnung' : flagged[last] ? 'achtung' : 'ok';
  return { status, nights };
}

// ---------- Gewohnheits-Check ----------

/** Welch-t-Wert zweier Gruppen. */
export function welchT(a, b) {
  if (a.length < 2 || b.length < 2) return 0;
  const se = Math.sqrt(variance(a) / a.length + variance(b) / b.length);
  return se > 0 ? (mean(a) - mean(b)) / se : 0;
}

const OUTCOMES = [
  { key: 'hrv', label: 'HRV', unit: 'ms', better: 1 },
  { key: 'rhr', label: 'Ruhepuls', unit: 'bpm', better: -1 },
  { key: 'recovery', label: 'Erholung', unit: '%', better: 1 },
  { key: 'deepMin', label: 'Tiefschlaf', unit: 'min', better: 1 },
];

/**
 * Logbuch-Antwort eines Tages → Werte der folgenden Nacht (Zyklus, der beim Ende des Logbuch-Zyklus beginnt).
 * Liefert je Frage {q, yes, no, effects:[{label, diff, t, clear}]}; clear = |t| ≥ 2 bei je ≥ minN Tagen.
 */
export function habitEffects(journal, days, { minN = 5 } = {}) {
  const byStart = new Map(Object.values(days || {}).filter((d) => d.cycleStart).map((d) => [d.cycleStart, d]));
  const groups = new Map();
  for (const j of journal || []) {
    const next = j.cycleEnd ? byStart.get(j.cycleEnd) : null;
    if (!next) continue;
    const g = groups.get(j.q) || { q: j.q, yes: [], no: [] };
    (j.yes ? g.yes : g.no).push(next);
    groups.set(j.q, g);
  }
  const out = [];
  for (const g of groups.values()) {
    const effects = OUTCOMES.map((o) => {
      const a = g.yes.map((d) => d[o.key]).filter(Number.isFinite);
      const b = g.no.map((d) => d[o.key]).filter(Number.isFinite);
      if (!a.length || !b.length) return null;
      const t = welchT(a, b);
      const enough = a.length >= minN && b.length >= minN;
      return { key: o.key, label: o.label, unit: o.unit, diff: mean(a) - mean(b), t, nYes: a.length, nNo: b.length, clear: enough && Math.abs(t) >= 2, good: Math.sign(mean(a) - mean(b)) === o.better };
    }).filter(Boolean);
    out.push({ q: g.q, nYes: g.yes.length, nNo: g.no.length, enough: g.yes.length >= minN && g.no.length >= minN, effects });
  }
  return out.sort((x, y) => Math.max(0, ...y.effects.map((e) => (e.clear ? Math.abs(e.t) : 0))) - Math.max(0, ...x.effects.map((e) => (e.clear ? Math.abs(e.t) : 0))) || y.nYes + y.nNo - (x.nYes + x.nNo));
}

// ---------- Schlafrhythmus ----------

/** Einschlafzeit relativ zu Mitternacht (18:00–23:59 → negativ). */
const onsetRel = (m) => (m >= 18 * 60 ? m - 1440 : m);
const weekday = (key) => new Date(`${key}T12:00:00Z`).getUTCDay();

export function sleepRhythm(days, last = 28) {
  const keys = Object.keys(days || {}).sort().slice(-last);
  const rows = keys.map((k) => ({ k, on: days[k].onsetMin, wake: days[k].wakeMin, dur: days[k].sleepMin, cons: days[k].consistency })).filter((r) => Number.isFinite(r.on));
  if (rows.length < 3) return null;
  const on = rows.map((r) => onsetRel(r.on));
  const mid = rows.filter((r) => Number.isFinite(r.wake)).map((r) => ({ k: r.k, m: (onsetRel(r.on) + (r.wake < onsetRel(r.on) ? r.wake + 1440 : r.wake)) / 2 }));
  const free = mid.filter((x) => [0, 6].includes(weekday(x.k))).map((x) => x.m); // Nacht endet Sa/So
  const work = mid.filter((x) => ![0, 6].includes(weekday(x.k))).map((x) => x.m);
  return {
    nights: rows.length,
    onsetMedian: median(on),
    onsetSd: Math.sqrt(variance(on)),
    wakeMedian: median(rows.map((r) => r.wake).filter(Number.isFinite)),
    sleepMedian: median(rows.map((r) => r.dur).filter(Number.isFinite)),
    consistency: median(rows.map((r) => r.cons).filter(Number.isFinite)),
    socialJetlag: free.length && work.length ? median(free) - median(work) : null,
  };
}

// ---------- Belastung (ACWR) ----------

/** Edwards-TRIMP: Minuten × Zonenanteil × Zonengewicht 1–5. */
export const edwardsTrimp = (w) => (Number.isFinite(w.minutes) ? w.zones.reduce((s, z, i) => s + (w.minutes * (z || 0)) / 100 * (i + 1), 0) : 0);

export function trainingLoad(workouts, today) {
  if (!workouts?.length) return null;
  const day = (k) => Math.floor(Date.parse(`${k}T12:00:00Z`) / 86400000);
  const t = day(today);
  const loads = workouts.map((w) => ({ d: t - day(w.date), v: edwardsTrimp(w) })).filter((x) => x.d >= 0);
  const acute = loads.filter((x) => x.d < 7).reduce((s, x) => s + x.v, 0);
  const chronic28 = loads.filter((x) => x.d < 28).reduce((s, x) => s + x.v, 0) / 4;
  const span = Math.max(0, ...loads.map((x) => x.d));
  const ratio = chronic28 > 0 ? acute / chronic28 : null;
  const verdict = span < 21 || ratio === null ? 'zu-wenig-daten' : ratio > 1.5 ? 'hoch' : ratio > 1.3 ? 'erhoeht' : ratio >= 0.8 ? 'gut' : 'wenig';
  const late = workouts.filter((w) => t - day(w.date) < 28 && Number.isFinite(w.endMinutes) && (w.endMinutes >= 22 * 60 || w.endMinutes < 4 * 60) && Math.max(...w.zones.slice(3)) >= 10);
  return { acute, chronic: chronic28, ratio, verdict, spanDays: span, lateHard: late.length };
}

// ---------- Empfehlungen ----------

const P = (prio, kind, evidence, title, text) => ({ prio, kind, evidence, title, text });
const de = (x, d) => (Number.isFinite(x) ? x.toLocaleString('de-DE', d === undefined ? { maximumFractionDigits: 2 } : { minimumFractionDigits: d, maximumFractionDigits: d }) : '–');

/**
 * Priorisierte Empfehlungen aus Blutwerten, Genen, Körperdaten, Schlaf und Logbuch.
 * kind: Befund (gemessen) | Gene (Veranlagung) | Vermutung. prio 1 = am wichtigsten.
 */
export function recommendations({ labs = {}, dna = null, body = [], days = {}, workouts = [], journal = [], settings = {}, today }) {
  const out = [];
  const v = (k) => labs[k]?.value;
  const g = dna ? Object.fromEntries(interpretDNA(dna.genotypes).map((e) => [e.rs, e])) : {};
  const copies = (rs) => g[rs]?.copies ?? null;

  if (v('lpa') >= 50) out.push(P(1, 'Befund', 'stark', `Lp(a) erhöht (${de(v('lpa'))} mg/dl)`, 'Angeborener Risikofaktor für Herz und Gefäße. Mit Hausarzt/Lipidambulanz besprechen: LDL niedriger halten, Blutdruck kontrollieren, nicht rauchen. Eltern und Geschwister sollten Lp(a) einmal messen lassen. Kein Supplement senkt Lp(a) sinnvoll.'));
  else if (v('lpa') >= 30) out.push(P(2, 'Befund', 'mittel', `Lp(a) grenzwertig (${de(v('lpa'))} mg/dl)`, 'Leicht erhöht. Andere Risikofaktoren (LDL, Blutdruck, Rauchen) niedrig halten.'));
  if (v('ldl') >= 116) out.push(P(v('lpa') >= 50 ? 1 : 2, 'Befund', 'stark', `LDL ${de(v('ldl'))} mg/dl`, `${v('lpa') >= 50 ? 'Bei hohem Lp(a) ist niedrigeres LDL besser. ' : ''}Weniger gesättigte Fette (Butter, Wurst, fettes Fleisch, Kokosfett), mehr Olivenöl, Nüsse, Hülsenfrüchte, Hafer, Fisch.`));
  if (v('hdl') && v('hdl') < 45) out.push(P(3, 'Befund', 'schwach', `HDL eher niedrig (${de(v('hdl'))} mg/dl)`, 'Ausdauer- und Krafttraining heben HDL etwas. HDL selbst ist kein Behandlungsziel.'));
  if (v('vitd') > 80) out.push(P(2, 'Befund', 'stark', `Vitamin D hoch genug (${de(v('vitd'))} ng/ml)`, 'Nicht weiter erhöhen; Ergänzung im Sommer pausieren. Über 100 ng/ml wird es riskant.'));
  else if (v('vitd') && v('vitd') < 30) out.push(P(2, 'Befund', 'stark', `Vitamin D niedrig (${de(v('vitd'))} ng/ml)`, 'Mit dem Arzt eine Ergänzung besprechen (oft 1000–2000 IE/Tag) und nach 3 Monaten nachmessen.'));
  if (v('ferritin') && v('ferritin') < 30) out.push(P(2, 'Befund', 'stark', `Ferritin niedrig (${de(v('ferritin'))} ng/ml)`, 'Eisenspeicher leer – mit Arzt besprechen; schlechte Ausdauer und Müdigkeit möglich.'));
  if (v('b12') && v('b12') < 300) out.push(P(2, 'Befund', 'mittel', `B12 eher niedrig (${de(v('b12'))} pg/ml)`, 'Holo-TC nachmessen, B12-reich essen (Fisch, Fleisch, Eier, Milch) oder ergänzen.'));

  // Körper
  const bodySorted = [...body].filter((b) => Number.isFinite(b.weight)).sort((a, b) => a.date.localeCompare(b.date));
  const lastBody = bodySorted.at(-1);
  const h = Number(settings.heightCm) / 100;
  const bmi = lastBody && h ? lastBody.weight / (h * h) : null;
  const lastFat = [...body].filter((b) => Number.isFinite(b.bodyFat)).sort((a, b) => a.date.localeCompare(b.date)).at(-1)?.bodyFat;
  if ((bmi && bmi < 20) || (lastFat && lastFat < 11)) {
    out.push(P(1, 'Befund', 'stark', `Nicht weiter abnehmen${bmi ? ` (BMI ${de(bmi, 1)})` : ''}`, 'Gezielt Bauchfett verlieren geht nicht. Bei so wenig Körperfett kostet ein Defizit vor allem Muskeln, Hormone, Laune und Schlaf. Kalorien auf Erhaltung oder leicht darüber, Krafttraining 3×/Woche, Protein 1,6–2,2 g/kg, Kohlenhydrate rund ums Training. Taillenumfang statt Körperfett-Prozent verfolgen.'));
  }
  if (bodySorted.length >= 2) {
    const a = bodySorted.at(-1);
    const b = bodySorted.find((x) => (Date.parse(a.date) - Date.parse(x.date)) / 86400000 <= 35) || bodySorted[0];
    const weeks = (Date.parse(a.date) - Date.parse(b.date)) / (7 * 86400000);
    if (weeks >= 2 && (a.weight - b.weight) / weeks < -0.5 && bmi && bmi < 22) out.push(P(1, 'Befund', 'mittel', 'Du nimmst schnell ab', `${de((b.weight - a.weight) / weeks, 1)} kg pro Woche bei schon niedrigem Gewicht. Das ist zu schnell – mehr essen.`));
  }

  // Schlaf und Training
  const rhythm = sleepRhythm(days);
  if (rhythm && (rhythm.onsetMedian > 90 || (rhythm.consistency && rhythm.consistency < 70))) {
    out.push(P(rhythm.onsetMedian > 120 ? 1 : 2, 'Befund', 'stark', `Schlafrhythmus: Einschlafen ~${clockFromMinutes(rhythm.onsetMedian)}${rhythm.consistency ? `, Beständigkeit ${Math.round(rhythm.consistency)} %` : ''}`, 'Jeden Tag 15–30 min früher ins Bett, gleiche Aufstehzeit auch am Wochenende, morgens 10–20 min Tageslicht. Wirkt auf Laune, Hunger, HRV und Erholung.'));
  }
  const load = trainingLoad(workouts, today);
  if (load?.lateHard) out.push(P(2, 'Befund', 'mittel', `${load.lateHard} harte Einheiten spät abends (28 Tage)`, 'Hartes Training mindestens 3 Stunden vor dem Schlafen beenden; spät nur locker.'));
  if (load && (load.verdict === 'hoch' || load.verdict === 'erhoeht')) out.push(P(1, 'Befund', 'mittel', `Belastung steigt schnell (ACWR ${de(load.ratio, 2)})`, 'Diese Woche deutlich mehr als dein Schnitt der letzten 4 Wochen. Verletzungsrisiko steigt – 1–2 lockere Tage einbauen.'));

  // Stimmung (Logbuch)
  const sad = (journal || []).filter((j) => /depressiv|deprimiert|depressed/i.test(j.q));
  const sadRecent = sad.sort((a, b) => b.cycleStart.localeCompare(a.cycleStart)).slice(0, 7);
  if (sadRecent.filter((j) => j.yes).length >= 2) out.push(P(1, 'Befund', 'mittel', 'Stimmung öfter gedrückt', 'Laut Logbuch mehrfach niedergeschlagen. Zu wenig Energie und Schlaf drücken die Stimmung nachweislich. Wenn es länger als 2 Wochen so ist: mit dem Hausarzt sprechen. Akut: Telefonseelsorge 0800 111 0 111 (kostenlos, rund um die Uhr).'));

  // Gene
  if (copies('rs174537') === 2) out.push(P(2, 'Gene', 'mittel', 'Omega-3 direkt aufnehmen (FADS1)', 'Pflanzen-Omega-3 wird schlechter umgewandelt: 2× pro Woche fetter Fisch oder Fisch-/Algenöl (250–500 mg EPA+DHA).'));
  if (copies('rs4149056') >= 1) out.push(P(2, 'Gene', 'stark', 'Statin-Hinweis für den Arzt (SLCO1B1)', 'Mit Simvastatin mehr Muskelbeschwerden. Falls je ein Statin kommt: dem Arzt sagen (max. 20 mg Simvastatin oder ein anderes Statin).'));
  if (copies('rs7903146') >= 1) out.push(P(3, 'Gene', 'mittel', 'Diabetes-Veranlagung (TCF7L2)', 'Muskeln und Bewegung schützen. HbA1c bei Blutabnahmen ab und zu mitmessen.'));
  if (copies('rs10757274') === 2 && v('lpa') >= 50) out.push(P(2, 'Gene', 'mittel', 'Zweites Herz-Risikogen (9p21)', 'Zusammen mit dem hohen Lp(a) ein Grund mehr, LDL, Blutdruck und Fitness gut zu halten.'));
  if (copies('rs762551') >= 1) out.push(P(3, 'Gene', 'schwach', 'Koffein nur bis mittags (CYP1A2)', 'Du baust Koffein eher langsamer ab.'));
  if (copies('rs1815739') === 2) out.push(P(3, 'Gene', 'schwach', 'Ausdauer-Typ (ACTN3 XX)', 'Muskelaufbau klappt trotzdem. Nach Bergab-Läufen oder langsamen Negativ-Wiederholungen etwas mehr Erholung einplanen.'));
  if (copies('rs17782313') === 2) out.push(P(3, 'Gene', 'schwach', 'Appetit-Variante (MC4R)', 'Feste Mahlzeiten mit viel Protein und Ballaststoffen helfen gegen Snacken.'));
  if (copies('rs4988235') === 0) out.push(P(3, 'Vermutung', 'mittel', 'Laktose testen', 'Wenn der Bauch nach Milch bläht: eine Woche laktosefrei ausprobieren.'));

  // Fehlende Messungen
  const missing = ['apob', 'hba1c', 'b12', 'ferritin', 'crp'].filter((k) => !labs[k]);
  if (missing.length && Object.keys(labs).length) out.push(P(3, 'Vermutung', 'mittel', 'Beim nächsten Bluttest mitmessen', LABS.filter((l) => missing.includes(l.key)).map((l) => l.label).join(', ') + '.'));

  const kindOrder = { Befund: 0, Gene: 1, Vermutung: 2 };
  const evOrder = { stark: 0, mittel: 1, schwach: 2 };
  return out.sort((a, b) => a.prio - b.prio || kindOrder[a.kind] - kindOrder[b.kind] || evOrder[a.evidence] - evOrder[b.evidence]);
}
