# Henda ohne Mac installieren (Sideloading)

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
Henda zeigt sie unter **Google Health verbinden** an (lange drücken zum
Kopieren). Genau diese ID beim Anlegen der iOS-Client-ID in Google Cloud eintragen.

## 3. Update installieren (z. B. auf 0.3)

1. Neue `VitalCockpit.ipa` holen (Release-Seite oder letzter Lauf von *Build IPA*).
2. Mit **demselben Werkzeug und derselben Apple-ID** wie beim ersten Mal installieren
   (Sideloadly: IPA hineinziehen, gleiche Apple-ID, *Start*). Die App wird dabei
   **überschrieben** – Google-Anmeldung, Tagesdaten und Körperdaten bleiben.
3. **Die alte App vorher nicht löschen.** Löschen entfernt die Daten der App
   (Tagesdaten, Körperdaten, Einstellungen samt Google-Client-ID); du müsstest neu
   einrichten und neu synchronisieren.
4. Ändert das Werkzeug die Bundle-ID (andere Apple-ID, andere Einstellung), entsteht
   eine zweite App ohne deine Daten und ohne passende Google-Client-ID.

## Grenzen

- **7 Tage (kostenlose Apple-ID):** danach startet die App nicht mehr, bis sie
  aufgefrischt bzw. neu installiert wird. Daten bleiben erhalten.
- **App-Limits (kostenlose Apple-ID):** höchstens 3 aktive Sideload-Apps, 10 neue
  App-IDs pro 7 Tage. Henda braucht 2 (App + Widget).
- **Google-Testmodus:** Anmeldung läuft nach 7 Tagen ab, ein Tipp auf *Neu
  verbinden*.
- **Bluetooth, Bewegung, Live-Aktivität** funktionieren wie im Xcode-Build, sofern
  das Werkzeug die Berechtigungen (Entitlements) übernimmt.
