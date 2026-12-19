-- ============================================================================
-- 02_sql/creation.sql — Responsable : Membre 1 (Architecte DW)
-- Objectif : Créer les schémas src, staging, dw et toutes les tables
--            (rejouable sur une base PostgreSQL neuve)
-- ============================================================================

-- 1. Création des 3 schémas
CREATE SCHEMA IF NOT EXISTS src;
CREATE SCHEMA IF NOT EXISTS staging;
CREATE SCHEMA IF NOT EXISTS dw;

-- 2. Tables brutes dans src (8 fichiers CSV Kaggle)
-- TODO [Membre 1] :
--   - src.olist_orders_dataset
--   - src.olist_order_items_dataset
--   - src.olist_order_payments_dataset
--   - src.olist_order_reviews_dataset
--   - src.olist_customers_dataset
--   - src.olist_sellers_dataset
--   - src.olist_products_dataset
--   - src.product_category_name_translation

-- 3. Tables de préparation et table de rejets dans staging
-- TODO [Membre 1] :
--   - staging.rejets (table_source, id_ligne, motif_rejet, date_rejet)

-- 4. Tables Dimensions & Table de Faits dans dw (Schéma en étoile)
-- TODO [Membre 1] :
--   - dw.dim_date
--   - dw.dim_geographie
--   - dw.dim_client
--   - dw.dim_vendeur
--   - dw.dim_produit
--   - dw.dim_statut
--   - dw.fact_ventes

-- 5. Table de réintégration IA (pour Membre 4 -> Dashboard Page 3)
CREATE TABLE IF NOT EXISTS dw.score_mecontentement (
    order_id        VARCHAR(50) PRIMARY KEY,
    probabilite     NUMERIC(5,4) NOT NULL CHECK (probabilite >= 0 AND probabilite <= 1),
    classe_predite  SMALLINT NOT NULL CHECK (classe_predite IN (0, 1)),
    date_calcul     TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);
