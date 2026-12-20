# Plan d'Audit Qualité & Règles de Traitement (Contrat M1 → M2)

Ce document définit les **contrôles qualité** exécutés par [`02_sql/audit_qualite.sql`](../02_sql/audit_qualite.sql) sur le schéma `src`, les nombres relevés sur les 8 CSV Kaggle Olist, ainsi que les **règles de traitement** appliquées par **Membre 2** dans `02_sql/etl.sql`.

| # | Défaut contrôlé | Nombre (Olist) | Règle de traitement (ETL `staging` → `dw`) |
| :-: | :--- | :---: | :--- |
| 1 | Commandes sans date de livraison (tous statuts) | 2 965 | Conserver avec `date_livraison_sk = -1` (sentinelle Inconnue), `delai_livraison_jours = NULL`, `retard_jours = NULL`, `est_en_retard = NULL`. Exclure des KPIs de délai/retard et du dataset ML. |
| 2 | Commandes `delivered` sans date de livraison | 8 | Conserver dans `fact_ventes` avec `date_livraison_sk = -1` et journaliser un avertissement dans `staging.rejets`. |
| 3 | Produits sans catégorie (`NULL` ou vide) | 610 | Imputer `categorie_pt = 'sem_categoria'` et `categorie_en = 'unknown'` dans `dw.dim_produit` (aucune perte de CA). |
| 4 | Produits dont la catégorie n'a pas de traduction anglaise | 13 | Mapping manuel (`pc_gamer` → `pc_gamer`, `portateis_cozinha_e_preparadores_de_alimentos_e_cafe` → `portable_kitchen_appliances`) ; à défaut conserver la catégorie PT normalisée. |
| 5 | Commandes avec plusieurs avis clients | 547 | Garder **1 seule note par commande** : l'avis le plus récent (`ORDER BY review_creation_date DESC, review_answer_timestamp DESC, review_id DESC`), car il reflète la satisfaction finale après résolution ou retard. |
| 6 | Commandes sans aucun avis client | 768 | Conserver dans `fact_ventes` avec `note_client = NULL` (ignoré par `AVG(note_client)` et exclu du jeu d'apprentissage ML). |
| 7a | Écart non nul `|montant payé - (prix + port)| > 0` | 576 | Inclut **273** micro-écarts `<= 0,01 R$` (1 centavo) dus aux arrondis bancaires / fractionnement en échéances et **303** écarts réels `> 0,01 R$`. |
| 7b | Écart significatif `|montant payé - (prix + port)| > 0,01 R$` | 303 | La tolérance de **0,01 R$** filtre les simples arrondis au centavo. Pour les 303 écarts réels (bons d'achat, remises ou frais), la référence officielle du CA reste `SUM(prix)` de `order_items` (réconciliation exacte avec la source) et `montant_paye_commande` est conservé à titre informatif. |
| 8 | Commandes sans ligne d'article (`order_items`) | 775 | Router dans `staging.rejets` (`motif_rejet = 'COMMANDE_SANS_ARTICLE'`) pour respecter le grain article de `fact_ventes`. |
| 9 | Clients récurrents (`customer_id` ≠ `customer_unique_id`) | 3 345 | Dédoublonner `dw.dim_client` sur `customer_unique_id` (99 441 `customer_id` → 96 096 clients uniques) et résoudre `customer_id → customer_unique_id` en staging. |
| 10 | Dates impossibles (`livraison < achat`) ou prix/frais négatifs | 0 | Router toute ligne invalide dans `staging.rejets` avec motif explicite et l'exclure de `dw.fact_ventes`. |
