# Henda aufs iPhone bringen – ehrlich erklärt

Kurz vorweg, damit keine falschen Erwartungen entstehen:

- **Die 7-Tage-Grenze kommt von Apple, nicht von Henda.** Jede App, die nicht aus dem
  App Store oder TestFlight kommt und mit einer **kostenlosen** Apple-ID signiert ist,
  startet nach 7 Tagen nicht mehr, bis sie neu signiert wird. Das lässt sich im Code
  nicht umgehen. Deine Daten bleiben dabei erhalten.
- **Dauerhaft ohne Auffrischen** geht nur mit dem **Apple Developer Program**
  (99 € pro Jahr): Signatur 1 Jahr gültig, oder Verteilung über **TestFlight**
  (Builds 90 Tage, Update per Tipp).
- **Komplett kostenlos und ohne Ablauf** ist nur die **Web-App**
  (<https://mxxcxl.github.io/henda/>). Sie kann aber **kein Apple Health** lesen –
  Browser haben keinen Zugriff darauf.

Ich helfe nicht bei Diensten mit „Enterprise-Zertifikaten“ oder gekauften fremden
Zertifikaten: Apple widerruft sie regelmäßig, sie verstoßen gegen Apples Regeln und
du gibst die Kontrolle über die App an Fremde.

## Welche Datei?

Die Pipeline ([`ipa.yml`](.github/workflows/ipa.yml)) baut zwei unsignierte Dateien
(Actions → Lauf → Artefakte, bei Releases auf der Release-Seite):

| Datei | Für wen |
|---|---|
| `VitalCockpit-AppleHealth.ipa` | Apple Watch / Apple Health. Enthält die HealthKit-Berechtigung. |
| `VitalCockpit.ipa` | Nur Fitbit (Google Health) und Bluetooth-Puls. Ohne HealthKit. |

**Apple Health:** Der Dateiname und die Berechtigungen der unsignierten IPA reichen
nicht aus. Ein Sideloading-Werkzeug kann HealthKit beim erneuten Signieren entfernen.
Für Apple Health verwende deshalb den Doppelklick-Starter `Henda aktualisieren.command`
oder `Tools/iphone.sh`: Xcode signiert die App, anschließend werden die Berechtigungen
von App und Provisionierungsprofil vor der Installation geprüft.

Apple führt HealthKit auch für kostenlose Entwicklerkonten auf
([unterstützte iOS-Funktionen](https://developer.apple.com/help/account/reference/supported-capabilities-ios/)).
Ein Bezahlkonto ist deshalb keine pauschale Voraussetzung für den lokalen HealthKit-Build.
Wenn du von Sideloadly zu Xcode wechselst, Henda aus Sideloadlys automatischer
Auffrischung nehmen, damit die gespeicherte IPA das Update nicht wieder ersetzt.

## Weg 1 (kostenlos, empfohlen): SideStore

[SideStore](https://sidestore.io) signiert und frischt Apps **direkt auf dem
iPhone** auf – nach der Einrichtung brauchst du keinen Computer mehr.

1. Einmalig am Computer: SideStore mit der auf sidestore.io beschriebenen Methode
   (derzeit [iloader](https://github.com/nab138/iloader)) installieren und die
   Kopplungsdatei einrichten. SideStore braucht dazu die dort genannte VPN-App.
2. Die passende IPA in die Dateien-App laden, in SideStore *Meine Apps → +*.
3. **Alle paar Tage auffrischen** (*Meine Apps → Auffrischen*). Bequemer: Kurzbefehle →
   Automation → täglich → Aktion von SideStore „Alle Apps auffrischen“ (sofern deine
   SideStore-Version sie anbietet).

Grenzen mit kostenloser Apple-ID: höchstens **3 aktive** Sideload-Apps, **10 neue
App-IDs pro 7 Tage**. Henda braucht 2 (App + Widget); SideStore selbst zählt mit.

## Weg 2: Sideloadly oder AltStore

Funktionieren ebenfalls, brauchen aber zum Auffrischen alle 7 Tage einen Computer
(Sideloadly: IPA erneut installieren; AltStore: AltServer im gleichen WLAN).

## Weg 3 (99 €/Jahr): Apple Developer Program

Damit entfällt das wöchentliche Auffrischen. Mit Konto kann die Pipeline um eine
signierte Version und TestFlight erweitert werden (Zertifikat und Schlüssel liegen
dann nur in den GitHub-Secrets deines Repositorys). Das richte ich erst ein, wenn du
das Konto hast.

## Update installieren (z. B. auf 0.4)

1. Neue IPA holen.
2. Mit **demselben Werkzeug und derselben Apple-ID** wie beim ersten Mal
   installieren. Die App wird **überschrieben** – Anmeldung, Tagesdaten,
   Körperdaten, Training und Ernährung bleiben.
3. **Die alte App vorher nicht löschen** – Löschen entfernt alle Daten der App.
4. Wechsel von `VitalCockpit.ipa` zu `VitalCockpit-AppleHealth.ipa` ist ein normales
   Update (gleiche Bundle-ID), solange Werkzeug und Apple-ID gleich bleiben.
5. Ändert das Werkzeug die Bundle-ID, entsteht eine zweite App ohne deine Daten.

## Google-Client (nur für Fitbit)

Das Werkzeug vergibt oft eine eigene Bundle-ID (`de.vitalcockpit.app.<TEAMID>`).
Henda zeigt sie unter **Google Health verbinden** an. Genau diese ID beim Anlegen der
iOS-Client-ID in Google Cloud eintragen ([`SETUP.md`](SETUP.md)).

## Weitere Grenzen

- **Google-Testmodus:** Anmeldung läuft nach 7 Tagen ab, ein Tipp auf *Neu verbinden*.
- **Bluetooth, Bewegung, Live-Aktivität, Kamera (Barcode)** funktionieren, sofern das
  Werkzeug die Berechtigungen übernimmt.
- **Teilen:** Andere installieren Henda mit **ihrer eigenen** Apple-ID und haben
  dieselbe 7-Tage-Grenze. Für alle anderen ist die Web-App der einfache Weg
  (in Henda: *Mehr → Henda teilen*, mit QR-Code).
