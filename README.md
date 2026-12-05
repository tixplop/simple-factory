# Simple Factory — plugin Claude Code

Des spécifications en entrée, un produit testé et versionné en sortie ; amélioré ensuite par de simples propositions. Ce fichier n'est lu par aucun agent.

## Installation
Depuis le marketplace (dans Claude Code) :
```
/plugin install factory --marketplace tixplop/simple-factory
```
Ou, sur une version plus ancienne de Claude Code :
```
/plugin marketplace add tixplop/simple-factory
/plugin install factory@simple-factory
```

En local, pour développer le plugin :
```bash
git clone git@github.com:tixplop/simple-factory.git
claude --plugin-dir ./simple-factory/plugin
```
Vérification : `claude plugin validate ./simple-factory`.

Prérequis pour les interfaces web, mobile et desktop : un serveur MCP nommé `playwright`, avec son navigateur installé (`claude mcp add playwright -- npx @playwright/mcp@latest`). Sans lui, l'atelier et le designer s'arrêtent et te donnent l'erreur.

## Utilisation
1. Poser la spec : `/factory:ideate <idée en une phrase>` (atelier interactif : tu tranches chaque choix, la spec s'écrit au fil de l'eau dans `project/specs/` ; si le produit ou l'évolution a une interface, tu approuves les maquettes, présentées sur des parcours d'exemple, et la direction visuelle ; un atelier interrompu se reprend sans argument). Ou déposer directement les spécifications dans `project/specs/`.
2. `/factory:build` : construction autonome, livraison `v0.1.0` taguée dans `<slug-projet>/`, à la racine (slug tiré du nom du projet). **Exceptions à l'autonomie : la stack**, proposée par l'architecte et tranchée par toi, **et les données de test au-delà de 3 Go**, qui demandent ton arbitrage. Si le produit a une interface (web, mobile, desktop, TUI, CLI), le designer UX/UI la conçoit avant le plan.
3. `/factory:improve <proposition>` : une phrase suffit ; plusieurs se séparent par `;`. Si l'interface change, le designer te soumet ses maquettes, sur des parcours d'exemple, et ses changements au design system : rien n'est planifié sans ton approbation. Chaque tâche est commitée en local ; rien n'est tagué ni poussé.

4. `/factory:review [dépôt entier | <tag> | <tag>..<ref>] [slug]` : revue de projet à la demande (qualité, stabilité, sécurité), rapport par sévérité dans `project/reviews/`. Sans argument : ce qui n'est pas encore livré, ou tout le dépôt si rien n'a changé depuis le dernier tag.

5. `/factory:release [patch | minor | major | vX.Y.Z] [local]` : livraison à la demande de ce que les `improve` ont accumulé. Vérifie que tout est commité et vert, tague (dernier tag + bump consigné par `improve`, ou celui donné) et pousse la branche et le tag (`local` : sans push).

Une construction interrompue se reprend en relançant la même commande.

