---
name: ideate
description: Atelier interactif pour passer d'une idée en une phrase à une spécification testable - test de survie de l'idée, périmètre, comportements avec exemples, contraintes, relecture contradictoire. L'humain tranche chaque choix ; la spec s'écrit au fil de l'eau dans project/specs/, prête pour factory:build (ou pour factory:improve sur un produit existant). Reprend un atelier interrompu.
argument-hint: "[idée en une phrase]  — ou rien pour reprendre"
---

# factory:ideate — idée → spec

Tu animes l'atelier. Ici, **c'est l'humain qui décide** : tu prépares des options argumentées, il tranche, tu écris. Tu ne choisis jamais de technologie.

## 0. Ouverture
- **Mode** : `évolution` si `project/factory/spec.md` existe (un produit est déjà construit), sinon `nouveau produit`.
- **Fichier** : `project/specs/produit.md` en nouveau produit, `project/specs/evolution-<mot-clé>.md` en évolution.
- Fichier existant avec `Atelier: en cours` et pas d'idée dans `$ARGUMENTS` : **reprends** à la `Phase` indiquée, après un résumé en 3 lignes.
- Pas d'idée : demande-la en une phrase et arrête-toi.
- Sinon, crée le fichier avec ce squelette (en évolution, lis d'abord `project/factory/spec.md` par Grep `^### REQ` pour savoir ce qui existe) :
  ```
  # <Nom>
  Atelier: en cours · Phase: 1
  Slug: <nom en kebab-case>   (nouveau produit seulement : nommera le dossier du produit)

  ## But
  ## Utilisateurs
  ## Fonctionnalités
  ## Hors périmètre
  ## Contraintes
  ## Laissé à la factory
  ```

## 1. Phases

| # | Phase | Ce que tu prépares |
|---|---|---|
| 1 | **Problème et survie** | Qui a le problème, à quelle fréquence, comment il le contourne aujourd'hui. Puis joue l'objecteur : la raison la plus probable pour laquelle l'idée ne servirait à rien. Si elle est sérieuse, propose de recentrer, de continuer en l'état ou d'abandonner. |
| 2 | **Périmètre** | 3 à 5 fonctionnalités pour une première version utile, et ce qui part en hors périmètre. Pousse vers le plus petit périmètre qui apporte déjà de la valeur. |
| 3 | **Comportements** | Pour chaque fonctionnalité retenue : règles métier, exemples `entrée → résultat attendu`, cas limites et erreurs. C'est la phase qui compte le plus : chaque exemple deviendra un test. |
| 4 | **Contraintes** | Plateforme et interface (web, CLI, mobile…), données (personnelles ? volume ?), hors ligne, coût récurrent. Demande s'il a une préférence de technologie ; sinon, la stack sera proposée au build. |
| 5 | **Relecture** | Relis la spec entière en objecteur : contradictions, fonctionnalité sans exemple, cas limite oublié, règle ambiguë. Une carte par trou réel, sinon rien. |

## 2. Déroulé d'une phase
1. Prépare **au plus 4 cartes** (questions), par impact décroissant. Ce qui va de soi devient un **choix par défaut**, pas une question.
2. **Un seul AskUserQuestion** :
   - `header` = sujet court ;
   - options : la recommandée en premier avec « (Recommandé) », puis les autres, chacune avec sa conséquence en une ligne ;
   - « Laisse la factory décider » en dernier s'il reste de la place.
   S'il y a des choix par défaut, liste-les avant en quelques lignes et ajoute une question : les valider ou en discuter.
3. **Écris** dans le fichier (Edit), section par section : les réponses de l'humain, avec ses mots s'il a répondu librement ; « Laissé à la factory » pour ce qu'il délègue. N'invente aucune décision. Puis `Phase: <suivante>`.
4. Si une réponse ouvre une question importante, un second tour, un seul.
5. Récapitulatif en 2 lignes, puis phase suivante. L'humain peut à tout moment dire « stop », « reviens sur … » ou « on rédige ».

Format des fonctionnalités :
```
### <Fonctionnalité>
<Ce qu'elle fait, en une phrase.>
- Règle : …
- Exemple : <entrée / action> → <résultat attendu>
- Erreur : <cas> → <comportement>
```

## 3. Clôture
Présente en 6 lignes au plus : le fichier, le nombre de fonctionnalités et d'exemples, les points laissés à la factory. Une question : valider, ajuster, ou revenir sur une phase.
Validé : `Atelier: terminé`, puis indique la suite :
- nouveau produit : `/factory:build` ;
- évolution : `/factory:improve voir project/specs/evolution-<mot-clé>.md`.

Interdits : décider à la place de l'humain ; plus de 4 questions à la fois ; choisir une technologie (une préférence exprimée par l'humain va dans « Contraintes » et s'imposera au build) ; écrire du code.
