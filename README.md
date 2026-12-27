# Henda – iPhone-App für den Fitbit Air

> **Aufs iPhone mit einem Befehl:** siehe [AUF-DEM-IPHONE.md](AUF-DEM-IPHONE.md) (`Tools/iphone.sh`).

> Früher „Vital Cockpit“. Nur der sichtbare Name und das Symbol haben sich geändert;
> Projekt-, Ziel- und Bundle-Namen (`VitalCockpit`, `de.vitalcockpit.app`) bleiben,
> damit bestehende Google-Anmeldedaten und Installationen weiter passen.

Private iOS-App (iOS 17+), die deinen **Fitbit Air** auf zwei Wegen nutzt:

1. **Live per Bluetooth** – Puls in Echtzeit, Zonen, Live-Stress, Sitzungen,
   Atemübung, Puls auf Sperrbildschirm und Dynamic Island.
2. **Tagesdaten über die Google Health API** – Schlaf, nächtliche HRV, Ruhepuls,
   Atemfrequenz, Schritte, Workouts und Puls-Tagesverlauf. Daraus berechnet die App
   Recovery, Belastung, Schlafbedarf, Stress-Monitor, Vital-Alter und Alterungstempo.

Seit **0.4** zusätzlich mit **Apple Watch über Apple Health** (Schlafphasen, HRV,
Gehpuls, Pulserholung, SpO₂, EKG-Einordnung, Herz-Mitteilungen) – siehe
„Neu in 0.4“ unten.

Alles wird **auf dem iPhone** gerechnet. Kein Server, kein Abo. Ausnahmen, nur wenn
du sie nutzt: Coach-Fragen an Claude oder Google Gemini (mit deinem eigenen
Schlüssel; Gene und Blutwerte nur nach ausdrücklicher Freigabe), Suchbegriffe bzw.
Barcodes an Open Food Facts, der gewählte Wetter-Ort an Open-Meteo.

> **Keine Verbindung zu WHOOP, Google, Fitbit oder Apple.** Kein Medizinprodukt –
> alle Werte sind Schätzungen. Lizenz: Apache-2.0 (siehe [`LICENSE`](LICENSE),
> [`NOTICE`](NOTICE)).

> **Ohne Mac und Xcode:** Es gibt zusätzlich eine **Web-App** (Ordner `web/`) mit
> Live-Puls per Bluetooth, Stress-Monitor, Atemübung und Coach. Auf dem iPhone läuft
> sie im Browser **Bluefy** (Safari kann kein Bluetooth). Einrichtung und ehrliche
> Grenzen: [`WEBAPP.md`](WEBAPP.md).

---

## Neu in 0.4

