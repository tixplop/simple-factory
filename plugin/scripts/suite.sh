#!/usr/bin/env bash
# Suite complète puis lint, tracés dans project/factory/full-test.log. À lancer depuis la racine du projet,
# en arrière-plan (Bash run_in_background) : la suite peut durer plusieurs minutes.
# Usage : suite.sh [--forcer]
# Saute la suite si full-test.log est déjà vert sur HEAD avec un arbre propre (sauf --forcer).
# Sortie : "SUITE: verte|rouge|déjà verte · durée: <s> s · BUDGET: ok|dépassé (plus de <seuil> s) · cible: <s> s",
# puis la fin du log. Budget : ligne "- Budget suite: <n> s" de plan.md (300 s par défaut).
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
  b=ok; [ "$1" -le $BUDGET ] || b="dépassé (plus de $BUDGET s)"
  echo "SUITE: $2 · durée: $1 s · BUDGET: $b · cible: $CIBLE s"
  case "$2" in rouge*) suivi message erreur "suite complète $2 sur $h ($1 s)" ;; *) suivi message info "suite complète $2 sur $h ($1 s)" ;; esac
  [ "$b" = ok ] || suivi message alerte "budget de la suite dépassé : $1 s (plus de $BUDGET s)"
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
