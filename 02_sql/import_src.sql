-- À lancer avec psql depuis la racine du dépôt. Les chemins sont côté client.
-- Les huit remplacements sont atomiques, y compris si un CSV manque.
\set ON_ERROR_STOP on
BEGIN;
SET LOCAL datestyle = 'ISO, YMD';
TRUNCATE src.olist_orders_dataset, src.olist_order_items_dataset,
         src.olist_order_payments_dataset, src.olist_order_reviews_dataset,
         src.olist_customers_dataset, src.olist_sellers_dataset,
         src.olist_products_dataset, src.product_category_name_translation;

\copy src.olist_orders_dataset FROM 'data/raw/olist_orders_dataset.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8')
\copy src.olist_order_items_dataset FROM 'data/raw/olist_order_items_dataset.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8')
\copy src.olist_order_payments_dataset FROM 'data/raw/olist_order_payments_dataset.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8')
\copy src.olist_order_reviews_dataset FROM 'data/raw/olist_order_reviews_dataset.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8')
\copy src.olist_customers_dataset FROM 'data/raw/olist_customers_dataset.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8')
\copy src.olist_sellers_dataset FROM 'data/raw/olist_sellers_dataset.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8')
\copy src.olist_products_dataset FROM 'data/raw/olist_products_dataset.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8')
\copy src.product_category_name_translation FROM 'data/raw/product_category_name_translation.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8')

-- Volumes de la version Kaggle utilisée par l'équipe. Détecte une copie tronquée.
DO $$
BEGIN
    IF (SELECT count(*) FROM src.olist_orders_dataset) <> 99441
       OR (SELECT count(*) FROM src.olist_order_items_dataset) <> 112650
       OR (SELECT count(*) FROM src.olist_order_payments_dataset) <> 103886
       OR (SELECT count(*) FROM src.olist_order_reviews_dataset) <> 99224
       OR (SELECT count(*) FROM src.olist_customers_dataset) <> 99441
       OR (SELECT count(*) FROM src.olist_sellers_dataset) <> 3095
       OR (SELECT count(*) FROM src.olist_products_dataset) <> 32951
       OR (SELECT count(*) FROM src.product_category_name_translation) <> 71 THEN
        RAISE EXCEPTION 'Volumes inattendus. Vérifier les huit CSV Olist avant de remplacer src.';
    END IF;
END $$;
COMMIT;
