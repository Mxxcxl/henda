// Laborwerte wie in der iPhone-App 0.5 (1:1 aus Core/Body/LabCatalog.swift, LabCSV.swift,
// LabTrends.swift und LabEntry/LabDefinition in BodyData.swift). Wer hier etwas ändert, muss die
// Swift-Seite mitziehen – sonst zeigen Web und App verschiedene Bewertungen.

const fin = Number.isFinite;

// ---------- Zahlen wie BodyFormat ----------

export function de(value, digits = 1) {
  if (!fin(value)) return '–';
  const d = Math.max(0, Math.min(2, digits));
  return value.toLocaleString('de-DE', { minimumFractionDigits: d, maximumFractionDigits: d });
}
export function compact(value) {
  if (!fin(value)) return '–';
  if (Math.abs(value - Math.round(value)) < 0.005) return de(value, 0);
  if (Math.abs(value * 10 - Math.round(value * 10)) < 0.05) return de(value, 1);
  return de(value, 2);
}

// ---------- Katalog ----------

export const OTHER_GROUP = 'Sonstige';
export const GROUP_ORDER = ['Zucker', 'Fette', 'Leber', 'Niere', 'Blutbild', 'Eisen', 'Vitamine', 'Mineralstoffe', 'Schilddrüse', 'Entzündung', 'Hormone', 'Herz & Muskel', 'Gerinnung', 'Stoffwechsel', OTHER_GROUP];

