#!/bin/bash
# Doppelklick: mit Apple Health bauen, Signierung prüfen und vorhandene App aktualisieren.
set -euo pipefail
export PATH="$HOME/.local/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"
cd "$(dirname "$0")"

pause() {
  if [ -t 0 ]; then read -r -p "Zum Schließen Enter drücken …" _; fi
}
trap 'printf "\nDas Update wurde angehalten. Die Fehlermeldung steht oben.\n"; pause' ERR

TEAM=""
if [ -f .henda-team ]; then TEAM="$(tr -d '[:space:]' < .henda-team)"; fi
if [ -z "$TEAM" ]; then
  printf '\nEinmalig in Xcode → Einstellungen → Accounts deine Apple-ID anmelden.\n'
  printf 'Die Team-ID (10 Zeichen) steht beim Team deiner Apple-ID.\n'
  read -r -p "Team-ID: " TEAM
fi
Tools/iphone.sh "$TEAM"
printf '\nAuf dem iPhone: Henda → Mehr → Mit Apple Health verbinden.\n'
printf 'Den Apple-Dialog bestätigen und die gewünschten Lesekategorien freigeben.\n'
pause
