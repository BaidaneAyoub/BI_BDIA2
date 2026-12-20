-- ============================================================================
-- 02_sql/audit_qualite.sql
-- Responsable : Membre 1 (Architecte Data Warehouse & Qualité)
-- Projet      : BI_BDIA2 — Piloter une place de marché en ligne (Olist)
-- Objectif    : Contrôler la qualité des données brutes chargées dans src,
--               diagnostiquer tous les pièges identifiés dans l'énoncé et
--               produire le tableau de synthèse :
--               [ défaut | nombre | règle de traitement ].
-- Prérequis   : Exécuter après 02_sql/creation.sql et chargement des 8 CSV dans src.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 0. VOLUMÉTRIE DES 8 TABLES SOURCES (CONTRÔLE DE CHARGEMENT)
-- ----------------------------------------------------------------------------
SELECT 'olist_orders_dataset'              AS table_src, COUNT(*) AS nb_lignes FROM src.olist_orders_dataset
UNION ALL
SELECT 'olist_order_items_dataset',        COUNT(*) FROM src.olist_order_items_dataset
UNION ALL
SELECT 'olist_order_payments_dataset',     COUNT(*) FROM src.olist_order_payments_dataset
UNION ALL
SELECT 'olist_order_reviews_dataset',      COUNT(*) FROM src.olist_order_reviews_dataset
UNION ALL
SELECT 'olist_customers_dataset',          COUNT(*) FROM src.olist_customers_dataset
UNION ALL
SELECT 'olist_sellers_dataset',            COUNT(*) FROM src.olist_sellers_dataset
UNION ALL
SELECT 'olist_products_dataset',           COUNT(*) FROM src.olist_products_dataset
UNION ALL
SELECT 'product_category_name_translation',COUNT(*) FROM src.product_category_name_translation;

-- ----------------------------------------------------------------------------
-- 1. COMMANDES SANS DATE DE LIVRAISON (VENTILATION PAR STATUT)
-- ----------------------------------------------------------------------------
SELECT
    order_status,
    COUNT(*) AS nb_commandes_sans_date_livraison
FROM src.olist_orders_dataset
WHERE order_delivered_customer_date IS NULL
GROUP BY order_status
ORDER BY nb_commandes_sans_date_livraison DESC;

-- ----------------------------------------------------------------------------
-- 2. PRODUITS SANS CATÉGORIE OU SANS TRADUCTION ANGLAISE
-- ----------------------------------------------------------------------------
SELECT
    COUNT(*) FILTER (
        WHERE p.product_category_name IS NULL
           OR TRIM(p.product_category_name) = ''
    ) AS nb_produits_sans_categorie,
    COUNT(*) FILTER (
        WHERE p.product_category_name IS NOT NULL
          AND TRIM(p.product_category_name) <> ''
          AND t.product_category_name_english IS NULL
    ) AS nb_produits_sans_traduction
FROM src.olist_products_dataset p
LEFT JOIN src.product_category_name_translation t
       ON TRIM(p.product_category_name) = TRIM(t.product_category_name);

-- Liste des catégories portugaises présentes dans products mais absentes de translation
SELECT DISTINCT
    p.product_category_name AS categorie_pt_non_traduite,
    COUNT(*) AS nb_produits
FROM src.olist_products_dataset p
LEFT JOIN src.product_category_name_translation t
       ON TRIM(p.product_category_name) = TRIM(t.product_category_name)
WHERE p.product_category_name IS NOT NULL
  AND TRIM(p.product_category_name) <> ''
  AND t.product_category_name_english IS NULL
GROUP BY p.product_category_name
ORDER BY nb_produits DESC;