// [key, name, group, unit, refMin, refMax, better, aliases]
const RAW = [
  ["glucose", "Nüchternzucker", "Zucker", "mg/dl", 70.0, 99.0, "lower", ["glucose", "glukose", "blutzucker", "nuechternzucker", "nuechternglukose", "glucosenuechtern", "glukosenuechtern", "bz", "gluc", "glu", "glucoseserum", "glukoseimserum"]],
  ["hba1c", "HbA1c", "Zucker", "%", null, 5.6, "lower", ["hba1c", "hba1", "glykohaemoglobin", "glykohb", "langzeitzucker", "haemoglobina1c", "hba1cngsp", "hba1cdcct"]],
  ["hba1c_mmol", "HbA1c (IFCC)", "Zucker", "mmol/mol", null, 39.0, "lower", ["hba1cifcc", "hba1cmmolmol"]],
  ["insulin", "Nüchtern-Insulin", "Zucker", "µU/ml", null, 10.0, "lower", ["insulin", "nuechterninsulin", "insulinnuechtern"]],
  ["homa", "HOMA-Index", "Zucker", "", null, 2.5, "lower", ["homa", "homair", "homaindex"]],
  ["chol", "Gesamtcholesterin", "Fette", "mg/dl", null, 200.0, "lower", ["chol", "cholesterin", "gesamtcholesterin", "cholesteringesamt", "cholesterol", "totalcholesterol", "tc"]],
  ["ldl", "LDL-Cholesterin", "Fette", "mg/dl", null, 116.0, "lower", ["ldl", "ldlc", "ldlcholesterin", "ldlchol", "ldlcholesterol"]],
  ["hdl", "HDL-Cholesterin", "Fette", "mg/dl", 40.0, null, "higher", ["hdl", "hdlc", "hdlcholesterin", "hdlchol", "hdlcholesterol"]],
  ["nonhdl", "Non-HDL-Cholesterin", "Fette", "mg/dl", null, 130.0, "lower", ["nonhdl", "nonhdlc", "nonhdlcholesterin"]],
  ["tg", "Triglyceride", "Fette", "mg/dl", null, 150.0, "lower", ["tg", "triglyceride", "triglyzeride", "trig", "triglyceridenuechtern"]],
  ["ldlhdl", "LDL/HDL-Quotient", "Fette", "", null, 3.0, "lower", ["ldlhdl", "ldlhdlquotient", "ldlhdlratio"]],
  ["lpa", "Lipoprotein(a)", "Fette", "mg/dl", null, 30.0, "lower", ["lpa", "lipoproteina", "lipoprotein a"]],
  ["apob", "ApoB", "Fette", "mg/dl", null, 100.0, "lower", ["apob", "apolipoproteinb", "apob100"]],
  ["alt", "GPT (ALT)", "Leber", "U/l", null, 45.0, "lower", ["alt", "gpt", "alat", "altgpt", "gptalt", "alaninaminotransferase"]],
  ["ast", "GOT (AST)", "Leber", "U/l", null, 50.0, "lower", ["ast", "got", "asat", "astgot", "gotast", "aspartataminotransferase"]],
  ["ggt", "Gamma-GT", "Leber", "U/l", null, 60.0, "lower", ["ggt", "gammagt", "ggammagt", "gammaglutamyltransferase", "ygt"]],
  ["ap", "Alkalische Phosphatase", "Leber", "U/l", 40.0, 130.0, "range", ["ap", "alkalischephosphatase", "alp", "aph"]],
  ["bili", "Bilirubin gesamt", "Leber", "mg/dl", null, 1.2, "lower", ["bili", "bilirubin", "bilirubingesamt", "gesamtbilirubin", "tbil"]],
  ["albumin", "Albumin", "Leber", "g/dl", 3.5, 5.2, "range", ["albumin", "alb"]],
  ["che", "Cholinesterase", "Leber", "kU/l", 5.3, 12.9, "range", ["che", "cholinesterase", "pseudocholinesterase"]],
  ["ldh", "LDH", "Leber", "U/l", null, 250.0, "lower", ["ldh", "laktatdehydrogenase", "lactatdehydrogenase"]],
  ["protein", "Gesamteiweiß", "Leber", "g/dl", 6.4, 8.3, "range", ["protein", "gesamteiweiss", "gesamtprotein", "eiweiss", "totalprotein"]],
  ["krea", "Kreatinin", "Niere", "mg/dl", 0.7, 1.2, "range", ["krea", "kreatinin", "creatinin", "creatinine", "crea", "kreatininserum"]],
  ["egfr", "eGFR", "Niere", "ml/min/1,73m²", 60.0, null, "higher", ["egfr", "gfr", "egfrckdepi", "gfrckdepi", "ckdepi", "egfrmdrd", "glomerulaerefiltrationsrate", "kreatininclearance"]],
  ["harnstoff", "Harnstoff", "Niere", "mg/dl", 17.0, 43.0, "range", ["harnstoff", "urea", "bun", "harnstoffn", "harnstoffstickstoff"]],
  ["cystatin", "Cystatin C", "Niere", "mg/l", 0.6, 1.0, "range", ["cystatin", "cystatinc", "cysc"]],
  ["harnsaeure", "Harnsäure", "Niere", "mg/dl", null, 7.0, "lower", ["harnsaeure", "harnsure", "urat", "uricacid", "urate", "hs"]],
  ["albkrea", "Albumin/Kreatinin (Urin)", "Niere", "mg/g", null, 30.0, "lower", ["albkrea", "albuminkreatininquotient", "uacr", "acr", "mikroalbumin"]],
  ["hb", "Hämoglobin", "Blutbild", "g/dl", 12.0, 17.5, "range", ["hb", "haemoglobin", "hemoglobin", "hgb"]],
  ["hkt", "Hämatokrit", "Blutbild", "%", 37.0, 52.0, "range", ["hkt", "haematokrit", "hematocrit", "hct", "hk"]],
  ["ery", "Erythrozyten", "Blutbild", "/pl", 4.1, 5.9, "range", ["ery", "erys", "erythrozyten", "rbc", "erythrocytes"]],
  ["leuko", "Leukozyten", "Blutbild", "/nl", 4.0, 10.0, "range", ["leuko", "leukos", "leukozyten", "wbc", "leukocytes"]],
  ["thrombo", "Thrombozyten", "Blutbild", "/nl", 150.0, 400.0, "range", ["thrombo", "thrombos", "thrombozyten", "plt", "platelets", "blutplaettchen"]],
  ["mcv", "MCV", "Blutbild", "fl", 80.0, 96.0, "range", ["mcv"]],
  ["mch", "MCH", "Blutbild", "pg", 27.0, 33.0, "range", ["mch", "hbe"]],
  ["mchc", "MCHC", "Blutbild", "g/dl", 32.0, 36.0, "range", ["mchc"]],
  ["rdw", "RDW", "Blutbild", "%", 11.5, 14.5, "range", ["rdw", "rdwcv", "ery verteilungsbreite", "erythrozytenverteilungsbreite"]],
  ["neutro", "Neutrophile", "Blutbild", "%", 40.0, 75.0, "range", ["neutro", "neutrophile", "neutrophilegranulozyten", "neutrophil"]],
  ["lympho", "Lymphozyten", "Blutbild", "%", 20.0, 45.0, "range", ["lympho", "lymphozyten", "lymphocytes"]],
  ["ferritin", "Ferritin", "Eisen", "ng/ml", 30.0, 300.0, "range", ["ferritin", "ferr"]],
  ["eisen", "Eisen", "Eisen", "µg/dl", 60.0, 170.0, "range", ["eisen", "fe", "iron", "serumeisen", "eisenserum"]],
  ["transferrin", "Transferrin", "Eisen", "mg/dl", 200.0, 360.0, "range", ["transferrin", "trf"]],
  ["tsat", "Transferrinsättigung", "Eisen", "%", 20.0, 45.0, "range", ["tsat", "transferrinsaettigung", "transferrinsattigung"]],
  ["vitd", "Vitamin D (25-OH)", "Vitamine", "ng/ml", 30.0, 80.0, "range", ["vitd", "vitamind", "25ohd", "25ohvitamind", "25hydroxyvitamind", "vitd3", "vitamind3", "25ohd3", "calcidiol", "25ohvitd"]],
  ["b12", "Vitamin B12", "Vitamine", "pg/ml", 300.0, null, "higher", ["b12", "vitb12", "vitaminb12", "cobalamin", "cobalamine"]],
  ["holotc", "Holo-Transcobalamin", "Vitamine", "pmol/l", 50.0, null, "higher", ["holotc", "holotranscobalamin", "aktivesb12", "aktivesvitaminb12"]],
  ["folat", "Folsäure", "Vitamine", "ng/ml", 5.4, null, "higher", ["folat", "folsaeure", "folsure", "folate", "folicacid", "folsaeureserum"]],
  ["b6", "Vitamin B6", "Vitamine", "µg/l", 5.0, 50.0, "range", ["b6", "vitb6", "vitaminb6", "pyridoxal", "pyridoxalphosphat"]],
  ["omega3", "Omega-3-Index", "Vitamine", "%", 8.0, null, "higher", ["omega3", "omega3index", "o3index"]],
  ["natrium", "Natrium", "Mineralstoffe", "mmol/l", 136.0, 145.0, "range", ["natrium", "na", "sodium"]],
  ["kalium", "Kalium", "Mineralstoffe", "mmol/l", 3.5, 5.1, "range", ["kalium", "k", "potassium"]],
  ["calcium", "Calcium", "Mineralstoffe", "mmol/l", 2.2, 2.6, "range", ["calcium", "kalzium", "ca", "calciumgesamt"]],
  ["magnesium", "Magnesium", "Mineralstoffe", "mmol/l", 0.75, 1.05, "range", ["magnesium", "mg"]],
  ["phosphat", "Phosphat", "Mineralstoffe", "mmol/l", 0.8, 1.5, "range", ["phosphat", "phosphor", "anorganischesphosphat", "po4"]],
  ["zink", "Zink", "Mineralstoffe", "µg/dl", 70.0, 120.0, "range", ["zink", "zn", "zinc"]],
  ["selen", "Selen", "Mineralstoffe", "µg/l", 70.0, 140.0, "range", ["selen", "se", "selenium"]],
  ["tsh", "TSH", "Schilddrüse", "mIU/l", 0.27, 4.2, "range", ["tsh", "tshbasal", "thyreotropin", "basalestsh"]],
  ["ft3", "fT3", "Schilddrüse", "pg/ml", 2.0, 4.4, "range", ["ft3", "freiest3", "freiestrijodthyronin", "trijodthyroninfrei"]],
  ["ft4", "fT4", "Schilddrüse", "ng/dl", 0.93, 1.7, "range", ["ft4", "freiest4", "freiesthyroxin", "thyroxinfrei"]],
  ["crp", "CRP", "Entzündung", "mg/l", null, 5.0, "lower", ["crp", "creaktivesprotein", "hscrp", "crphs", "crphochsensitiv", "hochsensitivescrp"]],
  ["homocystein", "Homocystein", "Entzündung", "µmol/l", null, 10.0, "lower", ["homocystein", "homocystein", "hcy", "homocysteine"]],
  ["bsg", "Blutsenkung (BSG)", "Entzündung", "mm/h", null, 20.0, "lower", ["bsg", "blutsenkung", "esr", "blutkoerperchensenkung"]],
  ["testo", "Testosteron", "Hormone", "ng/ml", 2.5, 9.5, "range", ["testo", "testosteron", "testosterone", "testosterongesamt"]],
  ["psa", "PSA", "Hormone", "ng/ml", null, 4.0, "lower", ["psa", "psagesamt", "prostataspezifischesantigen", "tpsa"]],
  ["cortisol", "Cortisol", "Hormone", "µg/dl", 6.2, 19.4, "range", ["cortisol", "kortisol"]],
  ["shbg", "SHBG", "Hormone", "nmol/l", 18.0, 54.0, "range", ["shbg"]],
  ["ntprobnp", "NT-proBNP", "Herz & Muskel", "pg/ml", null, 125.0, "lower", ["ntprobnp", "probnp", "bnp", "ntprobnpserum"]],
  ["ck", "CK", "Herz & Muskel", "U/l", null, 190.0, "lower", ["ck", "kreatinkinase", "creatinkinase", "cpk"]],
  ["troponin", "Troponin", "Herz & Muskel", "ng/l", null, 14.0, "lower", ["troponin", "troponint", "hstnt", "troponini", "hstni"]],
  ["quick", "Quick", "Gerinnung", "%", 70.0, 120.0, "range", ["quick", "tpz", "thromboplastinzeit", "quickwert"]],
  ["inr", "INR", "Gerinnung", "", 0.85, 1.15, "range", ["inr"]],
  ["ptt", "PTT", "Gerinnung", "s", 25.0, 37.0, "range", ["ptt", "aptt"]]
];
export const MARKERS = RAW.map(([key, name, group, unit, refMin, refMax, better, aliases]) => ({ key, name, group, unit, refMin, refMax, better, aliases }));

