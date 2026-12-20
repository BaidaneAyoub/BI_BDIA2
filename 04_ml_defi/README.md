# Membre 4 · Prévoir une note de 1 ou 2 à la livraison

Les [trois modèles sauvegardés](models/README.md) sont l’arbre de décision,
ExtraTrees et XGBoost. Le notebook conserve les expériences de recherche.
Le script de publication charge par défaut l’arbre de décision.

## Reproduire les résultats

Depuis la racine du projet, utiliser une base PostgreSQL chargée selon le
[README principal](../README.md) et validée par les huit contrôles de M2.
Les requêtes lisent les schémas `dw`, `staging` et `src`. Le script de publication
a également besoin des droits de remplacement sur `dw.score_mecontentement`.

Avec Python 3.12 et uv, dans un nouvel environnement ou après activation de celui du projet :

```bash
# Seulement si .venv n'existe pas
uv venv --python 3.12 .venv
source .venv/bin/activate
uv pip install -r 04_ml_defi/requirements.txt
python -m unittest discover -s 04_ml_defi
```

Définir `DATABASE_URL` dans l'environnement ou dans le fichier local `.env` à la racine.
Exemple avec authentification locale PostgreSQL : `DATABASE_URL=postgresql+psycopg2:///olist_bi`.
Une variable déjà exportée est prioritaire. Ne jamais versionner les identifiants.

```bash
jupyter nbconvert --execute --to notebook --inplace --ExecutePreprocessor.timeout=600 04_ml_defi/olist_prediction_mecontentement.ipynb
# Remplace tout le contenu de la table de scores dans une transaction.
python 04_ml_defi/write_scores_to_dw.py
# Utiliser les mêmes paramètres de connexion PostgreSQL pour psql.
psql -X -v ON_ERROR_STOP=1 -d olist_bi -f 04_ml_defi/tests_m4.sql
```

Le notebook est en lecture seule pour la base. Le script de publication
charge un modèle sauvegardé sans réentraînement. Pour tester la lecture
sans remplacer les scores, ajouter `--check`. Voir les [options](models/README.md).
Exécution de référence avec pandas 3.1.2 et scikit-learn 1.10.0. Les volumes du
test SQL correspondent à l'instantané Kaggle utilisé par M2.

## Population et calendrier

- [Extraction](extract_ml_data.sql) depuis le DW au grain commande livrée.
  Une note absente reste inconnue. Les 10 variables de référence sont listées dans `BASE`.
  Les variantes utilisent 39 variables au total.
- Les heures de livraison et de réponse servent à simuler la disponibilité des avis.
  On écarte 8 livraisons non datées et 4 768 commandes ayant déjà reçu au moins
  un avis valide au moment de la livraison. La cible retenue est le dernier avis choisi par M2.
- Apprentissage avant mai 2018, validation en mai et juin, test à partir de juillet.
  Pour les deux premières périodes, la dernière réponse doit précéder la coupure.

## Enrichissement et réglage

[Le contexte de livraison](contexte_livraison.sql) ajoute notamment les délais de
préparation et de transport, la diversité du panier, les caractéristiques du
produit et le nombre de commandes passées par le même client sur les 24 heures
précédant l'achat, commande courante comprise. Le pipeline calcule aussi les
coûts unitaires, la part du port et le délai promis.

[L’historique](historique.sql) fournit le premier avis valide des commandes
antérieures. Pour un achat donné, le calcul utilise exclusivement des réponses
antérieures au jour de cet achat et au 1er mai 2018. Une commande ne compte
qu'une fois par vendeur ou produit. Les indicateurs décrivent le volume, le
taux de notes basses, la moyenne lissée et les 25 derniers avis. Les avis reçus
avant la date d'achat de leur propre commande sont exclus. Aucune donnée de
l'avis à prédire ne figure dans les entrées du modèle.

La grille compare trois arbres, trois forêts et trois modèles de gradient boosting
à la forêt d'origine. Les réglages portent sur la profondeur, la taille des
feuilles, la fraction de variables examinées, le nombre d'itérations et le taux
d'apprentissage selon la famille. Pour chaque variante, le seuil maximise le
F1 sous contrainte de rappel ≥ 40 % sur la validation. Ce plancher expérimental
ne garantit pas 40 % sur les livraisons futures. La référence conserve son seuil
initial. Le notebook présente aussi le changement de seuil seul et le F1 libre.

## Comparaison sur les 13 746 commandes notées du test

Les 1 131 notes basses représentent 8,23 % des commandes. Cette période a déjà
servi à examiner les erreurs du premier modèle. La comparaison est exploratoire
et devra être confirmée sur de nouvelles livraisons.

