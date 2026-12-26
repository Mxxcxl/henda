#!/bin/bash
# shellcheck disable=SC1111  # deutsche Anführungszeichen in Texten sind gewollt
# Henda mit EINEM Befehl aufs iPhone (kostenlose Apple-ID reicht).
#
#   Tools/iphone.sh              → aktualisieren, bauen, aufs angeschlossene iPhone installieren, starten
#   Tools/iphone.sh ABCDE12345   → dabei die Team-ID merken (Datei .henda-team, nicht im Repo)
#   HENDA_HEALTH=0 Tools/iphone.sh → ausdrücklich ohne Apple Health bauen
#
# Einmalig vorher: Xcode installieren, Xcode → Einstellungen → Accounts → Apple-ID hinzufügen,
# iPhone per Kabel anschließen, „Diesem Computer vertrauen“, auf dem iPhone
# Einstellungen → Datenschutz & Sicherheit → Entwicklermodus an.
# Nach 7 Tagen läuft die App ab (kostenlose Apple-ID): einfach diesen Befehl erneut starten –
# deine Daten bleiben erhalten.
#
# Eigene Daten gleich mitgeben: Profil-Dateien (*.json) und Befunde (*.pdf) in den Ordner „henda-import“ NEBEN diesem Ordner legen.
# Sie liegen damit nie in diesem öffentlichen Repo. Henda liest sie beim Start ein; auf dem Mac wandern sie
# danach nach „henda-import/gesendet“.
set -euo pipefail
export PATH="$HOME/.local/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"
cd "$(dirname "$0")/.."

say() { printf '\n\033[1m▶ %s\033[0m\n' "$1"; }
fail() { printf '\n\033[31m✗ %s\033[0m\n' "$1"; exit 1; }

if [ "${1:-}" != "" ]; then
  echo "$1" > .henda-team
  echo "Team-ID gespeichert."
fi

command -v xcodebuild >/dev/null 2>&1 || fail "Xcode fehlt. Aus dem App Store installieren und einmal öffnen."
if ! xcodebuild -version >/dev/null 2>&1; then
  fail "Xcode ist nicht ausgewählt. Einmal ausführen: sudo xcode-select -s /Applications/Xcode.app"
fi

if ! command -v xcodegen >/dev/null 2>&1; then
  command -v brew >/dev/null 2>&1 || fail "xcodegen fehlt. Erst Homebrew (https://brew.sh), dann: brew install xcodegen"
  say "Installiere xcodegen …"
  brew install xcodegen
fi

TEAM=""
[ -f .henda-team ] && TEAM="$(tr -d '[:space:]' < .henda-team)"
[ -n "$TEAM" ] || fail "Team-ID fehlt. Xcode → Einstellungen → Accounts → deine Apple-ID → Team (10 Zeichen), dann: Tools/iphone.sh DEINE-TEAM-ID"
[[ "$TEAM" =~ ^[A-Z0-9]{10}$ ]] || fail "Ungültige Team-ID (erwartet: 10 Buchstaben/Ziffern)."

# 1. Neuesten Stand holen (nur wenn nichts lokal geändert ist).
if [ -d .git ]; then
  if [ -z "$(git status --porcelain --untracked-files=no)" ]; then
    say "Hole den neuesten Stand …"
    before="$(git rev-parse HEAD)"
    git pull --ff-only || echo "Hinweis: git pull ging nicht – baue den vorhandenen Stand."
    # Kam eine neue Fassung dieses Skripts mit, damit weitermachen (höchstens einmal).
    if [ "$before" != "$(git rev-parse HEAD)" ] && [ -z "${HENDA_NEUSTART:-}" ]; then
      HENDA_NEUSTART=1 exec Tools/iphone.sh
    fi
  else
    echo "Hinweis: lokale Änderungen vorhanden – kein git pull, baue den vorhandenen Stand."
  fi
fi