export function normalize(text) {
  let s = String(text ?? '').toLowerCase();
  for (const [a, b] of [['ä', 'ae'], ['ö', 'oe'], ['ü', 'ue'], ['ß', 'ss'], ['γ', 'g'], ['µ', 'u']]) s = s.split(a).join(b);
  return s.replace(/[^a-z0-9]/g, '');
}

const BY_KEY = new Map(MARKERS.map((m) => [m.key, m]));
const BY_ALIAS = new Map();
for (const m of MARKERS) {
  for (const alias of [...m.aliases, m.key, m.name]) {
    const n = normalize(alias);
    if (n && !BY_ALIAS.has(n)) BY_ALIAS.set(n, m);
  }
}
export const marker = (key) => BY_KEY.get(key) || null;

export function markerRef(m) {
  if (fin(m.refMin) && fin(m.refMax)) return `${compact(m.refMin)}–${compact(m.refMax)}`;
  if (fin(m.refMax)) return `< ${compact(m.refMax)}`;
  if (fin(m.refMin)) return `> ${compact(m.refMin)}`;
  return null;
}

/** Katalog-Eintrag zu Schlüssel/Name. Kürzel ≤ 2 Zeichen zählen nur mit passender Einheit. */
export function match(key, name, unit = null) {
  const candidates = [];
  if (key) candidates.push(key);
  if (name) {
    candidates.push(name);
    candidates.push(...String(name).split(/[()[\],;/]/));
  }
  for (const c of candidates) {
    const n = normalize(c);
    const m = n && BY_ALIAS.get(n);
    if (!m) continue;
    if (n.length <= 2 && unit && m.unit && normalize(unit) !== normalize(m.unit)) continue;
    return m;
  }
  return null;
}

export function groupRank(group) {
  const i = GROUP_ORDER.findIndex((g) => normalize(g) === normalize(group));
  return i >= 0 ? i : GROUP_ORDER.length - 1;
}

// ---------- Feste Regeln (LabDefinition) ----------

