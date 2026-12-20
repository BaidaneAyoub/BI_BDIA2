# Plan d'Audit Qualité & Règles de Traitement (Contrat M1 → M2)

Ce document définit les **10 contrôles qualité** exécutés par [`02_sql/audit_qualite.sql`](../02_sql/audit_qualite.sql) sur le schéma `src` ainsi que les **règles de traitement** que **Membre 2** doit implémenter dans `02_sql/etl.sql`.

> Les nombres réels seront remplis automatiquement dans la table `staging.audit_qualite_resultats` dès que Membre 2 aura importé les 8 CSV Kaggle dans `src` et exécuté `02_sql/audit_qualite.sql`.

| # | Défaut contrôlé | Nombre *(à relever après import CSV)* | Règle de traitement (ETL `staging` → `dw`) |
| :-: | :--- | :---: | :--- |
| 1 | Commandes sans date de livraison (tous statuts) | *cf. `audit_qualite.sql`* | Conserver avec `date_livraison_sk = -1` (sentinelle Inconnue), `delai_livraison_jours = NULL`, `retard_jours = NULL`, `est_en_retard = NULL`. Exclure des KPIs de délai/retard et du dataset ML. |
| 2 | Commandes `delivered` sans date de livraison | *cf. `audit_qualite.sql`* | Conserver dans `fact_ventes` avec `date_livraison_sk = -1` et journaliser un avertissement dans `staging.rejets`. |
| 3 | Produits sans catégorie (`NULL` ou vide) | *cf. `audit_qualite.sql`* | Imputer `categorie_pt = 'sem_categoria'` et `categorie_en = 'unknown'` dans `dw.dim_produit` (aucune perte de CA). |
| 4 | Produits dont la catégorie n'a pas de traduction anglaise | *cf. `audit_qualite.sql`* | Mapping manuel (`pc_gamer` → `pc_gamer`, `portateis_cozinha_e_preparadores_de_alimentos_e_cafe` → `portable_kitchen_appliances`) ; à défaut conserver la catégorie PT normalisée. |
| 5 | Commandes avec plusieurs avis clients | *cf. `audit_qualite.sql`* | Garder **1 seule note par commande** : l'avis le plus récent (`ORDER BY review_creation_date DESC, review_answer_timestamp DESC, review_id DESC`), car il reflète la satisfaction finale après résolution ou retard. |
| 6 | Commandes sans aucun avis client | *cf. `audit_qualite.sql`* | Conserver dans `fact_ventes` avec `note_client = NULL` (ignoré par `AVG(note_client)` et exclu du jeu d'apprentissage ML). |
| 7 | Écart `|montant payé - (prix + port)| > 0,01` | *cf. `audit_qualite.sql`* | Référence officielle du CA = `SUM(prix)` de `order_items` (garantit la réconciliation exacte avec le fichier source). `montant_paye_commande` est conservé à titre informatif. |
| 8 | Commandes sans ligne d'article (`order_items`) | *cf. `audit_qualite.sql`* | Router dans `staging.rejets` (`motif_rejet = 'COMMANDE_SANS_ARTICLE'`) pour respecter le grain article de `fact_ventes`. |
| 9 | Clients récurrents (`customer_id` ≠ `customer_unique_id`) | *cf. `audit_qualite.sql`* | Dédoublonner `dw.dim_client` sur `customer_unique_id` (1 clé de substitution par client réel) et résoudre `customer_id → customer_unique_id` en staging. |
| 10 | Dates impossibles (`livraison < achat`) ou prix/frais négatifs | *cf. `audit_qualite.sql`* | Router les lignes invalides dans `staging.rejets` avec motif explicite et les exclure de `dw.fact_ventes`. |
