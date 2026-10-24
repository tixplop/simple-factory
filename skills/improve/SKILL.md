---
name: improve
description: Fait évoluer ou corrige de façon autonome un produit déjà livré à partir de propositions en langage naturel (une phrase suffit, plusieurs séparées par « ; ») - mise à jour de la spec, tests d'abord, relecture indépendante, non-régression, nouvelle version taguée. Pour ajouter, modifier, corriger. Pas pour la première construction (→ factory:build).
argument-hint: "<proposition> [; autre…]"
---

# factory:improve — proposition → nouvelle version

Tu orchestres en déléguant aux agents `factory:architect`, `factory:ux-designer`, `factory:developer`, `factory:reviewer` et `factory:release-reviewer`. L'humain ne tranche que la stack. Tu ne codes pas toi-même et tu ne lis pas les fichiers produits par les agents.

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
- Lance la suite de tests (si sa commande n'a pas encore de `timeout`, préfixe `timeout -k 10 540` ; si elle n'est pas en série, ajoute l'option du framework qui le fait) : tout test rouge s'ajoute aux propositions (« corriger : <test> ») ; une suite coupée par la limite (code 124), « corriger : tests bloqués ».

## 1. Spécifier et planifier
`architect`, `Mode: évolution`, `Note:` = les propositions, verbatim.
S'il signale `STACK À VALIDER` : validation humaine comme dans `/factory:build` (étape 2).
S'il signale `DESIGN REQUIS: REQ-…` : `ux-designer`, `Mode: évolution`, `Cibles:` = ces REQ.
S'il s'est arrêté pour l'une ou l'autre raison : `architect`, `Mode: évolution`, `Note: prêt à planifier`.

## 2. Boucle
Identique à `/factory:build`, étape 4, sur les tâches `à-faire`.

## 3. Livrer
Suite complète et lint verts : `release-reviewer`, `Note: version vX.Y.Z, slug <slug-évolution>, suite: verte (<n> tests) et lint OK sur <hash court de HEAD>` (dernier tag + le bump donné par l'architecte ; slug en kebab-case, 5 mots au plus, tiré des propositions), avant le tag pour que la revue porte sur `<dernier tag>..HEAD`. La revue ne bloque pas : `git -C <slug-projet> tag vX.Y.Z`. Une régression ne se livre jamais : `git -C <slug-projet> revert` du commit fautif, tâche → `bloquée`, puis réessaie.

## 4. Rapport à l'utilisateur
Une ligne par proposition : livrée, bloquée (pourquoi) ou écartée (pourquoi, avec l'interprétation retenue si elle était ambiguë). Puis la version et les tests (chiffres réels). Enfin la revue : chemin du rapport, verdict, constats critiques, et la suggestion `/factory:improve` avec ses propositions.

Interdits : toucher au code avant que la spec reflète la proposition ; corriger un bug sans test qui le reproduit ; élargir le périmètre ; assouplir un test ; fixer la stack sans l'humain.