const r = (key, label, unit, reference, rule) => ({ key, label, unit, reference, rule });
export const DEFINITIONS = [
  r('lpa', 'Lipoprotein(a)', 'mg/dl', '< 30', (v) => (v >= 50 ? 'high' : v >= 30 ? 'borderline' : 'ok')),
  r('ldl', 'LDL-Cholesterin', 'mg/dl', '< 116 (Ziel bei niedrigem Risiko)', (v) => (v >= 160 ? 'high' : v >= 116 ? 'borderline' : 'ok')),
  r('hdl', 'HDL-Cholesterin', 'mg/dl', '> 40', (v) => (v < 40 ? 'low' : v < 45 ? 'borderline' : 'ok')),
  r('tg', 'Triglyceride', 'mg/dl', '< 150', (v) => (v >= 150 ? 'high' : 'ok')),
  r('apob', 'ApoB', 'mg/dl', '< 100', (v) => (v >= 100 ? 'high' : v >= 80 ? 'borderline' : 'ok')),
  r('glucose', 'Nüchternzucker', 'mg/dl', '70–99', (v) => (v >= 100 ? 'high' : v < 70 ? 'low' : 'ok')),
  r('hba1c', 'HbA1c', '%', '< 5,7', (v) => (v >= 5.7 ? 'high' : 'ok')),
  r('vitd', 'Vitamin D (25-OH)', 'ng/ml', '30–80', (v) => (v > 100 ? 'high' : v > 80 ? 'borderline' : v < 20 ? 'low' : v < 30 ? 'borderline' : 'ok')),
  r('b12', 'Vitamin B12', 'pg/ml', '> 300', (v) => (v < 200 ? 'low' : v < 300 ? 'borderline' : 'ok')),
  r('ferritin', 'Ferritin', 'ng/ml', '30–300', (v) => (v < 30 ? 'low' : v > 300 ? 'high' : 'ok')),
  r('tsh', 'TSH', 'mIU/l', '0,2–4,25', (v) => (v > 4.25 ? 'high' : v < 0.2 ? 'low' : 'ok')),
  r('testo', 'Testosteron', 'ng/ml', '2,5–9,5 (Mann)', (v) => (v < 2.5 ? 'low' : 'ok')),
  r('crp', 'hs-CRP', 'mg/l', '< 1', (v) => (v >= 3 ? 'high' : v >= 1 ? 'borderline' : 'ok')),
  r('homocystein', 'Homocystein', 'µmol/l', '< 10', (v) => (v >= 15 ? 'high' : v >= 10 ? 'borderline' : 'ok')),
  r('folat', 'Folsäure (Serum)', 'ng/ml', '> 5,4', (v) => (v < 3 ? 'low' : v < 5.4 ? 'borderline' : 'ok')),
  r('holotc', 'Holo-Transcobalamin (aktives B12)', 'pmol/l', '> 50', (v) => (v < 35 ? 'low' : v < 50 ? 'borderline' : 'ok')),
  r('tsat', 'Transferrinsättigung', '%', '20–45', (v) => (v > 50 ? 'high' : v > 45 ? 'borderline' : v < 16 ? 'low' : v < 20 ? 'borderline' : 'ok')),
  r('hb', 'Hämoglobin', 'g/dl', '12–17,5 (je nach Geschlecht)', (v) => (v < 12 ? 'low' : v > 17.5 ? 'high' : 'ok')),
  r('insulin', 'Nüchtern-Insulin', 'µU/ml', '< 10', (v) => (v >= 15 ? 'high' : v >= 10 ? 'borderline' : 'ok')),
  r('omega3', 'Omega-3-Index', '%', '> 8', (v) => (v < 4 ? 'low' : v < 8 ? 'borderline' : 'ok')),
  r('alt', 'GPT (ALT)', 'U/l', '< 45', (v) => (v >= 70 ? 'high' : v >= 45 ? 'borderline' : 'ok')),
  r('harnsaeure', 'Harnsäure', 'mg/dl', '< 7', (v) => (v >= 8 ? 'high' : v >= 7 ? 'borderline' : 'ok')),
  r('magnesium', 'Magnesium', 'mmol/l', '0,75–1,05', (v) => (v < 0.7 ? 'low' : v < 0.75 ? 'borderline' : v > 1.05 ? 'high' : 'ok')),
];
export const definition = (key) => DEFINITIONS.find((d) => d.key === key) || null;

export const STATUS_LABEL = { ok: 'im Rahmen', borderline: 'grenzwertig', high: 'hoch', low: 'niedrig' };
export const STATUS_COLOR = { ok: 'var(--green)', borderline: 'var(--yellow)', high: 'var(--red)', low: 'var(--yellow)' };
export const STATUS_HEX = { ok: '#2fd673', borderline: '#f5c542', high: '#ef5350', low: '#f5c542' };

export function fromRange(value, lo, hi) {
  if (fin(hi) && value > hi) return 'high';
  if (fin(lo) && value < lo) return 'low';
  return 'ok';
}

export function fromText(text) {
  const t = String(text ?? '').trim().toLowerCase();
  if (!t) return null;
  if (['h', '+', '++', 'hoch', 'erhöht', 'erhoeht', 'zu hoch', 'high', 'über', 'ueber'].includes(t) || t.startsWith('erhöht') || t.startsWith('hoch')) return 'high';
  if (['l', '-', '--', 'niedrig', 'erniedrigt', 'zu niedrig', 'low', 'unter'].includes(t) || t.startsWith('erniedrigt') || t.startsWith('niedrig')) return 'low';
  if (t.includes('grenz') || t.includes('leicht') || t === 'borderline') return 'borderline';
  if (['n', 'ok', 'normal', 'im rahmen', 'unauffällig', 'unauffaellig', 'normwertig', 'im normbereich'].includes(t) || t.startsWith('normal') || t.startsWith('unauff')) return 'ok';
  return null;
}

// ---------- Ein Laborwert (LabEntry) ----------
// {id, date, key, value, name?, group?, unit?, refMin?, refMax?, refText?, rating?, lab?, note?, display?}

/** Bewertung: Referenz des Labors, dann App-Regel, dann Text, dann Katalog. null = nicht bewertbar. */
export function status(e) {
  if (fin(e.refMin) || fin(e.refMax)) return fromRange(e.value, e.refMin, e.refMax);
  // Feste Regeln und Katalog rechnen in Katalog-Einheiten (z. B. Vitamin D in ng/ml).
  const canon = canonicalValue(e);
  const d = definition(e.key);
  if (d && canon !== null) return d.rule(canon);
  if (e.rating) return fromText(e.rating);
  const m = marker(e.key);
  if (m && (fin(m.refMin) || fin(m.refMax)) && canon !== null) return fromRange(canon, m.refMin, m.refMax);
  return null;
}

// ---------- Einheiten (LabUnits.swift) ----------

