#!/usr/bin/env bash
# Compteurs de la boucle, gardés dans plan.md pour survivre à une reprise de session.
# Usage : compteur.sh T-nnn corrections|relances        → affiche la valeur
#         compteur.sh T-nnn corrections|relances +1     → l'incrémente et affiche la nouvelle valeur
#         compteur.sh allègement                         → fait | à-faire (passe d'allègement de cette construction ou évolution)
#         compteur.sh allègement fait
# Limites (code 1 quand elles sont dépassées après incrément) : 2 corrections, 1 relance.
D=$(cd "$(dirname "$0")" && pwd); . "$D/lib.sh"
exiger_produit
case "${1:-}" in
  allègement | allegement)
    if [ "${2:-}" = fait ]; then
      if ! grep -q '^Allègement de la suite: fait' "$PLAN"; then
        awk 'NR == 1 {print; print "Allègement de la suite: fait"; next} {print}' "$PLAN" >"$PLAN.tmp" && mv "$PLAN.tmp" "$PLAN"
      fi
      suivi message info "allègement de la suite lancé"
    fi
    grep -q '^Allègement de la suite: fait' "$PLAN" && echo fait || echo à-faire
    exit ;;
  T-*) ;;
  *) erreur "usage : compteur.sh T-nnn corrections|relances [+1] | allègement [fait]" ;;
esac
T=$1
[ -n "$(bloc_tache "$T")" ] || erreur "tâche $T absente de $PLAN"
case "${2:-}" in corrections) c=Corrections max=2 ;; relances) c=Relances max=1 ;; *) erreur "compteur inconnu : ${2:-}" ;; esac
v=$(champ_tache "$T" $c); v=${v:-0}
if [ "${3:-}" = +1 ]; then
  v=$((v + 1)); poser_champ "$T" $c $v
  [ "$2" = corrections ] && suivi tâche "$T" correction "correction $v/$max"
  echo "$v"
  if [ $v -gt $max ]; then echo "LIMITE DÉPASSÉE: $T, $v ${2} (max $max)"; suivi message alerte "$T : limite de $2 dépassée ($v, max $max)"; exit 1; fi
  suivi message info "$T : ${2%s} $v/$max"
else echo "$v"; fi
