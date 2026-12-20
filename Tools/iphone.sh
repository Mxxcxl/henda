#!/bin/bash
# shellcheck disable=SC1111  # deutsche Anführungszeichen in Texten sind gewollt
# Henda mit EINEM Befehl aufs iPhone (kostenlose Apple-ID reicht).
#
#   Tools/iphone.sh              → aktualisieren, bauen, aufs angeschlossene iPhone installieren, starten
#   Tools/iphone.sh ABCDE12345   → dabei die Team-ID merken (Datei .henda-team, nicht im Repo)
#   HENDA_HEALTH=0 Tools/iphone.sh → ohne Apple Health bauen (falls Xcode HealthKit ablehnt)
#
# Einmalig vorher: Xcode installieren, Xcode → Einstellungen → Accounts → Apple-ID hinzufügen,
# iPhone per Kabel anschließen, „Diesem Computer vertrauen“, auf dem iPhone
# Einstellungen → Datenschutz & Sicherheit → Entwicklermodus an.
# Nach 7 Tagen läuft die App ab (kostenlose Apple-ID): einfach diesen Befehl erneut starten –
# deine Daten bleiben erhalten.
set -euo pipefail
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

# 1. Neuesten Stand holen (nur wenn nichts lokal geändert ist).
if [ -d .git ]; then
  if [ -z "$(git status --porcelain --untracked-files=no)" ]; then
    say "Hole den neuesten Stand …"
    git pull --ff-only || echo "Hinweis: git pull ging nicht – baue den vorhandenen Stand."
  else
    echo "Hinweis: lokale Änderungen vorhanden – kein git pull, baue den vorhandenen Stand."
  fi
fi

# 2. Angeschlossenes iPhone finden.
say "Suche dein iPhone …"
TMPDIR_HENDA="$(mktemp -d)"
TMP="$TMPDIR_HENDA/devices.json"
xcrun devicectl list devices --json-output "$TMP" >/dev/null 2>&1 || fail "Konnte keine Geräte abfragen (Xcode 15 oder neuer nötig)."
UDID=""
NAME=""
i=0
while plutil -extract "result.devices.$i" raw -o - "$TMP" >/dev/null 2>&1 || plutil -extract "result.devices.$i" json -o - "$TMP" >/dev/null 2>&1; do
  platform="$(plutil -extract "result.devices.$i.hardwareProperties.platform" raw -o - "$TMP" 2>/dev/null || true)"
  if [ "$platform" = "iOS" ]; then
    UDID="$(plutil -extract "result.devices.$i.hardwareProperties.udid" raw -o - "$TMP" 2>/dev/null || true)"
    NAME="$(plutil -extract "result.devices.$i.deviceProperties.name" raw -o - "$TMP" 2>/dev/null || echo iPhone)"
    [ -n "$UDID" ] && break
  fi
  i=$((i + 1))
done
rm -rf "$TMPDIR_HENDA"
[ -n "$UDID" ] || fail "Kein iPhone gefunden. Per Kabel anschließen, entsperren, „Vertrauen“ tippen und Entwicklermodus einschalten."
echo "Gefunden: $NAME ($UDID)"

# 3. Projekt erzeugen; Apple Health (HealthKit) gleich mit eintragen.
say "Erzeuge das Xcode-Projekt …"
HENDA_TEAM_ID="$TEAM" xcodegen generate --quiet
use_health() {
  sed -i '' -E 's#CODE_SIGN_ENTITLEMENTS = "?App/VitalCockpit\.entitlements"?;#CODE_SIGN_ENTITLEMENTS = "App/VitalCockpit-Health.entitlements";#g' VitalCockpit.xcodeproj/project.pbxproj
  grep -q "VitalCockpit-Health.entitlements" VitalCockpit.xcodeproj/project.pbxproj
}

build() {
  xcodebuild build \
    -project VitalCockpit.xcodeproj -scheme VitalCockpit -configuration Release \
    -destination "id=$UDID" -derivedDataPath build/iphone \
    -allowProvisioningUpdates DEVELOPMENT_TEAM="$TEAM" 2>&1 | tee build/iphone.log | grep -E "error:|BUILD (SUCCEEDED|FAILED)" || true
  grep -q "BUILD SUCCEEDED" build/iphone.log
}

mkdir -p build
HEALTH="${HENDA_HEALTH:-1}"
if [ "$HEALTH" = "1" ] && ! use_health; then
  echo "Hinweis: Apple-Health-Berechtigung ließ sich nicht eintragen – baue ohne."
  HEALTH=0
fi
if [ "$HEALTH" = "1" ]; then
  say "Baue Henda mit Apple Health (dauert beim ersten Mal ein paar Minuten) …"
  if ! build; then
    echo "Mit Apple Health ging es nicht (z. B. HealthKit von der kostenlosen Apple-ID abgelehnt)."
    say "Neuer Versuch ohne Apple Health …"
    HENDA_TEAM_ID="$TEAM" xcodegen generate --quiet
    HEALTH=0
    build || fail "Build fehlgeschlagen – Details in build/iphone.log. Häufig: Apple-ID in Xcode → Accounts fehlt oder ist abgemeldet."
  fi
else
  say "Baue Henda ohne Apple Health …"
  build || fail "Build fehlgeschlagen – Details in build/iphone.log."
fi

APP="build/iphone/Build/Products/Release-iphoneos/VitalCockpit.app"
[ -d "$APP" ] || fail "App nicht gefunden unter $APP."

# 4. Installieren und starten.
say "Installiere auf $NAME …"
xcrun devicectl device install app --device "$UDID" "$APP" || fail "Installation fehlgeschlagen. iPhone entsperren und Entwicklermodus prüfen."
say "Starte Henda …"
if ! xcrun devicectl device process launch --device "$UDID" de.vitalcockpit.app >/dev/null 2>&1; then
  echo "Start ging nicht automatisch. Beim allerersten Mal auf dem iPhone:"
  echo "  Einstellungen → Allgemein → VPN & Geräteverwaltung → deinem Entwicklerprofil vertrauen,"
  echo "  dann Henda antippen."
fi

printf '\n\033[32m✓ Fertig.\033[0m Henda ist auf %s%s.\n' "$NAME" "$([ "$HEALTH" = "1" ] && echo " (mit Apple Health)" || echo " (ohne Apple Health)")"
echo "Profil-Dateien: in der Dateien-App oder per AirDrop antippen → Henda wählen."
echo "Kostenlose Apple-ID: nach 7 Tagen einfach erneut Tools/iphone.sh starten."
