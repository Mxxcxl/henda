# Henda aufs iPhone – in 5 Minuten

Kostenlos mit deiner Apple-ID. Du brauchst einen Mac mit Xcode und ein USB-Kabel.

## Einmalig (ca. 10 Minuten)

1. **Xcode** aus dem App Store installieren und einmal öffnen.
2. Xcode → **Einstellungen → Accounts** → **+** → deine Apple-ID anmelden.
   Dort beim Team die **Team-ID** ablesen (10 Zeichen, z. B. `ABCDE12345`).
3. **Homebrew** installieren (https://brew.sh), falls noch nicht da.
4. Terminal öffnen und Henda holen:
   ```
   git clone https://github.com/Mxxcxl/henda.git
   cd henda
   ```
5. iPhone per Kabel anschließen, entsperren, **„Diesem Computer vertrauen“**.
   Auf dem iPhone: **Einstellungen → Datenschutz & Sicherheit → Entwicklermodus** einschalten
   (iPhone startet neu).

## Installieren – ein Befehl

```
Tools/iphone.sh DEINE-TEAM-ID
```

Das Skript holt den neuesten Stand, baut Henda **mit Apple Health**, installiert es auf dem
angeschlossenen iPhone und startet es. Beim allerersten Mal auf dem iPhone:
**Einstellungen → Allgemein → VPN & Geräteverwaltung** → deinem Entwicklerprofil vertrauen.

Ab dem zweiten Mal reicht `Tools/iphone.sh` (die Team-ID ist gemerkt).

## Profile mit deinen Daten laden

Die Profil-Dateien (Papa, Mama, Ich) auf das iPhone bringen – per **AirDrop**, Mail oder die
**Dateien-App** – und antippen → **Henda** wählen. Henda liest sie ein und zeigt das Ergebnis.
Mehrere Dateien auf einmal: Henda → Körper → Profil oben → **Profile verwalten** →
**Dateien einlesen**.

Das Profil **„Ich“** verbindet sich mit dem iPhone-Profil (gleiche ID), Papa und Mama werden
neue Personen. Ein zweiter Import derselben Datei verdoppelt nichts.

## Gut zu wissen (ehrlich)

- **7 Tage:** Mit kostenloser Apple-ID läuft die App nach 7 Tagen ab. Dann iPhone anschließen
  und `Tools/iphone.sh` erneut starten – deine Daten bleiben erhalten.
  Dauerhaft (1 Jahr) nur mit dem Apple Developer Program (99 €/Jahr).
- **Apple Health:** Lehnt Xcode HealthKit für die kostenlose Apple-ID ab, baut das Skript
  automatisch ohne Apple Health und sagt das. Alles andere läuft trotzdem.
- **Ohne Mac:** Die fertigen IPAs liegen in GitHub unter **Actions → ipa → Artefakt
  `VitalCockpit-ipa`**; installieren dann mit Sideloadly oder AltStore (siehe `SIDELOADING.md`).
- Das Skript wurde nicht auf einem echten Mac getestet (nur geschrieben und geprüft) – wenn
  etwas hakt, schick mir die letzten Zeilen aus dem Terminal oder `build/iphone.log`.
- Kein Medizinprodukt; alle Werte sind Schätzungen.
