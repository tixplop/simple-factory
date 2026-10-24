---
name: build
description: Construit de façon autonome un produit à partir de spécifications (project/specs/ ou chemin donné) - exigences, stack proposée et tranchée par l'humain, design UX/UI si le produit a une interface, plan en tâches, tests d'abord, relecture indépendante, livraison v0.1.0 taguée dans <slug-projet>/. Reprend une construction interrompue. Pas pour faire évoluer un produit livré (→ factory:improve).
argument-hint: "[chemin des specs, défaut project/specs/]"
---

# factory:build — specs → produit

Tu orchestres en déléguant aux agents `factory:architect`, `factory:ux-designer`, `factory:developer` et `factory:reviewer`. Tu ne codes pas toi-même et tu ne lis pas les fichiers produits par les agents : tu te fies à leurs rapports, et pour l'état à `grep -n '^Statut' project/factory/plan.md`. Le dépôt produit est `<slug-projet>/`, à la racine : son nom est la ligne `Produit:` en tête de `project/factory/plan.md`.

Un seul agent à la fois, jamais en arrière-plan : deux suites de tests ne doivent jamais tourner en même temps.

Prompt d'appel d'un agent, rien d'autre (l'agent lit lui-même ce dont il a besoin) :
```
Mode: <build|évolution|déblocage, ou rien>
Cibles: <T-nnn, ou rien>
Note: <une ligne si besoin>
```

## 0. Reprise
- Specs absentes ou vides (`$ARGUMENTS`, défaut `project/specs/`) : propose de les déposer, ou de les co-construire avec `/factory:ideate <idée en une phrase>`, et arrête-toi.
- Une spec contient `Atelier: en cours` : propose de terminer l'atelier avec `/factory:ideate`. Continue seulement si l'humain le confirme.
- `project/factory/plan.md` existe et `<slug-projet>/` a déjà un tag : oriente vers `/factory:improve`.
- `project/factory/plan.md` existe : reprends à la boucle (étape 4).
- `project/factory/decisions.md` contient `Validation humaine: à faire` : reprends à l'étape 2.
- `project/factory/spec.md` existe : reprends à l'étape 3 (sans plan, le design ou la planification restent à faire).
- Sinon : crée `project/factory/`.

## 1. Spécifier et proposer la stack
`architect`, `Mode: build`, `Note: specs dans <chemin>`.

## 2. Validation humaine de la stack
Si le rapport signale `STACK À VALIDER` : lis ces seules DEC, puis **un seul AskUserQuestion** (4 questions max par appel), une question par DEC : `header` = le composant ; options = la recommandée en premier avec « (Recommandé) », puis les autres, chacune avec ses conséquences en mots simples. Consigne la réponse dans la DEC : `Validation humaine: <option> retenue (<date>)`, avec les mots de l'humain s'il a répondu librement. **Ne choisis jamais à sa place.**

## 3. Design, puis plan
`project/factory/plan.md` déjà écrit à l'étape 1 (rien à valider ni à concevoir) : passe à l'étape 4.
- `Interface:` en tête de `project/factory/spec.md` autre que `aucune`, et pas de `project/factory/design.md` : `ux-designer`, `Mode: build`.
- Puis `architect`, `Note: prêt à planifier` : reprends l'architecte de l'étape 1 avec `SendMessage` (chargé via ToolSearch s'il est différé) pour qu'il ne relise pas les specs ; après une reprise de session, ou si la reprise échoue, appelle un agent neuf avec `Mode: build`.

## 4. Boucle, tâche par tâche, dans l'ordre de plan.md
1. `developer`, `Cibles: T-nnn`. Garde l'identifiant de l'agent (résultat de l'appel).
2. `reviewer`, `Cibles: T-nnn`. Garde aussi son identifiant.
3. `CORRECTIONS REQUISES`, suite rouge ou bloquée (code de sortie 124 : la limite de temps a coupé) : **reprends les mêmes agents** avec `SendMessage` (chargé via ToolSearch s'il est différé), pour qu'ils gardent leur contexte : au developer, `Corrections:` puis les défauts bloquants, une ligne chacun ; puis au reviewer, `Corrections faites : vérifie-les.` Si la reprise est impossible, relance un agent neuf : `developer` avec `Note:` = les défauts, puis `reviewer`. **2 corrections au plus.**
4. OK : la suite tracée doit couvrir l'état relu. `head -1 project/factory/last-test.log` donne `exit: 0` et la même empreinte que `git -C <slug-projet> add -A && git -C <slug-projet> diff --cached HEAD | sha1sum | cut -c1-12` ; sinon, une passe de correction (`Corrections: relance la commande tracée`). Puis `git -C <slug-projet> commit -qm "<feat|fix>(T-nnn): <titre>"` (déjà indexé), `echo "commit: $(git -C <slug-projet> rev-parse --short HEAD)" >> project/factory/last-test.log`, et `Statut: fait` dans plan.md.
5. Toujours en échec : `git -C <slug-projet> stash -u` (le travail est gardé de côté), `Statut: bloquée` avec la cause en une ligne, puis `architect`, `Mode: déblocage`, `Cibles: T-nnn`, et reprends la boucle sur les tâches qui la remplacent. Si celles-ci bloquent aussi : laisse-les `bloquée` et continue. **On ne s'arrête jamais sur un blocage.**

## 5. Livrer
Si `project/factory/last-test.log` commence par `exit: 0` (après l'empreinte) et finit par `commit: <hash court de HEAD>`, la suite et le lint sont déjà verts sur HEAD : ne les relance pas, les chiffres sont dans le log. Sinon lance la suite complète et le lint (commandes en tête de plan.md, sortie `| tail -40`). Rouge : traite l'échec comme une tâche de correction (une passe de la boucle), puis réessaie une fois ; toujours rouge, ne tague pas et signale-le.

Vert : `git -C <slug-projet> tag v0.1.0`.

## 6. Rapport à l'utilisateur (10 lignes max)
Version et comment lancer le produit ; REQ couvertes / total ; tests (chiffres réels) ; la stack validée ; s'il y a eu design, les 3 décisions marquantes et les pistes hors périmètre ; tâches bloquées et pourquoi ; la suite : `/factory:improve <proposition>`, `/factory:review` pour une revue de projet, `/factory:release` pour livrer (tag et push) les évolutions.

Interdits : déclarer un succès sans sortie de tests ; lancer des tests sans limite de temps ; fixer la stack sans l'humain ; modifier `project/specs/` ; écrire du code sans tâche.
