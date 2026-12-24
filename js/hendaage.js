// Henda-Alter (Schätzung) – 1:1 aus Core/Metrics/HendaAge.swift (iPhone-App 0.5).
//
//   Alter = Kalenderalter + Σ wᵢ · 10 · ln(HRᵢ)
//
// HRᵢ = relatives Sterberisiko des Werts i gegenüber einer Schwelle mit HR = 1 (Gompertz:
// Risiko verdoppelt sich etwa alle 7 Jahre → 10 · ln(HR) Jahre). Die Gewichte wᵢ < 1 berücksichtigen,
// dass sich die Werte überlappen; sie sind an 4 Kalibrierpunkten geschätzt – 9 Gewichte aus 4 Punkten
// sind unterbestimmt, deshalb ausdrücklich eine Schätzung. Quellen und Abweichungen von der
// Vorlage des Nutzers stehen im Swift-Kommentar (z. B. Schritte −12 %/1.000 statt −23 %).

const fin = Number.isFinite;
const clamp = (v, lo, hi) => Math.min(hi, Math.max(lo, v));
const de = (v, d) => (fin(v) ? v.toLocaleString('de-DE', { minimumFractionDigits: d, maximumFractionDigits: d }) : '–');

export const DISPLAY_FLOOR = 18;
export const GOMPERTZ_SCALE = 10;
export const KEYS = ['regularity', 'sleepDuration', 'zone13', 'zone45', 'strength', 'steps', 'vo2max', 'restingHR', 'lean'];
export const WEIGHTS = { regularity: 0.3, sleepDuration: 0.5, zone13: 0.7, zone45: 0.2, strength: 0.4, steps: 0.95, vo2max: 0.45, restingHR: 0.45, lean: 0.6 };

const VO2 = [
  [20, 40, 46], [25, 40, 46], [30, 38, 44], [35, 36, 42], [40, 34, 40], [45, 32, 37], [50, 30, 36], [55, 29, 34],
  [60, 27, 32], [65, 26, 30], [70, 25, 29], [75, 23, 27], [80, 22, 26], [85, 21, 25], [90, 20, 23], [95, 19, 22], [100, 18, 21],
];

export function vo2Reference(age, sex) {
  const a = clamp(age, 20, 100);
  const val = (row) => (sex === 'male' ? row[2] : sex === 'female' ? row[1] : (row[1] + row[2]) / 2);
  for (let i = 0; i < VO2.length - 1; i++) {
    if (a >= VO2[i][0] && a <= VO2[i + 1][0]) {
      const t = (a - VO2[i][0]) / (VO2[i + 1][0] - VO2[i][0]);
      return val(VO2[i]) + t * (val(VO2[i + 1]) - val(VO2[i]));
    }
  }
  return val(VO2.at(-1));
}

const ageBlend = (age, young, old) => young + clamp((age - 50) / 15, 0, 1) * (old - young);
export const zone13Target = (age) => ageBlend(age, 100, 70);
export const zone45Target = (age) => ageBlend(age, 10, 7);
export const stepsTarget = (age) => ageBlend(age, 8000, 5600);
export const restingHRTarget = (sex) => (sex === 'female' ? 64 : sex === 'male' ? 60 : 62);
export const fatTarget = (age, sex) => (sex === 'female' ? 33 : sex === 'male' ? 20 : 26.5) + 0.1 * Math.max(0, age - 30);

const has = (v) => v !== null && v !== undefined && fin(v);

