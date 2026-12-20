# Support de Soutenance — Plan Détaillé (10 Minutes • 4 Membres)

> **Durée totale :** 10 minutes précises (~1 min par slide) — **2 min 30 par membre**.

| Slide | Titre & Contenu Clé | Responsable | Durée |
| :---: | :--- | :---: | :---: |
| **1** | **Page de titre :** Olist BI & IA, contexte marketplace, les 4 questions de la direction & objectif du défi IA. | **M1** | 0:45 |
| **2** | **Conception de l'Entrepôt (`dw`) :** Choix du grain article vs commande, schéma en étoile (`schema_etoile.svg`), *role-playing* `dim_date` (×3) et `dim_geographie` (×2). | **M1** | 1:00 |
| **3** | **Qualité des Données :** Architecture 3 schémas (`src`, `staging`, `dw`) + tableau d'audit qualité (les 4 défauts clés et règles de traitement). | **M1** | 0:45 |
| **4** | **Pipeline ETL & Nettoyage :** Traduction catégories EN, gestion `customer_unique_id`, 1 note par commande, calcul délai/retard, table `staging.rejets`. | **M2** | 1:15 |
| **5** | **Preuves de Réconciliation :** Vérification SQL `lignes lues = chargées + rejetées` (0 perte) et `CA dw = somme prix src` (0,00 R$ d'écart). | **M2** | 1:15 |
| **6** | **Résultats Analytiques SQL :** Faits marquants Ventes (`LAG`, Top 10), Livraison (Top 5 États mal servis), Satisfaction (chute des notes dès 1 jour de retard) et Vendeurs critiques. | **M3** | 1:00 |
| **7** | **Démonstration Dashboard Power BI :** Captures/démo Pages « Direction » & « Opérations » (KPIs alertes, carte Brésil, vendeurs à surveiller). | **M3** | 1:00 |
| **8** | **Défi IA — Modélisation & Évaluation :** Features sans *data leakage*, split temporel, Arbre vs Random Forest, matrice de confusion, Rappel vs Accuracy. | **M4** | 1:15 |
| **9** | **Explicabilité & Boucle BI ↔ IA :** Feature importance (retard = cause n°1 ?), écriture dans `dw.score_mecontentement` et Page 3 « Clients à risque ». | **M4** | 1:15 |
| **10** | **3 Recommandations Chiffrées & Conclusion :** Synthèse des 3 actions chiffrées pour la direction + conclusion globale. | **M3** (ou collectif) | 0:30 |

## Checklist avant la soutenance
- [ ] Vérifier que toutes les captures d'écran (schéma, tableaux, 3 pages Power BI, matrice de confusion, feature importance) sont lisibles à distance.
- [ ] Préparer un chronométrage en répétition générale (objectif : 9 min 30 pour garder 30 s de marge).
- [ ] Connaître les chiffres clés par cœur : CA total, panier moyen, taux de retard global, chute de note moyenne en cas de retard, rappel du modèle ML.