# 2. Angeschlossenes iPhone finden.
say "Suche dein iPhone …"
TMPDIR_HENDA="$(mktemp -d)"
trap 'rm -rf "$TMPDIR_HENDA"' EXIT
TMP="$TMPDIR_HENDA/devices.json"
xcrun devicectl list devices --json-output "$TMP" >/dev/null 2>&1 || fail "Konnte keine Geräte abfragen (Xcode 15 oder neuer nötig)."
UDID=""
NAME=""
i=0
while plutil -extract "result.devices.$i" raw -o - "$TMP" >/dev/null 2>&1 || plutil -extract "result.devices.$i" json -o - "$TMP" >/dev/null 2>&1; do
  platform="$(plutil -extract "result.devices.$i.hardwareProperties.platform" raw -o - "$TMP" 2>/dev/null || true)"
  reality="$(plutil -extract "result.devices.$i.hardwareProperties.reality" raw -o - "$TMP" 2>/dev/null || true)"
  transport="$(plutil -extract "result.devices.$i.connectionProperties.transportType" raw -o - "$TMP" 2>/dev/null || true)"
  if [ "$platform" = "iOS" ] && [ "$reality" != "simulated" ] && [ "$transport" != "sameMachine" ]; then
    UDID="$(plutil -extract "result.devices.$i.hardwareProperties.udid" raw -o - "$TMP" 2>/dev/null || true)"
    NAME="$(plutil -extract "result.devices.$i.deviceProperties.name" raw -o - "$TMP" 2>/dev/null || echo iPhone)"
    [ -n "$UDID" ] && break
  fi
  i=$((i + 1))
done
[ -n "$UDID" ] || fail "Kein iPhone gefunden. Per Kabel anschließen, entsperren, „Vertrauen“ tippen und Entwicklermodus einschalten."
echo "Gefunden: $NAME ($UDID)"

# Die installierte Bundle-ID beibehalten, auch nach einer früheren Sideloadly-Installation.
xcrun devicectl device info apps --device "$UDID" --filter 'bundleIdentifier BEGINSWITH "de.vitalcockpit.app"' --json-output "$TMPDIR_HENDA/apps.json" >/dev/null
BUNDLE_ID="${HENDA_BUNDLE_ID:-}"
app_count="$(plutil -extract result.apps raw -o - "$TMPDIR_HENDA/apps.json")"
if [ -z "$BUNDLE_ID" ]; then
  if [ "$app_count" = "1" ]; then
    BUNDLE_ID="$(plutil -extract result.apps.0.bundleIdentifier raw -o - "$TMPDIR_HENDA/apps.json")"
  elif [ "$app_count" = "0" ]; then
    BUNDLE_ID="de.vitalcockpit.app"
  else
    fail "Mehrere Henda-Apps gefunden. Gewünschte Bundle-ID mit HENDA_BUNDLE_ID festlegen."
  fi
fi
[[ "$BUNDLE_ID" =~ ^de\.vitalcockpit\.app(\.[A-Za-z0-9-]+)*$ ]] || fail "Ungültige Henda-Bundle-ID."

mkdir -p build

# 3. Projekt erzeugen; Apple Health (HealthKit) gleich mit eintragen.
say "Erzeuge das Xcode-Projekt …"
# Außerhalb synchronisierter Dokumentordner bauen: Dateianbieter hängen dort
# Finder-Metadaten an .app-Dateien, die Apples Signaturprüfung ablehnt.
BUILD_DIR="${HENDA_DERIVED_DATA:-$HOME/Library/Developer/Xcode/DerivedData/Henda-iphone}"
SOURCE_DIR="$BUILD_DIR/Source"
mkdir -p "$SOURCE_DIR"
for source in App Core Shared VitalWidget UITests ModelTests; do
  if [ -d "$source" ]; then
    mkdir -p "$SOURCE_DIR/$source"
    rsync -a --delete --exclude '.build/' --exclude '.DS_Store' "$source/" "$SOURCE_DIR/$source/"
  fi
