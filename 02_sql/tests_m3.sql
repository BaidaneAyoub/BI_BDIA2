-- Tests M3 sur Olist complet (en lecture seule), vérifiés après tests_m2.sql.
DO $$
DECLARE
 n bigint; ca numeric; late bigint; evaluable bigint; avg_note numeric; avg_delay numeric;
BEGIN
 SELECT count(DISTINCT order_id),sum(prix) INTO n,ca FROM dw.fact_ventes;
 IF n<>98666 OR ca<>13591643.70 THEN RAISE EXCEPTION 'M3.1 CA ou commandes'; END IF;
 RAISE NOTICE '[PASS] M3.1 CA et commandes';
 WITH c AS (SELECT order_id,max(est_en_retard) AS retard,max(note_client) AS note,max(delai_livraison_jours) AS delai FROM dw.fact_ventes GROUP BY 1)
 SELECT sum(retard),count(retard),avg(note),avg(delai) INTO late,evaluable,avg_note,avg_delay FROM c;
 IF late<>6535 OR evaluable<>96476 OR round(avg_note,4)<>4.1045 OR round(avg_delay,4)<>12.4973
 THEN RAISE EXCEPTION 'M3.2 Indicateurs commande'; END IF;
 RAISE NOTICE '[PASS] M3.2 Dédoublonnage et indicateurs commande';
 IF EXISTS (SELECT order_id FROM dw.fact_ventes GROUP BY order_id
   HAVING count(DISTINCT note_client)>1 OR count(DISTINCT est_en_retard)>1 OR count(DISTINCT retard_jours)>1
   OR count(DISTINCT delai_livraison_jours)>1 OR count(DISTINCT geo_client_sk)>1)
 THEN RAISE EXCEPTION 'M3.3 Valeur commande incohérente'; END IF;
 RAISE NOTICE '[PASS] M3.3 Cohérence intra-commande';
 WITH c AS (SELECT vendeur_sk,order_id,max(note_client) AS note FROM dw.fact_ventes WHERE vendeur_sk<>-1 GROUP BY 1,2),
 v AS (SELECT vendeur_sk FROM c GROUP BY vendeur_sk HAVING count(*)>=20 AND avg(note)<3)
 SELECT count(*) INTO n FROM v;
 IF n<>7 THEN RAISE EXCEPTION 'M3.4 Vendeurs surveillés'; END IF;
 RAISE NOTICE '[PASS] M3.4 Sept vendeurs à surveiller';
 IF EXISTS (SELECT FROM dw.score_mecontentement WHERE probabilite NOT BETWEEN 0 AND 1 OR classe_predite NOT IN (0,1))
 THEN RAISE EXCEPTION 'M3.5 Scores invalides'; END IF;
 RAISE NOTICE '[PASS] M3.5 Format des scores (table vide acceptée avant M4)';
END $$;
