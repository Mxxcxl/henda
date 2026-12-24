# Henda-Profilformat (Version 1)

Gemeinsames Datenformat für eine Person – iPhone-App (ab 0.5) und Web-App.
Quelle der Wahrheit im Code: `Core/Profiles/PersonProfile.swift`, `Core/Profiles/ProfileStore.swift`
(`ProfileBundle`), `Core/Body/BodyData.swift` (`LabEntry`, `BodyEntry`, `DNAImport`).
Nur synthetische Beispiele in diesem Dokument.

## 1. Profil-Datei (Austausch, Export/Import)

```json
{
  "format": "henda-profil",
  "version": 1,
  "exportedAt": "2026-12-20T10:00:00Z",
  "app": "Henda",
  "profile": { … PersonProfile … },
  "labs": [ … LabEntry … ],
  "body": [ … BodyEntry … ],
  "dna": { … DNAImport … },
  "herkunft": { … Herkunft … },
  "genbericht": { … DNA-Übersicht … },
  "findings": [ … Punkt für die Körperfigur … ],
  "links": [ … Zusammenhang … ],
  "scans": [ … Körperanalyse … ],
  "days": [ … Tagesdatensatz … ],
  "notes": "Freitext für den Arzt"
}
```

- `format` muss `henda-profil` sein; `version` > 1 lehnt die App ab („bitte aktualisieren“).
- Fehlende Felder sind erlaubt (Standardwerte). Unbekannte Felder werden ignoriert.
- Datumswerte: Tage als `yyyy-MM-dd`, Zeitpunkte als ISO-8601 (UTC, `Z`).
- Beim Export wird `isThisDevice` immer `false` und `aiSharing` immer `false` geschrieben.
- Import: gleiche `profile.id` → dasselbe Profil; sonst gleicher Name (ohne Groß/Klein) → dasselbe Profil;
  sonst gleiches Geburtsdatum und Geschlecht (iPhone ab 0.6) → dasselbe Profil; sonst neues Profil.
  Ein Name in der Datei überschreibt den Namen in der App; leerer Name lässt ihn stehen. Laborwerte mit gleichem `key` + `date` werden ersetzt, neue angehängt.

## 2. PersonProfile

| Feld | Typ | Bedeutung |
|---|---|---|
| `id` | String | stabil. Das Profil „auf diesem Gerät“ heißt beim ersten Anlegen `"ich"` (auch im Web). |
| `name` | String | |
| `birthday` | String? | `yyyy-MM-dd` |
| `ageYears` | Int? | nur wenn kein Geburtsdatum |
| `sex` | `male` / `female` / `unspecified` | |
| `heightCm`, `weightKg` | Double? | |
| `isThisDevice` | Bool | **gerätegebunden, nicht synchronisieren**. Nur hier fließen Apple Health, Google Health, Pulsoid ein. |
| `goals` | [String] | `loseWeight, buildMuscle, bloodSugar, cholesterol, bloodPressure, liver, kidney, sleep, endurance, longevity, energy` |
| `goalNote` | String | |
| `diagnoses`, `medications`, `notes` | String | Freitext |
| `allergiesNote` | String | Freitext |
| `avoid` | [String] | `gluten, milk, egg, nuts, peanut, fish, shellfish, soy, celery, mustard, sesame, pork` |
| `diet` | String | `omnivore, flexitarian, pescetarian, vegetarian, vegan` |
| `foodLikes`, `foodDislikes` | String | kommagetrennt |
| `conditions` | [String] | Erkrankungen als feste Felder: `reflux, gastritis, diverticulosis, fattyLiver, sleepApnea, atrialFibrillation, hypertension, gout, kidneyDisease, diabetes, hypercholesterolemia` – Essensplan, Schlaf- und Trainingshinweise werten sie aus |
| `restrictions` | [String] | Einschränkungen fürs Training: `shoulder, knee, back, hip, wrist` |
| `medicationList` | [Medication] | siehe unten; `medications` bleibt als Freitext daneben |
| `aiSharing` | Bool | Zustimmung, das Profil an Gemini zu senden (synchronisierbar) |
| `createdAt` | ISO-8601 | |

Unbekannte Werte in `goals`/`avoid`/`conditions`/`restrictions` werden beim Lesen übersprungen.

**Medication**: `id, name, dose` („40 mg“), `schedule` („1-0-0“, „bei Bedarf“), `since` (yyyy-MM-dd, Therapiebeginn – leer lassen, wenn unbekannt; ein Angabedatum gehört in `source`),
`source` (z. B. „Notaufnahmebrief 26.10.2026“), `active` (Bool, Standard true).