const SAME_UNIT = { 'miu/l': 'mu/l', 'uiu/ml': 'mu/l', 'uu/ml': 'mu/l', 'mie/l': 'mu/l', 'ug/l': 'ng/ml', 'g/l': 'g/l', 'iu/l': 'u/l', 'ie/l': 'u/l', 'mg/dl': 'mg/dl', '/nl': 'g/l', 'giga/l': 'g/l', '/pl': 't/l' };
export function normUnit(unit) {
  const u = String(unit || '').toLowerCase().replace(/ /g, '').replace(/[µμ]/g, 'u');
  return SAME_UNIT[u] ?? u;
}
const FACTORS = {
  'vitd|nmol/l|ng/ml': 1 / 2.496, 'b12|pmol/l|pg/ml': 1.355, 'holotc|pmol/l|pmol/l': 1, 'folat|nmol/l|ng/ml': 1 / 2.266,
  'lpa|nmol/l|mg/dl': 1 / 2.5, 'apob|g/l|mg/dl': 100, 'transferrin|g/l|mg/dl': 100, 'albumin|g/l|g/dl': 0.1, 'protein|g/l|g/dl': 0.1,
  'testo|nmol/l|ng/ml': 1 / 3.467, 'glucose|mmol/l|mg/dl': 18.016, 'chol|mmol/l|mg/dl': 38.67, 'ldl|mmol/l|mg/dl': 38.67,
  'hdl|mmol/l|mg/dl': 38.67, 'nonhdl|mmol/l|mg/dl': 38.67, 'tg|mmol/l|mg/dl': 88.57, 'harnsaeure|umol/l|mg/dl': 1 / 59.48,
  'krea|umol/l|mg/dl': 1 / 88.4, 'harnstoff|mmol/l|mg/dl': 6.006, 'ft3|pmol/l|pg/ml': 1 / 1.536, 'ft4|pmol/l|ng/dl': 1 / 12.87,
  'cortisol|nmol/l|ug/dl': 1 / 27.59, 'zink|umol/l|ug/dl': 6.54, 'eisen|umol/l|ug/dl': 5.585, 'calcium|mg/dl|mmol/l': 0.2495,
  'magnesium|mg/dl|mmol/l': 0.4114, 'hb|g/l|g/dl': 0.1, 'hb|mmol/l|g/dl': 1.611,
};
/** Umrechnungsfaktor; null = unbekannt (nicht raten). */
export function unitFactor(key, from, to) {
  const f = normUnit(from);
  const t = normUnit(to);
  if (f === t) return 1;
  return FACTORS[`${key}|${f}|${t}`] ?? null;
}
/** Wert in Katalog-Einheit; ohne Einheit wird die Katalog-Einheit angenommen; null = nicht umrechenbar. */
export function canonicalValue(e) {
  const m = marker(e.key);
  if (!m || !String(e.unit || '').trim() || !m.unit) return e.value;
  const k = unitFactor(e.key, e.unit, m.unit);
  return k === null ? null : e.value * k;
}
/** Kopie in Katalog-Einheit (Wert, Referenz, Einheit) für Regeln; null, wenn nicht umrechenbar. */
export function canonical(e) {
  const m = marker(e.key);
  if (!m || !String(e.unit || '').trim() || !m.unit) return e;
  const k = unitFactor(e.key, e.unit, m.unit);
  if (k === null) return null;
  if (k === 1) return e;
  const c = { ...e, value: e.value * k, unit: m.unit };
  if (fin(e.refMin)) c.refMin = e.refMin * k;
  if (fin(e.refMax)) c.refMax = e.refMax * k;
  delete c.display;
  return c;
}
/** Neueste Werte je Marker in Katalog-Einheit (nicht umrechenbare fallen weg). */
export function latestCanonical(entries) {
  const out = {};
  for (const [k, e] of Object.entries(latest(entries))) {
    const c = canonical(e);
    if (c) out[k] = c;
  }
  return out;
}
export const displayName = (e) => e.name || definition(e.key)?.label || marker(e.key)?.name || e.key;
export const displayUnit = (e) => e.unit || definition(e.key)?.unit || marker(e.key)?.unit || '';
export const displayGroup = (e) => e.group || marker(e.key)?.group || OTHER_GROUP;
export const valueText = (e) => e.display || compact(e.value);
export function referenceText(e) {
  if (e.refText) return e.refText;
  if (fin(e.refMin) && fin(e.refMax)) return `${compact(e.refMin)}–${compact(e.refMax)}`;
  if (fin(e.refMax)) return `< ${compact(e.refMax)}`;
  if (fin(e.refMin)) return `> ${compact(e.refMin)}`;
  const d = definition(e.key);
  if (d) return d.reference;
  const m = marker(e.key);
  return m ? markerRef(m) : null;
}
export function effectiveRange(e) {
  if (fin(e.refMin) || fin(e.refMax)) return { min: fin(e.refMin) ? e.refMin : null, max: fin(e.refMax) ? e.refMax : null };
  const m = canonicalValue(e) === null ? null : marker(e.key);
  return m ? { min: m.refMin, max: m.refMax } : { min: null, max: null };
}

/** Neuester Wert je Schlüssel. */
export function latest(entries) {
  const out = {};
  for (const e of entries.slice().sort((a, b) => (a.date < b.date ? -1 : a.date > b.date ? 1 : 0))) if (fin(e.value)) out[e.key] = e;
  return out;
}

// ---------- CSV (LabCSV) ----------

export const CSV_HEADER = 'id,datum,key,name,gruppe,wert,anzeige,einheit,ref_min,ref_max,referenz,bewertung,labor,hinweis';

function splitRows(text) {
  const rows = [];
  let cur = '';
  let q = false;
  let line = 1;
  let start = 1;
  for (let i = 0; i < text.length; i++) {
    const ch = text[i];
    if (ch === '"') q = !q;
    if ((ch === '\n' || ch === '\r') && !q) {
      if (ch === '\r' && text[i + 1] === '\n') i++;
      rows.push({ number: start, text: cur });
      cur = '';
      line++;
      start = line;
      continue;
    }
    if (ch === '\n') line++;
    cur += ch;
  }
  if (cur) rows.push({ number: start, text: cur });
  return rows;
}

function detectDelimiter(header) {
  const counts = [[';', (header.match(/;/g) || []).length], ['\t', (header.match(/\t/g) || []).length], [',', (header.match(/,/g) || []).length]];
  let best = counts[0];
  for (const c of counts) if (c[1] > best[1]) best = c;
  return best[1] > 0 ? best[0] : ',';
}

