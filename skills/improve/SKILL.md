---
name: improve
description: Fait évoluer ou corrige de façon autonome un produit déjà livré à partir de propositions en langage naturel (une phrase suffit, plusieurs séparées par « ; ») - mise à jour de la spec, tests d'abord, relecture indépendante, non-régression. Commite chaque tâche en local, sans taguer ni pousser : la livraison se fait à la demande avec factory:release. Pour ajouter, modifier, corriger. Pas pour la première construction (→ factory:build).
argument-hint: "<proposition> [; autre…]"
---

# factory:improve — proposition → évolution validée, prête à livrer

Tu orchestres en déléguant aux agents `factory:architect`, `factory:ux-designer`, `factory:developer` et `factory:reviewer`. L'humain ne tranche que la stack. Tu ne codes pas toi-même et tu ne lis pas les fichiers produits par les agents.

Un seul agent à la fois, jamais en arrière-plan : deux suites de tests ne doivent jamais tourner en même temps.

Prompt d'appel d'un agent, rien d'autre :
```
Mode: <évolution|déblocage, ou rien>
Cibles: <T-nnn, ou rien>
Note: <une ligne si besoin>
```

## 0. Pré-vérifications
- Le dépôt produit est `<slug-projet>/`, nommé par la ligne `Produit:` de `project/factory/plan.md`. Pas de plan, ou aucun tag dans ce dépôt : oriente vers `/factory:build`.
- `$ARGUMENTS` vide : s'il reste des tâches `à-faire` dans plan.md, reprends à la boucle ; sinon demande la proposition et arrête-toi.
- Si HEAD porte le dernier tag (`git -C <slug-projet> describe --tags --exact-match HEAD`) et que `git -C <slug-projet> status --porcelain` est vide, la suite était verte à la livraison : ne la relance pas. Sinon lance-la (si sa commande n'a pas encore de `timeout`, préfixe `timeout -k 10 540` ; si elle n'est pas en série, ajoute l'option du framework qui le fait) : tout test rouge s'ajoute aux propositions (« corriger : <test> ») ; une suite coupée par la limite (code 124), « corriger : tests bloqués ».

## 1. Spécifier et planifier
`architect`, `Mode: évolution`, `Note:` = les propositions, verbatim.
S'il signale `STACK À VALIDER` : validation humaine comme dans `/factory:build` (étape 2).
S'il signale `DESIGN REQUIS: REQ-…` : `ux-designer`, `Mode: évolution`, `Cibles:` = ces REQ.
S'il s'est arrêté pour l'une ou l'autre raison : reprends le même architecte avec `SendMessage`, `Note: prêt à planifier` (agent neuf avec `Mode: évolution` si la reprise échoue).
Consigne le bump qu'il donne sous la ligne `Produit:` de plan.md : `Bump à livrer: <patch|minor|major>`. Si la ligne existe déjà (évolutions non encore livrées), garde le plus fort des deux.

## 2. Boucle
Identique à `/factory:build`, étape 4, sur les tâches `à-faire`.

## 3. Valider
Suite complète et lint verts (même règle que `/factory:build`, étape 5 : pas de relance si le log les donne déjà verts sur HEAD). Une régression ne reste jamais sur la branche : `git -C <slug-projet> revert` du commit fautif, tâche → `bloquée`, puis réessaie. **Ne tague pas et ne pousse pas** : c'est le rôle de `/factory:release`, lancé par l'humain.

## 4. Rapport à l'utilisateur
Une ligne par proposition : faite (commitée), bloquée (pourquoi) ou écartée (pourquoi, avec l'interprétation retenue si elle était ambiguë). Puis la version qui sera livrée (dernier tag + `Bump à livrer:`) et les tests (chiffres réels). Enfin la suite : `/factory:review` pour une revue de projet, `/factory:release` pour taguer et pousser.

Interdits : toucher au code avant que la spec reflète la proposition ; corriger un bug sans test qui le reproduit ; élargir le périmètre ; assouplir un test ; fixer la stack sans l'humain ; taguer ou pousser.
