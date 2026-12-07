# Vital Cockpit ohne Mac installieren (Sideloading)

Die GitHub-Actions-Pipeline ([`ipa.yml`](.github/workflows/ipa.yml)) baut bei jedem
Push eine unsignierte `VitalCockpit.ipa` (Artefakt des Workflow-Laufs, bei Tags
auch als Release). Mit einem Sideloading-Werkzeug installierst du sie mit deiner
eigenen Apple-ID – von Windows, Linux oder macOS, ohne Xcode.

> Ehrlich: Das läuft über Werkzeuge von Drittanbietern, die die App mit deiner
> Apple-ID neu signieren. Probleme mit Signierung oder Ablauf liegen bei diesen
> Werkzeugen. Die IPA entsteht erst, wenn das Projekt in der CI fehlerfrei
> kompiliert.

## Was du brauchst

- iPhone mit iOS 17+, Google-Health-App, gekoppelter Fitbit Air
- Ein Sideloading-Werkzeug, z. B. [SideStore](https://sidestore.io) (eingerichtet
  mit [iloader](https://github.com/nab138/iloader)), [AltStore](https://altstore.io)
  oder iloader allein
- Eine Apple-ID (kostenlos reicht)
- Ein eigenes Google-Cloud-Projekt ([`SETUP.md`](SETUP.md), Teil 1)

## 1. IPA installieren

1. `VitalCockpit.ipa` aus dem letzten erfolgreichen Lauf von *Build IPA*
   herunterladen (Actions → Lauf → Artefakte).
2. Mit SideStore/AltStore (*Meine Apps → +*) oder iloader installieren.
3. Die App-Erweiterung behalten, wenn du Widgets und die Live-Aktivität auf dem
   Sperrbildschirm willst (kostet eine zusätzliche App-ID).

## 2. Google-Client mit *deiner* Bundle-ID

Das Werkzeug vergibt eine eigene Bundle-ID (meist `de.vitalcockpit.app.<TEAMID>`).
Vital Cockpit zeigt sie unter **Google Health verbinden** an (lange drücken zum
Kopieren). Genau diese ID beim Anlegen der iOS-Client-ID in Google Cloud eintragen.

## Grenzen

- **7 Tage (kostenlose Apple-ID):** danach startet die App nicht mehr, bis sie
  aufgefrischt bzw. neu installiert wird. Daten bleiben erhalten.
- **App-Limits (kostenlose Apple-ID):** höchstens 3 aktive Sideload-Apps, 10 neue
  App-IDs pro 7 Tage. Vital Cockpit braucht 2 (App + Widget).
- **Google-Testmodus:** Anmeldung läuft nach 7 Tagen ab, ein Tipp auf *Neu
  verbinden*.
- **Bluetooth, Bewegung, Live-Aktivität** funktionieren wie im Xcode-Build, sofern
  das Werkzeug die Berechtigungen (Entitlements) übernimmt.
