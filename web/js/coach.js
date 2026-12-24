// Coach: Offline-Regeln aus deinen Werten (ohne KI, ohne Internet) oder
// Claude über deinen eigenen API-Schlüssel. Mit Schlüssel gehen deine Frage
// und eine Zusammenfassung deiner Kennzahlen an Anthropic.

import { alternating, dec, hm } from './core.js';

export const SUGGESTIONS = [
  'Wie erholt bin ich heute?',
  'Soll ich heute hart trainieren?',
  'Warum ist mein Stress hoch?',
  'Wie war mein Schlaf?',
  'Wie senke ich meinen Ruhepuls?',
  'Wie verbessere ich meine VO₂max?',
];

/**
 * Kennzahlen als Text (für Claude und für die Offline-Antworten).
 * ctx: {profile, bpm, liveStress, day (Stress-Tag), google: {today, yesterday, last7}, sessionsToday}
 */
export function facts(ctx) {
  const lines = [];
  const p = ctx.profile;
  lines.push(`Profil: ${p.age} Jahre, Ruhepuls-Einstellung ${p.restingHR} bpm, Maxpuls ${p.maxHR} bpm, ${p.weightKg} kg.`);
  if (ctx.bpm) lines.push(`Puls jetzt (live): ${ctx.bpm} bpm.`);
  if (ctx.liveStress?.kind === 'value') lines.push(`Live-Stress jetzt: ${dec(ctx.liveStress.value)} von 3.`);
  if (ctx.day) {
    const b = ctx.day.bandMinutes;
    lines.push(`Stress heute: niedrig ${hm(b.low)} h, mittel ${hm(b.medium)} h, hoch ${hm(b.high)} h; Ø ${ctx.day.average !== null ? dec(ctx.day.average) : '–'}.`);
    if (ctx.day.longestHigh) {
      const minutes = Math.round((ctx.day.longestHigh.end - ctx.day.longestHigh.start) / 60000);
      lines.push(`Längste Phase mit hohem Stress: ab ${new Date(ctx.day.longestHigh.start).toTimeString().slice(0, 5)}, ${minutes} Minuten.`);
    }
  }
  const g = ctx.google || {};
  if (g.today?.restingHR) lines.push(`Ruhepuls heute: ${Math.round(g.today.restingHR)} bpm.`);
  if (g.avgRestingHR) lines.push(`Ruhepuls Ø 7 Tage: ${Math.round(g.avgRestingHR)} bpm.`);
  if (g.today?.hrv) lines.push(`HRV letzte Nacht: ${Math.round(g.today.hrv)} ms.`);
  if (g.avgHrv) lines.push(`HRV Ø 7 Tage: ${Math.round(g.avgHrv)} ms.`);
  if (g.today?.mainSleepMinutes) lines.push(`Schlaf letzte Nacht: ${hm(g.today.mainSleepMinutes)} h.`);
  if (g.avgSleep) lines.push(`Schlaf Ø 7 Nächte: ${hm(g.avgSleep)} h.`);
  if (g.today?.steps) lines.push(`Schritte heute: ${g.today.steps}.`);
  const ins = ctx.insights || {};
  if (ins.readiness) {
    const r = ins.readiness;
    lines.push(`Bereitschaft (eigene Formel, 0–100): ${r.score} für die Nacht zum ${r.key}${r.stale ? ' (veraltet)' : ''}${r.provisional ? ', vorläufig' : ''}; ${r.parts.map((p) => `${p.label} ${Math.round(p.value)} ${p.unit} (Vergleich ${Math.round(p.baseline)})`).join(', ')}.`);
  }
  if (ins.plan) lines.push(`Trainingsempfehlung heute: ${ins.plan.title}${ins.plan.hr ? ` (${ins.plan.hr[0]}–${ins.plan.hr[1]} bpm)` : ''}.`);
  if (ins.sleep && ins.sleep.debt !== null) lines.push(`Schlafschuld 7 Tage: ${hm(ins.sleep.debt)} h; Schlafbedarf heute Nacht ~${hm(ins.sleep.tonight)} h.`);
  if (ins.acwr?.ratio) lines.push(`Belastungsverhältnis akut/chronisch: ${dec(ins.acwr.ratio, 2)}.`);
  if (ctx.sessionsToday?.length) {
    lines.push(`Live-Sitzungen heute: ${ctx.sessionsToday.map((s) => `${s.title} ${Math.round(s.minutes)} min, Belastung ${dec(s.strain)}`).join('; ')}.`);
  }
  if (ctx.plus) lines.push(ctx.plus);
  return lines.join('\n');
}