-- ----------------------------------------------------------------------------
-- 3. COMMANDES AVEC PLUSIEURS AVIS (ET COMMANDES SANS AVIS)
-- ----------------------------------------------------------------------------
WITH avis_par_commande AS (
    SELECT
        order_id,
        COUNT(*) AS nb_avis,
        MIN(review_score) AS note_min,
        MAX(review_score) AS note_max
    FROM src.olist_order_reviews_dataset
    GROUP BY order_id
)
SELECT
    COUNT(*) FILTER (WHERE nb_avis > 1) AS nb_commandes_multi_avis,
    COUNT(*) FILTER (WHERE nb_avis > 1 AND note_min <> note_max) AS nb_commandes_avis_contradictoires,
    (
        SELECT COUNT(*)
        FROM src.olist_orders_dataset o
        LEFT JOIN avis_par_commande a ON o.order_id = a.order_id
        WHERE a.order_id IS NULL
    ) AS nb_commandes_sans_avis
FROM avis_par_commande;

-- ----------------------------------------------------------------------------
-- 4. ÉCART ENTRE MONTANT PAYÉ ET SOMME (PRIX + FRAIS DE PORT)
--    On affiche les deux seuils :
--      - écart non nul (> 0) : total brut des écarts (576 sur Olist)
--      - écart > 0,01 R$     : écarts métiers réels (303 sur Olist)
--    Justification de la tolérance de 0,01 R$ (1 centavo) : les 273 écarts
--    compris dans ]0 ; 0,01 R$] proviennent uniquement d'arrondis bancaires
--    ou de divisions d'échéances en virgule flottante.
-- ----------------------------------------------------------------------------
WITH items_cmd AS (
    SELECT
        order_id,
        SUM(COALESCE(price, 0) + COALESCE(freight_value, 0)) AS total_items_port
    FROM src.olist_order_items_dataset
    GROUP BY order_id
),
pay_cmd AS (
    SELECT
        order_id,
        SUM(COALESCE(payment_value, 0)) AS total_paye
    FROM src.olist_order_payments_dataset
    GROUP BY order_id
),
comparaison AS (
    SELECT
        o.order_id,
        COALESCE(i.total_items_port, 0) AS total_items_port,
        COALESCE(p.total_paye, 0)       AS total_paye,
        ABS(COALESCE(p.total_paye, 0) - COALESCE(i.total_items_port, 0)) AS ecart_abs,
        (i.order_id IS NULL) AS sans_items,
        (p.order_id IS NULL) AS sans_paiement
    FROM src.olist_orders_dataset o
    LEFT JOIN items_cmd i ON o.order_id = i.order_id
    LEFT JOIN pay_cmd   p ON o.order_id = p.order_id
)
SELECT
    COUNT(*) FILTER (WHERE NOT sans_items AND NOT sans_paiement AND ecart_abs > 0)                        AS nb_cmd_ecart_paiement_non_nul,
    COUNT(*) FILTER (WHERE NOT sans_items AND NOT sans_paiement AND ecart_abs > 0 AND ecart_abs <= 0.01)  AS nb_cmd_ecart_arrondi_le_0_01,
    COUNT(*) FILTER (WHERE NOT sans_items AND NOT sans_paiement AND ecart_abs > 0.01)                     AS nb_cmd_ecart_paiement_gt_0_01,
    COUNT(*) FILTER (WHERE NOT sans_items AND NOT sans_paiement AND ecart_abs > 1.00)                     AS nb_cmd_ecart_paiement_gt_1_00,
    ROUND(COALESCE(MAX(ecart_abs) FILTER (WHERE NOT sans_items AND NOT sans_paiement), 0), 2)             AS ecart_max_br,
    COUNT(*) FILTER (WHERE sans_items)    AS nb_cmd_sans_articles,
    COUNT(*) FILTER (WHERE sans_paiement) AS nb_cmd_sans_paiement
FROM comparaison;

