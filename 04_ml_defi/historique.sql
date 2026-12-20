-- Un avis antérieur par commande. Sa date de réponse détermine quand il
-- devient observable. Jamais de mise à jour avec les avis de validation/test.
WITH premiers AS (
    SELECT DISTINCT ON (order_id) order_id, review_answer_timestamp AS reponse,
           (review_score <= 2)::integer AS negatif, review_score AS note
    FROM src.olist_order_reviews_dataset
    WHERE review_score BETWEEN 1 AND 5 AND review_answer_timestamp < :cutoff
    ORDER BY order_id, review_answer_timestamp, review_id
)
SELECT DISTINCT f.order_id, f.vendeur_sk, f.produit_sk, p.reponse, p.negatif, p.note
FROM dw.fact_ventes f
LEFT JOIN premiers p USING (order_id);
