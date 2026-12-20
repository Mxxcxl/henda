#!/bin/bash
# Prüft die fertige, signierte App vor der Installation. Eine Health-IPA allein reicht nicht.
set -euo pipefail
APP="${1:?Aufruf: Tools/verify-health-signing.sh PFAD/ZUR/APP.app}"
CHECK_DIR="$(mktemp -d)"
trap 'rm -rf "$CHECK_DIR"' EXIT
fail() { printf '%s\n' "$1" >&2; exit 1; }

codesign --verify --deep --strict "$APP" || fail "Die App-Signatur ist ungültig."
codesign -d --entitlements - --xml "$APP" > "$CHECK_DIR/app.plist" 2>/dev/null \
  || fail "Die signierten Berechtigungen sind nicht lesbar."
[ "$(/usr/libexec/PlistBuddy -c 'Print :com.apple.developer.healthkit' "$CHECK_DIR/app.plist" 2>/dev/null)" = "true" ] \
  || fail "In der signierten App fehlt die HealthKit-Berechtigung."
[ -f "$APP/embedded.mobileprovision" ] || fail "Das Apple-Provisionierungsprofil fehlt."
security cms -D -i "$APP/embedded.mobileprovision" > "$CHECK_DIR/profile.plist" \
  || fail "Das Apple-Provisionierungsprofil ist nicht lesbar."
[ "$(/usr/libexec/PlistBuddy -c 'Print :Entitlements:com.apple.developer.healthkit' "$CHECK_DIR/profile.plist" 2>/dev/null)" = "true" ] \
  || fail "Das Apple-Provisionierungsprofil erlaubt kein HealthKit."
printf 'Apple Health: App-Signatur und Provisionierungsprofil geprüft.\n'