## 3. LabEntry (Laborwert)

| Feld | Typ | Bedeutung |
|---|---|---|
| `id` | String | stabil je Person. Im Sync: Datensatz-ID `"<profileId>/<id>"`. |
| `date` | String | Abnahmetag `yyyy-MM-dd` |
| `key` | String | Katalog-Schlüssel (`Core/Body/LabCatalog.swift`, z. B. `hba1c`, `ldl`, `alt`), sonst normalisierter Name |
| `value` | Double | Zahlenwert („< 0,5“ → 0.5) |
| `name`, `group`, `unit` | String? | wie im Befund |
| `refMin`, `refMax` | Double? | Referenz des Labors |
| `refText` | String? | Referenz als Text |
| `rating` | String? | Bewertung laut Befund („hoch“, „normal“ …) |
| `lab`, `note` | String? | |
| `display` | String? | Wert wie geschrieben („< 0,5“) |

Bewertung (`status`): Laborreferenz → feste App-Regel (`LabDefinition`) → `rating`-Text → Katalog-Referenz.

## 4. BodyEntry, DNAImport

- `BodyEntry`: `id, date, weight?, waist?, bodyFat?, systolic?, diastolic?` sowie für Körperanalyse-Waagen
  `visceralFat?, muscleKg?, leanKg?, source?` (Bioimpedanz = Schätzwerte; mit Datum je Messung)
- `DNAImport`: `format, total, importedAt (ISO), genotypes {rsID: "AG"}` – nur die Varianten des Panels.

## 5. CSV für Laborwerte

Kopfzeile (Reihenfolge egal, Pflicht: `datum`, `wert` oder `anzeige`, `key` oder `name`):

```
id,datum,key,name,gruppe,wert,anzeige,einheit,ref_min,ref_max,referenz,bewertung,labor,hinweis
```

Trennzeichen `,` `;` oder Tab, Anführungszeichen wie Excel, Zahlen mit Komma oder Punkt,
Datum `yyyy-MM-dd` oder `TT.MM.JJJJ`. Referenztext „70–99“, „< 5,7“, „> 40“ wird in Grenzen zerlegt.

## 6. Tagesdaten (nur Gerät, für den Sync als Tagessummen)

Schlaf, Puls, HRV, Schritte usw. bleiben in `MetricsStore` (`DayRecord`) des iPhones. Wenn sie
synchronisiert werden, dann als Tagessumme je Tag `yyyy-MM-dd` mit den `DayRecord`-Feldern
`hrvRmssd, restingHR, respiratoryRate, spo2Avg, vo2max, steps` sowie `sleepMinutes` (Summe) –
keine Minutenwerte. Sie gehören immer zum Profil mit `isThisDevice` auf dem Quellgerät.

Ausnahme (iPhone ab 0.6.1): `days` enthält Nächte und Tageswerte einer Person **ohne** Verbindung auf diesem iPhone, z. B.
aus ihrem Apple-Health-Export (`Core/Body/HealthExport.swift`). Felder wie `DayRecord`, Puls nur aus der Nacht. Henda
speichert sie getrennt in `days-<id>.json`. Beim Profil des Geräts wird das Feld nicht beachtet. Gibt es einen Tag schon,
gewinnt der Datensatz mit dem späteren `syncedAt`.

## 7. Rezepte und Henda-Alter

- Rezepte: `docs/rezepte.json` (aus `Core/Nutrition/Recipes.swift` erzeugt; der Selbsttest prüft Gleichstand).
- Henda-Alter: Formel, Gewichte und Kalibrierpunkte in `Core/Metrics/HendaAge.swift`.

## Herkunft (`herkunft`, Web ab 1.7, iPhone ab 0.5.3)

Fertiges Ergebnis einer Herkunftsschätzung für die Seite „Herkunft“ (Karte, Vater- und Mutterlinie). Henda rechnet
nichts selbst und wertet keine Rohdatei aus. Web: `normalizeOrigin` in `web/js/herkunft.js`, Speicher `vc.herkunft`
`{profileId: …}`. iPhone: `OriginData` in `Core/Body/Origin.swift`, gespeichert in der Körper-Datei des Profils.
Ungültige Einträge fallen einzeln weg.

