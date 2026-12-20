-- Tests d'acceptation après le rejeu creation.sql → etl.sql → analyse.sql.
-- Lecture seule. Toute divergence arrête psql avec -v ON_ERROR_STOP=1.
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT FROM staging.reconciliation
        WHERE lus = 112650 AND charges = 112650 AND rejetes = 0 AND ecart_lignes = 0
          AND ca_src = 13591643.70 AND ecart_ca = 0 AND ecart_ca_inexplique = 0
    ) THEN RAISE EXCEPTION 'M2.1 Volumes ou CA incorrects'; END IF;
    RAISE NOTICE '[PASS] M2.1 Réconciliation des lignes et du CA';

    IF EXISTS (
        SELECT FROM src.olist_order_items_dataset i
        FULL JOIN dw.fact_ventes f USING (order_id, order_item_id)
        WHERE i.order_id IS NULL OR f.order_id IS NULL
           OR (i.price, i.freight_value) IS DISTINCT FROM (f.prix, f.frais_port)
    ) OR (SELECT count(DISTINCT order_id) FROM dw.fact_ventes) <> 98666 THEN
        RAISE EXCEPTION 'M2.2 Article perdu, ajouté ou montant modifié';
    END IF;
    RAISE NOTICE '[PASS] M2.2 Grain article, prix et port';

    -- Chaque jointure doit préserver les 112 650 articles, y compris les clés -1.
    IF (SELECT count(*) FROM dw.fact_ventes f
        JOIN dw.dim_date da ON da.date_sk = f.date_achat_sk
        JOIN dw.dim_date dl ON dl.date_sk = f.date_livraison_sk
        JOIN dw.dim_date de ON de.date_sk = f.date_estimee_sk
        JOIN dw.dim_client c USING (client_sk)
        JOIN dw.dim_produit p USING (produit_sk)
        JOIN dw.dim_vendeur v USING (vendeur_sk)
        JOIN dw.dim_geographie gc ON gc.geo_sk = f.geo_client_sk
        JOIN dw.dim_geographie gv ON gv.geo_sk = f.geo_vendeur_sk
        JOIN dw.dim_statut s USING (statut_sk)
        JOIN dw.dim_paiement a USING (paiement_sk)
        WHERE -1 NOT IN (f.client_sk, f.vendeur_sk, f.produit_sk, f.geo_client_sk,
                         f.geo_vendeur_sk, f.statut_sk, f.date_achat_sk, f.date_estimee_sk)
    ) <> 112650 THEN RAISE EXCEPTION 'M2.3 Clé orpheline ou dimension manquante'; END IF;
    RAISE NOTICE '[PASS] M2.3 Dix relations vers les dimensions';

    IF EXISTS (
        SELECT customer_unique_id FROM dw.dim_client GROUP BY 1 HAVING count(*) > 1
        UNION ALL SELECT product_id FROM dw.dim_produit GROUP BY 1 HAVING count(*) > 1
        UNION ALL SELECT seller_id FROM dw.dim_vendeur GROUP BY 1 HAVING count(*) > 1
        UNION ALL SELECT order_status FROM dw.dim_statut GROUP BY 1 HAVING count(*) > 1
        UNION ALL SELECT date_complete::text FROM dw.dim_date GROUP BY 1 HAVING count(*) > 1
        UNION ALL SELECT ville FROM dw.dim_geographie GROUP BY zip_code_prefix, ville, etat HAVING count(*) > 1
        UNION ALL SELECT mode_paiement_principal FROM dw.dim_paiement
                  GROUP BY mode_paiement_principal, nb_echeances_max, est_multi_paiement HAVING count(*) > 1
    ) OR (SELECT count(*) FROM dw.dim_client WHERE client_sk <> -1) <> 96096 THEN
        RAISE EXCEPTION 'M2.4 Doublon de dimension ou nombre de clients incorrect';
    END IF;
    RAISE NOTICE '[PASS] M2.4 Sept dimensions sans doublon';

    IF (
        SELECT count(*) FROM dw.fact_ventes f
        JOIN src.olist_orders_dataset o USING (order_id)
        JOIN src.olist_customers_dataset c USING (customer_id)
        JOIN dw.dim_client dc USING (client_sk)
        JOIN dw.dim_geographie g ON g.geo_sk = f.geo_client_sk
        JOIN dw.dim_date dl ON dl.date_sk = f.date_livraison_sk
        WHERE dc.customer_unique_id = c.customer_unique_id AND g.etat = c.customer_state
          AND g.zip_code_prefix = c.customer_zip_code_prefix
          AND dl.date_complete IS NOT DISTINCT FROM o.order_delivered_customer_date::date
          AND f.delai_livraison_jours IS NOT DISTINCT FROM
              (o.order_delivered_customer_date::date - o.order_purchase_timestamp::date)
          AND f.retard_jours IS NOT DISTINCT FROM
              (o.order_delivered_customer_date::date - o.order_estimated_delivery_date::date)
          AND f.est_en_retard IS NOT DISTINCT FROM (f.retard_jours > 0)::int
    ) <> 112650 THEN RAISE EXCEPTION 'M2.5 Client, adresse ou livraison incorrecte'; END IF;
    RAISE NOTICE '[PASS] M2.5 Adresses historiques, dates manquantes et délais';

    IF (SELECT count(*) FROM dw.dim_produit WHERE categorie_pt = 'sem_categoria' AND categorie_en = 'unknown') <> 610
       OR (SELECT count(*) FROM dw.dim_produit WHERE categorie_pt = 'pc_gamer' AND categorie_en = 'pc_gamer') <> 3
       OR (SELECT count(*) FROM dw.dim_produit WHERE categorie_pt = 'portateis_cozinha_e_preparadores_de_alimentos'
           AND categorie_en = 'portable_kitchen_appliances') <> 10 THEN
        RAISE EXCEPTION 'M2.6 Catégories non traitées';
    END IF;
    RAISE NOTICE '[PASS] M2.6 Catégories manquantes et traductions manuelles';

    IF (
        WITH avis AS (
            SELECT order_id, review_score, row_number() OVER (
                PARTITION BY order_id ORDER BY review_creation_date DESC NULLS LAST,
                review_answer_timestamp DESC NULLS LAST, review_id DESC NULLS LAST
            ) AS rang
            FROM src.olist_order_reviews_dataset
        ), paiements AS (
            SELECT order_id, sum(payment_value) AS total, count(*) > 1 AS multiple
            FROM src.olist_order_payments_dataset GROUP BY order_id
        )
        SELECT count(*) FROM dw.fact_ventes f
        LEFT JOIN avis r ON f.order_id = r.order_id AND r.rang = 1
        LEFT JOIN paiements p ON f.order_id = p.order_id
        JOIN dw.dim_paiement dp USING (paiement_sk)
        WHERE f.note_client IS DISTINCT FROM r.review_score
           OR f.montant_paye_commande IS DISTINCT FROM p.total
           OR (f.paiement_sk = -1) <> (p.order_id IS NULL)
           OR dp.est_multi_paiement <> p.multiple
    ) <> 0 THEN RAISE EXCEPTION 'M2.7 Note ou paiement incorrect'; END IF;
    RAISE NOTICE '[PASS] M2.7 Dernier avis et paiements agrégés';

    -- Vérifier chaque contrôle par son libellé, même si M1 en ajoute ou change l'ordre.
    IF (SELECT count(*) FROM staging.rejets) <> 783
       OR (SELECT count(*) FROM staging.rejets WHERE motif_rejet = 'COMMANDE_SANS_ARTICLE') <> 775
       OR (SELECT count(*) FROM staging.rejets WHERE motif_rejet = 'LIVREE_SANS_DATE') <> 8
       OR EXISTS (
           VALUES
               ('Commandes sans date de livraison (tous statuts)', 2965),
               ('Commandes au statut delivered sans date de livraison', 8),
               ('Produits sans catégorie (NULL ou vide)', 610),
               ('Produits dont la catégorie n''a pas de traduction anglaise', 13),
               ('Commandes avec plusieurs avis clients', 547),
               ('Commandes sans aucun avis client', 768),
               ('Commandes avec écart |montant payé - (prix + port)| > 0,01', 303),
               ('Commandes sans ligne d''article (order_items)', 775),
               ('Identifiants client multiples (customer_id vs customer_unique_id)', 3345),
               ('Dates incohérentes (livraison antérieure à l''achat) ou montants négatifs', 0)
           EXCEPT
           SELECT defaut, min(nombre) FROM staging.audit_qualite_resultats
           GROUP BY defaut HAVING count(*) = 1
       ) THEN
        RAISE EXCEPTION 'M2.8 Vérifier audit et rejets';
    END IF;
    RAISE NOTICE '[PASS] M2.8 Onze contrôles source, 775 commandes sans article et 8 avertissements';
END $$;
