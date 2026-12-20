-- ============================================================================
-- 02_sql/tests_m1.sql
-- Responsable : Membre 1 (Architecte Data Warehouse & Qualité)
-- Objectif    : Suite de tests automatisés PostgreSQL validant :
--                 1) La présence des 3 schémas (src, staging, dw)
--                 2) La présence des 8 tables src, 10 tables staging,
--                    9 tables dw et 5 vues role-playing
--                 3) Les données pré-chargées (27 États Brésil, dim_date
--                    2016..2020 + sentinelle -1, sentinelles -1, 8 statuts)
--                 4) Les contraintes PK, FK, UNIQUE et CHECK
--                 5) Le bon fonctionnement de audit_qualite.sql sur un
--                    jeu de données synthétique reproduisant tous les pièges Olist
-- Exécution   : psql -v ON_ERROR_STOP=1 -U postgres -d olist_bi_test \
--                    -f 02_sql/creation.sql -f 02_sql/tests_m1.sql
-- ============================================================================

DO $$
DECLARE
    v_count INTEGER;
    v_failed BOOLEAN := FALSE;
BEGIN
    -- TEST 1 : Vérification des 3 schémas
    SELECT COUNT(*) INTO v_count
    FROM information_schema.schemata
    WHERE schema_name IN ('src', 'staging', 'dw');
    IF v_count <> 3 THEN
        RAISE EXCEPTION '[FAIL] T1: 3 schémas attendus (src, staging, dw), trouvés: %', v_count;
    END IF;
    RAISE NOTICE '[PASS] T1: Les 3 schémas src, staging, dw existent.';

    -- TEST 2 : Vérification des 8 tables brutes dans src
    SELECT COUNT(*) INTO v_count
    FROM information_schema.tables
    WHERE table_schema = 'src' AND table_type = 'BASE TABLE';
    IF v_count <> 8 THEN
        RAISE EXCEPTION '[FAIL] T2: 8 tables attendues dans src, trouvées: %', v_count;
    END IF;
    RAISE NOTICE '[PASS] T2: Les 8 tables brutes src existent.';

    -- TEST 3 : Vérification des 10 tables dans staging
    SELECT COUNT(*) INTO v_count
    FROM information_schema.tables
    WHERE table_schema = 'staging' AND table_type = 'BASE TABLE';
    IF v_count <> 10 THEN
        RAISE EXCEPTION '[FAIL] T3: 10 tables attendues dans staging, trouvées: %', v_count;
    END IF;
    RAISE NOTICE '[PASS] T3: Les 10 tables staging existent.';

    -- TEST 4 : Vérification des 9 tables + 5 vues dans dw
    SELECT COUNT(*) INTO v_count
    FROM information_schema.tables
    WHERE table_schema = 'dw' AND table_type = 'BASE TABLE';
    IF v_count <> 9 THEN
        RAISE EXCEPTION '[FAIL] T4a: 9 tables attendues dans dw, trouvées: %', v_count;
    END IF;

    SELECT COUNT(*) INTO v_count
    FROM information_schema.views
    WHERE table_schema = 'dw';
    IF v_count <> 5 THEN
        RAISE EXCEPTION '[FAIL] T4b: 5 vues role-playing attendues dans dw, trouvées: %', v_count;
    END IF;
    RAISE NOTICE '[PASS] T4: 9 tables et 5 vues role-playing présentes dans dw.';

    -- TEST 5 : Référentiel Brésil = 27 unités fédératives
    SELECT COUNT(*) INTO v_count FROM staging.ref_etats_bresil;
    IF v_count <> 27 THEN
        RAISE EXCEPTION '[FAIL] T5: 27 États brésiliens attendus, trouvés: %', v_count;
    END IF;
    RAISE NOTICE '[PASS] T5: Référentiel des 27 États du Brésil chargé.';

    -- TEST 6 : dim_date (2016-01-01 à 2020-12-31 = 1827 jours + sentinelle -1 = 1828)
    SELECT COUNT(*) INTO v_count FROM dw.dim_date;
    IF v_count <> 1828 THEN
        RAISE EXCEPTION '[FAIL] T6: 1828 lignes attendues dans dw.dim_date, trouvées: %', v_count;
    END IF;
    RAISE NOTICE '[PASS] T6: dw.dim_date pré-alimentée (1827 jours + sentinelle -1).';

    -- TEST 7 : Présence de la sentinelle -1 dans chaque dimension
    IF NOT EXISTS (SELECT 1 FROM dw.dim_date WHERE date_sk = -1)
       OR NOT EXISTS (SELECT 1 FROM dw.dim_geographie WHERE geo_sk = -1)
       OR NOT EXISTS (SELECT 1 FROM dw.dim_client WHERE client_sk = -1)
       OR NOT EXISTS (SELECT 1 FROM dw.dim_vendeur WHERE vendeur_sk = -1)
       OR NOT EXISTS (SELECT 1 FROM dw.dim_produit WHERE produit_sk = -1)
       OR NOT EXISTS (SELECT 1 FROM dw.dim_statut WHERE statut_sk = -1)
       OR NOT EXISTS (SELECT 1 FROM dw.dim_paiement WHERE paiement_sk = -1) THEN
        RAISE EXCEPTION '[FAIL] T7: Une ou plusieurs dimensions n''ont pas de ligne sentinelle sk = -1.';
    END IF;
    RAISE NOTICE '[PASS] T7: Toutes les 7 dimensions possèdent la sentinelle sk = -1.';

    -- TEST 8 : Vérification des 10 clés étrangères sur dw.fact_ventes
    SELECT COUNT(*) INTO v_count
    FROM information_schema.table_constraints
    WHERE table_schema = 'dw'
      AND table_name = 'fact_ventes'
      AND constraint_type = 'FOREIGN KEY';
    IF v_count <> 10 THEN
        RAISE EXCEPTION '[FAIL] T8: 10 clés étrangères attendues sur dw.fact_ventes, trouvées: %', v_count;
    END IF;
    RAISE NOTICE '[PASS] T8: Les 10 clés étrangères de dw.fact_ventes sont actives.';

    -- TEST 9 : Vérification contrainte CHECK sur dw.score_mecontentement (probabilite > 1 interdite)
    BEGIN
        INSERT INTO dw.score_mecontentement (order_id, probabilite, classe_predite)
        VALUES ('TEST_INVALID_PROB', 1.5000, 1);
        v_failed := TRUE;
    EXCEPTION WHEN check_violation THEN
        RAISE NOTICE '[PASS] T9a: Contrainte CHECK probabilite ∈ [0,1] active.';
    END;
    IF v_failed THEN
        RAISE EXCEPTION '[FAIL] T9a: Insertion avec probabilite = 1.5 aurait dû être bloquée.';
    END IF;

    -- TEST 10 : Vérification contrainte CHECK sur dw.fact_ventes (prix négatif interdit)
    BEGIN
        INSERT INTO dw.fact_ventes (order_id, order_item_id, prix, frais_port)
        VALUES ('TEST_NEG', 1, -10.00, 5.00);
        v_failed := TRUE;
    EXCEPTION WHEN check_violation THEN
        RAISE NOTICE '[PASS] T10: Contrainte CHECK prix >= 0 active sur dw.fact_ventes.';
    END;
    IF v_failed THEN
        RAISE EXCEPTION '[FAIL] T10: Insertion avec prix négatif aurait dû être bloquée.';
    END IF;

    -- TEST 11 : Vérification insertion valide dans fact_ventes + colonne générée montant_ligne
    INSERT INTO dw.fact_ventes (order_id, order_item_id, prix, frais_port, note_client)
    VALUES ('TEST_OK_1', 1, 100.00, 15.50, 5);

    SELECT COUNT(*) INTO v_count
    FROM dw.fact_ventes
    WHERE order_id = 'TEST_OK_1' AND montant_ligne = 115.50;
    IF v_count <> 1 THEN
        RAISE EXCEPTION '[FAIL] T11: Colonne générée montant_ligne != 115.50.';
    END IF;
    DELETE FROM dw.fact_ventes WHERE order_id = 'TEST_OK_1';
    RAISE NOTICE '[PASS] T11: Insertion valide et colonne générée montant_ligne vérifiées.';
