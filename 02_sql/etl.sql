-- M2 · Exécuter avec psql depuis la racine du dépôt, après creation.sql.
-- Les chemins de \ir sont relatifs à ce script, ceux de \copy au dossier courant.
\set ON_ERROR_STOP on

-- Import initial uniquement. Ne jamais remplacer des sources déjà présentes.
SELECT bool_and(vide) AS toutes_vides, bool_or(vide) AS au_moins_une_vide
FROM (VALUES
    (NOT EXISTS (SELECT FROM src.olist_orders_dataset)),
    (NOT EXISTS (SELECT FROM src.olist_order_items_dataset)),
    (NOT EXISTS (SELECT FROM src.olist_order_payments_dataset)),
    (NOT EXISTS (SELECT FROM src.olist_order_reviews_dataset)),
    (NOT EXISTS (SELECT FROM src.olist_customers_dataset)),
    (NOT EXISTS (SELECT FROM src.olist_sellers_dataset)),
    (NOT EXISTS (SELECT FROM src.olist_products_dataset)),
    (NOT EXISTS (SELECT FROM src.product_category_name_translation))
) AS sources(vide)
\gset m2_

\if :m2_toutes_vides
    \ir import_src.sql
\elif :m2_au_moins_une_vide
    DO $$
    BEGIN
        RAISE EXCEPTION 'Chargement partiel de src. Vérifier les huit tables avant de relancer l''ETL.'
            USING HINT = 'Pour remplacer toutes les sources par les CSV, lancer explicitement 02_sql/import_src.sql.';
    END $$;
\endif

-- L'audit et les ventes décrivent le même instantané. Les scores ML sont conservés.
BEGIN ISOLATION LEVEL REPEATABLE READ;
\ir audit_qualite.sql

TRUNCATE staging.stg_orders, staging.stg_order_items, staging.stg_payments_agg,
         staging.stg_reviews_dedup, staging.stg_products_clean,
         staging.stg_customers_clean, staging.stg_sellers_clean,
         staging.rejets, dw.fact_ventes RESTART IDENTITY;

-- 1. Commandes et adresses. Le profil retient la dernière adresse connue.
-- Les faits gardent l'adresse effective de chaque achat, même après déménagement.
CREATE TEMP VIEW adresses_achat AS
SELECT customer_id, customer_unique_id, customer_zip_code_prefix AS zip_code_prefix,
       lower(trim(customer_city)) AS ville, upper(customer_state) AS etat
FROM src.olist_customers_dataset;

INSERT INTO staging.stg_customers_clean (customer_unique_id, zip_code_prefix, ville_client, etat_client)
SELECT DISTINCT ON (c.customer_unique_id)
       c.customer_unique_id, c.zip_code_prefix, c.ville, c.etat
FROM adresses_achat c
LEFT JOIN src.olist_orders_dataset o USING (customer_id)
WHERE nullif(trim(c.customer_unique_id), '') IS NOT NULL
ORDER BY c.customer_unique_id, o.order_purchase_timestamp DESC NULLS LAST, c.customer_id;

INSERT INTO staging.stg_sellers_clean (seller_id, zip_code_prefix, ville_vendeur, etat_vendeur)
SELECT seller_id, seller_zip_code_prefix, lower(trim(seller_city)), upper(seller_state)
FROM src.olist_sellers_dataset;

-- Délai et retard en jours civils. Une livraison le jour prévu reste à l'heure.
INSERT INTO staging.stg_orders (
    order_id, customer_id, customer_unique_id, order_status, order_purchase_timestamp,
    order_approved_at, order_delivered_carrier_date, order_delivered_customer_date,
    order_estimated_delivery_date, delai_livraison_jours, retard_jours, est_en_retard
)
SELECT o.order_id, o.customer_id, c.customer_unique_id, o.order_status,
       o.order_purchase_timestamp, o.order_approved_at, o.order_delivered_carrier_date,
       o.order_delivered_customer_date, o.order_estimated_delivery_date,
       o.order_delivered_customer_date::date - o.order_purchase_timestamp::date,
       o.order_delivered_customer_date::date - o.order_estimated_delivery_date::date,
       (o.order_delivered_customer_date::date > o.order_estimated_delivery_date::date)::int
FROM src.olist_orders_dataset o
LEFT JOIN adresses_achat c USING (customer_id)
WHERE o.order_id IS NOT NULL AND o.customer_id IS NOT NULL
  AND o.order_status IS NOT NULL AND o.order_purchase_timestamp IS NOT NULL
  AND (o.order_delivered_customer_date IS NULL
       OR o.order_delivered_customer_date >= o.order_purchase_timestamp);

