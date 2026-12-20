#!/bin/bash
# Henda in Xcode öffnen – kostenlos mit eigener Apple-ID.
#   Tools/xcode.sh            → Projekt erzeugen und öffnen
#   Tools/xcode.sh ABCDE12345 → Team-ID einmalig merken (Datei .henda-team, nicht im Repo)
# Team-ID finden: Xcode → Einstellungen → Accounts → deine Apple-ID → Team
# („Personal Team“), oder nach einmaligem Wählen unter Signing & Capabilities.
set -euo pipefail
export PATH="$HOME/.local/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"
cd "$(dirname "$0")/.."

if [ "${1:-}" != "" ]; then
  echo "$1" > .henda-team
  echo "Team-ID gespeichert."
fi

if ! command -v xcodegen >/dev/null 2>&1; then
  if command -v brew >/dev/null 2>&1; then
    echo "xcodegen fehlt – installiere über Homebrew …"
    brew install xcodegen
  else
    echo "xcodegen fehlt. Erst Homebrew (https://brew.sh), dann: brew install xcodegen"
    exit 1
  fi
fi

TEAM=""
[ -f .henda-team ] && TEAM="$(tr -d '[:space:]' < .henda-team)"
if [ -z "$TEAM" ]; then
  echo "Hinweis: keine Team-ID gespeichert. Du kannst das Team in Xcode wählen,"
  echo "         nach dem nächsten Lauf dieses Skripts ist es aber wieder weg."
  echo "         Dauerhaft: Tools/xcode.sh DEINE-TEAM-ID"
fi

HENDA_TEAM_ID="$TEAM" xcodegen generate
open VitalCockpit.xcodeproj