-- ----------------------------------------------------------------------------
-- 5. CONTRÔLES COMPLÉMENTAIRES (PIÈGES PAGE 2 & INTÉGRITÉ)
-- ----------------------------------------------------------------------------
SELECT
    (SELECT COUNT(DISTINCT customer_id)        FROM src.olist_customers_dataset) AS nb_customer_id_distincts,
    (SELECT COUNT(DISTINCT customer_unique_id) FROM src.olist_customers_dataset) AS nb_clients_uniques_reels,
    (SELECT COUNT(*) FROM src.olist_orders_dataset
     WHERE order_delivered_customer_date IS NOT NULL
       AND order_delivered_customer_date < order_purchase_timestamp)             AS nb_cmd_livraison_avant_achat,
    (SELECT COUNT(*) FROM src.olist_order_items_dataset
     WHERE price IS NULL OR price < 0 OR freight_value IS NULL OR freight_value < 0) AS nb_items_montant_invalide,
    (SELECT COUNT(*) FROM src.olist_order_items_dataset i
     LEFT JOIN src.olist_orders_dataset o ON i.order_id = o.order_id
     WHERE o.order_id IS NULL)                                                   AS nb_items_orphelins_commande;

-- ----------------------------------------------------------------------------
-- 6. SYNTHÈSE FINALE : TABLEAU [ DÉFAUT / NOMBRE / RÈGLE DE TRAITEMENT ]
--    Enregistré dans staging.audit_qualite_resultats puis affiché.
-- ----------------------------------------------------------------------------
TRUNCATE TABLE staging.audit_qualite_resultats RESTART IDENTITY;

WITH items_cmd AS (
    SELECT order_id, SUM(COALESCE(price, 0) + COALESCE(freight_value, 0)) AS total_items_port
    FROM src.olist_order_items_dataset
    GROUP BY order_id
),
pay_cmd AS (
    SELECT order_id, SUM(COALESCE(payment_value, 0)) AS total_paye
    FROM src.olist_order_payments_dataset
    GROUP BY order_id
),
avis_cmd AS (
    SELECT order_id, COUNT(*) AS nb_avis
    FROM src.olist_order_reviews_dataset
    GROUP BY order_id
)
INSERT INTO staging.audit_qualite_resultats (defaut, nombre, regle_traitement)
SELECT
    'Commandes sans date de livraison (tous statuts)',
    (SELECT COUNT(*) FROM src.olist_orders_dataset WHERE order_delivered_customer_date IS NULL),
    'Conserver la commande avec date_livraison_sk = -1 (sentinelle Inconnue), delai_livraison_jours = NULL, retard_jours = NULL et est_en_retard = NULL ; exclure des calculs de délai/retard et du dataset ML (commandes livrées uniquement).'
UNION ALL
SELECT
    'Commandes au statut delivered sans date de livraison',
    (SELECT COUNT(*) FROM src.olist_orders_dataset WHERE order_status = 'delivered' AND order_delivered_customer_date IS NULL),
    'Anomalie métier : conserver dans fact_ventes avec date_livraison_sk = -1 (mesures délai/retard NULL) et journaliser un avertissement dans staging.rejets pour traçabilité.'
UNION ALL
SELECT
    'Produits sans catégorie (NULL ou vide)',
    (SELECT COUNT(*) FROM src.olist_products_dataset WHERE product_category_name IS NULL OR TRIM(product_category_name) = ''),
    'Imputer categorie_pt = ''sem_categoria'' et categorie_en = ''unknown'' dans dw.dim_produit afin de ne perdre aucun chiffre d''affaires lors des analyses par catégorie.'
UNION ALL
SELECT
    'Produits dont la catégorie n''a pas de traduction anglaise',
    (SELECT COUNT(*)
     FROM src.olist_products_dataset p
     LEFT JOIN src.product_category_name_translation t
            ON TRIM(p.product_category_name) = TRIM(t.product_category_name)
     WHERE p.product_category_name IS NOT NULL
       AND TRIM(p.product_category_name) <> ''
       AND t.product_category_name_english IS NULL),
    'Appliquer un mapping manuel complémentaire (ex. portateis_cozinha_e_preparadores_de_alimentos_e_cafe -> portable_kitchen_appliances, pc_gamer -> pc_gamer) ou à défaut conserver la catégorie portugaise normalisée.'