INSERT INTO staging.rejets (table_source, cle_metier, motif_rejet, details)
SELECT 'olist_orders_dataset', o.order_id,
       CASE WHEN o.order_delivered_customer_date < o.order_purchase_timestamp
            THEN 'LIVRAISON_AVANT_ACHAT' ELSE 'COMMANDE_INCOMPLETE' END,
       jsonb_build_object('achat', o.order_purchase_timestamp, 'livraison', o.order_delivered_customer_date)
FROM src.olist_orders_dataset o
WHERE NOT EXISTS (SELECT FROM staging.stg_orders s WHERE s.order_id = o.order_id)
UNION ALL
SELECT 'olist_orders_dataset', o.order_id, 'COMMANDE_SANS_ARTICLE', NULL
FROM staging.stg_orders o
WHERE NOT EXISTS (SELECT FROM src.olist_order_items_dataset i WHERE i.order_id = o.order_id)
UNION ALL
SELECT 'olist_orders_dataset', order_id, 'LIVREE_SANS_DATE', '{"niveau":"avertissement"}'::jsonb
FROM staging.stg_orders
WHERE order_status = 'delivered' AND order_delivered_customer_date IS NULL;

-- Un seul motif par ligne d'article. Une commande rejetée entraîne le rejet de ses articles.
CREATE TEMP TABLE controle_articles ON COMMIT DROP AS
SELECT i.*,
       CASE WHEN o.order_id IS NULL THEN 'COMMANDE_ABSENTE_OU_INVALIDE'
            WHEN i.order_item_id IS NULL OR i.order_item_id < 1
                 OR i.product_id IS NULL OR i.seller_id IS NULL THEN 'ARTICLE_INCOMPLET'
            WHEN i.price IS NULL OR i.price < 0 THEN 'PRIX_INVALIDE'
            WHEN i.freight_value IS NULL OR i.freight_value < 0 THEN 'PORT_INVALIDE'
            WHEN count(*) OVER (PARTITION BY i.order_id, i.order_item_id) > 1
                 THEN 'CLE_ARTICLE_AMBIGUE'
       END AS motif
FROM src.olist_order_items_dataset i
LEFT JOIN staging.stg_orders o USING (order_id);

INSERT INTO staging.rejets (table_source, cle_metier, motif_rejet, details)
SELECT 'olist_order_items_dataset', concat_ws('/', order_id, order_item_id), motif,
       jsonb_build_object('prix', price, 'port', freight_value)
FROM controle_articles WHERE motif IS NOT NULL;

INSERT INTO staging.stg_order_items (order_id, order_item_id, product_id, seller_id,
                                     shipping_limit_date, price, freight_value)
SELECT order_id, order_item_id, product_id, seller_id, shipping_limit_date, price, freight_value
FROM controle_articles WHERE motif IS NULL;

-- 2. Réduire avis et paiements à une ligne par commande AVANT la jointure aux articles.
-- Le dernier avis valide reflète la dernière opinion exprimée.
INSERT INTO staging.rejets (table_source, cle_metier, motif_rejet)
SELECT 'olist_order_reviews_dataset', review_id, 'AVIS_INVALIDE'
FROM src.olist_order_reviews_dataset
WHERE order_id IS NULL OR review_score IS NULL OR review_score NOT BETWEEN 1 AND 5;

INSERT INTO staging.stg_reviews_dedup (order_id, review_id, note_client, nb_avis_source, review_creation_date)
SELECT DISTINCT ON (order_id) order_id, review_id, review_score,
       count(*) OVER (PARTITION BY order_id), review_creation_date
FROM src.olist_order_reviews_dataset
WHERE order_id IS NOT NULL AND review_score BETWEEN 1 AND 5
ORDER BY order_id, review_creation_date DESC NULLS LAST,
         review_answer_timestamp DESC NULLS LAST, review_id DESC NULLS LAST;

-- Moyen principal = plus grand montant cumulé, puis ordre alphabétique en cas d'égalité.
INSERT INTO staging.rejets (table_source, cle_metier, motif_rejet)
SELECT 'olist_order_payments_dataset', concat_ws('/', order_id, payment_sequential), 'PAIEMENT_INVALIDE'
FROM src.olist_order_payments_dataset
WHERE order_id IS NULL OR payment_value IS NULL OR payment_value < 0 OR payment_installments < 0;

WITH par_mode AS (
    SELECT order_id, coalesce(nullif(trim(payment_type), ''), 'unknown') AS mode,
           count(*) AS nb, max(coalesce(payment_installments, 0)) AS echeances,
           sum(payment_value) AS montant
    FROM src.olist_order_payments_dataset
    WHERE order_id IS NOT NULL AND payment_value >= 0 AND coalesce(payment_installments, 0) >= 0
    GROUP BY 1, 2
)
INSERT INTO staging.stg_payments_agg (order_id, mode_paiement_principal, nb_paiements,
                                     nb_echeances_max, est_multi_paiement, montant_paye_total)