| Feld | Inhalt |
|---|---|
| `date`, `source`, `headline`, `summary`, `limits` | Text; `limits` sagt, wie genau die Schätzung ist |
| `regions` | `[{name, percent, note, lon, lat, width, height, turn}]` – heutige Regionen als grobe Ellipsen: Mitte und Maße in Grad, `turn` im Uhrzeigersinn |
| `countries` | `[{code, level, note}]` – ISO-Code mit 2 Buchstaben, Stufe 4 am ähnlichsten … 1 kleine, alte Spur |
| `places` | `[{name, lon, lat}]` – Punkte auf der Karte |
| `parts` | `[{name, percent, plusMinus?, note}]` – Bausteine der Mischung |
| `lines` | `[{side: father/mother, group, title, note, countries}]` – hier Stufe 4 besonders häufig … 1 selten |
| `parents` | `[{name, side?, note, regions: [{name, percent}]}]` – höchstens zwei Elternteile (Web ab 1.7.2, iPhone ab 0.5.4). `side` = father/mother nur, wenn bekannt. Anteile an der ganzen eigenen DNA; `name` muss einer Region aus `regions` entsprechen |
| `facts` | `[{from: both/mother/father, title, value, note, sure: high/medium/low}]` |

## DNA-Übersicht (`genbericht`, iPhone ab 0.5.4; im Web noch nicht)

Fertiger Bericht für die Seite „DNA-Übersicht“. Henda rechnet nichts. iPhone: `GeneReport` in
`Core/Body/GeneReport.swift`, gespeichert in der Körper-Datei des Profils. Ungültige Einträge fallen einzeln weg.

| Feld | Inhalt |
|---|---|
| `date`, `source`, `headline`, `summary`, `limits` | Text; `limits` sagt, wie genau der Bericht ist |
| `sections` | `[{title, intro?, compare?, scale?, items?, note?}]` – der erste Abschnitt ist aufgeklappt |
| `compare` | `[{label, count, of}]` – „23 von 100“ als Punkte-Bild, `of` höchstens 1000 |
| `scale` | `[{name, value}]` – Lage in Standardabweichungen (−3 … 3): ab 1 „höher“, ab −1 „niedriger“ |
| `items` | `[{title, text?, tag?, status?: high/watch/good}]` – `tag` z. B. „gut belegt“ |

## Körperfigur (`findings`, `links`, `scans`, Web ab 1.8, iPhone ab 0.6)

Henda baut die Figur selbst aus Laborwerten, Messungen, Diagnosen und Gen-Hinweisen. Diese Felder ergänzen sie.
iPhone: `Core/Body/BodyMap.swift`, `Core/Body/BodyScan.swift`. Web: `web/js/koerperkarte.js`. Beide gleich halten.
Ungültige Einträge fallen einzeln weg. `findings` und `links` ersetzen immer den ganzen Stand, leere Listen ändern nichts.

| Feld | Inhalt |
|---|---|
| `findings` | `[{id, region, title, status, kind?, value?, text?, todo?, date?, source?, lab?}]` – `region`: `gene, lunge, leber, blut, nieren, hormone, knochen, kopf, hals, herz, magen, stoffwechsel, muskeln`; `status`: `alert, open, watch, ok`; `kind`: `labor, messung, beschwerde, diagnose, familie, gene`; `lab` = Laborschlüssel, der damit abgedeckt ist |
| `links` | `[{from, to, text}]` – Zusammenhang zwischen zwei Regionen |
| `scans` | `[{id, date, time?, source?, weight, fatKg?, fatPct?, muscleKg?, skeletalKg?, leanKg?, waterKg?, proteinKg?, boneKg?, visceralFat?, bmr?, metabolicAge?, score?, segments?}]` – Körperanalyse einer Waage (Bioimpedanz, Schätzwerte). Gleiche `id` wird ersetzt |
| `segments` | `{armL, armR, rumpf, beinL, beinR}` mit `{muscleKg, musclePct, muscleStd, muscleRating, fatKg, fatPct, fatStd, fatRating}` – Prozent = Anteil am Richtwert der Waage, `…Rating`: `low, normal, high` |

`replaces` (`[id]`, iPhone): doppelte Profile derselben Person. Henda übernimmt erst Laborwerte, Messungen,
Körperanalysen und Gen-Daten und löscht dann das doppelte Profil. Angehängte Dokumente vorher selbst sichern.
Das Profil auf diesem Gerät wird nie gelöscht.

Eine Körperanalyse gleicht den Eintrag mit derselben `id` in `body` an (iPhone): Der Bericht der Waage zählt.
