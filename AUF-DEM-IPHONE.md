# Henda aufs iPhone

## Von allein: iPhone anstecken genügt

Einmal im Terminal einrichten (iPhone dabei per Kabel verbunden und entsperrt):

```bash
python3 Tools/auto-update.py einrichten
```

Danach läuft auf diesem Mac ein kleiner Dienst. Er sieht alle 30 Minuten nach, ob es auf `main` einen neuen Stand
der iPhone-App gibt, und baut ihn im Hintergrund vor. Steckt das iPhone am Kabel und ist entsperrt, sichert er die
App-Daten und spielt die neue Fassung ein. Eine Mitteilung auf dem Mac sagt Bescheid. Henda wird dabei kurz beendet,
aber nicht von allein geöffnet.

Er erneuert auch die Signatur, bevor sie nach 7 Tagen abläuft. Dafür muss das iPhone alle paar Tage einmal ans Kabel.

- Stand ansehen: `python3 Tools/auto-update.py status`
- Abschalten: `python3 Tools/auto-update.py abschalten`
- Weitere eigene App aus einem Ordner: `--lenda ORDNER` beim Einrichten. Sie wird erst gebaut, wenn dort 20 Minuten niemand gearbeitet hat.
- Ohne gelungene Sicherung wird nichts ersetzt, eine neuere Fassung auf dem iPhone nie überschrieben und eine gelöschte App nicht neu installiert.
- Einstellungen, die letzten 5 Sicherungen und das Protokoll liegen lokal in `~/Library/Application Support/Henda/AutoUpdate`.

## Auf diesem Mac: per Doppelklick aktualisieren

1. iPhone anschließen und entsperren.
2. **Henda aktualisieren.command** im Henda-Ordner doppelt anklicken.
3. Nach der Installation: Henda → **Mehr → Mit Apple Health verbinden**. Im Apple-Dialog
   die gewünschten Lesekategorien erlauben.

Das Skript sichert die vorhandenen App-Daten, baut Henda mit Apple Health und prüft vor der
Installation die HealthKit-Berechtigung in der signierten App **und** im Apple-Provisionierungsprofil.
Fehlt eine der Berechtigungen, wird die Installation angehalten. Es wird nicht automatisch
auf eine Version ohne Apple Health gewechselt.

## Einmalig einrichten

- Xcode installieren und unter **Xcode → Einstellungen → Accounts / Apple Accounts**
  dieselbe Apple-ID wie bei der bisherigen Henda-Installation anmelden.
- iPhone per Kabel anschließen, entsperren und dem Computer vertrauen.
- Auf dem iPhone **Einstellungen → Datenschutz & Sicherheit → Entwicklermodus** aktivieren.
- XcodeGen installieren (`brew install xcodegen`), falls es noch fehlt.
- Beim ersten Start die Team-ID aus Xcode eingeben. Sie wird lokal in `.henda-team` gemerkt.
  Auf einem bereits eingerichteten Mac wird sie nicht erneut abgefragt.

Im Terminal geht dasselbe mit `Tools/iphone.sh DEINE-TEAM-ID`, später mit `Tools/iphone.sh`.

## Vorhandene Daten behalten

Die bisherige Henda-App installiert lassen und dieselbe Apple-ID verwenden. Das Skript
übernimmt die Bundle-ID der vorhandenen App, auch wenn sie zuvor mit Sideloadly installiert wurde.
Die Sicherungen liegen lokal unter `build/backups/`; sie enthalten Gesundheitsdaten und gehören
nicht ins öffentliche Repository.

Falls Henda bisher in Sideloadlys automatischer Auffrischung eingetragen ist, diesen Eintrag
nach dem Wechsel zu Xcode deaktivieren. Sonst kann Sideloadly die Xcode-Installation später
wieder durch seine gespeicherte Version ersetzen.

## Apple Health und Signierung

Eine Datei namens `VitalCockpit-AppleHealth.ipa` garantiert allein keinen Health-Zugriff:
Ein Sideloading-Werkzeug kann Berechtigungen beim erneuten Signieren ändern. Deshalb verwendet
der Doppelklick-Starter Xcodes automatische Signierung und prüft das fertige Ergebnis.
Apple führt HealthKit auch für kostenlose Entwicklerkonten auf:
[Unterstützte iOS-Funktionen](https://developer.apple.com/help/account/reference/supported-capabilities-ios/).

Mit kostenloser Apple-ID muss die App nach Ablauf der Signierung (üblicherweise 7 Tage)
neu installiert werden. Dafür denselben Starter verwenden; die Daten bleiben bei einem
Update mit gleicher App-Kennung und Apple-ID erhalten.

Eine Version ausdrücklich ohne Apple Health lässt sich mit `HENDA_HEALTH=0 Tools/iphone.sh`
bauen. Das ist eine bewusste Auswahl und keine automatische Fehlerbehandlung.

## Persönliche Profile importieren

Profil-Dateien in der Dateien-App oder per AirDrop antippen und mit Henda öffnen.
Mehrere Dateien: **Körper → Profile verwalten → Dateien einlesen**.
Das Profil „Ich“ gehört zum iPhone; andere Personen bekommen eigene Profile.

Kein Medizinprodukt; berechnete Gesundheitswerte sind Schätzungen.