SELECT order_id, (array_agg(mode ORDER BY montant DESC, mode))[1],
       sum(nb), max(echeances), sum(nb) > 1, sum(montant)
FROM par_mode GROUP BY order_id;

WITH produits AS (
    SELECT p.*, nullif(lower(trim(product_category_name)), '') AS categorie
    FROM src.olist_products_dataset p
)
INSERT INTO staging.stg_products_clean (product_id, categorie_pt, categorie_en, poids_g,
                                        longueur_cm, hauteur_cm, largeur_cm, volume_cm3, nb_photos)
SELECT p.product_id, coalesce(p.categorie, 'sem_categoria'),
       coalesce(nullif(trim(t.product_category_name_english), ''),
           CASE p.categorie
               WHEN 'pc_gamer' THEN 'pc_gamer'
               WHEN 'portateis_cozinha_e_preparadores_de_alimentos' THEN 'portable_kitchen_appliances'
               WHEN 'portateis_cozinha_e_preparadores_de_alimentos_e_cafe' THEN 'portable_kitchen_appliances'
               ELSE coalesce(p.categorie, 'unknown')
           END),
       p.product_weight_g, p.product_length_cm, p.product_height_cm, p.product_width_cm,
       p.product_length_cm * p.product_height_cm * p.product_width_cm, p.product_photos_qty
FROM produits p
LEFT JOIN src.product_category_name_translation t ON trim(t.product_category_name) = p.categorie;

-- 3. Dimensions. creation.sql fournit le calendrier, les statuts et les clés -1.
-- Réattribuer les clés dans un ordre stable pour un même instantané des CSV.
DELETE FROM dw.dim_client WHERE client_sk <> -1;
DELETE FROM dw.dim_vendeur WHERE vendeur_sk <> -1;
DELETE FROM dw.dim_geographie WHERE geo_sk <> -1;
DELETE FROM dw.dim_produit WHERE produit_sk <> -1;
DELETE FROM dw.dim_paiement WHERE paiement_sk <> -1;
ALTER SEQUENCE dw.dim_client_client_sk_seq RESTART WITH 1;
ALTER SEQUENCE dw.dim_vendeur_vendeur_sk_seq RESTART WITH 1;
ALTER SEQUENCE dw.dim_geographie_geo_sk_seq RESTART WITH 1;
ALTER SEQUENCE dw.dim_produit_produit_sk_seq RESTART WITH 1;
ALTER SEQUENCE dw.dim_paiement_paiement_sk_seq RESTART WITH 1;

INSERT INTO dw.dim_client (customer_unique_id, zip_code_prefix, ville_client, etat_client)
SELECT customer_unique_id, zip_code_prefix, ville_client, etat_client
FROM staging.stg_customers_clean ORDER BY customer_unique_id;

INSERT INTO dw.dim_vendeur (seller_id, zip_code_prefix, ville_vendeur, etat_vendeur)
SELECT seller_id, zip_code_prefix, ville_vendeur, etat_vendeur
FROM staging.stg_sellers_clean ORDER BY seller_id;

INSERT INTO dw.dim_produit (product_id, categorie_pt, categorie_en, poids_g, longueur_cm,
                            hauteur_cm, largeur_cm, volume_cm3, nb_photos)
SELECT product_id, categorie_pt, categorie_en, poids_g, longueur_cm,
       hauteur_cm, largeur_cm, volume_cm3, nb_photos
FROM staging.stg_products_clean ORDER BY product_id;

WITH lieux AS (
    SELECT zip_code_prefix, ville, etat FROM adresses_achat
    UNION
    SELECT zip_code_prefix, ville_vendeur, etat_vendeur FROM staging.stg_sellers_clean
)
INSERT INTO dw.dim_geographie (zip_code_prefix, ville, etat, nom_etat, region_bresil)
SELECT l.zip_code_prefix, l.ville, e.etat, e.nom_etat, e.region_bresil
FROM lieux l JOIN staging.ref_etats_bresil e USING (etat)
WHERE l.zip_code_prefix IS NOT NULL AND l.ville IS NOT NULL
ORDER BY 1, 2, 3;

INSERT INTO dw.dim_paiement (mode_paiement_principal, nb_echeances_max, est_multi_paiement)
SELECT DISTINCT mode_paiement_principal, nb_echeances_max, est_multi_paiement
FROM staging.stg_payments_agg ORDER BY 1, 2, 3
ON CONFLICT ON CONSTRAINT uq_dim_paiement DO NOTHING;

-- Le premier chargement précède la mise à jour automatique des statistiques.
ANALYZE staging.stg_orders;
ANALYZE staging.stg_order_items;
ANALYZE staging.stg_reviews_dedup;
ANALYZE staging.stg_payments_agg;
ANALYZE dw.dim_client;
ANALYZE dw.dim_vendeur;
ANALYZE dw.dim_produit;
ANALYZE dw.dim_geographie;
ANALYZE dw.dim_paiement;

