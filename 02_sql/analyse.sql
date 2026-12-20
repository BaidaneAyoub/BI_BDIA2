-- M3 | Olist : neuf analyses, CA = prix hors port, toutes lignes du DW.
-- Les mesures au niveau commande sont dédupliquées dans le contexte étudié.
\pset pager off
\echo '1.1 — Ventes mensuelles et croissance'
WITH mensuel AS (
 SELECT d.annee_mois_achat AS mois, SUM(f.prix) AS ca,
 COUNT(DISTINCT f.order_id) AS commandes
 FROM dw.fact_ventes f JOIN dw.v_dim_date_achat d USING(date_achat_sk)
 WHERE d.date_achat IS NOT NULL GROUP BY 1
), calendrier AS (
 SELECT DISTINCT annee_mois_achat AS mois FROM dw.v_dim_date_achat
 WHERE annee_mois_achat BETWEEN (SELECT min(mois) FROM mensuel) AND (SELECT max(mois) FROM mensuel)
), serie AS (
 SELECT c.mois, coalesce(m.ca,0) AS ca, coalesce(m.commandes,0) AS commandes
 FROM calendrier c LEFT JOIN mensuel m USING(mois)
), precedent AS (
 SELECT *, LAG(ca) OVER (ORDER BY mois) AS ca_prec FROM serie
)
SELECT mois, ca, commandes, ROUND(ca/NULLIF(commandes,0),2) AS panier_moyen,
 ROUND(100*(ca-ca_prec)/NULLIF(ca_prec,0),2) AS evolution_pct
FROM precedent ORDER BY mois;

\echo '1.2 — Top 10 catégories'
WITH categories AS (
 SELECT p.categorie_en, SUM(f.prix) AS ca
 FROM dw.fact_ventes f JOIN dw.dim_produit p USING(produit_sk) GROUP BY 1
)
SELECT categorie_en, ca, ROUND(100*ca/NULLIF(SUM(ca) OVER(),0),2) AS part_ca_pct
FROM categories ORDER BY ca DESC,categorie_en LIMIT 10;

\echo '1.3 — CA par État et catégorie (ROLLUP)'
SELECT CASE WHEN GROUPING(g.etat_client)=1 THEN 'TOTAL' ELSE g.etat_client::text END AS etat,
 CASE WHEN GROUPING(p.categorie_en)=1 THEN 'TOTAL' ELSE p.categorie_en END AS categorie,
 SUM(f.prix) AS ca, GROUPING(g.etat_client,p.categorie_en) AS niveau
FROM dw.fact_ventes f JOIN dw.v_dim_geo_client g USING(geo_client_sk)
JOIN dw.dim_produit p USING(produit_sk)
GROUP BY ROLLUP(g.etat_client,p.categorie_en)
ORDER BY GROUPING(g.etat_client),g.etat_client,GROUPING(p.categorie_en),p.categorie_en;

\echo '2.1 — Délai et retard par État client'
WITH commandes AS (
 SELECT f.order_id,g.etat_client,MAX(f.delai_livraison_jours) AS delai,MAX(f.est_en_retard) AS retard
 FROM dw.fact_ventes f JOIN dw.v_dim_geo_client g USING(geo_client_sk)
 GROUP BY 1,2
)
SELECT etat_client, COUNT(*) AS commandes, COUNT(delai) AS delais_connus,
 ROUND(AVG(delai),2) AS delai_moyen_jours, COUNT(retard) AS retards_evaluables,
 SUM(retard) AS commandes_retard,ROUND(100.0*SUM(retard)/NULLIF(COUNT(retard),0),2) AS taux_retard_pct
FROM commandes GROUP BY 1 ORDER BY etat_client;

\echo '2.2 — Top 5 États mal servis (taux de retard)'
WITH commandes AS (
 SELECT f.order_id,g.etat_client,MAX(f.delai_livraison_jours) AS delai,MAX(f.est_en_retard) AS retard
 FROM dw.fact_ventes f JOIN dw.v_dim_geo_client g USING(geo_client_sk)
 WHERE g.etat_client<>'NA' GROUP BY 1,2
)
SELECT etat_client,COUNT(retard) AS effectif, SUM(retard) AS commandes_retard,
 ROUND(AVG(delai),2) AS delai_moyen_jours,
 ROUND(100.0*SUM(retard)/NULLIF(COUNT(retard),0),2) AS taux_retard_pct
FROM commandes GROUP BY 1 HAVING COUNT(retard)>0
ORDER BY SUM(retard)::numeric/COUNT(retard) DESC,COUNT(retard) DESC,etat_client LIMIT 5;

\echo '3.1 — Satisfaction à temps / en retard'
WITH commandes AS (
 SELECT order_id,MAX(est_en_retard) AS retard,MAX(note_client) AS note
 FROM dw.fact_ventes GROUP BY 1
)
SELECT CASE retard WHEN 0 THEN 'À temps' ELSE 'En retard' END AS livraison,
 COUNT(note) AS avis,ROUND(AVG(note),2) AS note_moyenne
FROM commandes WHERE retard IS NOT NULL AND note IS NOT NULL GROUP BY retard ORDER BY retard;

\echo '3.2 — Satisfaction par tranche de retard'
WITH commandes AS (
 SELECT order_id,MAX(retard_jours) AS retard,MAX(note_client) AS note
 FROM dw.fact_ventes GROUP BY 1
), classes AS (
 SELECT CASE WHEN retard<=0 THEN 0 WHEN retard<=3 THEN 1 WHEN retard<=7 THEN 2 ELSE 3 END AS tranche,note
 FROM commandes WHERE retard IS NOT NULL AND note IS NOT NULL
)
SELECT CASE tranche WHEN 0 THEN '0 (à temps ou en avance)' WHEN 1 THEN '1 à 3' WHEN 2 THEN '4 à 7' ELSE '> 7' END AS jours,
 COUNT(*) AS avis,ROUND(AVG(note),2) AS note_moyenne
FROM classes GROUP BY tranche ORDER BY tranche;

\echo '4.1 — Classement vendeur dans son État'
WITH vendeurs AS (
 SELECT v.etat_vendeur,v.seller_id,SUM(f.prix) AS ca,COUNT(DISTINCT f.order_id) AS commandes
 FROM dw.fact_ventes f JOIN dw.dim_vendeur v USING(vendeur_sk)
 WHERE v.vendeur_sk<>-1 GROUP BY 1,2
)
SELECT *,RANK() OVER(PARTITION BY etat_vendeur ORDER BY ca DESC) AS rang
FROM vendeurs ORDER BY etat_vendeur,rang,seller_id;

\echo '4.2 — Vendeurs à surveiller'
WITH commandes AS (
 SELECT v.seller_id,v.etat_vendeur,f.order_id,MAX(f.note_client) AS note
 FROM dw.fact_ventes f JOIN dw.dim_vendeur v USING(vendeur_sk)
 WHERE v.vendeur_sk<>-1 GROUP BY 1,2,3
)
SELECT seller_id,etat_vendeur,COUNT(*) AS commandes,COUNT(note) AS avis,
 ROUND(AVG(note),2) AS note_moyenne
FROM commandes GROUP BY 1,2 HAVING COUNT(*)>=20 AND AVG(note)<3
ORDER BY AVG(note),COUNT(*) DESC,seller_id;
