---
name: build
description: Construit de façon autonome un produit à partir de spécifications (project/specs/ ou chemin donné) - exigences, stack proposée et tranchée par l'humain, design UX/UI si le produit a une interface, plan en tâches, tests d'abord, relecture indépendante, livraison v0.1.0 taguée dans <slug-projet>/. Reprend une construction interrompue. Pas pour faire évoluer un produit livré (→ factory:improve).
argument-hint: "[chemin des specs, défaut project/specs/]"
---

# factory:build — specs → produit

Tu orchestres en déléguant aux agents `factory:architect`, `factory:ux-designer`, `factory:developer` et `factory:reviewer`. Tu ne codes pas toi-même et tu ne lis pas les fichiers produits par les agents : tu te fies à leurs rapports, et pour l'état à `grep -n '^Statut' project/factory/plan.md`. Le dépôt produit est `<slug-projet>/`, à la racine : son nom est la ligne `Produit:` en tête de `project/factory/plan.md`.

Un seul agent à la fois : attends la fin de l'un avant de lancer le suivant, car deux suites de tests ne doivent jamais tourner en même temps.

**Langue** : tout ce que tu écris à l'humain (questions, options, rapports) est en français, en phrases courtes et mots courants, sans jargon.

## Surveillance
Tu n'attends jamais un agent sans le contrôler : un agent qui tourne a toujours sa surveillance, et tu reçois son état toutes les 5 min. Juste après chaque lancement ou reprise d'un agent, arrête la surveillance précédente (TaskStop) et démarre celle-ci avec l'outil Monitor (chargé via ToolSearch s'il est différé), `timeout_ms: 1800000` :
```
bash <dossier du skill build>/surveillance.sh <slug-projet> <output_file>
```
`<output_file>` : le chemin donné par le résultat de l'appel de l'agent (une reprise garde le même). Tant qu'il n'y a pas de plan, donc pas de slug : `project/factory` à la place de `<slug-projet>`. Ne lis jamais ce fichier toi-même : il est énorme, le script n'en sort que l'essentiel. Monitor indisponible : lance la même commande avec Bash en arrière-plan (`run_in_background`) ; tu ne recevras que les alertes.

Chaque ligne reçue est un contrôle :
- `ACTIF` : l'agent avance. Dis à l'humain où il en est en une ligne courte (agent, tâche, ce qui bouge), sans rien lancer d'autre. Un journal muet pendant plusieurs minutes avec une commande limitée en cours est normal : c'est une suite de tests.
- `SANS ACTIVITÉ`, `TOURNE EN ROND` : voir « Agent bloqué ». `DONNÉES DE TEST` : voir « Données de test ». La surveillance s'est arrêtée d'elle-même.
- Monitor expiré (30 min) et agent encore en cours : relance-la.

Arrête-la (TaskStop) avant toute question à l'humain et dès que l'agent a fini, puis relance-la avec l'agent suivant. Une notification « waiting on its own background work » ne veut pas dire qu'il a fini : garde la surveillance et attends son rapport.

