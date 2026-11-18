---
name: improve
description: Fait évoluer ou corrige de façon autonome un produit déjà livré à partir de propositions en langage naturel (une phrase suffit, plusieurs séparées par « ; ») - mise à jour de la spec, maquettes et parcours d'exemple soumis à approbation si l'interface change, tests d'abord, relecture indépendante, non-régression. Commite chaque tâche en local, sans taguer ni pousser : la livraison se fait à la demande avec factory:release. Pour ajouter, modifier, corriger. Pas pour la première construction (→ factory:build).
argument-hint: "<proposition> [; autre…]"
---

# factory:improve — proposition → évolution validée, prête à livrer

Tu orchestres en déléguant aux agents `factory:architect`, `factory:ux-designer`, `factory:developer` et `factory:reviewer`. L'humain tranche la stack et approuve le design. Tu ne codes pas toi-même et tu ne lis pas les fichiers produits par les agents, sauf `project/factory/design-proposal.md`, pour le lui montrer.

Un seul agent à la fois : attends la fin de l'un avant de lancer le suivant, car deux suites de tests ne doivent jamais tourner en même temps.

**Langue** : tout ce que tu écris à l'humain (questions, options, rapports) est en français, en phrases courtes et mots courants, sans jargon.

**Simplicité** : fais ce que la proposition demande, de la façon la plus simple, et rien d'autre.

**Surveillance** : lis la section `## Surveillance` de `../build/SKILL.md` (depuis le dossier de ce skill) et applique-la à tous les agents (agent bloqué, données de test).

Prompt d'appel d'un agent, rien d'autre :
```
Mode: <évolution|déblocage, ou rien>
Cibles: <T-nnn, ou rien>
Note: <une ligne si besoin>
```

## 0. Pré-vérifications
- Le dépôt produit est `<slug-projet>/`, nommé par la ligne `Produit:` de `project/factory/plan.md`. Pas de plan, ou aucun tag dans ce dépôt : oriente vers `/factory:build`.
- `project/factory/design-proposal.md` contient `Validation humaine: à faire` : reprends à l'étape 1 bis, puis appelle un `architect` neuf, `Mode: évolution`, `Note: prêt à planifier, REQ-…` (ligne `REQ:` de la proposition).
- `$ARGUMENTS` vide : s'il reste des tâches `à-faire` dans plan.md, reprends à la boucle ; sinon demande la proposition et arrête-toi.
- `git -C <slug-projet> status --porcelain` vide : ne lance aucun test, chaque commit a passé son test de tâche et la suite complète tournera à l'étape 3. Sinon lance `test rapide` (`test` s'il n'existe pas ; si la commande n'a pas de `timeout`, préfixe `timeout -k 10 540`), avec Bash `run_in_background: true`, et attends sa notification, sans sonder : tout test rouge s'ajoute aux propositions (« corriger : <test> ») ; une commande coupée par la limite (code 124), « corriger : tests bloqués ».

## 1. Spécifier et planifier
`architect`, `Mode: évolution`, `Note:` = les propositions, verbatim.
S'il signale `STACK À VALIDER` ou `DONNÉES À ARBITRER` : validation humaine comme dans `/factory:build` (étape 2).
S'il signale `DESIGN REQUIS: REQ-…` : `ux-designer`, `Mode: évolution`, `Cibles:` = ces REQ. Garde son identifiant, puis validation du design (étape 1 bis).
S'il s'est arrêté pour l'une de ces raisons, une fois la stack et les données validées et le design approuvé : reprends le même architecte avec `SendMessage`, `Note: prêt à planifier` (agent neuf avec `Mode: évolution` si la reprise échoue).
Consigne le bump qu'il donne sous la ligne `Produit:` de plan.md : `Bump à livrer: <patch|minor|major>`. Si la ligne existe déjà (évolutions non encore livrées), garde le plus fort des deux.

## 1 bis. Approbation du design
Le designer a signalé `DESIGN À VALIDER` : aucune interface, maquette ou modification du design system n'est planifiée sans l'accord de l'humain. Lis `project/factory/design-proposal.md`, puis AskUserQuestion (4 questions max par appel ; plusieurs appels s'il y en a plus) :
- une question par parcours d'exemple : le texte de la question rappelle la situation et les REQ ; options : « Approuver (Recommandé) », avec un `preview` qui montre les étapes du parcours, `Ce qui change:` et les `Après:` des vues qu'il traverse (et `Avant:` pour une vue modifiée), puis « Ajuster » (l'humain précise dans les notes ou en réponse libre) ;
- s'il y a des changements au design system : une question, même forme, `preview` = la section `## Design system` ;
- s'il y a des écarts aux maquettes approuvées dans l'atelier, ils figurent dans le texte de la question concernée.

Avant ces questions, donne à l'humain la liste des fichiers rendus (HTML et PNG) à ouvrir : il approuve ce qu'il a vu, et un `preview` ne montre pas d'image. Proposition avec `Évolution légère: oui` : aucune page n'a été rendue ; dis-le, cite les maquettes existantes données dans les `Après:`, et pose les mêmes questions.

Tout approuvé : `Validation humaine: approuvée (<date>)` dans la proposition. Un ajustement : reprends le même designer avec `SendMessage` (si la reprise échoue : agent neuf, `Mode: évolution`, `Cibles:` = les REQ, `Note: Retours design: …`), `Retours design:` puis les mots de l'humain, une ligne par retour ; puis soumets de nouveau la proposition, jusqu'à l'approbation. **Ne valide jamais à sa place.**

## 2. Boucle
Identique à `/factory:build`, étape 4, sur les tâches `à-faire`.

## 3. Valider
Suite complète et lint verts, une seule fois pour toute l'évolution : même commande, même règle de relance et même **budget** que `/factory:build`, étape 5. Une régression ne reste jamais sur la branche. Rouge : `developer`, `Note: régression : <tests en échec> ; corrige la cause racine, ou donne le commit fautif (Commit fautif: <hash>) si tu n'y arrives pas`, puis `reviewer` et commit comme dans la boucle, et relance la suite une fois. Toujours rouge, ou rapport `BLOQUÉ:` : `git -C <slug-projet> stash -u` s'il reste du travail non commité, `git -C <slug-projet> revert` du commit fautif, sa tâche → `bloquée`, puis relance la suite une fois. Pas de commit fautif identifié, ou toujours rouge : signale-le à l'humain, sans rien annuler de plus. **Ne tague pas et ne pousse pas** : c'est le rôle de `/factory:release`, lancé par l'humain.

## 4. Rapport à l'utilisateur
Une ligne par proposition : faite (commitée), bloquée (pourquoi) ou écartée (pourquoi, avec l'interprétation retenue si elle était ambiguë). Agents arrêtés par la surveillance et limite de données autorisée, s'il y en a. Puis la version qui sera livrée (dernier tag (`git -C <slug-projet> describe --tags --abbrev=0`) + `Bump à livrer:`), les tests (chiffres réels) et la durée de la suite complète. Enfin la suite : `/factory:review` pour une revue de projet, `/factory:release` pour taguer et pousser.

Interdits : toucher au code avant que la spec reflète la proposition ; planifier une interface, une maquette ou un changement du design system que l'humain n'a pas approuvés ; corriger un bug sans test qui le reproduit ; élargir le périmètre ; assouplir un test ; fixer la stack sans l'humain ; dépasser la limite de données de test sans son accord ; taguer ou pousser.