const has = (text, words) => words.some((w) => text.includes(w));

/** Feste Regeln – ehrlich, wenn Daten fehlen. */
export function rulesAnswer(question, ctx) {
  const q = question.toLowerCase();
  const g = ctx.google || {};
  const missingGoogle = 'Dafür fehlen mir Werte von Google (Ruhepuls, HRV, Schlaf). Verbinde Google Health unter „Mehr“ – oder trag deinen Ruhepuls dort selbst ein.';

  const ins = ctx.insights || {};
  if (has(q, ['erhol', 'recovery', 'fit heute', 'bereit']) && ins.readiness) {
    const r = ins.readiness;
    const word = r.band === 'gruen' ? 'Gut erholt' : r.band === 'gelb' ? 'Mittel erholt' : 'Eher nicht erholt';
    return `${word}: Bereitschaft ${r.score} von 100 (Nacht zum ${r.key.slice(8, 10)}.${r.key.slice(5, 7)}.). ${r.parts.map((p) => `${p.label} ${p.key === 'sleep' ? `${hm(p.value)} h` : `${Math.round(p.value)} ${p.unit}`}`).join(', ')}.${r.stale ? ' Achtung: Das ist nicht die letzte Nacht – neue Daten laden.' : ''}${r.provisional ? ' Noch vorläufig (wenige Vergleichsnächte).' : ''} Eigene Formel, keine Messung von „Erholung“.`;
  }
  if (has(q, ['trainier', 'training', 'workout', 'hart']) && ins.plan && ins.plan.level !== 'offen') {
    const p = ins.plan;
    return `${p.title}. ${p.text}${p.hr ? ` Puls etwa ${p.hr[0]}–${p.hr[1]} bpm.` : ''}${p.reasons.length ? ` (Grund: ${p.reasons.join(', ')}.)` : ''}`;
  }
  if (has(q, ['erhol', 'recovery', 'fit heute'])) {
    if (!g.today?.hrv && !g.today?.restingHR) return missingGoogle;
    const parts = [];
    let score = 0;
    if (g.today?.hrv && g.avgHrv) {
      const d = (g.today.hrv - g.avgHrv) / g.avgHrv;
      score += d > 0.05 ? 1 : d < -0.1 ? -1 : 0;
      parts.push(`HRV ${Math.round(g.today.hrv)} ms (Ø ${Math.round(g.avgHrv)})`);
    }
    if (g.today?.restingHR && g.avgRestingHR) {
      const d = g.today.restingHR - g.avgRestingHR;
      score += d < -1 ? 1 : d > 3 ? -1 : 0;
      parts.push(`Ruhepuls ${Math.round(g.today.restingHR)} (Ø ${Math.round(g.avgRestingHR)})`);
    }
    if (g.today?.mainSleepMinutes) {
      score += g.today.mainSleepMinutes >= 420 ? 1 : g.today.mainSleepMinutes < 360 ? -1 : 0;
      parts.push(`Schlaf ${hm(g.today.mainSleepMinutes)} h`);
    }
    const verdict = score >= 1 ? 'Gut erholt.' : score <= -1 ? 'Eher nicht erholt.' : 'Normal erholt.';
    return `${verdict} ${parts.join(', ')}. Das ist eine grobe Einordnung aus wenigen Werten, keine Messung.`;
  }
  if (has(q, ['trainier', 'training', 'workout', 'hart'])) {
    const tired = (g.today?.hrv && g.avgHrv && g.today.hrv < g.avgHrv * 0.9) || (g.today?.mainSleepMinutes && g.today.mainSleepMinutes < 360);
    if (!g.today) return `${missingGoogle} Ohne diese Werte: Wenn du dich frisch fühlst, ist eine harte Einheit okay; sonst locker im Bereich Leicht bis Moderat.`;
    return tired
      ? 'Heute eher locker: HRV unter deinem Schnitt oder kurzer Schlaf. 30–45 Minuten im Bereich Leicht bis Moderat, hart dann morgen.'
      : 'Deine Werte sprechen nicht gegen eine harte Einheit. Gut aufwärmen und auf dein Gefühl hören.';
  }
  if (has(q, ['stress'])) {
    if (!ctx.day) return 'Für heute habe ich noch zu wenig Puls (mindestens 30 Minuten). Verbinde den Fitbit Air auf „Live“ oder lade die Werte von Google.';
    const b = ctx.day.bandMinutes;
    let text = `Heute: niedrig ${hm(b.low)} h, mittel ${hm(b.medium)} h, hoch ${hm(b.high)} h.`;
    if (ctx.day.longestHigh) {
      const minutes = Math.round((ctx.day.longestHigh.end - ctx.day.longestHigh.start) / 60000);
      text += ` Die längste hohe Phase begann um ${new Date(ctx.day.longestHigh.start).toTimeString().slice(0, 5)} und dauerte ${minutes} Minuten.`;
    }
    text += ' Der Wert kommt nur aus dem Puls – Kaffee, Hitze, Krankheit oder ein Spaziergang ohne Workout-Eintrag erhöhen ihn auch. Wenn du magst: 3 Minuten Resonanzatmung unter „Atmen“.';
    return text;
  }
  if (has(q, ['schlaf', 'geschlafen'])) {
    if (!g.today?.mainSleepMinutes) return 'Ich habe keine Schlafdaten. Die kommen nur von Google Health (unter „Mehr“ verbinden).';
    const avg = g.avgSleep ? ` (Ø 7 Nächte ${hm(g.avgSleep)} h)` : '';
    const advice = g.today.mainSleepMinutes < 420 ? ' Unter 7 Stunden: Am meisten hilft eine feste Zubettgehzeit.' : ' Das ist im empfohlenen Bereich.';
    return `Letzte Nacht ${hm(g.today.mainSleepMinutes)} h geschlafen${avg}.${advice}`;
  }
  if (has(q, ['ruhepuls'])) {
    return 'Der Ruhepuls sinkt vor allem durch regelmäßiges Ausdauertraining (3–4× pro Woche, überwiegend locker), genug Schlaf und wenig Alkohol. Veränderungen sieht man meist nach 4–8 Wochen.';
  }
  if (has(q, ['vo2', 'vo₂', 'ausdauer', 'kondition'])) {
    const hi = Math.round(ctx.profile.maxHR * 0.95);
    const lo = Math.round(ctx.profile.maxHR * 0.85);
    return `Am wirksamsten: 1–2× pro Woche Intervalle (z. B. 4×4 Minuten bei 85–95 % Maxpuls, bei dir ${lo}–${hi} bpm, 3 Minuten locker dazwischen) plus 2–3 lockere Einheiten. Nach 6–8 Wochen ist eine Verbesserung typischerweise messbar.`;
  }
  if (has(q, ['puls'])) {
    return ctx.bpm ? `Dein Puls ist gerade ${ctx.bpm} bpm.` : 'Gerade kommt kein Live-Puls. Auf „Live“ den Fitbit Air verbinden.';
  }
  return 'Das kann ich offline nicht beantworten. Ich kenne feste Antworten zu Erholung, Training, Stress, Schlaf, Ruhepuls und VO₂max. Für freie Fragen trag unter „Mehr“ einen kostenlosen Gemini-Schlüssel ein.';
}