| Modèle et règle | Précision | Rappel | F1 | Détectés | Faux positifs |
| --- | ---: | ---: | ---: | ---: | ---: |
| Forêt d'origine | 21,69 % | 25,46 % | 0,2342 | 288 | 1 040 |
| Forêt d'origine, seuil seul ajusté | 17,47 % | 29,27 % | 0,2188 | 331 | 1 564 |
| Arbre enrichi, profondeur 4, 80 exemples par feuille au minimum | 19,30 % | 32,10 % | 0,2410 | 363 | 1 518 |
| Forêt enrichie, profondeur 12, 40 exemples par feuille au minimum | 20,49 % | 28,74 % | 0,2392 | 325 | 1 261 |
| Boosting retenu sur validation, 7 feuilles et 100 itérations | 20,97 % | 27,14 % | 0,2366 | 307 | 1 157 |

Le boosting obtient le meilleur F1 de validation sous contrainte (0,3087),
avec un taux d'apprentissage de 0,06 et un seuil de décision proche de 0,1571.
Le rappel baisse de 40,05 % à 27,14 % entre validation et test. L'arbre
enrichi repère davantage de mauvaises notes sur le test, mais au prix de
nombreux faux positifs. Sur ce test, il enregistre 75 détections et 478
fausses alertes de plus que la forêt initiale. Le notebook détaille aussi
les compromis pour différents objectifs de rappel. Une capacité de contact
et un coût par alerte seraient utiles pour fixer le seuil opérationnel.

## Page 3 · Clients à risque

La publication couvre les 13 819 livraisons admissibles depuis juillet 2018,
dont 73 sans note. Il s'agit d'une simulation historique sur des commandes
hors apprentissage. Les commandes antérieures n'ont pas de score.
Après actualisation de Power BI, relier `dw.score_mecontentement[order_id]` (1)
à `dw.fact_ventes[order_id]` (*). Pour les filtres par État et catégorie,
partir des commandes visibles dans les ventes et compter les identifiants
distincts. Trier par probabilité décroissante et utiliser `classe_predite`
pour les alertes, car le seuil est appliqué avant arrondi à quatre décimales.

## Expérience complémentaire · XGBoost, LightGBM et CatBoost

Depuis la racine, avec le même environnement Python et la même base :

```bash
uv pip install -r 04_ml_defi/requirements-boosting.txt
python 04_ml_defi/comparaison_boosting.py
```

Cette expérience lit la base et écrit deux fichiers de résultats agrégés.
Elle ne modifie ni la table de scores ni la sélection du notebook principal.

- [Résultats de validation](validation_boosting.csv) pour 22 configurations.
  XGBoost, LightGBM et CatBoost traitent les deux variables catégorielles
  directement. Pour chacun, on compare deux couples profondeur et itérations
  (3 et 130, 6 et 180) avec un poids de 1 ou 3 sur les notes basses.
  ExtraTrees et la régression logistique complètent la comparaison.
- [Résultats de test](test_boosting.csv) pour chaque famille et pour la moyenne
  simple des trois nouveaux modèles de boosting. Chaque famille conserve le
  paramétrage et le seuil qui maximisent le F1 de validation avec au moins
  40 % de rappel. Pour les variantes pondérées, les cotes sont divisées par le
  poids avant le calcul de la moyenne. Cette correction ne garantit pas la
  calibration des probabilités.
- Les colonnes VP, FP et FN comptent les vraies alertes, les fausses alertes
  et les mauvaises notes manquées. AP mesure la précision moyenne sur le
  classement. VP_top_1000 compte les notes basses parmi les 1 000 premiers
  scores, indépendamment du seuil. Les ex æquo sont départagés par ordre
  d'identifiant de commande. Ce budget de contact est illustratif.

Sur les 13 746 commandes de test, ExtraTrees obtient le meilleur F1 des
nouvelles familles (0,2392), suivi de XGBoost (0,2389). L'arbre enrichi reste
devant sur cette période (0,2410), tandis que le modèle HistGradientBoosting
conserve le meilleur F1 de validation (0,3087). Par rapport à ce dernier,
XGBoost détecte 22 mauvaises notes supplémentaires avec 137 fausses alertes
de plus. À budget fixe de 1 000 contacts, l'arbre trouve 255 mauvaises notes,
XGBoost 253 et HistGradientBoosting 249. Les écarts sont faibles et cette
période a déjà été examinée. Évaluer à nouveau sur des données inédites avant tout
déploiement opérationnel.
