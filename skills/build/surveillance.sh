#!/usr/bin/env bash
# Surveille un agent de la factory. Chaque ligne écrite réveille l'orchestrateur (outil Monitor) :
# un relevé ACTIF toutes les 5 min ; une alerte dès qu'il y a un problème, puis le script s'arrête.
# Usage : surveillance.sh <slug-projet> [output_file de l'agent]
# Sans journal lisible, seuls les fichiers modifiés servent de signal d'activité.
S=$1
J=${2:-}
SILENCE=15 # min : une commande Bash dure jusqu'à 10 min sans rien écrire au journal
REPET=6    # appels identiques de suite : 4 au plus sur 2268 journaux de construction réels

l=$(sed -n 's/.*Limite données de test: *\([0-9]*\) Go.*/\1/p' project/factory/plan.md 2>/dev/null)
l=${l:-3}

# Fichiers modifiés depuis $1 min, hors .git
modifies() { find "$S" project/factory -path '*/.git' -prune -o -type f -mmin "-$1" -print 2>/dev/null; }

# Appels d'outils de l'agent, un par ligne, sans leur identifiant. Lit le journal sans jamais l'afficher.
appels() {
  grep -v '^{"type":"api-request' "$J" 2>/dev/null | grep '"role":"assistant"' |
    grep -o '"type":"tool_use","id":"[^"]*","name":.*"caller"' | sed 's/^.*"name":"\([^"]*\)","input":/\1 /; s/,"caller"$//'
}

avant=0
tours=0
while :; do
  sleep 30

  m=$(du -sm "$S/.test-data" 2>/dev/null | cut -f1)
  [ "${m:-0}" -lt $((l * 1024)) ] || { echo "DONNÉES DE TEST: $m Mo (limite $l Go)"; exit; }

  tours=$((tours + 1))
  [ $((tours % 10)) -eq 0 ] || continue

  # Une commande de plan.md porte sa limite de temps (timeout -k) : elle finira forcément.
  encours=non
  pgrep -f '^g?timeout -k' >/dev/null 2>&1 && encours=oui

  if [ -f "$J" ]; then
    muet=$((($(date +%s) - $(stat -Lc %Y "$J" 2>/dev/null || stat -Lf %m "$J")) / 60))
  else
    muet=$SILENCE
  fi
  if [ "$muet" -ge "$SILENCE" ] && [ "$encours" = non ] && [ -z "$(modifies "$SILENCE" | head -1)" ]; then
    echo "SANS ACTIVITÉ depuis $muet min : journal muet, aucun fichier modifié, aucune commande en cours"
    exit
  fi

  liste=$(appels)
  fin=$(printf '%s\n' "$liste" | tail -n "$REPET")
  if [ "$(printf '%s\n' "$fin" | grep -c .)" -ge "$REPET" ] && [ "$(printf '%s\n' "$fin" | sort -u | wc -l)" -eq 1 ]; then
    echo "TOURNE EN ROND : $REPET fois de suite : $(printf '%s\n' "$fin" | tail -1 | cut -c1-100)"
    exit
  fi

  total=$(printf '%s\n' "$liste" | grep -c .)
  dernier=$(printf '%s\n' "$liste" | tail -1 | cut -d' ' -f1)
  echo "ACTIF : +$((total > avant ? total - avant : 0)) appels d'outils (dernier : ${dernier:-aucun}), journal muet depuis $muet min, $(modifies 5 | wc -l | tr -d ' ') fichiers modifiés en 5 min, commande limitée en cours : $encours"
  avant=$total
done