-- 4. Une vente par couple (order_id, order_item_id). L'absence d'avis ou de paiement
-- laisse la mesure NULL et ne supprime jamais la vente.
INSERT INTO dw.fact_ventes (
    date_achat_sk, date_livraison_sk, date_estimee_sk, client_sk, vendeur_sk,
    produit_sk, geo_client_sk, geo_vendeur_sk, statut_sk, paiement_sk,
    order_id, order_item_id, prix, frais_port, delai_livraison_jours, retard_jours,
    est_en_retard, note_client, meme_etat, montant_paye_commande
)
SELECT coalesce(da.date_sk, -1), coalesce(dl.date_sk, -1), coalesce(de.date_sk, -1),
       coalesce(c.client_sk, -1), coalesce(v.vendeur_sk, -1), coalesce(p.produit_sk, -1),
       coalesce(gc.geo_sk, -1), coalesce(gv.geo_sk, -1), coalesce(s.statut_sk, -1),
       coalesce(dp.paiement_sk, -1), i.order_id, i.order_item_id, i.price, i.freight_value,
       o.delai_livraison_jours, o.retard_jours, o.est_en_retard, r.note_client,
       (gc.etat = gv.etat)::int, a.montant_paye_total
FROM staging.stg_order_items i
JOIN staging.stg_orders o ON o.order_id = i.order_id
LEFT JOIN dw.dim_date da ON da.date_complete = o.order_purchase_timestamp::date
LEFT JOIN dw.dim_date dl ON dl.date_complete = o.order_delivered_customer_date::date
LEFT JOIN dw.dim_date de ON de.date_complete = o.order_estimated_delivery_date::date
LEFT JOIN dw.dim_statut s ON s.order_status = o.order_status
LEFT JOIN dw.dim_client c ON c.customer_unique_id = o.customer_unique_id
LEFT JOIN dw.dim_vendeur v ON v.seller_id = i.seller_id
LEFT JOIN dw.dim_produit p ON p.product_id = i.product_id
LEFT JOIN adresses_achat adr ON adr.customer_id = o.customer_id
LEFT JOIN dw.dim_geographie gc ON gc.zip_code_prefix = adr.zip_code_prefix
    AND gc.ville = adr.ville AND gc.etat = adr.etat
LEFT JOIN dw.dim_geographie gv ON gv.zip_code_prefix = v.zip_code_prefix
    AND gv.ville = v.ville_vendeur AND gv.etat = v.etat_vendeur
LEFT JOIN staging.stg_reviews_dedup r ON r.order_id = o.order_id
LEFT JOIN staging.stg_payments_agg a ON a.order_id = o.order_id
LEFT JOIN dw.dim_paiement dp ON dp.mode_paiement_principal = a.mode_paiement_principal
    AND dp.nb_echeances_max = a.nb_echeances_max AND dp.est_multi_paiement = a.est_multi_paiement
ORDER BY i.order_id, i.order_item_id;

DROP VIEW pg_temp.adresses_achat;
ANALYZE dw.fact_ventes;

-- 5. Les commandes sans article et avertissements ne sont pas des articles rejetés.
-- Conserver l'écart brut de CA visible, même si un rejet explique cet écart.
CREATE OR REPLACE VIEW staging.reconciliation AS
WITH source AS (
    SELECT count(*) AS lus, coalesce(sum(price), 0) AS ca_src FROM src.olist_order_items_dataset
), faits AS (
    SELECT count(*) AS charges, coalesce(sum(prix), 0) AS ca_dw FROM dw.fact_ventes
), rejets AS (
    SELECT count(*) AS rejetes, coalesce(sum((details->>'prix')::numeric), 0) AS ca_rejete
    FROM staging.rejets WHERE table_source = 'olist_order_items_dataset'
)
SELECT lus, charges, rejetes, lus - charges - rejetes AS ecart_lignes,
       ca_src, ca_dw, ca_src - ca_dw AS ecart_ca, ca_rejete,
       ca_src - ca_dw - ca_rejete AS ecart_ca_inexplique
FROM source CROSS JOIN faits CROSS JOIN rejets;

TABLE staging.reconciliation;
SELECT table_source, motif_rejet, count(*) AS nombre
FROM staging.rejets GROUP BY 1, 2 ORDER BY 1, 2;

DO $$
BEGIN
    IF EXISTS (SELECT FROM staging.reconciliation WHERE ecart_lignes <> 0 OR ecart_ca_inexplique <> 0) THEN
        RAISE EXCEPTION 'Écart inexpliqué entre articles source, ventes et rejets. Chargement annulé.';
    END IF;
END $$;
COMMIT;