## Fonctionnement
| Agent | Modèle · effort | Rôle |
|---|---|---|
| architect | opus · medium | specs ou proposition → REQ ; propose la stack ; découpe en tâches ; re-planifie une tâche bloquée |
| ux-designer | opus · high | produits avec interface : design system pour un nouveau produit à UI (tokens, composants, règles d'usage), parcours, vues et leurs états, textes, accessibilité ; ajoute des AC UX testables ; maquettes et design system rendus avec le MCP Playwright (web, mobile, desktop) ; reprend les maquettes approuvées dans l'atelier, et soumet les siennes à ton approbation en évolution |
| developer | sonnet · medium | une tâche : tests d'abord, puis code (design appliqué via les tokens), jusqu'au vert |
| reviewer | sonnet · medium, lecture seule | relit le diff à froid : tests réels, conformité, correction, sécurité |
| release-reviewer | opus · high, lecture seule sur le code | uniquement via `/factory:review`, hors construction : revue qualité, stabilité, sécurité du produit, rapport par sévérité avec évolutions recommandées dans `project/reviews/` |

L'orchestration (`build`, `improve`, `release`, `review`) tourne sur sonnet (champ `model` du skill) : elle enchaîne des scripts et des agents, sans concevoir. L'atelier `ideate` garde le modèle de ta session.

Conception : architect (spec, stack) → toi (stack) → ux-designer (si interface) → toi (maquettes, parcours d'exemple, design system : en évolution) → architect (plan). Une évolution qui ne change qu'un comportement, vers un écran déjà maquetté, est « légère » : pas de nouvelle maquette, tu approuves les parcours en texte.

Boucle, tâche par tâche : developer (qui passe lui-même les contrôles par script avant son test de tâche : `verifier-tache.sh --auto`) → contrôles par script (`verifier-tache.sh`) → reviewer → (2 corrections au plus, en reprenant les mêmes agents pour garder leur contexte ; compteur gardé dans `plan.md`) → commit (`commit-tache.sh`). Chaque passage du developer lance le test de tâche (tests rapides, limités aux parties touchées si le produit en a plusieurs et, s'ils dépassent 90 s, aux tests d'intégration liés à la tâche ; e2e concernés), tracé dans `project/factory/last-test.log` avec l'empreinte du diff : le reviewer ne le relance que si le code a changé depuis. Après un échec ou une correction, seuls les tests concernés repassent d'abord au vert, puis le test de tâche est relancé une fois ; jamais sans modification pour obtenir un vert : un test intermittent se corrige, ou bloque la tâche. La suite complète tourne une fois en fin de `build` et d'`improve`, et avant un `release` si elle n'est pas déjà verte sur HEAD (`project/factory/full-test.log`). Une régression qu'elle trouve est corrigée, ou le commit fautif est annulé. Au-delà de 5 min 30, une tâche d'allègement est ajoutée automatiquement, avec une cible de 4 min pour laisser de la marge aux évolutions suivantes : la limite de temps n'est jamais relevée. Une tâche qui échoue est re-planifiée une fois, puis laissée `bloquée` ; le reste continue. Livraison : suite complète et lint verts → tag `v0.1.0` à la fin du build ; ensuite, `improve` s'arrête aux commits locaux et c'est `/factory:release`, lancé à la main, qui tague et pousse. La revue de projet ne fait pas partie de la construction : elle se lance à la main avec `/factory:review`, typiquement avant un `release`.

Mémoire (`project/factory/`) : `spec.md` (REQ et critères d'acceptation), `plan.md` (commandes, tâches, `Bump à livrer:` tant qu'une évolution n'est pas livrée), `last-test.log` (dernier test de tâche, non versionné), `full-test.log` (dernière suite complète, avec son commit et sa durée, non versionné), `decisions.md` (stack et décisions structurantes), `design.md` (design UX/UI, si interface), `design-system.md` (tokens, composants et règles d'usage sur lesquels l'application s'appuie : nouveau produit à interface graphique ou TUI), `maquettes/` (pages HTML et captures PNG des maquettes et du design system, avec le MCP Playwright), `design-proposal.md` (dernière proposition de design soumise à ton approbation en évolution : parcours d'exemple, maquettes avant/après, changements du design system). Ces fichiers décrivent l'état actuel : les tâches faites ou bloquées partent dans `plan-archive.md` au début de chaque évolution, et le texte remplacé d'une REQ ou d'une vue dans `spec-archive.md` et `design-archive.md` ; les anciennes versions de maquettes dans `maquettes/archive/`. Les agents ne lisent pas les archives. L'historique, c'est aussi `git log` et les tags de `<slug-projet>/`.

Suivi (`project/factory/suivis/suivi.json`, schéma public [`schemas/suivi.schema.json`](schemas/suivi.schema.json), référencé par son URL dans `$schema`) : l'état de la commande en cours (`build`, `improve`, `release`, `review`, `ideate`), à lire par toi ou par un outil. Étapes avec leur statut (`à-faire`, `en-cours`, `fait`, `ignorée`, `bloquée`, `échec`), leur détail et leur progression (en tâches pour la boucle), progression globale pondérée, `en-attente` quand une question t'attend, tâches de `plan.md` avec leur statut, la phase de la tâche en cours (développement, correction, contrôles, relecture) qui donne sa progression, leurs corrections et relances, coût de la commande, de chaque étape et de chaque tâche (appels, tokens d'entrée, de cache écrits et lus, de sortie, prix estimé en dollars), dernier relevé de la surveillance, messages datés `info`, `alerte` et `erreur` avec leur source. Mis à jour à chaque étape par l'orchestrateur, et par les scripts eux-mêmes à chaque commit, correction, blocage, suite, livraison, alerte ou erreur. Une nouvelle commande range le suivi précédent dans `suivis/suivi-precedent.json` ; la même commande, interrompue puis relancée, reprend le sien.

Page de statut (`statut.html`, à la racine du projet, hors du dépôt de code) : à ouvrir dans un navigateur, directement depuis le disque ; elle relit le suivi toutes les 2 s et affiche la progression globale et par étape, les tâches (la tâche en cours avec sa phase, sa progression et ses corrections ; les autres, bloquées, à faire, faites), la question en attente, le dernier relevé de la surveillance, les coûts (estimé à ce jour, projection à la fin d'après la progression, tableau des tokens et du prix par étape et par tâche) et les messages filtrables par niveau, en thème clair ou sombre. `suivi.sh` la pose (et la remplace si le plugin l'a changée) à chaque écriture, et écrit à côté du JSON `suivis/suivi.js`, le même contenu lisible par la page sur `file://` où un navigateur interdit `fetch` ; servie en http, elle lit `suivi.json`. L'orchestrateur te donne son chemin au début de chaque commande.

Coûts : à chaque écriture, `suivi.sh` note la session Claude Code (`CLAUDE_CODE_SESSION_ID`) et lit, là où il s'était arrêté, l'usage de chaque appel API dans ses transcriptions et celles de ses sous-agents (`~/.claude/projects/…`, ou `$CLAUDE_CONFIG_DIR`). Un appel compte pour la commande, l'étape et la tâche en cours à son heure. Un appel ne compte que pour une étape, la plus récemment ouverte de celles en cours (le design, ouvert pendant la spécification, lui prend ses appels) : la somme des étapes est le coût de la commande. Le prix est une **estimation** aux tarifs publics de l'API (`plugin/scripts/prix.tsv`, date du relevé affichée, mode rapide et tarif au-delà d'un seuil de prompt compris) : avec un abonnement, rien n'est facturé à l'appel. Un modèle absent de `prix.tsv` est compté en tokens, pas en dollars : ajoute sa ligne à chaque nouveau modèle ou changement de tarif.

Carte du code (`<slug-projet>/CARTE.md`, versionnée avec le code) : une ligne par fichier ou dossier (rôle, points d'entrée) et une par fonctionnalité (REQ → fichiers), 150 lignes au plus. Les agents en reçoivent les lignes utiles avant de chercher dans le code, au lieu de refaire ce repérage à chaque tâche. Le développeur la met à jour dans le diff de sa tâche ; le relecteur le vérifie sur ce seul diff. Un produit plus ancien qui n'en a pas reçoit, à sa prochaine évolution, une tâche qui l'écrit.

Contexte en un appel (`contexte.sh`) : la mémoire de la factory grossit à chaque évolution (sur un produit de 90 REQ actives : `spec.md` 3 300 lignes, `design.md` 2 600, `design-system.md` 1 500). Au lieu de la parcourir à coups de Grep, chaque agent demande son contexte au script, qui le tire des identifiants que la factory écrit elle-même : `contexte.sh T-nnn` (developer, reviewer, architecte en déblocage) donne la tâche, les commandes, ses REQ, les DEC qu'elles citent, les vues et composants de sa ligne `Design:`, les règles d'usage, les tokens cités, les maquettes à lire (dernière version de chaque vue) et les lignes de `CARTE.md` qui la concernent ; `contexte.sh REQ-nnn …` (ux-designer en évolution), le même pour des REQ, avec les vues qui les citent ; un composant qui ne cite pas ces REQ n'y figure qu'en résumé. `contexte.sh --bref REQ-nnn …` (architecte en évolution) ne garde du design que l'en-tête des vues et le titre des composants. Une section de plus de 80 lignes ou 12 000 caractères est réduite à son début et aux passages qui citent les REQ visées, avec le numéro de ligne de chaque coupure ; au-delà de 25 000 caractères en tout, le design est encore réduit aux lignes qui citent ces REQ, pour que la sortie se lise en une fois (sur yaide, 3 à 5 REQ : 30 à 50 Ko au lieu de 100 à 150). Exact, sans LLM ni index à reconstruire : c'est un graphe de connaissance limité aux liens que la factory trace déjà, et la raison pour laquelle elle n'utilise pas d'outil de graphe généraliste sur le code.

## Scripts
Le mécanique est dans `plugin/scripts/` (bash, git, coreutils ; Node seulement pour le rendu des maquettes), pas dans la prose : les agents ne gardent que le jugement. Les skills les trouvent à `<dossier du skill>/../../scripts` et passent ce chemin aux agents par une ligne `Outils:` du prompt. Ils se lancent depuis la racine du projet et répondent en lignes courtes `CLÉ: valeur`.

| Script | Rôle |
|---|---|
| `contexte.sh` | contexte d'une tâche ou de REQ en une sortie : tâche, commandes, REQ, DEC, design cité (sections longues réduites, composants non concernés résumés, `--bref` pour planifier, budget de 25 000 caractères), tokens, maquettes, lignes de la carte |
| `etat.sh` | phase de reprise, produit, tag, arbre, suite, tâches non faites et leurs compteurs, prochaine tâche |
| `commande.sh` | une commande de `plan.md`, nettoyée ; `--zones` |
| `test-tache.sh` | test de tâche : choisit les zones d'après le diff, trace `last-test.log` avec l'empreinte, refuse de relancer un rouge sur un diff inchangé |
| `verifier-tache.sh` | avant la relecture (et `--auto` : par le developer, avant son test de tâche, sans le test tracé) : test tracé vert sur ce diff, un test nommé `REQnnn_ACk` par AC, carte du code à jour, données sous la limite |
| `commit-tache.sh`, `bloquer-tache.sh`, `compteur.sh` | commit et `Statut: fait` ; mise de côté d'une tâche bloquée (patch + stash) ; corrections, relances et allègement comptés dans `plan.md` |
| `suite.sh` | suite complète et lint, `full-test.log`, budget (`Budget suite:` de `plan.md`) ; ne relance rien si déjà verte sur HEAD |
| `archiver-plan.sh`, `numeros.sh`, `verifier-plan.sh`, `bump.sh` | archivage d'évolution ; prochains numéros, archives comprises ; format et couverture du plan ; bump à livrer |
| `version.sh` | version dans les manifestes (`package.json`, `Cargo.toml`, `pyproject.toml`, `pubspec.yaml`, verrous compris) : seule écriture de la version |
| `release.sh`, `perimetre-review.sh` | livraison (version, tag, push sans forcer) ; périmètre, version et slug d'une revue |
| `rendre-maquette.sh`, `contrastes.sh` | maquettes HTML → PNG avec Playwright, plusieurs pages en un appel (`+`), repli : MCP ; ratios de contraste WCAG |
| `surveillance.sh` | surveillance d'un agent (outil Monitor) ; relevés et alertes aussi dans le suivi |
| `suivi.sh`, `statut.html`, `prix.tsv` | seule écriture de `suivis/suivi.json` (étapes, tâches, progression, coûts, messages), sous verrou, et de la page de statut ; sans argument, un résumé |

Tests : `bash tests/run.sh [motif]` (faux projet dans un dossier temporaire).

## Dépôt
- `plugin/` : le plugin, seul dossier déployé (`source` du marketplace) : manifeste, `agents/`, `skills/`, `scripts/`.
- `schemas/` : schémas JSON publics des fichiers que produit la factory, un seul par format, pour les outils tiers ; non déployés. Chaque fichier produit les cite par leur URL (`$schema`), égale à leur `$id` : `https://raw.githubusercontent.com/tixplop/simple-factory/master/schemas/<nom>.schema.json`.
- `tests/` : tests des scripts ; non déployés.

## Version
Une seule source : le tag `vX.Y.Z` du dépôt produit. La version à livrer = dernier tag + `Bump à livrer:` (le plus fort des évolutions non livrées ; sans lui, déduit des commits). `version.sh aligner` l'écrit dans les manifestes à la fin du build (`0.1.0`) et de chaque `improve`, puis la suite complète tourne dessus ; `release.sh` vérifie que manifestes et tag concordent avant de taguer (sinon il aligne et demande la suite). Aucune tâche n'écrit de version : un script le refuse. Un produit dont les manifestes avaient pris de l'avance sur les tags repart de la plus grande des deux versions : rien ne recule (`pubspec.yaml` en 1.14.0 au tag v0.15.0 → v1.14.1 au prochain patch).

## Règles communes
- **Simplicité** : la solution la plus simple qui colle à la demande. La sur-ingénierie est un défaut relevé par le reviewer.
- **Français** : messages de la factory et textes des interfaces produites en français simple et direct, sauf si la spec impose une autre langue. En évolution, seuls les textes ajoutés ou modifiés changent.
- **Surveillance** : pendant `build`, `improve`, `review` et la correction d'une suite rouge dans `release`, l'état de l'agent en cours est relevé toutes les 5 min sur la page de statut (`plugin/scripts/surveillance.sh`, outil Monitor) ; l'orchestrateur n'est réveillé que par les alertes. Le script lit le journal de l'agent et les fichiers modifiés. Il alerte aussitôt si l'agent reste 15 min sans rien faire (journal muet, aucun fichier modifié, aucune commande limitée en cours) ou s'il répète 6 fois de suite le même appel. Les agents de construction ont un budget de tours (`maxTurns`), et install, test et lint ont une limite de temps. Un agent bloqué est relancé une fois, puis sa tâche passe `bloquée`, son travail gardé dans `project/factory/bloquees/T-nnn.patch` (architect, ux-designer ou release-reviewer : la factory s'arrête et te prévient). Le developer s'arrête de lui-même après 3 tentatives sans progrès.
- **Tests** : chaque AC se teste au niveau le plus bas qui le prouve ; le navigateur est réservé à ce qui l'exige. Chaque test est isolé (port, dossier, base), et la moitié des cœurs tourne à la fois. Budget de la suite complète : 5 min par défaut (allègement au-delà de 5 min 30, vers 4 min), réglable par projet avec la ligne `- Budget suite: <n> s` de `plan.md` (au plus 490 s ; allègement au-delà du budget + 10 %, vers 80 % du budget). Un allègement qui ne ramène pas la suite sous ce seuil fixe un palier (`Palier de la suite:` en tête de `plan.md`) : pas de nouvel allègement tant que la suite reste sous le palier + 10 %, car les passes suivantes gagnaient peu et l'écart venait surtout de la charge de la machine. Si le palier dure, relève le budget. Chaque tâche prévoit le niveau de test de chaque AC (ligne `Tests:`), et les AC d'un même parcours e2e se prouvent dans un seul test. Les agents ne sondent pas une commande longue : ils attendent sa notification.
- **Données de test** : les tests écrivent dans `<slug-projet>/.test-data/`, vidé à chaque lancement et ignoré par git. Limite : 3 Go (`Limite données de test:` dans `plan.md`). Au-delà, estimé à l'avance ou mesuré toutes les 30 s, l'agent est arrêté et tu choisis : réduire le jeu ou autoriser plus. Ton choix est noté dans `decisions.md`.

## Quand la complexifier
N'ajouter un élément que sur un signe observé :

| Signe observé | Piste |
|---|---|
| Le reviewer trouve souvent des tests trop complaisants | agent `qa-engineer` (tests écrits par un autre agent que le code) |
| Des choix de stack ou d'architecture regrettés | agent `decision-critic` (contre-expertise) |
| Les sorties de tests gonflent le contexte | `factory-fx run` (sorties condensées, log sur disque) |
| L'atelier manque de contradiction | experts séparés dans `/factory:ideate` (`idea-challenger`, `domain-expert`…) |
| Des bugs dont la cause est difficile à trouver | agent `diagnostician` |
| Le produit respecte le design mais déçoit à l'usage | revue visuelle du produit lancé par `ux-designer` (captures, parcours réels) avant la livraison |
| Les agents cherchent souvent qui appelle quoi dans le code, ou la carte ne suffit plus à situer le code (produit trop gros pour 150 lignes) | graphe du code (graphify, nephila…) servi aux agents par MCP, reconstruit à chaque commit |
| Construction trop lente sur de gros produits | vagues de tâches en parallèle (les tests d'une suite sont déjà isolés et simultanés, mais une seule suite tourne à la fois) |
| Produit trop gros pour un seul dépôt | mode suite |
| Envie que la factory trouve elle-même les améliorations | `/factory:audit` |