/** ln(HR) eines Werts; null bei fehlendem Wert. */
export function lnHR(key, inputs, age, sex) {
  switch (key) {
    case 'regularity': {
      const r = inputs.regularity;
      if (!has(r)) return null;
      return r < 70 ? 0.0142 * (70 - Math.max(r, 30)) : -0.007 * (Math.min(r, 90) - 70);
    }
    case 'sleepDuration': {
      const h = inputs.sleepHours;
      if (!has(h)) return null;
      return h < 7 ? Math.log(1.12) * Math.min(7 - h, 3) : 0;
    }
    case 'zone13': {
      const m = inputs.zone13Minutes;
      if (!has(m)) return null;
      return -0.134 * Math.log((Math.min(Math.max(m, 0), 600) + 20) / (zone13Target(age) + 20));
    }
    case 'zone45': {
      const v = inputs.zone45Minutes;
      if (!has(v)) return null;
      return -0.1 * Math.log((Math.min(Math.max(v, 0), 60) + 5) / (zone45Target(age) + 5));
    }
    case 'strength': {
      const s = inputs.strengthMinutes;
      if (!has(s)) return null;
      const c = Math.min(Math.max(s, 0), 120);
      return c < 40 ? (Math.log(1 / 0.85) * (40 - c)) / 40 : 0;
    }
    case 'steps': {
      const n = inputs.steps;
      if (!has(n)) return null;
      const target = stepsTarget(age);
      const x = Math.max(n, 2000);
      if (x < target) return (-Math.log(0.88) * (target - x)) / 1000;
      return (Math.log(0.92) * Math.min(x - target, 2000)) / 2000;
    }
    case 'vo2max': {
      const v = inputs.vo2max;
      if (!has(v)) return null;
      return Math.log(0.87) * clamp((v - vo2Reference(age, sex)) / 3.5, -5, 4);
    }
    case 'restingHR': {
      const r = inputs.restingHR;
      if (!has(r)) return null;
      const t = restingHRTarget(sex);
      return r > t ? (Math.log(1.09) * (r - t)) / 10 : 0;
    }
    case 'lean': {
      const lean = inputs.leanPercent;
      if (!has(lean)) return null;
      return (Math.log(1.11) * Math.max(100 - lean - fatTarget(age, sex), -5)) / 10;
    }
    default:
      return null;
  }
}

export const LABEL = {
  regularity: 'Schlafregelmäßigkeit', sleepDuration: 'Schlafdauer', zone13: 'Ausdauer (Zonen 1–3)', zone45: 'Intensiv (Zonen 4–5)',
  strength: 'Krafttraining', steps: 'Schritte', vo2max: 'VO₂max', restingHR: 'Ruhepuls', lean: 'Magermasse',
};
const TIP = {
  regularity: 'Jeden Tag zur gleichen Zeit ins Bett und aufstehen – auch am Wochenende (±30 min).',
  sleepDuration: '7–9 Stunden Schlafgelegenheit einplanen; Schlafplaner nutzen.',
  zone13: 'Zügiges Gehen, lockeres Radfahren oder Joggen, bei dem du noch sprechen kannst.',
  zone45: 'Ein- bis zweimal pro Woche kurze, harte Intervalle (z. B. 4×4 min).',
  strength: 'Zwei Ganzkörper-Einheiten à 20–30 min pro Woche reichen.',
  steps: 'Wege zu Fuß, Treppe statt Aufzug, kurze Runden nach dem Essen.',
  vo2max: 'Steigt am stärksten durch Intervalle plus regelmäßige Ausdauer.',
  restingHR: 'Sinkt mit Ausdauertraining, gutem Schlaf und weniger Alkohol.',
  lean: 'Krafttraining plus ausreichend Eiweiß; Körperfett per Waage eintragen.',
};

/** Studiengrundlage je Wert (wie HendaAge.source in der App). */
export const SOURCE = {
  regularity: 'Windred et al. 2024 (UK Biobank, ~60.000 Personen): unregelmäßigster vs. mittlerer Schlaf ≈ 1,5-faches Sterberisiko.',
  sleepDuration: 'Cappuccio et al. 2010 (Meta-Analyse, 1,4 Mio. Personen): kurzer Schlaf ≈ +12 % Risiko.',
  zone13: 'Arem et al. 2015 (661.000 Personen): 150–300 min/Woche ≈ −31 %, Plateau ab ~450 min.',
  zone45: 'Gebel et al. 2015: ein Anteil intensiver Bewegung senkt das Risiko zusätzlich um ~9–13 %.',
  strength: 'Momma et al. 2022 (Meta-Analyse): 30–60 min Kraft/Woche ≈ −10–20 %.',
  steps: 'Paluch et al. 2022 (Lancet Public Health): Plateau bei 8–10 k (ab 60 J.: 6–8 k); Henda rechnet −12 % je 1.000 darunter.',
  vo2max: 'Kodama et al. 2009 (JAMA, Meta-Analyse): je +1 MET Fitness −13 % Sterberisiko.',
  restingHR: 'Zhang et al. 2016 (CMAJ, Meta-Analyse): je +10 Schläge/min +9 %.',
  lean: 'Jayedi et al. 2022 (Meta-Analyse): je +10 Prozentpunkte Körperfett +11 %.',
};