export function fields(line, delimiter) {
  const out = [];
  let cur = '';
  let q = false;
  const chars = line.endsWith('\r') ? line.slice(0, -1) : line;
  for (let i = 0; i < chars.length; i++) {
    const ch = chars[i];
    if (q) {
      if (ch === '"') {
        if (chars[i + 1] === '"') {
          cur += '"';
          i++;
        } else q = false;
      } else cur += ch;
    } else if (ch === '"') q = true;
    else if (ch === delimiter) {
      out.push(cur);
      cur = '';
    } else cur += ch;
  }
  out.push(cur);
  return out;
}

/** „5,4“, „5.4“, „< 0,5“, „>90“, „1.234,5“ → Zahl. „negativ“ → null. */
export function parseNumber(raw) {
  if (typeof raw === 'number') return fin(raw) ? raw : null;
  let s = String(raw ?? '').trim();
  if (!s) return null;
  s = s.replace(/\u00A0/g, '');
  for (const w of ['ca.', 'ca ', 'unter', 'über', 'ueber', 'bis', 'kleiner', 'größer']) {
    if (s.toLowerCase().startsWith(w)) {
      s = s.slice(w.length);
      break;
    }
  }
  while (s && '<>≤≥=~ '.includes(s[0])) s = s.slice(1);
  s = s.replace(/ /g, '');
  let n = '';
  for (const ch of s) {
    if (/[0-9]/.test(ch) || ch === ',' || ch === '.' || (ch === '-' && !n)) n += ch;
    else break;
  }
  if (!n) return null;
  if (n.includes(',') && n.includes('.')) {
    n = n.lastIndexOf(',') > n.lastIndexOf('.') ? n.replace(/\./g, '').replace(',', '.') : n.replace(/,/g, '');
  } else n = n.replace(/,/g, '.');
  const v = Number(n);
  return fin(v) && n !== '-' && n !== '.' ? v : null;
}

const validDay = (key) => {
  const [y, m, d] = key.split('-').map(Number);
  const dt = new Date(Date.UTC(y, m - 1, d));
  return dt.getUTCFullYear() === y && dt.getUTCMonth() === m - 1 && dt.getUTCDate() === d;
};

/** „2024-03-15“, „15.03.2024“, „15.3.24“, „2024-03-15T08:00“ → yyyy-mm-dd. */
export function parseDate(raw) {
  const s = String(raw ?? '').trim();
  if (s.length < 6) return null;
  if (s.length >= 10 && s[4] === '-') {
    const key = s.slice(0, 10);
    return /^\d{4}-\d{2}-\d{2}$/.test(key) && validDay(key) ? key : null;
  }
  const parts = s.split(/[./]/).filter((x) => x !== '');
  if (parts.length !== 3) return null;
  const d = Number(parts[0]);
  const m = Number(parts[1]);
  let y = Number(parts[2].slice(0, 4));
  if (![d, m, y].every(Number.isInteger)) return null;
  if (y < 100) y += y < 50 ? 2000 : 1900;
  if (d < 1 || d > 31 || m < 1 || m > 12 || y < 1900 || y > 2100) return null;
  const key = `${String(y).padStart(4, '0')}-${String(m).padStart(2, '0')}-${String(d).padStart(2, '0')}`;
  return validDay(key) ? key : null;
}

/** „70–99“, „< 5,7“, „> 40“, „bis 200“ → Grenzen. */
export function parseReference(text) {
  const t = String(text ?? '').trim().toLowerCase();
  if (/^(<|≤|bis|unter)/.test(t)) return { min: null, max: parseNumber(t.replace('bis', '').replace('unter', '')) };
  if (/^(>|≥|über|ab)/.test(t)) return { min: parseNumber(t.replace('über', '').replace('ab', '')), max: null };
  for (const sep of ['–', '—', ' - ', '-', ' bis ']) {
    const parts = t.split(sep);
    if (parts.length === 2) {
      const lo = parseNumber(parts[0]);
      const hi = parseNumber(parts[1]);
      if (lo !== null && hi !== null && lo <= hi) return { min: lo, max: hi };
    }
  }
  return { min: null, max: null };
}

/**
 * CSV im Henda-Format lesen. Pflicht: datum, wert (oder anzeige), key oder name.
 * Ergebnis {entries, skipped:[{line, reason}], columns}; wirft bei leerer Datei/fehlenden Spalten.
 */
