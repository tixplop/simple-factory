#!/usr/bin/env bash
# Suite complète puis lint, tracés dans project/factory/full-test.log. À lancer depuis la racine du projet,
# en arrière-plan (Bash run_in_background) : la suite peut durer plusieurs minutes.
# Usage : suite.sh [--forcer]
# Saute la suite si full-test.log est déjà vert sur HEAD avec un arbre propre (sauf --forcer).
# Sortie : "SUITE: verte|rouge|déjà verte · durée: <s> s · BUDGET: ok|au palier (…)|dépassé (plus de <seuil> s)|non jugé (suite rouge) · cible: <s> s",
# puis la fin du log. Budget : ligne "- Budget suite: <n> s" de plan.md (300 s par défaut).
# Palier : une suite verte après un allègement (marque "Allègement de la suite: fait") mais encore au-delà du seuil
# devient le palier ("Palier de la suite: <n> s", en tête de plan.md) ; une suite verte plus rapide l'abaisse,
# une suite sous le seuil l'efface. Jusqu'à palier + 10 % : "au palier", pas de nouvel allègement.
# Code de sortie : celui de la suite ou du lint (124 = limite de temps atteinte), 2 = erreur d'usage.
D=$(cd "$(dirname "$0")" && pwd); . "$D/lib.sh"
exiger_produit
BUDGET=$(seuil_s) # s : budget du projet (Budget suite:, 300 s par défaut), plus une marge pour ne pas alléger à chaque évolution
CIBLE=$(cible_s)
L=$F/full-test.log

git -C "$S" rev-parse -q --verify HEAD >/dev/null || erreur "le dépôt $S n'a aucun commit"
h=$(git -C "$S" rev-parse --short HEAD)
arbre=propre; [ -z "$(git -C "$S" status --porcelain)" ] || arbre=modifié

verdict() { # durée, résultat
  p=$(palier_s); b=
  case "$2" in rouge*) b="non jugé (suite rouge : corrige d'abord, une suite qui échoue ou bloque n'est pas lente)" ;; esac
  if [ -n "${b:-}" ]; then :
  elif [ "$1" -le $BUDGET ]; then b=ok
  elif [ -n "$p" ] && [ "$1" -le $((p * 11 / 10)) ]; then b="au palier ($p s après le dernier allègement, + 10 %) : pas de nouvel allègement"
  else b="dépassé (plus de $BUDGET s)"; fi
  case "$2" in
    verte | déjà*)
      if [ "$1" -le $BUDGET ]; then [ -z "$p" ] || { sed -i.bak '/^Palier de la suite:/d' "$PLAN" && rm -f "$PLAN.bak"; }
      elif grep -q '^Allègement de la suite: fait' "$PLAN" || { [ -n "$p" ] && [ "$1" -lt "$p" ]; }; then
        awk -v l="Palier de la suite: $1 s ($(date +%F))" '/^Palier de la suite:/ {next} {print} NR == 1 {print l}' "$PLAN" >"$PLAN.tmp" && mv "$PLAN.tmp" "$PLAN"
      fi ;;
  esac
  echo "SUITE: $2 · durée: $1 s · BUDGET: $b · cible: $CIBLE s"
  case "$2" in rouge*) suivi message erreur "suite complète $2 sur $h ($1 s)" ;; *) suivi message info "suite complète $2 sur $h ($1 s)" ;; esac
  case "$b" in dépassé*) suivi message alerte "budget de la suite dépassé : $1 s (plus de $BUDGET s)" ;; esac
}

if [ "${1:-}" != --forcer ] && [ $arbre = propre ] && head -1 "$L" 2>/dev/null | grep -q "^commit: $h exit: 0 "; then
  verdict "$(head -1 "$L" | sed -n 's/.*durée: *\([0-9]*\).*/\1/p')" "déjà verte sur HEAD (rien relancé)"
  tail -5 "$L"; exit 0
fi

t=$(commande test); [ -n "$t" ] || erreur "pas de commande test dans $PLAN"
l=$(commande lint)
d=$(date +%s)
lancer "$(limiter "$t" 540)" 40 >"$L.tmp"; c=$?
s=$(($(date +%s) - d))
if [ $c = 0 ] && [ -n "$l" ]; then echo "--- lint" >>"$L.tmp"; lancer "$(limiter "$l" 120)" 20 >>"$L.tmp"; c=$?; fi
{ echo "commit: $h exit: $c durée: $s s arbre: $arbre données: $(donnees_mo) Mo"; cat "$L.tmp"; } >"$L"; rm -f "$L.tmp"

if [ $c = 0 ]; then verdict $s verte; elif [ $c = 124 ]; then verdict $s "rouge (limite de temps atteinte : tests bloqués)"; else verdict $s rouge; fi
[ $arbre = propre ] || echo "ATTENTION: arbre modifié : ce résultat ne vaut pas pour HEAD"
tail -30 "$L"
exit $c
