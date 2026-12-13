# Apple Health → Henda (Web) mit dem Kurzbefehl „Henda Sync“

**Ehrlich vorweg:** Eine Webseite kann Apple Health nicht selbst lesen. Das erlaubt Apple
nur echten Apps. Der Weg hier ist ein Kurzbefehl in der Apple-App **Kurzbefehle**: Er
liest die Werte auf deinem iPhone und gibt sie an Henda weiter.

- Kein Echtzeit-Abgleich: Werte kommen an, wenn der Kurzbefehl läuft (von Hand oder als
  tägliche Automation). Den **Live-Puls** in Echtzeit holt Henda über Pulsoid.
- Nur lesen: Henda kann nichts zurück nach Apple Health schreiben.
- Noch nicht auf einem echten iPhone durchgetestet. Die Namen der Aktionen können je nach
  iOS-Version leicht abweichen. Wenn etwas hakt: Henda → Mehr → Apple Health zeigt, wie
  viele Zeilen erkannt wurden.
- Einmal gebaut, kannst du den Kurzbefehl per iCloud-Link an Freunde und Familie
  schicken (Kurzbefehl lange drücken → Teilen → Link kopieren).

## Was Henda erwartet

Eine Zeile je Messwert, Teile mit `;` getrennt:

```
typ;start;wert;ende;quelle
```

| typ | Apple-Health-Typ (deutsch) | Zeitraum-Empfehlung |
|---|---|---|
| `rhr` | Ruhepuls | 30 Tage |
| `hrv` | Herzfrequenzvariabilität (SDNN) | 30 Tage |
| `sleep` | Schlafanalyse (Wert = Schlafphase) | 14 Tage |
| `steps` | Schritte | 14 Tage |
| `vo2` | Cardiofitness (VO₂max) | 90 Tage |
| `resp` | Atemfrequenz | 14 Tage |
| `spo2` | Blutsauerstoff | 14 Tage |
| `walkhr` | Durchschnittliche Gehherzfrequenz | 30 Tage |
| `hr` | Herzfrequenz | **nur 1 Tag** (sonst sehr viele Zeilen) |
| `weight` | Gewicht | 90 Tage |
| `energy` | Aktive Energie | 14 Tage |

`ende` und `quelle` sind wichtig bei `steps`, `energy` und `sleep`: iPhone und Apple Watch
zählen sonst doppelt. Henda nimmt je Tag die Quelle mit der größten Summe bzw. je Nacht
die Quelle mit dem meisten Schlaf.

## Kurzbefehl bauen (etwa 10 Minuten)

App **Kurzbefehle** → **+** → Name „Henda Sync“. Beim ersten Ausführen fragt iOS, ob der
Kurzbefehl Health-Daten lesen darf: **Alle erlauben** (bzw. die Typen oben).

### Block je Typ (für jeden Typ der Tabelle wiederholen)

1. Aktion **„Health-Samples suchen“** hinzufügen.
   - Filter: **Typ** ist *Ruhepuls* und **Startdatum** ist *in den letzten 30 Tagen*
     (Zeitraum laut Tabelle).
   - Sortieren nach: *Startdatum*, Reihenfolge *Neueste zuerst*. Limit: aus (bei
     Herzfrequenz: Limit an, 1500).
2. Aktion **„Wiederholen mit jedem Objekt“** (Eingabe: die Health-Samples).
3. Darin Aktion **„Text“** mit genau diesem Inhalt (die eckigen Klammern sind Variablen):

   `rhr;[Wiederholungsobjekt → Startdatum];[Wiederholungsobjekt → Wert];[Wiederholungsobjekt → Enddatum];[Wiederholungsobjekt → Quelle]`

   Variable einfügen: in das Textfeld tippen → über der Tastatur **Wiederholungsobjekt**
   wählen → antippen → Eigenschaft (*Startdatum*, *Wert*, *Enddatum*, *Quelle*) wählen.
   Bei Start- und Enddatum zusätzlich **Datumsformat: ISO 8601** und **Zeit einschließen**
   einschalten. (Deutsches Format wie „13.12.2026, 07:12“ versteht Henda zur Not auch.)
4. Nach dem Text, noch in der Schleife: Aktion **„Zu Variable hinzufügen“** →
   Variable **Henda**.
5. Schleife endet („Ende der Wiederholung“).

Für die anderen Typen den Block kopieren (Aktion lange drücken → Duplizieren) und nur
**Typ**, **Zeitraum** und das **Kürzel am Anfang des Texts** ändern (`hrv`, `sleep`, …).

### Ende des Kurzbefehls

6. Aktion **„Text kombinieren“**: Eingabe *Henda*, Trennzeichen **Neue Zeile**.
7. Jetzt eine der zwei Varianten:

**Variante A – Henda in Safari (vollautomatisch):**

- Aktion **„URL codieren“** (Eingabe: kombinierter Text).
- Aktion **„URL“**: `https://mxxcxl.github.io/henda/#apple=` und dahinter die Variable
  *URL-codierter Text*.
- Aktion **„URLs öffnen“**.

Safari öffnet Henda und übernimmt die Werte sofort. Achtung: Safari und die
Home-Bildschirm-App haben auf dem iPhone **getrennte Speicher**. Variante A füllt Henda
in Safari.

**Variante B – Henda als Home-Bildschirm-App (ein Tipp):**

- Aktion **„In Zwischenablage kopieren“** (Eingabe: kombinierter Text).
- Henda-Symbol öffnen → **Mehr → Apple Health → Aus Zwischenablage** → iOS fragt
  „Einsetzen erlauben?“ → *Erlauben*.

## Täglich automatisch

Kurzbefehle → **Automation** → **+** → **Tageszeit** (z. B. 8:00, täglich) →
**Sofort ausführen** → Kurzbefehl „Henda Sync“. Bei Variante A öffnet sich Henda morgens
von selbst mit den neuen Werten. Bei Variante B liegen sie in der Zwischenablage und
brauchen einen Tipp in Henda.

## Was Henda mit den Werten macht

- **Bereitschaft:** Ruhepuls, HRV und Schlaf gegen deine eigenen Werte der letzten 28
  Nächte. Apple liefert HRV als **SDNN**, Fitbit/WHOOP als **RMSSD**. Die beiden Zahlen sind
  nicht vergleichbar, darum führt Henda SDNN als eigenes Feld und vergleicht es nur mit
  deinem eigenen SDNN-Verlauf.
- **Trends, Arztbericht, Coach:** nutzen die Apple-Werte zusammen mit Import und Google.
- **Puls-Verlauf (Stress):** Herzfrequenz-Samples der Apple Watch füllen den Tagesverlauf.
