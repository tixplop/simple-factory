---
name: release
description: Livre à la demande un produit de la factory - vérifie que tout est commité et que la suite et le lint sont verts, tague la nouvelle version (dernier tag + bump consigné par factory:improve) et pousse la branche et le tag vers le dépôt distant. Lancé explicitement par l'humain, typiquement après un ou plusieurs factory:improve. Ne modifie pas le code.
argument-hint: "[patch | minor | major | vX.Y.Z] [local]"
---

# factory:release — évolutions validées → version taguée et poussée

Tu livres ce que `/factory:improve` a commité depuis le dernier tag. Tu ne modifies pas le code toi-même ; tu n'appelles d'agents (`factory:developer`, `factory:reviewer`) que pour corriger une suite rouge, sous la surveillance décrite dans `../build/SKILL.md`, section `## Surveillance` (chemin depuis le dossier de ce skill).

**Langue** : tout ce que tu écris à l'humain est en français, en phrases courtes et mots courants, sans jargon.

## 0. Pré-vérifications
- Pas de `project/factory/plan.md`, ou pas de ligne `Produit:` en tête : oriente vers `/factory:build` et arrête-toi. Le dépôt produit est `<slug-projet>/`, nommé par cette ligne.
- Aucun tag dans ce dépôt : la première version se livre avec `/factory:build` ; arrête-toi.
- `git -C <slug-projet> status --porcelain` non vide : liste les fichiers, dis qu'une évolution semble en cours (`/factory:improve` sans argument la reprend) et arrête-toi. Ne commite rien toi-même.
- Dernier tag (`git -C <slug-projet> describe --tags --abbrev=0`) sur HEAD : rien à livrer ; si la branche n'est pas encore sur le distant, propose seulement de la pousser (étape 3, sans nouveau tag).
- Des tâches `à-faire` dans plan.md (`grep -n '^Statut' project/factory/plan.md`) : préviens qu'elles ne seront pas livrées, et continue.

## 1. Vérifier
Même règle que `/factory:build`, étape 5 : si `project/factory/last-test.log` commence par `exit: 0` (après l'empreinte) et finit par `commit: <hash court de HEAD>`, la suite et le lint sont déjà verts sur HEAD. Sinon lance la suite complète et le lint (commandes en tête de plan.md, sortie `| tail -40`, appel Bash avec son timeout maximal). Rouge : `developer`, `Note: corriger : <tests en échec>`, puis `reviewer` et commit comme dans la boucle de `/factory:build` (étape 4) ; toujours rouge, **ne tague pas** et signale-le.

## 2. Version
- Dans `$ARGUMENTS` : `vX.Y.Z` explicite (doit être plus grand que le dernier tag), ou `patch` / `minor` / `major`.
- Sinon la ligne `Bump à livrer:` de plan.md. Absente : `minor` si un commit depuis le dernier tag commence par `feat`, sinon `patch` (`git -C <slug-projet> log --format=%s <dernier tag>..HEAD`).
- Nouvelle version = dernier tag + ce bump (SemVer : major remet minor et patch à 0, minor remet patch à 0).

Puis `git -C <slug-projet> tag vX.Y.Z`, et retire la ligne `Bump à livrer:` de plan.md.

## 3. Pousser
Sauf si `$ARGUMENTS` contient `local` :
- `git -C <slug-projet> remote` vide : dis que la version reste locale, et comment ajouter un distant (`git -C <slug-projet> remote add origin <url>`).
- Sinon, sur le distant de la branche courante (`origin` par défaut) : `git -C <slug-projet> push <distant> HEAD` puis `git -C <slug-projet> push <distant> vX.Y.Z`. Échec (droits, branche divergente…) : montre l'erreur, laisse le tag local en place, ne force jamais.

## 4. Rapport à l'utilisateur (6 lignes max)
Version livrée et tag précédent ; commits livrés (nombre, et leurs sujets s'il y en a 10 au plus) ; tests (chiffres réels) ; poussé vers `<distant>/<branche>` ou resté local (pourquoi) ; tâches non livrées s'il y en a.

Interdits : taguer avec une suite rouge ; commiter du travail non relu ; `push --force` ; déplacer ou supprimer un tag existant.