export function parseCSV(input) {
  let text = String(input ?? '');
  if (text.startsWith('\uFEFF')) text = text.slice(1);
  const rows = splitRows(text);
  const headerRow = rows.find((r) => r.text.trim() !== '');
  if (!headerRow) throw new Error('Die CSV-Datei ist leer.');
  const delim = detectDelimiter(headerRow.text);
  const header = fields(headerRow.text, delim).map(normalize);
  const col = (names) => {
    for (const n of names) {
      const i = header.indexOf(n);
      if (i >= 0) return i;
    }
    return null;
  };
  const c = {
    id: col(['id']),
    date: col(['datum', 'date', 'abnahmedatum', 'tag']),
    key: col(['key', 'schluessel', 'code', 'kuerzel']),
    name: col(['name', 'parameter', 'marker', 'analyt', 'bezeichnung', 'test']),
    group: col(['gruppe', 'group', 'kategorie', 'bereich']),
    value: col(['wert', 'value', 'ergebnis', 'messwert']),
    display: col(['anzeige', 'display', 'befund', 'text']),
    unit: col(['einheit', 'unit']),
    min: col(['refmin', 'referenzmin', 'untergrenze', 'min']),
    max: col(['refmax', 'referenzmax', 'obergrenze', 'max']),
    ref: col(['referenz', 'reference', 'referenzbereich', 'normbereich', 'norm']),
    rating: col(['bewertung', 'rating', 'status', 'flag', 'kennzeichen']),
    lab: col(['labor', 'lab', 'praxis', 'quelle']),
    note: col(['hinweis', 'note', 'notiz', 'kommentar', 'bemerkung']),
  };
  const missing = [];
  if (c.date === null) missing.push('datum');
  if (c.key === null && c.name === null) missing.push('key/name');
  if (c.value === null && c.display === null) missing.push('wert');
  if (missing.length) throw new Error(`In der CSV fehlen Spalten: ${missing.join(', ')}. Erwartet: datum, name (oder key), wert.`);
  const entries = [];
  const skipped = [];
  const seen = new Set();
  for (const row of rows) {
    if (row.number <= headerRow.number) continue;
    const trimmed = row.text.trim();
    if (!trimmed || trimmed.startsWith('#')) continue;
    const f = fields(row.text, delim);
    const get = (i) => {
      if (i === null || i >= f.length) return null;
      const v = f[i].trim();
      return v === '' ? null : v;
    };
    const date = parseDate(get(c.date));
    if (!date) {
      skipped.push({ line: row.number, reason: 'Datum fehlt oder unlesbar' });
      continue;
    }
    const display = get(c.display);
    const value = parseNumber(get(c.value)) ?? parseNumber(display);
    if (value === null) {
      skipped.push({ line: row.number, reason: 'kein Zahlenwert' });
      continue;
    }
    const rawKey = get(c.key);
    const rawName = get(c.name);
    const unit = get(c.unit);
    if (rawKey === null && rawName === null) {
      skipped.push({ line: row.number, reason: 'Name fehlt' });
      continue;
    }
    const m = match(rawKey, rawName, unit);
    const key = m?.key ?? normalize(rawKey ?? rawName ?? '');
    if (!key) {
      skipped.push({ line: row.number, reason: 'Name unlesbar' });
      continue;
    }
    let refMin = parseNumber(get(c.min));
    let refMax = parseNumber(get(c.max));
    const refText = get(c.ref);
    if (refMin === null && refMax === null && refText) ({ min: refMin, max: refMax } = parseReference(refText));
    let id = get(c.id) ?? `csv-${date}-${key}`;
    if (seen.has(id)) id += `-${row.number}`;
    seen.add(id);
    const shownDisplay = display === null ? null : parseNumber(display) === value && /[0-9]/.test(display[0]) ? null : display;
    entries.push(clean({ id, date, key, value, name: rawName ?? m?.name, group: get(c.group) ?? m?.group, unit: unit ?? m?.unit, refMin, refMax, refText, rating: get(c.rating), lab: get(c.lab), note: get(c.note), display: shownDisplay }));
  }
  entries.sort((a, b) => (a.date === b.date ? (a.key < b.key ? -1 : a.key > b.key ? 1 : 0) : a.date < b.date ? -1 : 1));
  return { entries, skipped, columns: header };
}

export function clean(o) {
  const out = {};
  for (const [k, v] of Object.entries(o)) if (v !== null && v !== undefined && v !== '') out[k] = v;
  return out;
}

