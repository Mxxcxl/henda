# Henda – Kurzüberblick für Claude

Gesundheits-App (WHOOP-/Bevel-ähnlich) in zwei Teilen. Sprache: Deutsch, ehrlich, keine Beschönigung.

- **iPhone-App** (SwiftUI, iOS 17+): `App/` (UI, Live, Auth, Health), `Core/` (plattformneutrale Logik,
  auch als Paket `VitalCore`), `VitalWidget/`, `Shared/`. Projekt aus `project.yml` (xcodegen).
- **Web-App** (PWA, Vanilla-ES-Module): `web/` → GitHub Pages `https://mxxcxl.github.io/henda/`.

## Bauen und testen
- Swift-Selbsttests: `cd SelfTest && swift run vital-selftest` (macOS). In CI: `.github/workflows/tests.yml`.
- Xcode lokal: `Tools/xcode.sh [TEAM-ID]` (erzeugt Projekt, merkt Team in `.henda-team`).
- Aufs iPhone mit einem Befehl: `Tools/iphone.sh [TEAM-ID]` (pull, Build mit HealthKit, Installation per devicectl); Anleitung `AUF-DEM-IPHONE.md`.
- Von allein beim Anstecken: `Tools/auto-update.py` (LaunchAgent `de.henda.auto-update`, baut `main` vor, Test `python3 Tools/test_auto_update.py`).
  Nach Änderungen am Skript `python3 Tools/auto-update.py einrichten` erneut ausführen. Neue App-Stände immer mit höherer
  `MARKETING_VERSION`/`CURRENT_PROJECT_VERSION` in `project.yml`, sonst erkennt man sie auf dem iPhone nicht.
- IPA unsigniert: `.github/workflows/ipa.yml` (zwei IPAs, eine mit HealthKit).
- Web-Tests: `node --test web/test/*.test.mjs`. Deploy: Push auf `main` → `web.yml` → `gh-pages`.
- Web-Version erhöhen: Meta-Angabe `VC_VERSION` in `web/index.html` **und** `VERSION` in `web/sw.js`, neue Dateien in `sw.js` FILES.

## Feste Regeln
- Keine Geheimnisse ins Repo (öffentlich!): Client-Secrets, API-Schlüssel, Tokens nie. Öffentliche Client-IDs nur in
  `web/js/config.js` (Web) bzw. `Core/Live/Pulsoid.swift` (Pulsoid). Schlüssel nur auf dem Gerät (Keychain/localStorage).
- Schutzregel der Web-App (Content-Security-Policy in `web/index.html`): Neue Dienste bei `connect-src` ergänzen, keine Skripte in
  HTML-Attributen. Ändert sich ein Inline-Skript, nennt `web/test/schutz.test.mjs` die neue Prüfsumme.
- Keine persönlichen Gesundheitsdaten (DNA, Laborwerte, Namen) im Repo, in Tests oder externen Anfragen – nur synthetische Daten.
- Nicht umbenennen: Bundle-IDs `de.vitalcockpit.app(.widget)`, App-Group `group.de.vitalcockpit.app`,
  Ordner/Ziel `VitalCockpit`, localStorage-Präfix `vc.`, URL-Schema `henda`.
- Keine Modellnamen in Commits/Code. Kein Medizinprodukt – Werte als Schätzung kennzeichnen.
- Vor der Arbeit `git fetch` und mit `main` abgleichen: Es haben schon parallele Sitzungen dieselben Dateien geändert.

## Essensbilder

- Im Essensplan immer echte, passende Food-Fotos verwenden, auch in der iPhone-App, Wochenübersicht und Tauschauswahl. Keine generierten Bilder oder Zutaten-Illustrationen als Gerichtsfoto.
- Gemeinsamer Katalog: `web/photos/catalog.json`; Nachweise und Pflege: `docs/ESSENSFOTOS.md`. Neue Rezepte brauchen ebenfalls ein geprüftes Foto.

## Wo was steht
- Pulsoid (Live-Puls Apple Watch): Web `web/js/pulsoid.js`; App `Core/Live/Pulsoid.swift`, `App/Live/PulsoidLink.swift`.
  Web reicht `state=app.…` an `henda://pulsoid` weiter (`web/index.html`).
- Apple Health: App `App/Health/`, Web per Kurzbefehl `web/js/apple.js` (`docs/APPLE-HEALTH-KURZBEFEHL.md`).
- Andere Personen (Eltern): Schlaf aus deren Export – `Core/Body/HealthExport.swift`, `App/AppModel+Guest.swift`,
  `App/UI/Sleep/GuestSleepView.swift`. Tageswerte in Ansichten immer über `shownStore`/`shownSleep` lesen, nie direkt `store`.
- Körperfigur: Betrachter `web/js/koerper3d.js` (Web und iPhone gleich), Daten `Core/Body/BodyMap.swift`, `BodyScan.swift`.
- Coach: Gemini/Claude/Offline – App `Core/Coach/`, Web `web/js/coach.js`.
- Neue 0.4-Seiten Web: Logik `web/js/plus.js`, Ansichten `web/js/plusview.js`.
- Beschwerden-Tagebuch: Daten nur in `web/js/beschwerden-daten.js` ändern, dann `node Tools/beschwerden.mjs` (erzeugt
  `Core/Nutrition/ComplaintData.swift`). Rechnung doppelt in `web/js/beschwerden.js` und `Core/Nutrition/Complaints.swift`;
  nach Änderungen `node Tools/beschwerden-pruefstein.mjs`, beide Selbsttests prüfen dieselben Fälle. Ansichten
  `web/js/beschwerdenview.js`, `App/UI/Food/ComplaintsView.swift`. Persönliche Beschwerden nie ins Repo.
- Doku für Nutzer: `README.md`, `SETUP.md` (Xcode), `SIDELOADING.md`, `WEBAPP.md`, `CHANGELOG.md`.
