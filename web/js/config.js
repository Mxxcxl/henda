// Öffentliche Kennungen für die geteilte Web-Adresse. Hier stehen KEINE Geheimnisse:
// Eine OAuth-Client-ID ist bei Browser-Anmeldungen absichtlich öffentlich (sie steht
// in jeder Anmelde-Adresse). Geheime Schlüssel (Gemini, Claude, Tokens) kommen nie
// hierher – die trägt jede Person selbst unter „Mehr“ ein, sie bleiben im Browser.
// Leer = die Person trägt die ID selbst unter „Mehr“ ein.
export const CONFIG = {
  // pulsoid.net/ui/api-clients → Client mit Weiterleitung auf die Adresse dieser Seite.
  pulsoidClientId: '4bf9ae53-4fc5-411e-97a9-9fafc4c4e5bc',
  // Google Cloud → Anmeldedaten → OAuth-Client-ID (Webanwendung).
  googleClientId: '100140682288-hm8oqlmuuusis0qe7p7lab1r80ees42l.apps.googleusercontent.com',
  // Gemini-Standardmodell (Gratisstufe laut aistudio.google.com am 13.12.2026). Unter „Mehr“ änderbar.
  geminiModel: 'gemini-3.8-flash',
};