const SYSTEM = `Du bist der Coach in der App „Henda“ (Fitbit Air, Apple Watch oder Pulsgurt). Antworte auf Deutsch, kurz (höchstens 6 Sätze), konkret und ehrlich.
Nutze nur die Werte unten; erfinde keine Zahlen. Wenn Werte fehlen, sag das.
Der Stresswert ist eine Schätzung aus dem Puls (0–3), keine Messung von Stresshormonen.
Gen-Hinweise sind Veranlagungen, keine Diagnosen. Kein Ersatz für ärztlichen Rat. Bei Brustschmerz, Atemnot oder Ohnmacht: sofort Notruf 112.`;

/** Fragt Claude (direkt aus dem Browser mit dem Schlüssel des Nutzers). */
export async function askClaude(key, history, ctx) {
  const res = await fetch('https://api.anthropic.com/v1/messages', {
    method: 'POST',
    headers: {
      'x-api-key': key.trim(),
      'anthropic-version': '2026-10-21',
      'anthropic-beta': 'server-side-fallback-2026-07-01',
      'anthropic-dangerous-direct-browser-access': 'true',
      'content-type': 'application/json',
    },
    body: JSON.stringify({
      model: 'claude-opus-5-5',
      max_tokens: 8000,
      output_config: { effort: 'low' },
      fallbacks: 'default',
      system: [{ type: 'text', text: `${SYSTEM}\n\nDeine Werte (Stand ${new Date().toLocaleString('de-DE')}):\n${facts(ctx)}`, cache_control: { type: 'ephemeral' } }],
      messages: alternating(history).map((m) => ({ role: m.role, content: m.text })),
    }),
  });
  const json = await res.json().catch(() => ({}));
  if (!res.ok) throw new Error(`Claude: HTTP ${res.status} – ${json.error?.message || 'unbekannter Fehler'}`);
  if (json.stop_reason === 'refusal') throw new Error('Claude hat die Antwort abgelehnt.');
  const text = (json.content || []).filter((b) => b.type === 'text').map((b) => b.text).join('\n').trim();
  if (!text) throw new Error('Claude hat keinen Text geliefert.');
  return text;
}