/** CSV im selben Format erzeugen (Export). */
export function exportCSV(entries) {
  const q = (s) => {
    if (s === null || s === undefined || s === '') return '';
    const t = String(s);
    return /[,"\n]/.test(t) ? `"${t.replace(/"/g, '""')}"` : t;
  };
  const n = (v) => (fin(v) ? String(v) : '');
  const lines = entries
    .slice()
    .sort((a, b) => (a.date === b.date ? (a.key < b.key ? -1 : 1) : a.date < b.date ? -1 : 1))
    .map((e) => [q(e.id), e.date, q(e.key), q(displayName(e)), q(displayGroup(e)), String(e.value), q(e.display), q(displayUnit(e)), n(e.refMin), n(e.refMax), q(e.refText), q(e.rating), q(e.lab), q(e.note)].join(','));
  return `${[CSV_HEADER, ...lines].join('\n')}\n`;
}

/** Stabile Befund-IDs aktualisieren; getrennte Beobachtungen am selben Tag bleiben erhalten. */
export function upsert(existing, incoming) {
  const labs = existing.slice();
  let added = 0;
  let updated = 0;
  for (const e of incoming) {
    if (!fin(e.value)) continue;
    const collision = labs.some((x) => x.id === e.id && (x.key !== e.key || x.date !== e.date));
    const id = collision ? `${e.id}@${e.date}@${e.key}` : e.id;
    const i = labs.findIndex((x) => x.id === id && x.key === e.key && x.date === e.date);
    if (i >= 0) {
      const replacement = { ...e, id };
      if (JSON.stringify(clean(labs[i])) !== JSON.stringify(clean(replacement))) updated++;
      labs[i] = replacement;
    } else {
      labs.push({ ...e, id });
      added++;
    }
  }
  return { list: labs, added, updated };
}

// ---------- Verlauf (LabTrends) ----------

export const STABLE_THRESHOLD = 0.05;
const DAY = 86400000;
export const dayTime = (date) => {
  const [y, m, d] = date.split('-').map(Number);
  return new Date(y, m - 1, d).getTime();
};

function betterFromRange(lo, hi) {
  if (!fin(lo) && fin(hi)) return 'lower';
  if (fin(lo) && !fin(hi)) return 'higher';
  return 'range';
}

function distanceOutside(v, lo, hi) {
  if (!fin(lo) && !fin(hi)) return null;
  const width = fin(lo) && fin(hi) && hi > lo ? hi - lo : Math.max(Math.abs(fin(hi) ? hi : fin(lo) ? lo : 1), 1e-6);
  if (fin(hi) && v > hi) return (v - hi) / width;
  if (fin(lo) && v < lo) return (lo - v) / width;
  return 0;
}

/** Veränderung a → b: improved | worsened | stable | unclear. */
export function change(a, b, s) {
  const lo = fin(b.refMin) ? b.refMin : s.refMin;
  const hi = fin(b.refMax) ? b.refMax : s.refMax;
  const scale = fin(lo) && fin(hi) && hi > lo ? hi - lo : Math.max(Math.abs(a.value), Math.abs(b.value), 1e-6);
  const relative = Math.abs(b.value - a.value) / scale;
  const out = (kind) => ({ fromDate: a.date, fromValue: a.value, toValue: b.value, kind, delta: b.value - a.value, percent: a.value !== 0 ? ((b.value - a.value) / Math.abs(a.value)) * 100 : null });
  // Liegt ein Wert außerhalb der Referenz, zählt zuerst der Abstand zur Grenze (≥ 0,02 Bereichsbreiten).
  const da = distanceOutside(a.value, lo, hi);
  const db = distanceOutside(b.value, lo, hi);
  if (da !== null && db !== null && (da > 0 || db > 0) && Math.abs(db - da) >= 0.02) return out(db < da ? 'improved' : 'worsened');
  if (relative < STABLE_THRESHOLD) return out('stable');
  if (s.better === 'lower') return out(b.value < a.value ? 'improved' : 'worsened');
  if (s.better === 'higher') return out(b.value > a.value ? 'improved' : 'worsened');
  if (fin(lo) && fin(hi)) {
    const mid = (lo + hi) / 2;
    return out(Math.abs(b.value - mid) < Math.abs(a.value - mid) ? 'improved' : 'worsened');
  }
  return out('unclear');
}
export const CHANGE_LABEL = { improved: 'besser', worsened: 'schlechter', stable: 'gleich', unclear: '–' };
export const CHANGE_COLOR = { improved: 'var(--green)', worsened: 'var(--red)', stable: 'var(--muted)', unclear: 'var(--muted)' };

/** Vergleich mit dem Wert, der am nächsten an „vor N Jahren“ liegt (±9 Monate = 274 Tage). */
export function changeVsYearsAgo(s, years) {
  const last = s.points.at(-1);
  if (!last) return null;
  const d = new Date(last.day);
  const target = new Date(d.getFullYear() - years, d.getMonth(), d.getDate()).getTime();
  const tol = 274 * DAY;
  const cands = s.points.slice(0, -1).filter((p) => Math.abs(p.day - target) <= tol);
  if (!cands.length) return null;
  const best = cands.reduce((a, b) => (Math.abs(b.day - target) < Math.abs(a.day - target) ? b : a));
  return change(best, last, s);
}

export function changeVsPrevious(s) {
  return s.points.length >= 2 ? change(s.points.at(-2), s.points.at(-1), s) : null;
}

/** Benötigte Nachkommastellen (0–2) einer Zahl. */
export function decimals(v) {
  if (Math.abs(v - Math.round(v)) < 0.005) return 0;
  if (Math.abs(v * 10 - Math.round(v * 10)) < 0.05) return 1;
  return 2;
}

/** Alle Marker mit Punkten, sortiert nach Gruppenreihenfolge und Name. */
export function series(entries) {
  const byKey = new Map();
  for (const original of entries) if (fin(original.value)) {
    let e = canonical(original);
    const key = e ? original.key : `${original.key}@${normUnit(original.unit || '')}`;
    if (e) {
      e = { ...e, unit: marker(original.key)?.unit || e.unit };
      if (e.value !== original.value || displayUnit(e) !== displayUnit(original)) {
        e.note = [original.note, `Befund: ${original.display || compact(original.value)} ${displayUnit(original)}`].filter(Boolean).join(' · ');
        const prefix = String(original.display || '').match(/^([<>])/);
        if (prefix) e.display = prefix[1] + ' ' + compact(e.value);
        delete e.refText;
      }
    } else e = original;
    (byKey.get(key) || byKey.set(key, []).get(key)).push(e);
  }
  const out = [];
  for (const [key, list] of byKey) {
    const sorted = list.slice().sort((a, b) => a.date.localeCompare(b.date));
    const last = sorted.at(-1);
    if (!last) continue;
    const m = marker(key);
    // Einheitliche Nachkommastellen je Verlauf (6,0 neben 6,2 statt 6 neben 6,2) – wie die App.
    const digits = Math.max(...sorted.map((e) => decimals(e.value)));
    const points = sorted
      .filter((e) => /^\d{4}-\d{2}-\d{2}$/.test(e.date))
      .map((e) => {
        const rg = effectiveRange(e);
        return { id: e.id, date: e.date, day: dayTime(e.date), value: e.value, valueText: e.display ? e.display : de(e.value, digits), status: status(e), lab: e.lab || null, note: e.note || null, refMin: rg.min, refMax: rg.max, entry: e };
      });
    if (!points.length) continue;
    const rg = effectiveRange(last);
    out.push({ key, name: displayName(last), group: displayGroup(last), unit: displayUnit(last), better: m?.better ?? betterFromRange(rg.min, rg.max), points, refMin: rg.min, refMax: rg.max, referenceText: referenceText(last) });
  }
  return out.sort((a, b) => {
    const ra = groupRank(a.group);
    const rb = groupRank(b.group);
    if (ra !== rb) return ra - rb;
    if (a.group !== b.group) return a.group < b.group ? -1 : 1;
    return a.name.localeCompare(b.name, 'de', { sensitivity: 'base' });
  });
}

export function groups(list) {
  const order = [];
  const by = new Map();
  for (const s of list) {
    if (!by.has(s.group)) {
      order.push(s.group);
      by.set(s.group, []);
    }
    by.get(s.group).push(s);
  }
  return order.map((group) => {
    const items = by.get(group);
    return {
      group,
      series: items,
      outOfRange: items.filter((s) => ['high', 'low'].includes(s.points.at(-1)?.status)).length,
      improved: items.filter((s) => changeVsPrevious(s)?.kind === 'improved').length,
      worsened: items.filter((s) => changeVsPrevious(s)?.kind === 'worsened').length,
    };
  });
}

export function headline(list) {
  return {
    improved: list.filter((s) => changeVsPrevious(s)?.kind === 'improved'),
    worsened: list.filter((s) => changeVsPrevious(s)?.kind === 'worsened'),
    outOfRange: list.filter((s) => ['high', 'low'].includes(s.points.at(-1)?.status)),
  };
}

export const drawDays = (entries) => [...new Set(entries.map((e) => e.date))].sort().reverse();