done
# Die 3D-Figur teilt sich die App mit der Web-App.
mkdir -p "$SOURCE_DIR/web/js"
cp web/js/koerper3d.js web/js/koerper3d-daten.js "$SOURCE_DIR/web/js/"
# Gerichtsfotos und Katalog werden mit der App ausgeliefert.
mkdir -p "$SOURCE_DIR/web/photos"
rsync -a --delete --exclude '.DS_Store' web/photos/ "$SOURCE_DIR/web/photos/"
cp project.yml "$SOURCE_DIR/project.yml"
(cd "$SOURCE_DIR" && HENDA_TEAM_ID="$TEAM" xcodegen generate --quiet)
sed -i '' -e "s/PRODUCT_BUNDLE_IDENTIFIER = de.vitalcockpit.app;/PRODUCT_BUNDLE_IDENTIFIER = $BUNDLE_ID;/g" \
  -e "s/PRODUCT_BUNDLE_IDENTIFIER = de.vitalcockpit.app.widget;/PRODUCT_BUNDLE_IDENTIFIER = $BUNDLE_ID.widget;/g" \
  "$SOURCE_DIR/VitalCockpit.xcodeproj/project.pbxproj"

build() {
  xcodebuild build \
    -project "$SOURCE_DIR/VitalCockpit.xcodeproj" -scheme VitalCockpit -configuration Release \
    -destination "id=$UDID" -derivedDataPath "$BUILD_DIR" \
    -allowProvisioningUpdates -allowProvisioningDeviceRegistration DEVELOPMENT_TEAM="$TEAM" \
    2>&1 | tee build/iphone.log | awk '/error:|BUILD (SUCCEEDED|FAILED)/ { print; fflush() }'
}

HEALTH="${HENDA_HEALTH:-1}"
[[ "$HEALTH" = "0" || "$HEALTH" = "1" ]] || fail "HENDA_HEALTH muss 0 oder 1 sein."
if [ "$HEALTH" = "1" ]; then
  say "Baue Henda mit Apple Health (dauert beim ersten Mal ein paar Minuten) …"
  build || fail "Build mit Apple Health fehlgeschlagen. Xcode → Einstellungen → Accounts prüfen. Details: build/iphone.log."
else
  sed -i '' 's#App/VitalCockpit-Health.entitlements#App/VitalCockpit.entitlements#g' "$SOURCE_DIR/VitalCockpit.xcodeproj/project.pbxproj"
  say "Baue Henda ohne Apple Health …"
  build || fail "Build fehlgeschlagen – Details in build/iphone.log."
fi

APP="$BUILD_DIR/Build/Products/Release-iphoneos/VitalCockpit.app"
[ -d "$APP" ] || fail "App nicht gefunden unter $APP."
if [ "$HEALTH" = "1" ]; then
  Tools/verify-health-signing.sh "$APP" || fail "Apple-Health-Signierung ist unvollständig. Die vorhandene App wird nicht ersetzt."
fi
ACTUAL_BUNDLE_ID="$(plutil -extract CFBundleIdentifier raw -o - "$APP/Info.plist")"
[ "$ACTUAL_BUNDLE_ID" = "$BUNDLE_ID" ] || fail "Die gebaute Bundle-ID passt nicht zur vorhandenen App. Installation abgebrochen."

# 4. App-Daten sichern – erst jetzt, weil das iPhone dafür entsperrt sein muss und beim Bauen meist wieder sperrt.
if [ "$app_count" = "1" ]; then
  BACKUP="build/backups/iphone-$(date +%Y%m%d-%H%M%S)"
  say "Sichere deine gespeicherten App-Daten …"
  save_folder() {
    xcrun devicectl device copy from --device "$UDID" --domain-type appDataContainer --domain-identifier "$BUNDLE_ID" \
      --source "$1" --destination "$BACKUP/$2" >"$TMPDIR_HENDA/backup.txt" 2>&1
  }
  tries=0
  until save_folder 'Library/Application Support' ApplicationSupport && save_folder Library/Preferences Preferences; do
    rm -rf "$BACKUP"
    tries=$((tries + 1))
    if [ "$tries" = "1" ]; then
      echo "Bitte das iPhone entsperren und offen lassen. Ich warte bis zu 20 Minuten."
    elif [ "$tries" -ge 120 ]; then
      cat "$TMPDIR_HENDA/backup.txt"
      fail "Datensicherung fehlgeschlagen, es wurde nichts installiert. iPhone entsperren und erneut starten."
    fi
    sleep 8
  done
  echo "Gesichert: $BACKUP"