/**
 * Fragt Gemini (Google AI Studio, Gratisstufe möglich) direkt aus dem Browser mit dem
 * Schlüssel des Nutzers. Schlüssel im Header, nicht in der Adresse.
 * Ehrlich: Außerhalb von EWR/Schweiz/UK darf Google Gratis-Anfragen zum Training nutzen.
 */
export async function askGemini(key, model, history, ctx) {
  return askGeminiWith(key, model, history, `${SYSTEM}\n\nDeine Werte (Stand ${new Date().toLocaleString('de-DE')}):\n${facts(ctx)}`);
}

/** Ausweichmodelle, wenn das gewählte überlastet ist. Reihenfolge wie in Core/Coach/GeminiClient.swift. */
export const GEMINI_FALLBACKS = ['gemini-3.6-flash', 'gemini-3.5-flash-lite', 'gemini-3.1-flash-lite'];
const BUSY = [500, 502, 503, 504];

/** Gemini mit eigener Systemanweisung (auch für „KI fragen“ mit Profilkontext). */
export async function askGeminiWith(key, model, history, systemText, fetchFn = (...a) => fetch(...a), pauses = [1200, 3000]) {
  const m = String(model || 'gemini-3.8-flash').trim().replace(/^models\//, '');
  const body = JSON.stringify({
    systemInstruction: { parts: [{ text: systemText }] },
    contents: alternating(history).map((x) => ({ role: x.role === 'assistant' ? 'model' : 'user', parts: [{ text: x.text }] })),
    generationConfig: { maxOutputTokens: 8192 },
  });
  const steps = [[m, 0], [m, pauses[0]], ...GEMINI_FALLBACKS.filter((x) => x !== m).map((x) => [x, 0]), [m, pauses[1]]];
  const gone = new Set();
  let res = null, first = null;
  for (const [name, wait] of steps) {
    if (gone.has(name)) continue;
    if (wait) await new Promise((r) => setTimeout(r, wait));
    try {
      res = await fetchFn(`https://generativelanguage.googleapis.com/v1beta/models/${encodeURIComponent(name)}:generateContent`, {
        method: 'POST', headers: { 'x-goog-api-key': key.trim(), 'content-type': 'application/json' }, body,
      });
    } catch {
      throw new Error('Gemini nicht erreichbar (keine Internetverbindung?)');
    }
    if (!BUSY.includes(res.status) && res.status !== 429 && res.status !== 404) { first = null; break; }
    // 429 = Kontingent dieses Modells leer, 404 = Modell abgeschaltet: nicht noch einmal fragen.
    if (!BUSY.includes(res.status)) gone.add(name);
    first ??= res;
  }
  if (first) res = first;
  if (BUSY.includes(res.status)) throw new Error(`Google ist gerade überlastet (Fehler ${res.status}). Es liegt nicht an dir oder deinem Schlüssel. Bitte in ein paar Minuten nochmal`);
  const json = await res.json().catch(() => ({}));
  if (res.status === 429) throw new Error('Gemini: Gratis-Limit für heute erreicht (setzt sich um 9 Uhr deutscher Zeit zurück)');
  if (res.status === 404) throw new Error(`Gemini: Modell „${m}“ gibt es nicht (mehr). Unter „Mehr“ ein anderes Modell eintragen`);
  if (!res.ok) throw new Error(`Gemini: HTTP ${res.status} – ${json.error?.message || 'unbekannter Fehler'}`);
  if (json.promptFeedback?.blockReason) throw new Error('Gemini hat die Frage abgelehnt.');
  const cand = json.candidates?.[0];
  if (['SAFETY', 'PROHIBITED_CONTENT', 'BLOCKLIST', 'SPII'].includes(cand?.finishReason)) throw new Error('Gemini hat die Antwort abgelehnt.');
  const text = (cand?.content?.parts || []).filter((p) => !p.thought && typeof p.text === 'string').map((p) => p.text).join('').trim();
  if (!text) throw new Error('Gemini hat keinen Text geliefert.');
  return text;
}