UNION ALL
SELECT
    'Commandes avec plusieurs avis clients',
    (SELECT COUNT(*) FROM avis_cmd WHERE nb_avis > 1),
    'Dédoublonner à 1 seule note par commande en conservant l''avis le plus récent (ORDER BY review_creation_date DESC, review_answer_timestamp DESC, review_id DESC) car il reflète le ressenti final du client.'
UNION ALL
SELECT
    'Commandes sans aucun avis client',
    (SELECT COUNT(*) FROM src.olist_orders_dataset o LEFT JOIN avis_cmd a ON o.order_id = a.order_id WHERE a.order_id IS NULL),
    'Conserver dans fact_ventes avec note_client = NULL ; exclure uniquement des calculs de note moyenne et de l''apprentissage supervisé ML.'
UNION ALL
SELECT
    'Commandes avec écart non nul |montant payé - (prix + port)| > 0',
    (SELECT COUNT(*)
     FROM src.olist_orders_dataset o
     INNER JOIN items_cmd i ON o.order_id = i.order_id
     INNER JOIN pay_cmd   p ON o.order_id = p.order_id
     WHERE ABS(p.total_paye - i.total_items_port) > 0),
    'Total brut des écarts de paiement : inclut les micro-écarts <= 0,01 R$ (1 centavo) dus aux arrondis bancaires et au fractionnement des échéances, ainsi que les écarts réels > 0,01 R$.'
UNION ALL
SELECT
    'Commandes avec écart |montant payé - (prix + port)| > 0,01',
    (SELECT COUNT(*)
     FROM src.olist_orders_dataset o
     INNER JOIN items_cmd i ON o.order_id = i.order_id
     INNER JOIN pay_cmd   p ON o.order_id = p.order_id
     WHERE ABS(p.total_paye - i.total_items_port) > 0.01),
    'Tolérance de 0,01 R$ justifiée pour ignorer les simples arrondis au centavo ; pour les écarts significatifs restants (bons d''achat, remises, frais), utiliser SUM(prix) de order_items comme référence officielle du CA et conserver montant_paye_commande à titre informatif.'
UNION ALL
SELECT
    'Commandes sans ligne d''article (order_items)',
    (SELECT COUNT(*) FROM src.olist_orders_dataset o LEFT JOIN items_cmd i ON o.order_id = i.order_id WHERE i.order_id IS NULL),
    'Router ces commandes (généralement annulées/indisponibles avant facturation) dans staging.rejets avec motif ''COMMANDE_SANS_ARTICLE'' afin de préserver le grain article de dw.fact_ventes.'
UNION ALL
SELECT
    'Identifiants client multiples (customer_id vs customer_unique_id)',
    (SELECT COUNT(DISTINCT customer_id) - COUNT(DISTINCT customer_unique_id) FROM src.olist_customers_dataset),
    'Modéliser dw.dim_client au grain customer_unique_id (1 surrogate key par client réel) et résoudre la correspondance customer_id -> customer_unique_id en staging.'
UNION ALL
SELECT
    'Dates incohérentes (livraison antérieure à l''achat) ou montants négatifs',
    (SELECT COUNT(*) FROM src.olist_orders_dataset
     WHERE order_delivered_customer_date IS NOT NULL
       AND order_delivered_customer_date < order_purchase_timestamp)
    + (SELECT COUNT(*) FROM src.olist_order_items_dataset
       WHERE price IS NULL OR price < 0 OR freight_value IS NULL OR freight_value < 0),
    'Router toute ligne à prix/frais négatif ou date impossible dans staging.rejets avec motif explicite et exclure de dw.fact_ventes.';

-- Affichage final du tableau qualité demandé par l'énoncé
SELECT
    audit_id,
    defaut,
    nombre,
    regle_traitement
FROM staging.audit_qualite_resultats
ORDER BY audit_id;