fi

# 5. Installieren und starten.
say "Installiere auf $NAME …"
xcrun devicectl device install app --device "$UDID" "$APP" || fail "Installation fehlgeschlagen. iPhone entsperren und Entwicklermodus prüfen."

# 6. Eigene Profil-Dateien direkt in die App legen.
IMPORT_DIR="${HENDA_IMPORT:-$(cd .. && pwd)/henda-import}"
DELIVERED=0
for file in "$IMPORT_DIR"/*.json "$IMPORT_DIR"/*.pdf; do
  [ -f "$file" ] || continue
  [ "$DELIVERED" -gt 0 ] || say "Lege deine Dateien in die App …"
  name="$(basename "$file")"
  if xcrun devicectl device copy to --device "$UDID" --domain-type appDataContainer --domain-identifier "$BUNDLE_ID" \
    --source "$file" --destination "Documents/henda-import-$name" >/dev/null; then
    DELIVERED=$((DELIVERED + 1))
    mkdir -p "$IMPORT_DIR/gesendet"
    mv "$file" "$IMPORT_DIR/gesendet/$name"
    echo "Übertragen: $name"
  else
    echo "Hinweis: $name ließ sich nicht übertragen. iPhone entsperren und erneut starten."
  fi
done

say "Starte Henda …"
STARTED=1
if ! xcrun devicectl device process launch --device "$UDID" "$BUNDLE_ID" >/dev/null 2>&1; then
  STARTED=0
  echo "Start ging nicht automatisch. Beim allerersten Mal auf dem iPhone:"
  echo "  Einstellungen → Allgemein → VPN & Geräteverwaltung → deinem Entwicklerprofil vertrauen,"
  echo "  dann Henda antippen."
fi

if [ "$DELIVERED" -gt 0 ] && [ "$STARTED" = "1" ]; then
  # Henda löscht jede Datei nach dem Einlesen. Danach den neuen Stand sichern.
  say "Prüfe das Einlesen …"
  for _ in 1 2 3 4 5 6; do
    sleep 4
    xcrun devicectl device info files --device "$UDID" --domain-type appDataContainer --domain-identifier "$BUNDLE_ID" \
      --subdirectory Documents > "$TMPDIR_HENDA/files.txt" 2>/dev/null || { echo "?" > "$TMPDIR_HENDA/files.txt"; break; }
    grep -q 'henda-import-' "$TMPDIR_HENDA/files.txt" || break
  done
  if grep -Eq 'henda-import-|^[?]$' "$TMPDIR_HENDA/files.txt"; then
    echo "Noch nicht bestätigt. iPhone entsperren und Henda öffnen, dann liest es die Daten ein."
  else
    echo "Eingelesen."
  fi
  xcrun devicectl device copy from --device "$UDID" --domain-type appDataContainer --domain-identifier "$BUNDLE_ID" \
    --source 'Library/Application Support/VitalCockpit' --destination "build/backups/iphone-$(date +%Y%m%d-%H%M%S)-nach-import" >/dev/null \
    || echo "Hinweis: Sicherung nach dem Einlesen ging nicht."
elif [ "$DELIVERED" -gt 0 ]; then
  echo "Deine Daten liegen schon in der App. Sie werden beim nächsten Öffnen eingelesen."
fi

printf '\n\033[32m✓ Fertig.\033[0m Henda ist auf %s%s.\n' "$NAME" "$([ "$HEALTH" = "1" ] && echo " (mit Apple Health)" || echo " (ohne Apple Health)")"
echo "Profil-Dateien: in der Dateien-App oder per AirDrop antippen → Henda wählen."
echo "Kostenlose Apple-ID: nach 7 Tagen einfach erneut Tools/iphone.sh starten."