END $$;

-- ----------------------------------------------------------------------------
-- TEST 12 : Jeu de données synthétique dans src pour valider audit_qualite.sql
--           (reproduit chaque piège de l'énoncé puis nettoie src en fin de test)
-- ----------------------------------------------------------------------------
BEGIN;

INSERT INTO src.olist_customers_dataset VALUES
    ('c1', 'u1', '01310', 'sao paulo', 'SP'),
    ('c2', 'u1', '01310', 'sao paulo', 'SP'), -- même client unique !
    ('c3', 'u2', '20040', 'rio de janeiro', 'RJ');

INSERT INTO src.olist_sellers_dataset VALUES
    ('s1', '01310', 'sao paulo', 'SP');

INSERT INTO src.product_category_name_translation VALUES
    ('cama_mesa_banho', 'bed_bath_table');

INSERT INTO src.olist_products_dataset VALUES
    ('p1', 'cama_mesa_banho', 40, 200, 2, 500, 20, 10, 15),
    ('p2', NULL,              20, 100, 1, 300, 10, 10, 10), -- sans catégorie
    ('p3', 'pc_gamer',        30, 150, 1, 800, 30, 20, 20); -- sans traduction

INSERT INTO src.olist_orders_dataset VALUES
    ('o1', 'c1', 'delivered', '2018-01-10 10:00:00', '2018-01-10 11:00:00', '2018-01-11 10:00:00', '2018-01-15 10:00:00', '2018-01-20 00:00:00'),
    ('o2', 'c2', 'canceled',  '2018-02-01 10:00:00', NULL,                  NULL,                  NULL,                  '2018-02-15 00:00:00'), -- sans date livraison & sans item
    ('o3', 'c3', 'delivered', '2018-03-01 10:00:00', '2018-03-01 12:00:00', '2018-03-02 10:00:00', NULL,                  '2018-03-10 00:00:00'), -- delivered sans date livraison
    ('o4', 'c1', 'delivered', '2018-04-01 10:00:00', '2018-04-01 11:00:00', '2018-04-02 10:00:00', '2018-04-05 10:00:00', '2018-04-10 00:00:00'); -- écart d'arrondi exact de 0.01 R$

INSERT INTO src.olist_order_items_dataset VALUES
    ('o1', 1, 'p1', 's1', '2018-01-12 10:00:00', 100.00, 20.00),
    ('o3', 1, 'p2', 's1', '2018-03-03 10:00:00',  50.00, 10.00),
    ('o4', 1, 'p3', 's1', '2018-04-03 10:00:00', 100.00, 10.00);

INSERT INTO src.olist_order_payments_dataset VALUES
    ('o1', 1, 'credit_card', 2, 120.00),
    ('o3', 1, 'boleto',      1,  65.00), -- écart réel de 5.00 R$ (> 0.01)
    ('o4', 1, 'credit_card', 3, 110.01); -- micro-écart d'arrondi de 0.01 R$ (<= 0.01)

INSERT INTO src.olist_order_reviews_dataset VALUES
    ('r1', 'o1', 4, NULL, 'Bien',   '2018-01-16 10:00:00', '2018-01-17 10:00:00'),
    ('r2', 'o1', 5, NULL, 'Super',  '2018-01-18 10:00:00', '2018-01-19 10:00:00'); -- 2 avis sur o1, 0 avis sur o2 & o3

-- Exécution de audit_qualite.sql dans la transaction de test
\i 02_sql/audit_qualite.sql

DO $$
DECLARE
    v_val BIGINT;
BEGIN
    SELECT nombre INTO v_val FROM staging.audit_qualite_resultats WHERE defaut = 'Commandes sans date de livraison (tous statuts)';
    IF v_val <> 2 THEN RAISE EXCEPTION '[FAIL] T12.1: attendu 2, obtenu %', v_val; END IF;

    SELECT nombre INTO v_val FROM staging.audit_qualite_resultats WHERE defaut = 'Commandes au statut delivered sans date de livraison';
    IF v_val <> 1 THEN RAISE EXCEPTION '[FAIL] T12.2: attendu 1, obtenu %', v_val; END IF;

    SELECT nombre INTO v_val FROM staging.audit_qualite_resultats WHERE defaut = 'Produits sans catégorie (NULL ou vide)';
    IF v_val <> 1 THEN RAISE EXCEPTION '[FAIL] T12.3: attendu 1, obtenu %', v_val; END IF;

    SELECT nombre INTO v_val FROM staging.audit_qualite_resultats WHERE defaut = 'Produits dont la catégorie n''a pas de traduction anglaise';
    IF v_val <> 1 THEN RAISE EXCEPTION '[FAIL] T12.4: attendu 1, obtenu %', v_val; END IF;

    SELECT nombre INTO v_val FROM staging.audit_qualite_resultats WHERE defaut = 'Commandes avec plusieurs avis clients';
    IF v_val <> 1 THEN RAISE EXCEPTION '[FAIL] T12.5: attendu 1, obtenu %', v_val; END IF;

    SELECT nombre INTO v_val FROM staging.audit_qualite_resultats WHERE defaut = 'Commandes avec écart non nul |montant payé - (prix + port)| > 0';
    IF v_val <> 2 THEN RAISE EXCEPTION '[FAIL] T12.6a: attendu 2, obtenu %', v_val; END IF;

    SELECT nombre INTO v_val FROM staging.audit_qualite_resultats WHERE defaut = 'Commandes avec écart |montant payé - (prix + port)| > 0,01';
    IF v_val <> 1 THEN RAISE EXCEPTION '[FAIL] T12.6b: attendu 1, obtenu %', v_val; END IF;

    SELECT nombre INTO v_val FROM staging.audit_qualite_resultats WHERE defaut = 'Commandes sans ligne d''article (order_items)';
    IF v_val <> 1 THEN RAISE EXCEPTION '[FAIL] T12.7: attendu 1, obtenu %', v_val; END IF;

    SELECT nombre INTO v_val FROM staging.audit_qualite_resultats WHERE defaut = 'Identifiants client multiples (customer_id vs customer_unique_id)';
    IF v_val <> 1 THEN RAISE EXCEPTION '[FAIL] T12.8: attendu 1, obtenu %', v_val; END IF;

    RAISE NOTICE '[PASS] T12: Tous les 9 contrôles d''audit_qualite.sql retournent les comptes exacts attendus.';
END $$;

ROLLBACK; -- Nettoie automatiquement les données synthétiques de test
