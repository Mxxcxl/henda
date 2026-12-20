// „KI fragen“: Profilkontext für Gemini – 1:1 aus Core/Coach/ProfileContext.swift (iPhone-App 0.5).
// Der Nutzer sieht vorher genau diese Abschnitte („Was wird gesendet?“).

import * as L from './labs.js';
import { GOALS, DIETS, ALLERGENS, SEXES, CONDITIONS, RESTRICTIONS, RESTRICTION_AVOID, medicationsText, age as ageOf } from './profiles.js';

const de = (v, d) => (Number.isFinite(v) ? v.toLocaleString('de-DE', { minimumFractionDigits: d, maximumFractionDigits: d }) : '–');

/**
 * input: {profile, labs:[LabEntry], dna:[{gene, rs, gt, flag, text}], body:[{date, weight, sys, dia}],
 *         sleep?: Text, age?: Text, extra?: [Text], today: yyyy-mm-dd}
 */
export function sections(input) {
  const out = [];
  const p = input.profile;
  const person = [`Name: ${p.name}`];
  const a = ageOf(p);
  if (a !== null) person.push(`Alter: ${a} Jahre`);
  if (p.sex !== 'unspecified') person.push(`Geschlecht: ${SEXES[p.sex]}`);
  if (Number.isFinite(p.heightCm)) person.push(`Größe: ${de(p.heightCm, 0)} cm`);
  const w = [...(input.body || [])].reverse().find((b) => Number.isFinite(b.weight))?.weight ?? p.weightKg;
  if (Number.isFinite(w)) person.push(`Gewicht: ${de(w, 1)} kg`);
  const analysis = [...(input.body || [])].reverse().find((b) => [b.visceralFat, b.muscleKg, b.bodyFat].some(Number.isFinite));
  if (analysis) {
    const parts = [];
    if (Number.isFinite(analysis.bodyFat)) parts.push(`Körperfett ${de(analysis.bodyFat, 1)} %`);
    if (Number.isFinite(analysis.visceralFat)) parts.push(`Viszeralfett ${de(analysis.visceralFat, 0)}`);
    if (Number.isFinite(analysis.muscleKg)) parts.push(`Muskelmasse ${de(analysis.muscleKg, 1)} kg`);
    if (Number.isFinite(analysis.leanKg)) parts.push(`fettfreie Masse ${de(analysis.leanKg, 1)} kg`);
    person.push(`Körperanalyse ${analysis.date}${analysis.source ? ` (${analysis.source}, Schätzung)` : ''}: ${parts.join(', ')}`);
  }
  const bp = [...(input.body || [])].reverse().find((b) => Number.isFinite(b.systolic) && Number.isFinite(b.diastolic));
  if (bp) person.push(`Blutdruck zuletzt: ${de(bp.systolic, 0)}/${de(bp.diastolic, 0)} mmHg (${bp.date})`);
  if (p.goals.length) person.push(`Ziele: ${p.goals.map((g) => GOALS[g]).join(', ')}`);
  if (p.goalNote) person.push(`Ziel-Notiz: ${p.goalNote}`);
  person.push(`Ernährungsform: ${DIETS[p.diet]}`);
  out.push({ title: 'Person & Ziele', text: person.join('\n') });

  const notes = [];
  if ((p.conditions || []).length) notes.push(`Erkrankungen: ${p.conditions.map((c) => CONDITIONS[c]).join(', ')}`);
  if ((p.restrictions || []).length) notes.push(`Einschränkungen Training: ${p.restrictions.map((r) => `${RESTRICTIONS[r]} (${RESTRICTION_AVOID[r]})`).join('; ')}`);
  if (p.diagnoses) notes.push(`Diagnosen: ${p.diagnoses}`);
  const meds = medicationsText(p);
  if (meds) notes.push(`Medikamente: ${meds}`);
  if (p.avoid.length) notes.push(`Allergene meiden: ${p.avoid.map((x) => ALLERGENS[x]).join(', ')}`);
  if (p.allergiesNote) notes.push(`Allergien/Unverträglichkeiten: ${p.allergiesNote}`);
  if (p.foodLikes) notes.push(`Isst gern: ${p.foodLikes}`);
  if (p.foodDislikes) notes.push(`Isst nicht gern: ${p.foodDislikes}`);
  if (p.notes) notes.push(`Notizen: ${p.notes}`);
  if (notes.length) out.push({ title: 'Diagnosen, Medikamente, Essen', text: notes.join('\n') });

  const series = L.series(input.labs || []);
  if (series.length) {
    const lines = ['Format: Wert (Datum) – neueste zuletzt; Referenz laut Labor.'];
    for (const s of series) {
      const values = s.points.slice(-12).map((x) => `${x.valueText} (${x.date})`).join(', ');
      const ref = s.referenceText ? `, Ref. ${s.referenceText}` : '';
      const st = s.points.at(-1)?.status;
      lines.push(`[${s.group}] ${s.name} [${s.unit}]: ${values}${ref}${st ? `, zuletzt ${L.STATUS_LABEL[st]}` : ''}`);
    }
    out.push({ title: `Laborverlauf (${series.length} Werte)`, text: lines.join('\n') });
  }
  const relevant = (input.dna || []).filter((f) => f.flag === 'achtung' || f.flag === 'gut');
  if (relevant.length) {
    out.push({ title: `DNA (Verbrauchertest, ${relevant.length} relevante Varianten)`, text: relevant.map((f) => `${f.gene} ${f.rs} ${f.gt || '?'}: ${f.flag === 'achtung' ? 'Achtung' : 'günstig'} – ${f.text}`).join('\n') });
  }
  if (input.sleep) out.push({ title: 'Schlaf (Daten auf diesem Gerät)', text: input.sleep });
  if (input.age) out.push({ title: 'Henda-Alter (Schätzung)', text: input.age });
  if (input.extra?.length) out.push({ title: 'Weitere Werte', text: input.extra.join('\n') });
  return out;
}

export const text = (input) => sections(input).map((s) => `## ${s.title}\n${s.text}`).join('\n\n');

export function systemPrompt(input) {
  return `Du bist der Gesundheits-Assistent in der App Henda. Antworte auf Deutsch, ehrlich, konkret und verständlich, ohne zu beschönigen. Heute ist ${input.today}. Du sprichst über ${input.profile.name}. Nutze die Daten unten (Laborverlauf mit Datum, DNA, Schlaf, Ziele). Nenne Werte mit Datum, erkläre Trends. Du bist kein Arzt und stellst keine Diagnosen; bei auffälligen Werten rätst du zur ärztlichen Abklärung. Empfiehl niemals, Medikamente abzusetzen, zu ändern oder neu zu beginnen – verweise dafür an den Arzt. Verbraucher-Gentests sind nicht klinisch validiert. Wenn Daten fehlen, sag das.

${text(input)}`;
}

/** Ohne Freigabe: nur die Frage, keine Profildaten. */
export function systemPromptWithoutData(today) {
  return `Du bist der Gesundheits-Assistent in der App Henda. Antworte auf Deutsch, ehrlich, konkret und verständlich, ohne zu beschönigen. Heute ist ${today}. Dir liegen keine persönlichen Daten vor – sag das, wenn die Frage welche bräuchte, und rate, unter „Profile“ die Freigabe für „KI fragen“ einzuschalten. Du bist kein Arzt und stellst keine Diagnosen. Empfiehl niemals, Medikamente abzusetzen, zu ändern oder neu zu beginnen.`;
}
