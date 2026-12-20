-- Une ligne par commande livrée. Les montants sont au grain article,
-- les délais, le paiement et la note sont déjà au grain commande.
WITH commandes AS (
    SELECT f.order_id, min(f.date_achat_sk) AS achat, min(f.date_livraison_sk) AS livraison,
           min(f.delai_livraison_jours) AS delai_livraison,
           min(f.retard_jours) AS retard,  -- négatif si livraison en avance
           sum(f.frais_port) AS frais_port_total, sum(f.prix) AS prix_total,
           count(*) AS nb_articles, count(DISTINCT nullif(f.vendeur_sk, -1)) AS nb_vendeurs,
           min(f.paiement_sk) AS paiement_sk,
           min(f.meme_etat) AS meme_etat,  -- 1 si tous les vendeurs connus sont du même État que le client
           (min(f.note_client) <= 2)::int AS mecontent  -- NULL sans avis
    FROM dw.fact_ventes f
    JOIN dw.dim_statut s USING (statut_sk)
    WHERE s.est_livree
    GROUP BY f.order_id
), categories AS (
    -- Catégorie au plus fort montant cumulé, puis ordre alphabétique en cas d'égalité.
    SELECT DISTINCT ON (f.order_id) f.order_id, p.categorie_en AS categorie_principale
    FROM dw.fact_ventes f
    JOIN dw.dim_produit p USING (produit_sk)
    GROUP BY f.order_id, p.categorie_en
    ORDER BY f.order_id, sum(f.prix) DESC, p.categorie_en
)
SELECT c.order_id, a.date_complete AS date_achat, l.date_complete AS date_livraison,
       c.delai_livraison, c.retard, c.frais_port_total, c.prix_total,
       c.nb_articles, c.nb_vendeurs, cat.categorie_principale,
       p.mode_paiement_principal AS mode_paiement, p.nb_echeances_max AS nb_echeances,
       c.meme_etat, c.mecontent
FROM commandes c
JOIN dw.dim_date a ON a.date_sk = c.achat
JOIN dw.dim_date l ON l.date_sk = c.livraison
JOIN categories cat USING (order_id)
JOIN dw.dim_paiement p USING (paiement_sk)
ORDER BY c.order_id;
