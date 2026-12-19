# Section 4 — Défi Final IA : Prédire les Clients Mécontents (Membre 4)

## Objectif
Repérer, **dès la livraison** (sans aucune variable connue après l'avis, comme le commentaire), les commandes qui risquent de recevoir une note `<= 2` (`mecontent = 1`).

## Livrables attendus
- `extract_ml_data.sql` : requête SQL sur `dw` produisant 1 ligne par commande livrée.
- `olist_prediction_mecontentement.ipynb` : notebook Jupyter exécuté (EDA, split temporel, Arbre de décision, Forêt aléatoire, matrice de confusion, précision/rappel/F1, feature importance & règles).
- `write_scores_to_dw.py` : script Python réintégrant les prédictions dans `dw.score_mecontentement`.

## Installation des dépendances
```bash
pip install -r requirements.txt
```
