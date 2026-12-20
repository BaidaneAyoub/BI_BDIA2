# Trois modèles retenus pour la revue M4

Chaque dossier contient un modèle entraîné et son fichier `metadata.json` avec le
seuil exact, les 39 variables, les modalités, les versions et les résultats.
Classement par F1 sur les 13 746 commandes notées de juillet à septembre 2018
du [dernier comparatif](../test_boosting.csv).

| Dossier | Modèle | Seuil arrondi | Précision | Rappel | F1 |
| --- | --- | ---: | ---: | ---: | ---: |
| [decision_tree](decision_tree/) | Arbre, profondeur 4 | 0,1270 | 19,30 % | 32,10 % | 0,2410 |
| [extra_trees](extra_trees/) | ExtraTrees, 150 arbres | 0,1318 | 20,06 % | 29,62 % | 0,2392 |
| [xgboost](xgboost/) | XGBoost, 130 itérations | 0,1419 | 20,27 % | 29,09 % | 0,2389 |

Les seuils ont été réglés sur mai et juin. La présélection utilise le classement
observé sur la période de test déjà examinée. Ce résultat exploratoire devra
être confirmé sur une nouvelle période. HistGradientBoosting reste le premier
en validation dans le notebook de recherche. Seuls les trois modèles du tableau
sont sauvegardés pour la publication BI.

## Vérification sans écriture

Depuis la racine, suivre la [configuration PostgreSQL et Python](../README.md).
Installer les dépendances complémentaires pour XGBoost. Les fichiers joblib
contiennent également le prétraitement. Ne charger que des fichiers de confiance
car une désérialisation joblib peut exécuter du code. XGBoost utilise le format
JSON natif et les catégories de son fichier de métadonnées.

```bash
uv pip install -r 04_ml_defi/requirements-boosting.txt
python 04_ml_defi/write_scores_to_dw.py --model decision_tree --check
python 04_ml_defi/write_scores_to_dw.py --model extra_trees --check
python 04_ml_defi/write_scores_to_dw.py --model xgboost --check
```

Sans `--check`, le script remplace les scores de la table dans une transaction.
La clé primaire autorise un seul score par commande. Le choix par défaut est
`decision_tree`. Enregistrer le nom du modèle utilisé lors de la remise à M3.

## Régénération

La commande suivante réentraîne uniquement les trois configurations retenues,
remplace leurs fichiers locaux, vérifie les effectifs de la matrice de confusion
et compare les 13 819 prédictions avant et après sauvegarde sur les CSV de référence.

```bash
python 04_ml_defi/modeles.py
```
