-- Contrôles en lecture seule pour les huit CSV Olist du projet, après publication.
DO $$
BEGIN
    IF (SELECT count(*) FROM dw.score_mecontentement) <> 13819
       OR (SELECT count(DISTINCT order_id) FROM dw.score_mecontentement) <> 13819
       OR EXISTS (
           SELECT FROM dw.score_mecontentement
           WHERE probabilite IS NULL OR probabilite NOT BETWEEN 0 AND 1
              OR classe_predite IS NULL OR classe_predite NOT IN (0, 1)
              OR date_calcul IS NULL
       ) THEN
        RAISE EXCEPTION 'M4 : volume, grain ou valeurs des scores incorrects';
    END IF;

    IF (
        SELECT count(*) FROM dw.score_mecontentement s
        LEFT JOIN staging.stg_orders o USING (order_id)
        LEFT JOIN src.olist_order_reviews_dataset r
          ON r.order_id = s.order_id AND r.review_score BETWEEN 1 AND 5
         AND r.review_answer_timestamp <= o.order_delivered_customer_date
        WHERE o.order_status IS DISTINCT FROM 'delivered'
           OR o.order_delivered_customer_date IS NULL
           OR o.order_delivered_customer_date < DATE '2018-07-01'
           OR r.order_id IS NOT NULL
    ) > 0 THEN
        RAISE EXCEPTION 'M4 : commande hors période, non livrée ou déjà notée';
    END IF;
    RAISE NOTICE '[PASS] M4 : volume, unicité, valeurs et admissibilité des scores';
END $$;

SELECT classe_predite, count(*) AS commandes, min(probabilite), max(probabilite)
FROM dw.score_mecontentement GROUP BY classe_predite ORDER BY classe_predite;