**Agent bloqué** : alerte `SANS ACTIVITÉ` ou `TOURNE EN ROND` (arrête l'agent avec TaskStop), ou rapport marqué partiel (budget de tours épuisé). Relance une fois un agent neuf, avec `Note: reprise après blocage`. Second blocage : pour le `developer` ou le `reviewer`, passe à l'étape 4.5 ; pour l'`architect` ou l'`ux-designer`, arrête-toi et dis à l'humain ce qui bloque.

**Playwright indisponible** : rapport de l'`ux-designer` qui commence par `BLOQUÉ: Playwright indisponible`. Ne le relance pas : arrête-toi et donne à l'humain le message d'erreur. Il installe le navigateur ou active le MCP, puis relance la commande.

**Données de test** : alerte `DONNÉES DE TEST` (arrête l'agent avec TaskStop, puis `rm -rf <slug-projet>/.test-data`), ou `DONNÉES À ARBITRER` signalé par le `developer`. C'est la seule autre pause de la construction : AskUserQuestion qui précise quel jeu de données, sa taille, la limite et pourquoi elle est atteinte. Options : « Réduire le jeu de données (Recommandé) » ou « Autoriser <n> Go », chacune avec sa conséquence (place disque, durée, ce que le test ne prouvera plus). Ajoute à `project/factory/decisions.md` une `DEC-nnn — Données de test : <jeu>` avec `Validation humaine: <option> retenue (<date>)`. Si plus de place est autorisée, mets à jour `Limite données de test:` dans plan.md. Puis relance le `developer`, `Cibles: T-nnn`, `Note: données de test : <décision>`. **Ne dépasse jamais la limite sans cet accord.**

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

## 2. Validation humaine de la stack et des données de test
Si le rapport signale `STACK À VALIDER` ou `DONNÉES À ARBITRER` : lis ces seules DEC, puis **un seul AskUserQuestion** (4 questions max par appel), une question par DEC : `header` = le composant ; options = la recommandée en premier avec « (Recommandé) », puis les autres, chacune avec ses conséquences en mots simples. Consigne la réponse dans la DEC : `Validation humaine: <option> retenue (<date>)`, avec les mots de l'humain s'il a répondu librement. **Ne choisis jamais à sa place.**

## 3. Design, puis plan
`project/factory/plan.md` déjà écrit à l'étape 1 (rien à valider ni à concevoir) : passe à l'étape 4.
- `Interface:` en tête de `project/factory/spec.md` autre que `aucune`, et pas de `project/factory/design.md` : `ux-designer`, `Mode: build`.
- Puis `architect`, `Note: prêt à planifier` : reprends l'architecte de l'étape 1 avec `SendMessage` (chargé via ToolSearch s'il est différé) pour qu'il ne relise pas les specs ; après une reprise de session, ou si la reprise échoue, appelle un agent neuf avec `Mode: build`.

## 4. Boucle, tâche par tâche, dans l'ordre de plan.md
1. `developer`, `Cibles: T-nnn`. Garde l'identifiant de l'agent (résultat de l'appel). Rapport qui commence par `BLOQUÉ:` : passe directement au point 5.
2. `reviewer`, `Cibles: T-nnn`. Garde aussi son identifiant.
3. `CORRECTIONS REQUISES`, test de tâche rouge ou bloqué (code de sortie 124 : la limite de temps a coupé) : **reprends les mêmes agents** avec `SendMessage` (chargé via ToolSearch s'il est différé), pour qu'ils gardent leur contexte : au developer, `Corrections:` puis les défauts bloquants, une ligne chacun ; puis au reviewer, `Corrections faites : vérifie-les.` Si la reprise est impossible, relance un agent neuf : `developer` avec `Note:` = les défauts, puis `reviewer`. **2 corrections au plus.**
4. OK : le test de tâche tracé doit couvrir l'état relu. `head -1 project/factory/last-test.log` donne `exit: 0` et la même empreinte que `git -C <slug-projet> add -A && git -C <slug-projet> diff --cached HEAD | sha1sum | cut -c1-12` ; sinon, une passe de correction (`Corrections: relance la commande tracée`). Puis `git -C <slug-projet> commit -qm "<feat|fix>(T-nnn): <titre>"` (déjà indexé) et `Statut: fait` dans plan.md.
5. Toujours en échec : `git -C <slug-projet> stash -u` (le travail est gardé de côté), `Statut: bloquée` avec la cause en une ligne, puis `architect`, `Mode: déblocage`, `Cibles: T-nnn`, et reprends la boucle sur les tâches qui la remplacent. Si celles-ci bloquent aussi : laisse-les `bloquée` et continue. **On ne s'arrête jamais sur un blocage.**

## 5. Suite complète, puis livrer
Les tâches n'ont passé que leur test de tâche : la suite complète tourne ici. Si la première ligne de `project/factory/full-test.log` commence par `commit: <hash court de HEAD> exit: 0`, la suite et le lint sont déjà verts sur HEAD : ne les relance pas, les chiffres sont dans le log. Sinon, depuis la racine, avec Bash `run_in_background: true` (attends sa notification, sans sonder ; `<test>` et `<lint>` : commandes de plan.md) :
```
L=project/factory/full-test.log; d=$(date +%s); (cd <slug-projet> && set -o pipefail && { <test>; } 2>&1 | tail -40) > $L.tmp; c=$?; s=$(($(date +%s)-d)); if [ $c = 0 ]; then (cd <slug-projet> && set -o pipefail && { <lint>; } 2>&1 | tail -20) >> $L.tmp; c=$?; fi; { echo "commit: $(git -C <slug-projet> rev-parse --short HEAD) exit: $c durée: $s s"; cat $L.tmp; } > $L; rm $L.tmp; head -1 $L; tail -30 $L
```
Rouge : traite l'échec comme une tâche de correction (une passe de la boucle, `developer`, `Note: corriger : <tests en échec>`), puis réessaie une fois ; toujours rouge, ne tague pas et signale-le.

**Budget** : vert avec `durée:` au-delà de 330 s (budget de 300 s, plus une marge pour ne pas alléger à chaque évolution), une fois par construction ou par évolution : `architect`, `Mode: évolution`, `Note: alléger la suite : <durée> s`, puis la boucle (étape 4) sur sa tâche, puis de nouveau la suite complète. Toujours au-delà de 330 s : continue et signale-le dans le rapport.

Vert : `git -C <slug-projet> tag v0.1.0`.

## 6. Rapport à l'utilisateur (10 lignes max)
Version et comment lancer le produit ; REQ couvertes / total ; tests (chiffres réels) ; la stack validée ; s'il y a eu design, les 3 décisions marquantes et les pistes hors périmètre ; tâches bloquées et pourquoi ; agents arrêtés par la surveillance et limite de données autorisée, s'il y en a ; la suite : `/factory:improve <proposition>`, `/factory:review` pour une revue de projet, `/factory:release` pour livrer (tag et push) les évolutions.

Interdits : déclarer un succès sans sortie de tests ; lancer des tests sans limite de temps ; relever la limite de la suite ou la découper pour tenir le budget ; fixer la stack sans l'humain ; dépasser la limite de données de test sans son accord ; modifier `project/specs/` ; écrire du code sans tâche.
