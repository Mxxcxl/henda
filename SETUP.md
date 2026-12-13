# Henda einrichten

Kurzfassung im [`README.md`](README.md). Die übernommene Methodik von Recovery,
Belastung, Schlaf und Vital-Alter steht (englisch) in
[`docs/PULSE-METHODIK.md`](docs/PULSE-METHODIK.md).

---

## Voraussetzungen

- iPhone mit iOS 17 oder neuer, Google-Health-App, gekoppelter Fitbit Air
- Zum Bauen: Mac mit Xcode (16 oder neuer) und `xcodegen` (`brew install xcodegen`)
  – oder ohne Mac: fertige IPA aus der CI per Sideloading
  ([`SIDELOADING.md`](SIDELOADING.md))
- Google-Konto (dasselbe wie in der Google-Health-App)
- Optional: Google-AI-Studio-Schlüssel (gratis) für den Gemini-Coach oder
  Anthropic-API-Schlüssel (kostenpflichtig) für den Claude-Coach

---

## Teil 1: Google Cloud (einmalig, ca. 10 Minuten)

Jeder nutzt sein eigenes Google-Cloud-Projekt. Im Repository gibt es keinen
gemeinsamen Schlüssel.

1. **Projekt anlegen:** [console.cloud.google.com](https://console.cloud.google.com)
   → neues Projekt, z. B. `vital-cockpit`.
2. **API aktivieren:** API-Bibliothek → **Google Health API** → *Aktivieren*.
3. **OAuth-Zustimmungsbildschirm** (Google Auth Platform): Nutzertyp **Extern**,
   Status **Testing**, unter *Zielgruppe → Testnutzer* die eigene Google-Adresse.
4. **Bereiche (Scopes)** unter *Datenzugriff* hinzufügen (Suche „Google Health API“):
   - `…/auth/googlehealth.health_metrics_and_measurements.readonly`
   - `…/auth/googlehealth.sleep.readonly`
   - `…/auth/googlehealth.activity_and_fitness.readonly`
   - `…/auth/googlehealth.profile.readonly`
5. **iOS-Client-ID:** *Anmeldedaten → OAuth-Client-ID → iOS*, Bundle-ID
   `de.vitalcockpit.app` (oder deine eigene aus `project.yml`; nach Sideloading die
   Bundle-ID, die die App beim Verbinden anzeigt). Client-ID kopieren – ein
   Client-Secret ist nicht nötig (PKCE).

> **Testmodus:** Refresh-Tokens laufen nach **7 Tagen** ab. Die App warnt vorher und
> du verbindest dich mit einem Tipp neu. Eine Veröffentlichung bräuchte eine
> Google-Prüfung der Gesundheits-Scopes – für private Nutzung nicht sinnvoll.

---

## Teil 2: App bauen und installieren

```bash
brew install xcodegen
xcodegen generate          # erzeugt VitalCockpit.xcodeproj aus project.yml
open VitalCockpit.xcodeproj
```

In Xcode: Schema **VitalCockpit** wählen → beim Ziel **VitalCockpit** und
**VitalWidget** unter *Signing & Capabilities* dein Team wählen (kostenlose Apple-ID
reicht) → iPhone anschließen → ▶︎.

> Mit kostenloser Apple-ID läuft die installierte App nach **7 Tagen** ab und muss neu
> aus Xcode installiert werden. Ein bezahlter Developer-Account verlängert das auf ein
> Jahr. Klappt die App-Group fürs Widget mit kostenloser ID nicht, kannst du das
> Widget-Ziel vorübergehend aus `project.yml` entfernen – Live-Puls und alles andere
> laufen auch ohne.

**In der App:** „Google Health verbinden“ → Client-ID einfügen → anmelden. Der erste
Sync holt 60 Tage. Ohne Google-Einrichtung: **Demo-Modus** unter „Mehr“.

---

## Teil 3: Live-Puls vom Fitbit Air

1. Google-Health-App öffnen → dein Air → **„Herzfrequenz teilen“** einschalten
   (falls angeboten: „Immer sichtbar“).
2. Henda → Tab **Live** → **Sensor verbinden** → beim ersten Mal Bluetooth
   erlauben → den Air in der Liste antippen.
3. Fragt die Google-Health-App nach einer Bestätigung, dort zustimmen. Erst danach
   kommen Werte (1× pro Sekunde).
4. Optional: Bewegungssensor erlauben (damit Gehen nicht als Stress zählt) und
   Mitteilungen erlauben (für Hinweise bei hohem Puls oder Stress).

Ab dann verbindet sich die App automatisch, sobald der Air in Reichweite ist – auch
im Hintergrund, solange du die App nicht im App-Umschalter wegwischst.

**Was der Air live sendet und was nicht:** nur den Puls (Bluetooth *Heart Rate
Measurement*, ohne RR-Intervalle). Live-HRV und der HRV-Vergleich der Atemübung
funktionieren deshalb nur mit einem Brustgurt (z. B. Polar H10, Garmin HRM). Die
nächtliche HRV kommt über die Google Health API.

**Funktioniert nicht?**
- Kein Gerät in der Liste: „Herzfrequenz teilen“ ist aus, der Air ist mit einer
  anderen App verbunden, oder Bluetooth ist aus.
- Verbunden, aber keine Werte: Bestätigung in der Google-Health-App fehlt.
- „Warte auf … (verbindet automatisch)“: Air außer Reichweite oder Freigabe beendet.

---

## Teil 4: Coach (optional)

- **Ohne alles:** Offline-Regeln antworten zu Training, Schlaf, Stress, HRV, Alter.
- **Apple Intelligence:** auf iPhones mit iOS 26 und Apple Intelligence automatisch,
  komplett auf dem Gerät.
- **Claude:** Schlüssel in der Anthropic-Konsole erstellen → in Henda
  *Mehr → Coach* eintragen. Der Schlüssel liegt nur im iOS-Schlüsselbund. Jede
  Frage wird über dein Anthropic-Konto abgerechnet. Deine Frage und eine
  Zusammenfassung deiner Kennzahlen gehen an Anthropic. Serverseitige
  Ausweichmodelle sind aktiviert: Ist das Hauptmodell nicht verfügbar oder lehnt es
  ab, darf Anthropic automatisch ein anderes Modell antworten lassen.
- **Gemini (gratis):** Auf [aistudio.google.com/apikey](https://aistudio.google.com/apikey)
  mit deinem Google-Konto einen Schlüssel erstellen → in Henda *Mehr → Gemini*
  eintragen. Der Schlüssel liegt nur im iOS-Schlüsselbund. Ehrlich zu den Grenzen
  (Stand 13.12.2026, laut Google):
  - **Limits:** Die Gratisstufe hat Limits pro Minute und pro Tag; Google
    veröffentlicht sie nur in deinem Konto unter
    [aistudio.google.com/rate-limit](https://aistudio.google.com/rate-limit).
    Darüber kommt Fehler 429 statt einer Antwort (es wird nichts abgebucht). Der
    Tageszähler setzt sich um Mitternacht US-Westküstenzeit zurück.
  - **Modelle ändern sich:** Google tauscht Gratis-Modelle regelmäßig aus. Standard
    ist `gemini-3.8-flash`; meldet Henda „Modell gibt es nicht“ oder „Limit 0“,
    trag unter *Mehr → Gemini* ein anderes Gratis-Modell aus
    [Googles Preisliste](https://aistudio.google.com/docs/pricing) ein.
  - **Datenschutz:** Deine Frage und eine Zusammenfassung deiner Kennzahlen gehen an
    Google. Laut [Gemini-API-Bedingungen](https://ai.google.dev/gemini-api/terms)
    nutzt Google Gratis-Anfragen zum Verbessern seiner Produkte, und Menschen können
    sie (vom Konto getrennt) lesen. **Ausnahme:** Für Nutzer in EU/EWR, Schweiz und
    UK gelten auch gratis die Datenregeln der bezahlten Stufe (kein Training mit
    deinen Anfragen).
  - **Nutzungsregeln:** Die Bedingungen verlangen ein Alter ab 18 und verbieten die
    Nutzung als medizinische Beratung. Henda nutzt Gemini nur als Erklärhilfe zu
    deinen eigenen Werten; das ersetzt keinen Arzt.

---

## So rechnen die neuen Funktionen

### Live-Zonen, Kalorien, Belastung
- Zonen nach Herzfrequenz-Reserve (Karvonen): ab 20/30/45/60/72/85 % zwischen
  Ruhepuls (Median der letzten 7 Tage aus Google, sonst 60) und Maxpuls (Tanaka
  `208 − 0,7 × Alter` oder manuell).
- Belastung wie Pulse: gewichtete Zonenminuten, `21 × (1 − e^(−Last/450))`.
- Kalorien: Keytel et al. 2005 aus Puls, Alter, Gewicht, Geschlecht; nie unter dem
  Grundumsatz (Mifflin-St Jeor). Schätzung, kein Laborwert.

### Live-Stress und Stress-Monitor (0–3)
- Abstand des Median-Pulses (Live: 2 Minuten; Tagesverlauf: 5-Minuten-Fenster) zum
  Ruhepuls, verglichen mit deinen typischen ruhigen Wachphasen der letzten 14 Tage:
  `z = (Abstand − Mittel) / max(Streuung, 4)`, `Stress = 3 × logistisch(1,3 z − 0,85)`.
- Bereiche: unter 1 niedrig, unter 2 mittel, ab 2 hoch.
- Kein Stress: Schlaf, Workouts (inkl. 20 Minuten danach, auch Live-Workouts),
  Fenster ab 40 % der Herzfrequenz-Reserve, beim Live-Stress zusätzlich erkannte
  iPhone-Bewegung (Gehen, Laufen, Rad – Autofahren zählt als Stress).
- Persönliche Referenz ab 3 Tagen mit genug ruhigen Wachphasen, vorher ein
  Startwert (dann steht „noch nicht kalibriert“ dabei).
- Typischer Wochentag: Median der gleichen Wochentage 1–8 Wochen zurück, nur Tage
  mit mindestens 4 Stunden Ruhe-Wachdaten.

### Live-HRV (nur mit RR-Intervallen)
RMSSD über 60 Sekunden; Schlagabstände außerhalb 300–2000 ms oder mit mehr als 20 %
Sprung werden verworfen (Malik-Filter).

### Alterungstempo
Vital-Alter des letzten Tages jeder Kalenderwoche, Regressionsgerade über bis zu 26
Wochen, `Tempo = 1 + Steigung × min(1, Wochen/26)`, begrenzt auf −1,0 bis 3,0.
Ab 4 Wochen sichtbar, bis 8 Wochen als „kalibriert“ markiert.

---

## Selbsttests

```bash
cd SelfTest && swift run vital-selftest
```

Prüft u. a. den Bluetooth-Parser (Flags, 8/16-Bit-Puls, Energie, RR), HRV-Filter,
Zonen, Kalorien, Stress-Monitor mit synthetischen Tagen, Alterungstempo,
Atem-Taktgeber, Sitzungsspeicher und den Claude-Request.

---

## Haftungsausschluss

Kein Medizinprodukt. Alle Werte sind Schätzungen zur Orientierung, nicht klinisch
validiert und nicht für medizinische Entscheidungen. Bei Beschwerden: Arzt, nicht
App. WHOOP ist eine Marke von WHOOP, Inc.; Google, Fitbit und Google Health sind
Marken von Google LLC; Apple Intelligence ist eine Marke von Apple Inc.; Claude ist
eine Marke von Anthropic; Gemini ist eine Marke von Google LLC. Dieses Projekt ist unabhängig.
