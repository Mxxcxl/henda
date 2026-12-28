# Changelog

All notable changes to this project are documented here. The format is based on
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and this project follows
[Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Schutzregel für die Web-App (Web 1.12.1)

- Die Web-App führt nur noch eigene Skripte aus und darf Daten und Schlüssel nur an die Dienste senden, die Henda wirklich nutzt.

### Gute Tage: Was tut mir gut? (iPhone 0.6.9, Web 1.12.0)

- Auf der Seite **Beschwerden** lässt sich jetzt auch Gutes eintragen: guter Tag, gut geschlafen, viel Energie, klarer Kopf, ruhiger Bauch. Dazu freiwillig ein Grund, zum Beispiel wenig Stress oder viel Bewegung.
- Ab drei Einträgen vergleicht Henda gute Tage mit allen anderen: Was wurde davor öfter oder seltener gegessen, war der Schlaf in der Nacht davor länger, waren es am Vortag mehr Schritte? Genannt wird nur, was sich deutlich unterscheidet.
- Der Rückblick zeigt bei einem guten Tag, was geholfen haben könnte. Im Kalender sind gute Tage grün.
- Gute Tage zählen nie als Beschwerde, stehen nicht im Arztbericht und lassen sich ausblenden.
- Behoben: Im Kalender der iPhone-App fehlte die erste Woche.
- „So rechnet Henda“ erklärt, warum auch das Essen von gestern und vorgestern zählt.

### Beschwerden ohne Anrufknopf (iPhone 0.6.8, Web 1.11.2)

- Der Knopf „112 anrufen“ ist entfernt. Der Warnhinweis bleibt als Text.

### Allergen-Angaben im Essensplan korrigiert (iPhone 0.6.7, Web 1.11.1)

- Bei acht Gerichten fehlten Allergene, sie konnten deshalb trotz Allergie im Plan stehen. Ergänzt: Nüsse bei Chiapudding und Buchweizen-Porridge; Gluten bei Chili sin Carne, Thunfischsalat, Möhren-Linsen-Suppe, Rind mit Brokkoli, Tofu mit Erdnusssoße und Tempeh-Bowl; dazu Sellerie bei der Möhren-Linsen-Suppe und Sesam bei der Tempeh-Bowl.
- Sojasoße zählt auch im Beschwerden-Tagebuch als weizenhaltig.
- Eine automatische Prüfung vergleicht jetzt bei allen 71 Gerichten Zutaten und Allergene, in App und Website.

### Beschwerden-Tagebuch: Was vertrage ich nicht? (iPhone 0.6.6, Web 1.11.0)

- Neue Seite **Beschwerden** (Essen → Beschwerden, auch unter Körper): Kopf-, Bauch- und Brustschmerzen, Blähbauch, Sodbrennen und viele weitere, dazu eigene Beschwerden. Bei Brustschmerzen steht der Hinweis auf den Notruf 112 vor allem anderen.
- Nach dem Eintragen zeigt der Rückblick, was am selben Tag, gestern und vorgestern gegessen wurde und was am ehesten infrage kommt. Vergessene Mahlzeiten lassen sich dort nachtragen, mit Vorschlägen aus dem Essensplan und häufigen Speisen. Kalorien sind dafür nicht nötig.
- Ab drei Einträgen derselben Beschwerde vergleicht Henda Tage mit und ohne Beschwerde. Verdächtige Lebensmittel erscheinen mit Zahlen („an 10 von 12 Tagen, sonst an 0 von 22“). Was nur zufällig mitgegessen wurde, steht beim eigentlichen Verdacht und nicht als eigener.
- Weglass-Test über 14 Tage mit Ergebnis, Hinweis beim Eintragen verdächtiger Lebensmittel, Kalender, Häufigkeit, Begleitumstände, Schlaf davor und eine Zusammenfassung im Arztbericht.
- Alles wird auf dem Gerät gerechnet, ohne KI, je Person getrennt. Ein Verdacht ist kein Beweis und keine Diagnose. App und Website gleichen dieses Tagebuch noch nicht miteinander ab.
- Beim Essen auf der Website lässt sich jetzt die Uhrzeit wählen.

### App-Ansichten und Apple Health im Web (iPhone 0.6.5, Web 1.10.0)

- Eigene Startseite für weitere Personen, kompakte Profil-Auswahl, dieselben 19 Körper-Verknüpfungen wie in der App, angeglichene Ernährungsringe, Schlafwert-Anzeige, Schlafphasenfarben, Überschriften und Einstellungsgruppen. Herz- und Gen-Daten sowie Originalbefunde sind über die entsprechenden Ziele erreichbar.
- Optionaler verschlüsselter Apple-Health-Abgleich von der iPhone-App in den privaten Drive-App-Ordner. Separate Drive-Anmeldung, Schlüssel in der Keychain, automatische Übertragung nach Health-Abrufen. Die Website übernimmt Tageswerte, Schlafphasen, Minutenpuls, Trainings, Nachtserien, EKG-Ergebnisse und Herzereignisse je Profil. Kein Zurückschreiben nach Apple Health.
- Der Web-Abgleich zeigt übertragene Tagesergebnisse der App und ermöglicht eine bewusste Zuordnung des iPhone-Geräteprofils zum Geräteprofil des Browsers. Weitere Personen bleiben getrennt.
- Profil-Dateien funktionieren auch über „Sicherung einlesen“. Tagesdaten und DNA-Berichte bleiben beim Import/Export erhalten. App-Exporte enthalten jetzt auch die Tage des Geräteprofils.
- Einrichtung erfordert dieselben Google-Projektzuordnungen und dasselbe Sync-Passwort auf beiden Seiten; Einzelheiten in `docs/SYNC.md`.

### Website im Aufbau der iPhone-App (Web 1.9.0)

- Dieselben fünf Hauptbereiche: Heute, Schlaf, Essen, Körper und Mehr. Farben, runde Karten, Tagesauswahl, Ringe, Kopfzeilen und schwebende Navigation folgen der App; Zusatzfunktionen bleiben unter Mehr erreichbar.
- Heute zeigt die gemeinsame Körperfigur, Tageswerte und Gerichtsfotos. Schlaf bietet Nachtphasen und Zeiträume. Körper und Mehr verwenden die Reihenfolge und gruppierte Bedienung der App.
- Der Wochenplan bietet zwei oder drei Mahlzeiten plus Snack, echte Fotos, Gerichtetausch, Einkaufsliste und direktes Eintragen. Auswahl und Tausche bleiben je Profil gespeichert.
- Essensfotos lassen sich nach ausdrücklichem Bestätigen mit dem vorhandenen Google-Schlüssel auswerten. Nur das Foto wird gesendet; geschätzte Mengen können vor dem Eintragen geändert werden.
- Die Website bleibt eine Browser-App: Verbindungen zu Apple Health, Bluetooth und Hintergrundfunktionen behalten ihre bisherigen Grenzen.

### Echte Gerichtsfotos (iPhone 0.6.4, Web 1.8.4)

- Alle 71 Rezepte haben feste echte Fotos. In der App ersetzen sie die Zutaten-Illustrationen in Wochenplan, Tageskarten, Gerichtetausch und Startseite. Im Web stehen sie direkt bei der Mahlzeit.
- 74 Fotos werden mitgeliefert und im Web vollständig offline gespeichert. Drei einfache Snacks zeigen ihre beiden Zutaten als separate Fotos. Zutatenliste und Einkaufsliste im Plan verwenden Text.
- Fotos sind Serviervorschläge; Zubereitung, Beilagen und Mengen können abweichen. Quellen und Lizenzen stehen in den aufgeklappten Rezepten und unter `docs/ESSENSFOTOS.md`.

### Gemini überlastet (iPhone 0.6.3, Web 1.8.3)

- Behoben: Bei Fehler 503 (Google überlastet) brach „KI fragen“ sofort ab. Henda versucht es jetzt noch einmal und weicht
  dann auf andere Gemini-Modelle aus. Dasselbe gilt für Essensfotos und den Coach. Klappt nichts, steht da, woran es liegt.

### Ruhig beim Scrollen (iPhone 0.6.2, Web 1.8.2)

- Behoben: Die Körperfigur pendelte dauernd nach links und rechts. Sie steht jetzt still und dreht sich nur, wenn man sie
  zur Seite wischt.
- Behoben: In Diagrammen sprang die Markierung mit, wenn man beim Scrollen darüberkam. Sie reagiert nur noch auf
  Antippen und seitliches Ziehen.
- Neuer Simulator-Test `-hendaAudit` (`App/UI/ScrollAudit.swift`): öffnet alle Seiten und meldet, wenn eine breiter ist als
  der Bildschirm.

### Schlaf für andere Personen, Figur scrollt immer (iPhone 0.6.1, Web 1.8.1)

- Behoben: Nach dem Antippen oder Vergrößern der Körperfigur ließ sich die Seite nicht mehr scrollen. Ein Finger scrollt
  jetzt immer, zur Seite wischen dreht, zwei Finger vergrößern und verschieben. Mit Test in `UITests/GestureTests.swift`.
- Neu: Schlaf für Personen ohne eigene Verbindung (z. B. Eltern) aus ihrem Apple-Health-Export. Die ZIP-Datei wird auf dem
  iPhone stückweise gelesen (`Core/Body/HealthExport.swift`), auch bei mehreren hundert MB. Uhr geht vor Schlaf-Apps,
  nichts zählt doppelt. Das Geburtsdatum im Export entscheidet, zu wem die Nächte gehören; sonst wird nichts übernommen.
- Schlafseite, Nacht im Detail, Verläufe und Nachtwerte gibt es damit auch für diese Personen. Neue Karte „Atmung im Schlaf“
  und neuer Verlauf „Atemstörungen“.
- Sauerstoff in der Nacht wird mit einem festen Richtwert verglichen statt mit der eigenen Vorgeschichte.
- Behoben: englische Monatsnamen unter Diagrammen.

### Körperfigur, neue Startseite, Wochenplan und Essensfoto (iPhone 0.6.0, Web 1.8.0)

- Neue 3D-Körperfigur mit vier Ansichten: Befunde, Muskeln, Fett, Aufbau. Alles lässt sich antippen, drehen und vergrößern.
  Muskeln und Fett je Arm, Bein und Rumpf kommen aus Körperanalysen einer Waage (neues Feld `scans`), Punkte und
  Zusammenhänge aus `findings` und `links`. Läuft auf iPhone und im Web mit demselben Code (`web/js/koerper3d.js`).
- Neue Startseite (iPhone): Ringe, Körperfigur, letzter Schlaf, Puls, Vitalwerte mit Normalbereich, Essen, auffällige
  Laborwerte. Auch weitere Profile haben eine eigene Startseite mit Figur.
- Untere Leiste neu: Heute, Schlaf, Essen, Körper, Mehr. Live und Coach öffnen sich unter „Mehr“.
- Schlaf: Tag, Woche, Monat, 3 Monate, Jahr mit Schnitt, Zielband und Wochenmitteln; Nacht als Zeitleiste zum Vergrößern.
- Essensplan für die ganze Woche, passend zu Werten, Diagnosen und Gewicht. Zwei oder drei Mahlzeiten je nach Person,
  Tauschen, Einkaufsliste, Nutzen im Alltag. Bei niedrigem Gewicht oder starkem Verlust plant Henda kein Abnehmen.
- Essen fotografieren: Das iPhone schlägt Lebensmittel vor, eingetragen wird erst nach der Auswahl. Gemischte Teller
  kann die eigene KI (Gemini oder Claude) erkennen, erst nach Zustimmung.
- Behoben: „Groß anzeigen“ zeigte ein leeres Diagramm. Das Vergrößern der Nacht und der Figur bleibt jetzt unter den Fingern.
- Behoben: Beim Einlesen entsteht kein zweites Profil mehr, wenn die Person in der App anders heißt. Doppelte Profile
  lassen sich über die Profil-Datei zusammenführen (Feld `replaces`).
- Behoben: Eine Körperanalyse berichtigt den Eintrag vom selben Bericht, wenn dort ein falscher Wert stand.

### Herkunft nach Eltern getrennt, Daten direkt vom Mac (Web 1.7.2 und iPhone 0.5.4)

- Die Regionen lassen sich nach Elternteil umschalten; eine neue Karte zeigt, wer welche Region beigetragen hat.
  Neues Feld `parents` in `herkunft`. Ob Vater oder Mutter, bleibt offen, solange es nicht bekannt ist.
- Neue Seite „DNA-Übersicht“ (iPhone): fertiger Bericht aus der Profil-Datei (Feld `genbericht`) mit Abschnitten zum
  Aufklappen, Punkte-Bildern und Tendenzen. Als Schätzung gekennzeichnet, pro Person entfernbar.
- `Tools/iphone.sh` überträgt Profil-Dateien und PDFs aus dem Ordner „henda-import“ (neben dem Repo, nie darin) direkt in die
  App. Henda liest sie beim Start einmal ein und löscht die Kopie auf dem iPhone.
- `Tools/iphone.sh` baut zuerst und wartet dann auf das entsperrte iPhone, statt beim Sichern abzubrechen.

### Schlaf als eigener Tab (Web 1.7.1 und iPhone 0.5.3)

- „Schlaf“ steht jetzt direkt in der unteren Leiste; Schlafdetails und Schlafplaner führen dorthin zurück.

### Web 1.7.0 und iPhone 0.5.3: Herkunft als Karte

- Neue Seite „Herkunft“ unter Körper: Karte zum Antippen, umschaltbar zwischen Regionen, Ländern,
  Vaterlinie und Mutterlinie, dazu die Mischung in Prozent und Merkmale von Mutter und Vater.
- Die Daten kommen aus der Profil-Datei (Feld `herkunft`). Henda rechnet nichts selbst und lädt nichts nach;
  die Kartendaten (Natural Earth, gemeinfrei) liegen in der App und gehen auch offline.
- Alles ist als Schätzung gekennzeichnet und lässt sich pro Person wieder entfernen.

### iPhone 0.5.2: flüssigere Profilwechsel und Ansichten

- Bereits geladene Körperdaten, Laborverläufe, Dokumentlisten und Ernährungs-/Trainingsdateien
  bleiben pro Profil im Speicher. Änderungen und Löschungen invalidieren den passenden Cache.
- Wochenstatistiken werden pro Datenstand wiederverwendet; Kalendergrenzen werden einmal
  statt für jeden einzelnen Messpunkt berechnet.
- Der Profilwechsel erhält den Tab-Controller, setzt persönliche Ansichten aber weiterhin zurück.
  Die Auswahl wird in einer geordneten Hintergrund-Queue gespeichert.
- Lange Seiten erstellen zunächst ihre sichtbaren Karten. Profil-Exporte werden erst beim
  tatsächlichen Teilen serialisiert.
- Neue Modell- und Oberflächentests prüfen wiederholte Wechsel, Datenänderungen und Trennung.


### iPhone 0.5.1: persönliche Daten und lesbare Rückblicke

- Alle gespeicherten Befunde und Funktionen bleiben auch in Familienprofilen erreichbar.
  Messungen, Training, Ernährung, Chats und Auswertungen sind pro Person getrennt;
  Geräteverbindungen liefern ausschließlich Daten für das zugehörige Geräteprofil.
- Die Startseite zeigt eine Wochenansicht. Aktuelle Daten haben Vorrang; ein Rückblick
  verwendet die letzten eigenen Messungen und nennt ausdrücklich Datum und Jahr.
- Wochen und Monate zeigen Mittelwerte, Datenabdeckung, Vorperiodenvergleich,
  persönliche Normalbereiche und Laborreferenzen. Fehlende Tage bleiben fehlend.
- Diagramme bieten genaue Ablesewerte und eine Großansicht; Kennzahlen erklären sich
  beim Antippen. Lange Berichte bleiben ohne scrollabhängige Unschärfe lesbar.
- Originalbefunde lassen sich aus der privaten Dokumentablage des jeweiligen Profils öffnen.
- Getrennte Laborbefunde desselben Tages bleiben erhalten; Wiederimport aktualisiert
  dieselbe Befund-ID. Einheiten werden samt Referenzbereich für Diagramme umgerechnet.
- Henda-/Vital-Alter wird nur bei ausreichenden eigenen Messungen geschätzt.


### Apple Health auf dem iPhone

- Xcode-Builds enthalten HealthKit standardmäßig; vor der Installation werden App-Signatur
  und Provisionierungsprofil geprüft. Ein Fehler erzeugt keine automatische Version ohne HealthKit.
- Der Mac-Starter verwendet Xcode, behält die vorhandene App-Kennung bei und sichert die Daten.
- Hinweise zur Signierung verweisen auf den geprüften Installationsweg statt nur auf den IPA-Dateinamen.

### iPhone-Import und Updates auf dem Mac

- Große Profil-Dateien werden auch erkannt, wenn viele Körpermessungen vor der Formatkennung stehen.
- `Henda aktualisieren.command` baut und installiert per Doppelklick mit Xcode;
  die vorhandene App-Kennung und die gespeicherten Daten bleiben erhalten.

### Web-App 1.6.1 – mehr zum Antippen

- **Henda-Alter:** Verlauf der letzten 12 Monate als Diagramm (antippen/ziehen: Alter, Kalenderalter,
  größter Zuschlag); die 9 Werte als Balken, antippen klappt Risiko, Gewicht, Rechnung und Tipp auf.
- **Schlafplaner:** die letzten 14 Nächte als Balken (antippen: Zubettgehen, Aufwachen, Schlafdauer,
  Abstand zum empfohlenen Fenster); Schlafbedarf als antippbarer Balken (Grundbedarf, Schlafschuld,
  Belastung, Nickerchen).
- **Essensplan:** Kalorien je Mahlzeit gegen das Ziel (antippen: Nährwerte), Eiweiß/KH/Fett-Balken
  antippbar, Mahlzeiten aufklappbar mit allen Begründungen, Nährwerten und Zutaten.

### iPhone-App 0.5 – Profile, Laborverlauf, Schlaf, Henda-Alter, Essensplan (nur im Simulator getestet)

- **Mehrere Personen** (Ich, Vater, Mutter …) mit Name, Geburtsdatum, Geschlecht, Größe/Gewicht,
  Zielen, Diagnosen, Medikamenten, Allergien und Essensvorlieben. Umschalter oben in Heute und Körper.
  Bestehende Daten werden ohne Verlust das Profil „auf diesem iPhone“; nur dorthin fließen
  Apple Health, Google Health und Pulsoid (in der App so beschriftet).
- **Import**: Profil-Datei (`henda-profil`, Version 1, JSON) und Labor-CSV
  (`id,datum,key,name,gruppe,wert,anzeige,einheit,ref_min,ref_max,referenz,bewertung,labor,hinweis`;
  Komma/Semikolon, deutsche Zahlen, Datum ISO oder TT.MM.JJJJ). Export der Profil-Datei.
- **Laborverlauf**: Katalog mit ~70 Markern in Gruppen (Zucker, Fette, Leber, Niere, Blutbild …),
  besser/schlechter gegen vorher sowie vor 1/3/5 Jahren, Diagramm je Marker mit Referenzband,
  farbigen Punkten und Fadenkreuz (Wert, Datum, Labor).
- **Schlaf im Detail**: Hypnogramm, Puls und HRV der Nacht mit gemeinsamem Pinch-Zoom, Scrollen
  und Fadenkreuz; Einschlafdauer, Aufwachen (≥ 3 min), Effizienz, Phasenanteile, Vergleich mit
  7/30 Tagen, Nickerchen-Regel (unter 1 h immer Nickerchen, ab 1 h nach Tageszeit).
- **Schlafplaner**: Bedarf (Basis + Schlafschuld + Belastung − Nickerchen), Zubettgeh- und
  Aufwachfenster, feste Weckzeit, Regelmäßigkeit (Näherung an den SRI), Erinnerung.
- **Henda-Alter (Schätzung)** aus 9 Lebensstil-Werten nach Gompertz plus Alterungstempo;
  an 4 Bezugspunkten kalibriert (Abweichung ≤ 0,2 Jahre). Schritte vorsichtiger als in der Vorlage
  (−12 % statt −23 % je 1.000). Das bisherige Pulse-Alter bleibt daneben.
- **Essensplan** pro Person aus 71 deutschen Rezepten mit Nährwerten, gewichtet nach Laborwerten
  (Zucker, LDL, Triglyceride, Harnsäure, Leber, Niere, Eisen, Vitamin D, B12, Folat, Blutdruck),
  Genen, Zielen, Kalorienbedarf und Training – jede Empfehlung mit „weil …“. Optional mit Gemini abwandeln.
- **KI fragen**: Gemini-Chat mit dem Profil als Kontext, erst nach Zustimmung; „Was wird gesendet?“ zeigt alles.
- **Gesundheitsbericht (PDF)** je Person mit Laborverlauf, Diagnosen/Medikamenten/Allergien und Henda-Alter.
- **Erkrankungen und Einschränkungen als feste Felder**: Reflux, Gastritis, Divertikulose, Fettleber,
  Schlafapnoe, Vorhofflimmern, Bluthochdruck, Gicht, Nierenerkrankung, Diabetes, erhöhtes Cholesterin;
  Trainings-Einschränkungen (Schulter, Knie, Rücken, Hüfte, Handgelenk); Medikamentenliste mit Dosis,
  Einnahme, Beginn und Quelle; Körperanalyse (Viszeralfett, Muskelmasse). Essensplan (z. B. Reflux →
  leichtes, mildes Abendessen), Training, Schlaf, Bericht und KI-Kontext nutzen sie.
- **Aufs iPhone mit einem Befehl:** `Tools/iphone.sh` holt den neuesten Stand, baut mit Apple Health
  (fällt sonst automatisch auf ohne zurück), installiert aufs angeschlossene iPhone und startet; Anleitung
  `AUF-DEM-IPHONE.md`. Profil-Dateien, CSV und DNA-ZIP lassen sich aus Dateien/AirDrop/Mail mit
  „Öffnen in Henda“ einlesen, mehrere Dateien auf einmal. Diagramme und Karten werden beim Antippen groß.
- **Laborwerte in SI-Einheiten** (Vitamin D nmol/l, B12 pmol/l, ApoB g/l …) werden für die festen Regeln
  umgerechnet; die Anzeige bleibt wie im Befund.

### Web-App 1.6.0 – Profile, Laborverlauf, Henda-Alter, Sync über Google Drive

- **Sync und Backup über Google Drive** (kostenlos, ohne Henda-Server): versteckter App-Ordner,
  Berechtigung nur `drive.appdata`. Automatisch beim Start, nach Änderungen (entprellt), beim
  Zurückkehren in den Tab und alle 10 Minuten; Status „Zuletzt synchronisiert …“ mit Fehleranzeige.
  Zusammenführen je Feld (jüngste Änderung gewinnt), Löschungen als Tombstones. Optional
  Ende-zu-Ende-verschlüsselt (AES-256-GCM, PBKDF2-SHA256 mit 310.000 Runden). Etwa täglich ein
  Backup, die letzten 10 bleiben; Wiederherstellen, Export/Import der Sync-Datei. Schlüssel, Tokens
  und Passwort werden nie synchronisiert. Protokoll für die App: `docs/SYNC.md`.
  Ehrlich: Google gibt Webseiten nur ~1 Stunde Zugang – danach pausiert der Sync bis zum nächsten Tippen.
- **Profile** (Ich, Vater, Mutter, beliebig mehr) im Format der iPhone-App 0.5 (`henda-profil`),
  Umschalter oben. Bestehende Daten werden das Profil „Ich“ (ohne Datenverlust).
- **Laborwerte mit Verlauf**: CSV-Import (`id,datum,key,name,gruppe,wert,…`) und Profil-Datei,
  72 Marker wie in der App, Diagramm mit Referenzband, antippen/ziehen zeigt Wert, Datum, Labor;
  Zoom. Besser/schlechter gegenüber vorher und vor 1/3/5 Jahren.
- **Henda-Alter (Schätzung)** mit 9 Werten und Alterungstempo – gleiche Formel, Gewichte und
  Kalibrierung wie die App (6,07 / −1,44 / 7,66 / −1,50 an den 4 Punkten).
- **Schlaf im Detail** (Hypnogramm und Nachtpuls mit Zoom, Fadenkreuz, Aufwachen, Effizienz,
  Einschlafdauer, Phasenanteile, Nickerchen, Vergleich 7/30 Tage) und **Schlafplaner** (Bedarf,
  Bettzeit-Fenster, Regelmäßigkeit, Kalender-Erinnerung). Phasen nur mit dem Apple-Health-Kurzbefehl.
- **Essensplan** nach Laborwerten, Genen, Zielen und Allergien aus denselben 71 Rezepten wie die App,
  jede Empfehlung mit Begründung; „Mit KI abwandeln“.
- **Erweitertes Profilformat wie App 0.5**: Erkrankungen (Reflux, Gastritis, Divertikulose, Fettleber,
  Schlafapnoe, Vorhofflimmern, Bluthochdruck, Gicht, Nierenerkrankung, Diabetes), Trainings-Einschränkungen,
  Medikamentenliste mit Dosis, Einnahme, Datum und Quelle, Körperanalyse (Viszeralfett, Muskelmasse) aus
  Profil-Dateien. Essensplan wertet Erkrankungen aus (z. B. Reflux: mildes, kleines Abendessen). Laborwerte in
  SI-Einheiten (z. B. Vitamin D in nmol/l) werden für Regeln wie in der App umgerechnet.
- **KI fragen** (Gemini, eigener Schlüssel) mit dem vollen Profil als Kontext – nur mit Freigabe
  je Profil; „Was wird gesendet?“ zeigt den genauen Text.

### Web-App 1.5.1 und Apple Watch live in der iPhone-App

- **Web-App im Schwarz-Weiß-Design** wie die iPhone-App 0.4, mit sanften Animationen
  (abschaltbar über „Bewegung reduzieren“ im System).
- **Neue Seiten in der Web-App** (Tab Körper): Schlafwert (ohne Puls-Abfall und
  Einschlafzeit, die liefert der Import nicht), Training mit Wochenplan nach Ziel,
  Bereitschaft und Genen, geführte Intervalle mit Sprachansage und Live-Puls,
  Kraft-Log mit Gewichtsvorschlag, Ernährung (Open Food Facts, Barcode als Zahl
  eintippen), Wetter (Open-Meteo: beste Trainingsstunde, UV, Luft, Pollen), Erfolge.
  Der Coach bekommt Trainingsplan, Ernährung, Wetter und Gen-Hinweise als Zusammenfassung.
- **iPhone-App: Apple Watch live über Pulsoid** – Anmeldung im Tab Live oder unter
  Mehr, Puls per WebSocket in denselben Live-Weg wie Bluetooth (Zonen, Stress,
  Sitzungen). Pulsoids Antwort läuft über die Web-App-Adresse; die Web-App reicht
  Antworten mit `state=app.…` an `henda://pulsoid` weiter, daher reicht bei Pulsoid eine
  Weiterleitungsadresse. Nur mit Internet und solange Henda offen ist; keine Live-HRV.
- Fehlerbox erscheint nicht mehr, wenn nur ein fremdes Skript (z. B. Google-Anmeldung)
  offline nicht lädt.

### Web-App 1.5.0 – Pulsoid ohne Abo, Apple Health, Gemini

- **Pulsoid ging praktisch nicht:** Manuelle Tokens von pulsoid.net/ui/keys gibt es nur
  mit Pulsoid-Abo (BRO). Neu: **„Mit Pulsoid anmelden“** (OAuth, kein Abo für Nutzer,
  kein Kopieren). Ausweg „Token anzeigen lassen“ für Home-Bildschirm-Apps. Abgelaufene
  Tokens werden erkannt statt endlos neu zu verbinden.
- **Apple Health** über den Kurzbefehl „Henda Sync“ (Adresse `#apple=…`, Zwischenablage
  oder Datei): Ruhepuls, HRV (SDNN, getrennt von RMSSD), Schlafphasen, Schritte ohne
  Doppelzählung iPhone/Uhr, VO₂max, Atemfrequenz, SpO₂, Gehpuls, Puls-Minuten.
  Anleitung: [docs/APPLE-HEALTH-KURZBEFEHL.md](docs/APPLE-HEALTH-KURZBEFEHL.md).
- **Coach mit Gemini** (kostenloser Schlüssel aus Google AI Studio), Modell änderbar;
  Claude bleibt optional.
- Öffentliche Client-IDs (Pulsoid, Google) können in `web/js/config.js` für alle
  Besucher hinterlegt werden, damit Freunde nichts selbst einrichten müssen.
- Sicherungsdatei enthält keine Schlüssel oder Tokens mehr (auch Gemini/Pulsoid).
- Google Health und Gemini im Browser geprüft: Google erlaubt den Abruf (CORS).

### iPhone-App 0.4 – Schwarz-Weiß, Apple Watch, Schlafwert, Herz, Training

- **Neues Design:** tiefschwarz (#070708) mit weißen Akzenten, animierte Ringe und
  Zahlen, Haptik, Konfetti bei neuen Abzeichen, Karten mit Scroll-Effekt.
- **Apple Health / Apple Watch** als zweite Datenquelle (eigene IPA
  `VitalCockpit-AppleHealth.ipa` mit HealthKit-Berechtigung): Schlafphasen,
  Ruhe-/Geh-/Minutenpuls, HRV (SDNN, getrennt von RMSSD behandelt), Pulserholung,
  SpO₂, Atemfrequenz, Handgelenkstemperatur, VO₂max, EKG-Einordnung,
  Herz-Mitteilungen, Vorhofflimmern-Last, Atemaussetzer (ab Series 9/Ultra 2 mit watchOS 11).
- **Schlaf im Bevel-Stil:** Schlafwert mit Bausteinen (Dauer, Puls-Abfall, REM,
  Tiefschlaf, Effizienz, Beständigkeit), Schlafbedarf, Einschlafzeit, Nachtdiagramm
  HF/HRV/Atmung/SpO₂ zum Wischen.
- **Herz-Cockpit** mit Bewertung je Kennzahl, EKG-Liste, Warnungen und Hebeln aus
  Genen und Blutwerten.
- **DNA-Plan:** konkrete Schritte je Bereich, Gene × Blutwerte, Medikamenten-Check,
  Selbst-Experimente (prüfen mit eigenen Daten, ob eine Gen-Tendenz bei dir zutrifft).
- **Training:** Wochenplan nach Ziel, Recovery und Genen; geführte Intervalle
  (4×4, Zone 2, 30/30 …) mit Sprachansage und Live-Puls; Kraft-Log mit
  Gewichtsvorschlag.
- **Ernährung** (Open Food Facts, Barcode-Scanner), **Wetter** (Open-Meteo: beste
  Trainingsstunde, UV/Vitamin D, Luft, Pollen), **Erfolge** (Serien, Abzeichen).
- **Coach:** Google Gemini (kostenloser AI-Studio-Schlüssel) als weitere Engine;
  Gene/Blutwerte gehen nur nach ausdrücklicher Freigabe an Cloud-KIs.
- **Henda teilen:** Link und QR-Code zur Web-App, ehrliche Hinweise zur Installation.
- 10 weitere Blutwerte (Homocystein, Folat, Holo-TC, Transferrinsättigung, Hb,
  Insulin, Omega-3-Index, ALT, Harnsäure, Magnesium) und Blutdruck in Messungen.

### Web-App 1.4.2 und iPhone-App

- Gene: MTHFR C677T gilt erst bei zwei Kopien als „beachten“ (bei einer Kopie sagt der
  Text selbst „ohne Bedeutung“). Gleich in Web-App und iPhone-App.
- iPhone-App: Gene-Liste zeigt Auffälliges zuerst und nicht Gelesenes zuletzt.

### Web-App 1.4.1 – Fehlerbehebung Live-Tab

- **Pulsoid-Token ließ sich nicht eingeben:** Der Live-Tab zeichnete sich jede Sekunde
  neu und löschte dabei das gerade getippte oder eingefügte Token (und schloss die
  Tastatur). Jetzt pausiert das Neuzeichnen, solange in einem Feld getippt wird oder
  ein Finger auf einem Knopf liegt; das Token wird sofort gespeichert.
- Pulsoid-Token wird nur noch abgelehnt, wenn Pulsoid die Puls-Berechtigung
  ausdrücklich nicht nennt.

### iPhone-App 0.3 – Körper-Tab und Arztbericht

- Neuer Tab **Körper**: priorisierte Hinweise, Blutwerte mit Verlauf, Waage &
  Maßband mit Gewichtskurve, Fitness (VO₂max gegen Altersnorm), Energiebedarf, Gene.
- **Import** der Web-App-Sicherung (Blutwerte, Messungen, Gene, Notizen, Aktivität;
  doppelte Einträge werden erkannt) und von DNA-Rohdaten (23andMe, AncestryDNA,
  MyHeritage, auch ZIP). Export der Körperdaten im Web-Format.
- **Arztbericht** mit automatischen Fragen, Notizen und PDF-Export (A4).
- Karte **Plan für heute** im Heute-Tab.
- Tab-Leiste: Heute, Live, Körper, Coach, Mehr. Trends über Heute und Körper.
- Links `henda://…`, Simulator-Screenshots mit Demo-Daten (`screenshots.yml`).

### Web-App 1.4 – neuer Name „Henda“

- App heißt jetzt **Henda** (Web-App und iPhone-App: Anzeigename, Texte, Coach).
  Technische Namen und Bundle-IDs bleiben unverändert.
- Neues Symbol: weißes H auf Schwarz, der Querbalken ist ein Herzschlag
  (Web-Icons und `AppIcon.png` der iPhone-App).
- **Sicherung einlesen** unter *Mehr → Daten*: holt eine mit „Als Datei sichern“
  erzeugte Datei zurück (Claude-Schlüssel bleibt außen vor). Nötig, um Daten in ein
  neu hinzugefügtes Home-Bildschirm-Symbol zu übertragen.
- Sichern auf dem iPhone über das Teilen-Menü („In Dateien sichern“).

### Web-App 1.0

- **Web-App** in `web/` (ohne Build-Schritt, läuft auf GitHub Pages): Live-Puls per
  Web Bluetooth vom Fitbit Air (iPhone über den Browser Bluefy), Zonen, Live-Stress,
  Stress-Tagesverlauf mit Wochentagsvergleich, Workout und freie Messung mit
  Belastung und Kalorien, geführte Atemübung, Coach (Offline-Regeln oder Claude mit
  eigenem Schlüssel), Simulation ohne Gerät, Google Health (experimentell).
- Gleiche Formeln wie die iPhone-App, 18 Tests (`node --test web/test/*.test.mjs`).
- Ablauf `.github/workflows/web.yml`: Tests und Veröffentlichung auf GitHub Pages.
- Anleitung mit ehrlichen Grenzen: `WEBAPP.md`.

### Vital Cockpit 0.2 (Fork von Pulse)

- **Live-Puls per Bluetooth** (Heart Rate Service 0x180D): Fitbit Air mit
  „Herzfrequenz teilen“, Brustgurte (mit RR-Intervallen → Live-HRV), automatische
  Wiederverbindung, Hintergrundbetrieb.
- **Live-Tab:** „Gerade jetzt“-Übersicht, Live-Ticker, Pulsverlauf 5–60 min,
  Sitzungen (Workout, Atemübung, freie Messung) mit Zonen, Kalorien und Belastung.
- **Live-Aktivität** auf Sperrbildschirm und in der Dynamic Island.
- **Live-Stress** (0–3) mit iPhone-Bewegungskontext, optionale Hinweise bei hohem
  Puls in Ruhe und anhaltendem Stress.
- **Stress-Monitor:** Bogen 0–3, Tagesverlauf mit Schlaf/Aktivität, Zusammenfassung,
  Vergleich mit dem typischen Wochentag.
- **Geführte Atemübung** mit Live-Puls-Rückmeldung.
- **Alterungstempo** (−1,0x bis 3,0x) aus dem wöchentlichen Vital-Alter.
- **Coach:** Claude (eigener API-Schlüssel), Apple Intelligence auf dem Gerät oder
  Offline-Regeln.
- Neue Tabs: Heute, Live, Coach, Trends, Mehr (Health-Monitor jetzt unter Heute/Mehr).

### Pulse (übernommen)

### Added

- **Ready-made `Pulse.ipa`** on every GitHub release, built by GitHub Actions, for
  installing with SideStore, AltStore or iloader without a Mac. Guide in
  [`SIDELOADING.md`](SIDELOADING.md) ([#1](https://github.com/Luraxx/pulse/issues/1)).
- The *Connect Google Health* screen shows the app's bundle ID, which the Google iOS
  client has to match.
- **Share as image**: a workout or the day summary as a 1080×1920 story card or a
  transparent sticker for your own photo, rendered on device and shared through the
  system share sheet (Instagram, Messages, Save Image). Share buttons on Today, on the
  strain page and on every workout
  ([#5](https://github.com/Luraxx/pulse/issues/5)).

### Fixed

- The home-screen widget keeps working after sideloading: the App Group is taken from
  what the signing tool registered instead of a fixed name.
- The app version follows the release tag instead of a fixed 1.0.

## [0.1.0] - 2026-07-22

First public release. Everything runs on device, no server and no subscription.

### Metrics

- **Recovery score (1–99 %)** from HRV, resting heart rate, sleep performance and
  respiration, each scored against a personal 30-day baseline.
- **Strain (0–21)** from heart-rate-reserve zones on a logarithmic scale, including
  strain per workout and a daily strain target derived from recovery.
- **Sleep** with need, debt, performance, consistency, efficiency, a flowing stage
  hypnogram and a bedtime recommendation for tonight.
- **Pulse Age**, a biological age estimate anchored on VO₂max (measured by Google
  Health, or estimated through the heart-rate ratio method) mapped against
  sex- and age-specific reference norms, blended with an HRV-based age and capped
  corrections from resting HR, sleep and activity.
- **Health monitor** for resting HR, HRV, respiration, SpO₂ and skin temperature inside
  a personal baseline band, with a proactive warning when several values drift or one
  value stays off for days.
- **Journal** with behaviour factors and correlations against the next day's recovery,
  following Whoop's assessment thresholds (5 days on and 5 days off per factor,
  monthly view from 28 recovery days) and labelled solid or trend.
- **Trends** over 7, 30 and 90 days, with resolution adapting to the range: daily
  values, 7-day averages, and weekly means for the long view.

### App

- Two home-screen widgets: recovery ring (small) and a daily overview with three rings
  (medium).
- Background sync with a morning recovery notification, a bedtime reminder, health
  warnings and a heads-up before the Google connection expires.
- Customizable Today page: modules can be reordered and hidden.
- English and German, switchable in the app without a restart.
- Demo mode with 120 days of realistic sample data, no Fitbit required.

### Under the hood

- Built against the Google Health API v4, which replaces the Fitbit Web API being shut
  down in September 2026. Tolerant decoding with candidate keys and read-variant
  fallback, plus a per-metric sync log.
- Two-phase sync: daily metrics first (saved and displayed immediately), then intraday
  heart rate. Completed days are skipped on later syncs and requests are throttled to
  stay under Google's per-user rate limit.
- OAuth with PKCE, no client secret. Tokens in the keychain, all data as JSON in
  Application Support.
- Self-test suite covering the metric core, runnable without Xcode.

### Known limitations

- The Google Cloud project stays in testing mode for personal use, so the sign-in
  expires every 7 days and has to be renewed with one tap.
- Not distributed through the App Store. Build it yourself with Xcode; a free Apple ID
  works but the build expires after 7 days.
- Sleep-derived values only appear after a night wearing the band, and Pulse Age needs
  roughly 30 days before it leaves the calibrating state.
- The in-app sync log is still German only.

[Unreleased]: https://github.com/Luraxx/pulse/compare/v0.1.0...HEAD
[0.1.0]: https://github.com/Luraxx/pulse/releases/tag/v0.1.0
