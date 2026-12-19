-- ============================================================================
-- 02_sql/etl.sql — Responsable : Membre 2 (Data Engineer ETL)
-- Objectif : Alimenter staging -> dimensions -> fact_ventes + table de rejets
--            et prouver la réconciliation (lignes & CA total).
-- ============================================================================

-- 1. Nettoyage & préparation dans staging
-- TODO [Membre 2] :
--   - Dédoublonner les clients (customer_unique_id vs customer_id)
--   - Traduire les catégories portugais -> anglais (gérer NULL / sans traduction)
--   - Garder 1 seule note par commande (justifier la règle : ex. dernier avis ou moyenne)
--   - Router les lignes invalides dans staging.rejets

-- 2. Alimentation des Dimensions dans dw (avec clés de substitution / surrogate keys)
-- TODO [Membre 2] :
--   - dw.dim_date, dw.dim_geographie, dw.dim_client, dw.dim_vendeur, dw.dim_produit, dw.dim_statut

-- 3. Alimentation de dw.fact_ventes
-- TODO [Membre 2] :
--   - Calcul délai de livraison en jours (livraison - achat)
--   - Calcul retard en jours (livraison - date estimée)

-- 4. PREUVES DE RÉCONCILIATION (Obligatoire)
-- TODO [Membre 2] :
--   - Requête 1 : lignes lues (src) = lignes chargées (dw) + lignes rejetées (staging.rejets)
--   - Requête 2 : SUM(prix) dans dw.fact_ventes = SUM(price) dans src.olist_order_items_dataset