function valueText(key, i) {
  const f = (v, d, unit) => (has(v) ? `${de(v, d)} ${unit}`.trim() : 'fehlt');
  return {
    regularity: f(i.regularity, 0, '%'), sleepDuration: f(i.sleepHours, 1, 'h'), zone13: f(i.zone13Minutes, 0, 'min/Woche'),
    zone45: f(i.zone45Minutes, 0, 'min/Woche'), strength: f(i.strengthMinutes, 0, 'min/Woche'), steps: f(i.steps, 0, 'pro Tag'),
    vo2max: f(i.vo2max, 1, 'ml/kg/min'), restingHR: f(i.restingHR, 0, 'bpm'), lean: f(i.leanPercent, 1, '%'),
  }[key];
}
function targetText(key, age, sex) {
  return {
    regularity: '≥ 70 %', sleepDuration: '7–9 h', zone13: `≥ ${de(zone13Target(age), 0)} min`, zone45: `≥ ${de(zone45Target(age), 0)} min`,
    strength: '≥ 40 min', steps: `≥ ${de(stepsTarget(age), 0)}`, vo2max: `≥ ${de(vo2Reference(age, sex), 1)}`,
    restingHR: `< ${de(restingHRTarget(sex), 0)} bpm`, lean: `≥ ${de(100 - fatTarget(age, sex), 0)} %`,
  }[key];
}

/** Henda-Alter: {chronoAge, rawAge, displayAge, deltaYears, factors[], availableCount}. */
export function compute(chronoAge, sex, inputs = {}) {
  let sum = 0;
  const factors = KEYS.map((key) => {
    const ln = lnHR(key, inputs, chronoAge, sex);
    const w = WEIGHTS[key];
    const years = w * GOMPERTZ_SCALE * (ln ?? 0);
    sum += years;
    return { key, label: LABEL[key], valueText: valueText(key, inputs), targetText: targetText(key, chronoAge, sex), hazardRatio: Math.exp(ln ?? 0), weight: w, years, available: ln !== null, tip: TIP[key], source: SOURCE[key] };
  });
  const raw = chronoAge + sum;
  return { chronoAge, rawAge: raw, displayAge: Math.max(DISPLAY_FLOOR, raw), deltaYears: raw - chronoAge, factors, availableCount: factors.filter((f) => f.available).length };
}

/** Alterungstempo: Alter in ½ Jahr mit den 30-Tage-Werten vs. heute; 1 = ein Jahr pro Jahr; −1…3. */
export function pace(chronoAge, sex, current, recent) {
  const now = compute(chronoAge, sex, current).rawAge;
  const projected = compute(chronoAge + 0.5, sex, recent).rawAge;
  return clamp((projected - now) / 0.5, -1, 3);
}

export const CALIBRATION = [
  { name: 'Mann, US-Schnitt', sex: 'male', inputs: { regularity: 65, sleepHours: 6.35, zone13Minutes: 69, zone45Minutes: 0, strengthMinutes: 0, steps: 5200, vo2max: 42.4, restingHR: 67, leanPercent: 73.9 }, expected: 6.0 },
  { name: 'Mann, WHOOP-Median', sex: 'male', inputs: { regularity: 67, sleepHours: 7.0, zone13Minutes: 141, zone45Minutes: 6, strengthMinutes: 46, steps: 10900, vo2max: 46.8, restingHR: 58, leanPercent: 81 }, expected: -1.6 },
  { name: 'Frau, US-Schnitt', sex: 'female', inputs: { regularity: 65, sleepHours: 6.35, zone13Minutes: 46, zone45Minutes: 0, strengthMinutes: 0, steps: 5000, vo2max: 30.2, restingHR: 72, leanPercent: 62.2 }, expected: 7.5 },
  { name: 'Frau, WHOOP-Median', sex: 'female', inputs: { regularity: 68, sleepHours: 7.3, zone13Minutes: 124, zone45Minutes: 7, strengthMinutes: 56, steps: 11500, vo2max: 40.0, restingHR: 63, leanPercent: 73 }, expected: -1.6 },
];

/** Minuten in 40–80 % und ≥ 80 % der Herzfrequenzreserve (1 Wert = 1 Minute). */
export function zoneMinutes(bpms, restingHR, maxHR) {
  const reserve = maxHR - restingHR;
  if (!(reserve > 20)) return { z13: 0, z45: 0 };
  let z13 = 0;
  let z45 = 0;
  for (const b of bpms) {
    const f = (b - restingHR) / reserve;
    if (f >= 0.8) z45 += 1;
    else if (f >= 0.4) z13 += 1;
  }
  return { z13, z45 };
}

export const isStrength = (name) => ['kraft', 'strength', 'weight', 'gewicht', 'functional', 'hiit', 'crossfit', 'core', 'hantel', 'calisthenics'].some((w) => String(name || '').toLowerCase().includes(w));