- **Schwarz-Weiß-Design** (#070708), animierte Ringe, Haptik, Konfetti für Abzeichen.
- **Schlafwert** wie bei Bevel: Bausteine, Schlafbedarf, Einschlafzeit,
  Nachtdiagramm HF/HRV/Atmung/SpO₂.
- **Herz-Cockpit** (Ruhe-, Geh-Puls, Pulserholung, VO₂max, Nacht-Abfall, HRV,
  Blutdruck, EKGs, Mitteilungen, Hebel aus Genen und Blutwerten).
- **DNA-Plan**, **Training** mit geführten Intervallen und Sprachansage,
  **Kraft-Log**, **Ernährung** mit Barcode, **Beschwerden** (Auslöser im Essen finden), **Wetter**, **Erfolge**.
- **Gemini-Coach** mit kostenlosem Schlüssel aus Google AI Studio.
- **Henda teilen** mit QR-Code. Installation ohne 7-Tage-Ärger: [`SIDELOADING.md`](SIDELOADING.md).
- **Apple Watch live über Pulsoid:** Puls der Uhr in Echtzeit im Tab Live
  (kostenlose App „Pulsoid“ auf iPhone und Watch, Anmeldung per Knopf in Henda).

## Was die App kann

### Live (Tab „Live“)
- **Puls in Echtzeit** vom Fitbit Air (sobald in der Google-Health-App
  „Herzfrequenz teilen“ an ist) oder von jedem Brustgurt / jeder Uhr mit dem
  Bluetooth-Standard *Heart Rate Service*.
- **„Gerade jetzt“-Übersicht:** Puls gegenüber Ruhepuls, Zone, Live-Stress,
  Live-HRV (nur mit Brustgurt), iPhone-Bewegung und der Tagesstand aus Google mit
  Uhrzeit des letzten Syncs.
- **Live-Ticker „Was gerade passiert“:** Verbindung, Zonenwechsel, Stresswechsel,
  Bewegung, Sitzungen und Hinweise mit Uhrzeit.
- **Live-Stress (0–3)** aus den letzten 2 Minuten – Bewegung (iPhone-Sensor oder
  Puls ab 40 % der Herzfrequenz-Reserve) zählt nicht als Stress.
- **Sitzungen:** Workout (Zonen, Kalorien, Belastung 0–21 live), Atemübung,
  freie Messung. Läuft auch bei gesperrtem iPhone weiter.
- **Geführte Atemübung** (Resonanz 5,5/5,5 s, Beruhigung 4/6 s, Box 4-4-4-4) mit
  Live-Puls darunter – du siehst, ob dein Puls mit dem Atem schwingt.
- **Live-Aktivität:** Puls, Zone, Stress und Sitzungstimer auf dem Sperrbildschirm
  und in der Dynamic Island.
- **Hinweise (optional):** hoher Puls in Ruhe (Schwelle einstellbar, 3 Minuten,
  ohne erkannte Bewegung) und anhaltender Stress (10 Minuten ≥ 2,3).
- **Simulation** zum Ausprobieren ohne Sensor – überall als „Simulation“ markiert.

### Live-Monitor fürs Training (Laufband)

Start im Live-Tab mit **Laufband**: Vollbild mit großem Puls im Zonenring.
Tempo und Steigung stellst du per Knopf ein (die Uhr kennt dein Tempo nicht).
Daraus rechnet die App live:

- **Anlaufzeit** – Sekunden, bis dein Puls nach einem schnelleren Tempo 63 % des
  Anstiegs erreicht. Kürzer = besser trainiert.
- **Herz-Drift** – Pulsanstieg bei gleichem Tempo (nach 5 min Einschwingen);
  unter 5 % spricht für gute Grundlagenausdauer bei diesem Tempo.
- **Meter pro Herzschlag** – Effizienz, Steigung nach der ACSM-Laufformel umgerechnet.
- **Erholungspuls** – nach „Belastung beenden“ misst die App 2 Minuten, wie
  schnell der Puls fällt (Bewertung angelehnt an Cole et al., NEJM 1999), und
  schickt die Auswertung als Mitteilung.
- **Form-Check** – Puls in Minute 4–5 bei deinem üblichen Starttempo gegen deine
  letzten Läufe: zeigt, ob du heute erholt bist.
- **Trainingslast** (TRIMP, akut : chronisch) als Rechenbaustein im Kern.

Alles sind Schätzungen aus dem Puls, keine medizinischen Werte.

### Stress-Monitor
- Bogen 0–3 (niedrig / mittel / hoch) mit „Letzte Aktualisierung“, heute auch live.
- Tagesverlauf in 5-Minuten-Fenstern mit Schlaf- und Aktivitätsblöcken.
- Zusammenfassung („Du warst die meiste Zeit im Bereich mit niedrigem Stress. Dein
  längster Zeitraum mit hohem Stress begann um … und dauerte … Minuten.“) und
  Sprung zum Coach.
- **Tag gesamt vs. typischer Wochentag** (Median der gleichen Wochentage, 1–8
  Wochen zurück).

### Coach (Tab „Coach“)
Drei Engines, automatisch in dieser Reihenfolge:
1. **Claude** (Anthropic) mit deinem eigenen API-Schlüssel (liegt nur im
   iOS-Schlüsselbund). Serverseitige Ausweichmodelle sind aktiviert.
2. **Apple Intelligence auf dem Gerät** (iOS 26, passendes iPhone) – nichts
   verlässt das iPhone.
3. **Offline-Regeln** – immer verfügbar, ohne KI.

Der Coach bekommt nur echte, berechnete Werte: Recovery, HRV, Ruhepuls, Schlaf,
Belastung, Stress, Live-Puls, Vital-Alter, Alterungstempo und 7 Tageszeilen.

### Körper (Tab „Körper“, ab App 0.3)
- **Was jetzt zählt:** priorisierte Hinweise aus Blutwerten, Waage, Genen, Schlafrhythmus
  und Trainingslast, jeweils als *Befund*, *Gene* oder *Vermutung* gekennzeichnet.
- **Blutwerte** (13 Werte, gleiche Grenzen wie die Web-App) mit Bewertung und Verlauf,
  **Waage & Maßband** (Gewichtskurve, BMI, Taille/Größe, Trend pro Woche),
  **Fitness** (VO₂max gegen die Norm deines Alters), **Energiebedarf** (Mifflin-St Jeor mit
  wählbarer Aktivität).
- **Gene:** DNA-Rohdaten von 23andMe, AncestryDNA oder MyHeritage (auch als ZIP).
  Gespeichert werden nur die 29 Varianten des Panels, nicht die ganze Datei.
- **Arztbericht:** automatische Fragen, eigene Notizen, Blutwerte, Basisdaten,
  28-Tage-Vitalwerte vom Tracker, genetische Hinweise – als A4-PDF zum Teilen.
- **Daten aus der Web-App übernehmen:** dort *Mehr → Daten → Als Datei sichern*, hier
  *Körper → + → Datei einlesen*. Übernommen werden Blutwerte, Messungen, Gene,
  Notizen und die Aktivitätsstufe; doppelte Einträge werden erkannt. WHOOP-Nachtwerte,
  Check-ins und Laufband-Läufe aus der Web-App bleiben dort – die App rechnet mit
  deinen Google-Daten.
- **Plan für heute** (Heute-Tab): eine klare Ansage aus Recovery, Frühwarnung,
  Trainingslast und Schlafschuld, mit Strain-Ziel und Schlafenszeit.
- Links in die App: `henda://heute`, `henda://koerper`, `henda://koerper/arztbericht`,
  `henda://trends`, `henda://live`, `henda://coach`, `henda://mehr`.

### Vital-Alter & Alterungstempo
- Biologisches „Vital-Alter“ aus VO₂max, HRV, Ruhepuls, Schlaf und Aktivität
  (von Pulse übernommen) – jetzt mit einer Nachkommastelle.
- **Alterungstempo** (z. B. „0,8x“) auf einem Lineal von −1,0x bis 3,0x: Steigung
  deines wöchentlichen Vital-Alters über bis zu 26 Wochen, bei wenig Daten zur
  1,0x hin gedämpft. Wöchentlich (Sonntag) neu.

### Aus Pulse übernommen
Recovery (1–99 %), Belastung (0–21) mit Tagesziel, Schlaf (Bedarf, Schuld,
Leistung, Hypnogramm), Health-Monitor (Ruhepuls, HRV, Atmung, SpO₂, Temperatur
im persönlichen Band), Journal, Trends (jetzt über das Diagramm-Symbol im Heute-Tab
und im Körper-Tab), Widgets, Deutsch/Englisch.

---

## Ehrliche Grenzen

- **Ungetestet auf echtem Gerät.** Die App kompiliert auf GitHubs Mac-Server
  (Workflow `ipa`), und die Rechen-Logik ist durch Selbsttests mit synthetischen
  Pulsverläufen abgedeckt. Auf einem echten iPhone mit echtem Fitbit Air lief sie
  noch nicht – Fehler in der Bedienung sind möglich.
- **Der Fitbit Air sendet live nur den Puls** (1×/s), keine Schlag-zu-Schlag-
  Intervalle. Live-HRV gibt es daher nur mit Brustgurt; die HRV der Nacht kommt
  über Google.
- **Google-Daten sind nicht live.** Sie kommen beim Sync (manuell oder als
  Hintergrund-Sync, den iOS selbst terminiert).
- **Google im Testmodus:** Die Anmeldung läuft nach 7 Tagen ab und muss erneuert
  werden (ein Tipp).
- **Kostenlose Apple-ID:** Die installierte App läuft nach 7 Tagen ab und muss neu
  signiert werden (SideStore kann das auf dem iPhone). Dauerhaft nur mit dem
  Apple Developer Program (99 €/Jahr). Details: [`SIDELOADING.md`](SIDELOADING.md).
- **Apple Health ungetestet auf echtem Gerät:** Der HealthKit-Code kompiliert und die
  Zuordnungslogik ist getestet, aber mit echter Apple Watch lief er noch nicht. Ob
  eine kostenlose Apple-ID die HealthKit-Berechtigung signiert, hängt vom
  Sideloading-Werkzeug ab.
- **Apple-HRV ist SDNN**, Fitbit liefert RMSSD. Henda vergleicht beide nie
  miteinander; Recovery nutzt jeweils die eigene Basis.
- **Gemini kostenlos:** Google darf Eingaben im kostenlosen Kontingent zur
  Verbesserung nutzen (in der EU gelten andere Bedingungen – siehe Hinweis in den
  Einstellungen). Gene und Blutwerte gehen nur mit, wenn du es einschaltest.
- **Stress ist eine Puls-Schätzung.** Koffein, Hitze, Krankheit oder ein Spaziergang
  ohne Workout-Eintrag erhöhen den Puls ebenfalls.
- **Vital-Alter und Alterungstempo** sind Trends deiner eigenen Tracker-Werte,
  keine validierten Biomarker.
- **Pulsoid (Apple Watch live):** Der Puls läuft über Pulsoids Server, braucht
  Internet auf Uhr und iPhone und kommt nur an, solange Henda offen ist (iOS trennt
  WebSockets im Hintergrund; beim Öffnen verbindet Henda neu). Keine RR-Abstände,
  also keine Live-HRV. Die Anmeldung ist gegen den echten Pulsoid-Dienst noch nicht
  getestet; falls sie scheitert: „Token bei Pulsoid anzeigen lassen“ und einfügen
  (Tokens von pulsoid.net/ui/keys gehen nur mit Pulsoid-Abo BRO).
- **Bluetooth im Hintergrund:** funktioniert bei gesperrtem iPhone, aber nicht,
  wenn du die App im App-Umschalter wegwischst. Live-Aktivitäten beendet iOS nach
  spätestens 8 Stunden.

---

## Einrichten

Kurzfassung (Details in [`SETUP.md`](SETUP.md)):

1. **Google Cloud:** eigenes Projekt, Google Health API aktivieren, OAuth-Client
   vom Typ iOS mit der Bundle-ID `de.vitalcockpit.app` (oder deiner eigenen).
2. **Bauen mit Xcode (kostenlos):** `Tools/xcode.sh DEINE-TEAM-ID` → iPhone anschließen → ▶︎
   (Details und 7-Tage-Grenze in [`SETUP.md`](SETUP.md)).
   Ohne Mac: IPA aus der CI per Sideloading installieren
   ([`SIDELOADING.md`](SIDELOADING.md)).
3. **Live-Puls:** In der Google-Health-App beim Air „Herzfrequenz teilen“
   einschalten → in Henda Tab **Live** → **Sensor verbinden**.
4. **Apple Watch live (optional):** App „Pulsoid“ auf iPhone und Watch, dort
   anmelden, Messung auf der Uhr starten → in Henda Tab **Live** → **Mit Pulsoid
   anmelden**.
5. **Coach (optional):** Mehr → Gemini-Schlüssel (kostenlos) oder
   Anthropic-API-Schlüssel eintragen.

---

## Projektaufbau

```
vital-cockpit/
├── project.yml            # xcodegen-Definition (erzeugt VitalCockpit.xcodeproj)
├── App/                   # iOS: SwiftUI, Bluetooth, Bewegung, Live-Aktivität
│   ├── AppModel*.swift    # zentrales Modell (+Live, +Coach)
│   ├── Live/              # HeartRateMonitor (CoreBluetooth), MotionContext, LiveModel
│   ├── Coach/             # AppleCoach (FoundationModels, auf dem Gerät)
│   └── UI/                # Heute, Live, Körper, Stress, Coach, Trends, Mehr …
├── Core/                  # plattformneutral, durch Selbsttests geprüft
│   ├── Live/              # BLE-Parser, Zonen, Kalorien, HRV, Sitzungen, Atem-Taktgeber
│   ├── Metrics/           # Recovery, Belastung, Schlaf, Alter, Stress, Alterungstempo
│   ├── Coach/             # Claude-Client, Prompt, Offline-Regeln
│   └── API/, Sync/        # Google Health API (OAuth PKCE)
├── Shared/                # Live-Aktivität-Daten (App + Widget)
├── VitalWidget/           # Widgets + Live-Aktivität / Dynamic Island
└── SelfTest/              # `swift run vital-selftest` (macOS)
```

Selbsttests (auf einem Mac): `cd SelfTest && swift run vital-selftest`

---

## Herkunft

Basiert auf **Pulse** von Luraxx (Apache-2.0, https://github.com/Luraxx/pulse).
Stress-Ansatz und Coach-Anbindung angelehnt an **Fittr**
(https://github.com/sathvikkkkkk/fitty, Apache-2.0) – neu geschrieben, nicht
kopiert. Details und Änderungsliste in [`NOTICE`](NOTICE).
