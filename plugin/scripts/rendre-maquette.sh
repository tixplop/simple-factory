#!/usr/bin/env bash
# Rend une maquette ou la page du design system en PNG, depuis son fichier HTML.
# Usage : rendre-maquette.sh <page.html> <sortie.png> [LxH, défaut 1280x800 ; mobile 390x844] [clair|sombre]
# Signale un débordement horizontal. Code 2 : Playwright indisponible : rends alors la page avec le MCP Playwright.
D=$(cd "$(dirname "$0")" && pwd)
command -v node >/dev/null || { echo "PLAYWRIGHT ABSENT: node introuvable : rends la page avec le MCP Playwright"; exit 2; }
[ -f "${1:-}" ] || { echo "ERREUR: page introuvable : ${1:-}" >&2; exit 2; }
exec timeout -k 5 120 node "$D/rendre-maquette.mjs" "$@"
