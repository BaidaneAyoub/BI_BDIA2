-- Mesures complémentaires disponibles à la livraison. Ignorer les dates
-- de prise en charge incohérentes ou postérieures à la livraison.
WITH colis AS (
    SELECT f.order_id, count(DISTINCT f.produit_sk) AS nb_produits,
           count(DISTINCT p.categorie_en) AS nb_categories,
           sum(p.poids_g) AS poids_g, sum(p.volume_cm3) AS volume_cm3,
           min(raw.product_description_lenght) AS description_min,
           min(raw.product_name_lenght) AS titre_min,
           min(p.nb_photos) AS photos_min, min(i.shipping_limit_date) AS limite
    FROM dw.fact_ventes f
    JOIN dw.dim_produit p USING (produit_sk)
    LEFT JOIN src.olist_products_dataset raw USING (product_id)
    JOIN staging.stg_order_items i USING (order_id, order_item_id)
    GROUP BY f.order_id
), dates AS (
    SELECT order_id, order_purchase_timestamp AS achat,
           order_delivered_customer_date AS livraison,
           count(*) OVER (PARTITION BY customer_unique_id ORDER BY order_purchase_timestamp
                         RANGE BETWEEN INTERVAL '24 hours' PRECEDING AND CURRENT ROW) AS commandes_24h,
           CASE WHEN order_approved_at BETWEEN order_purchase_timestamp AND order_delivered_customer_date
                THEN order_approved_at END AS approbation,
           CASE WHEN order_delivered_carrier_date BETWEEN order_purchase_timestamp
                     AND order_delivered_customer_date
                THEN order_delivered_carrier_date END AS expedition
    FROM staging.stg_orders
)
SELECT order_id, nb_produits, nb_categories, poids_g, volume_cm3, photos_min,
       description_min, titre_min, commandes_24h,
       extract(epoch FROM approbation - achat)/3600 AS attente_approbation,
       extract(epoch FROM limite - achat)/86400 AS delai_expedition_prevu,
       CASE WHEN expedition >= approbation THEN extract(epoch FROM expedition - approbation)/86400 END AS attente_vendeur,
       extract(epoch FROM expedition - achat)/86400 AS preparation,
       extract(epoch FROM livraison - expedition)/86400 AS transport,
       extract(epoch FROM expedition - limite)/86400 AS retard_expedition,
       extract(isodow FROM livraison) AS jour_livraison,
       extract(hour FROM livraison) AS heure_livraison
FROM colis JOIN dates USING (order_id);
