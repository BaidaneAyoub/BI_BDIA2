-- ============================================================================
-- 02_sql/creation.sql
-- Responsable : Membre 1 (Architecte Data Warehouse & Qualité)
-- Projet      : BI_BDIA2 — Piloter une place de marché en ligne (Olist)
-- Objectif    : Créer l'architecture complète PostgreSQL en 3 schémas :
--                 1) src     : 8 tables brutes fidèles aux CSV Kaggle Olist
--                 2) staging : tables de préparation, référentiel Brésil, rejets, audit
--                 3) dw      : schéma en étoile (7 dimensions, fact_ventes, vues
--                              role-playing, index, et dw.score_mecontentement)
-- Rejouable   : OUI — exécutable sur une base PostgreSQL neuve ou existante.
-- ============================================================================

BEGIN;

-- ----------------------------------------------------------------------------
-- 0. RÉINITIALISATION PROPRE DES SCHÉMAS (idempotence)
-- ----------------------------------------------------------------------------
DROP SCHEMA IF EXISTS dw CASCADE;
DROP SCHEMA IF EXISTS staging CASCADE;
DROP SCHEMA IF EXISTS src CASCADE;

CREATE SCHEMA src;
CREATE SCHEMA staging;
CREATE SCHEMA dw;

-- ============================================================================
-- 1. SCHÉMA SRC (DONNÉES BRUTES KAGGLE OLIST)
--    Aucune contrainte PK/FK stricte ici afin d'absorber 100 % des lignes
--    brutes (doublons, NULL, anomalies) pour l'audit qualité et les rejets.
-- ============================================================================

CREATE TABLE src.olist_orders_dataset (
    order_id                       VARCHAR(50),
    customer_id                    VARCHAR(50),
    order_status                   VARCHAR(30),
    order_purchase_timestamp       TIMESTAMP,
    order_approved_at              TIMESTAMP,
    order_delivered_carrier_date   TIMESTAMP,
    order_delivered_customer_date  TIMESTAMP,
    order_estimated_delivery_date  TIMESTAMP
);

CREATE TABLE src.olist_order_items_dataset (
    order_id             VARCHAR(50),
    order_item_id        INTEGER,
    product_id           VARCHAR(50),
    seller_id            VARCHAR(50),
    shipping_limit_date  TIMESTAMP,
    price                NUMERIC(12, 2),
    freight_value        NUMERIC(12, 2)
);

CREATE TABLE src.olist_order_payments_dataset (
    order_id              VARCHAR(50),
    payment_sequential    INTEGER,
    payment_type          VARCHAR(40),
    payment_installments  INTEGER,
    payment_value         NUMERIC(12, 2)
);

CREATE TABLE src.olist_order_reviews_dataset (
    review_id                VARCHAR(50),
    order_id                 VARCHAR(50),
    review_score             SMALLINT,
    review_comment_title     TEXT,
    review_comment_message   TEXT,
    review_creation_date     TIMESTAMP,
    review_answer_timestamp  TIMESTAMP
);

CREATE TABLE src.olist_customers_dataset (
    customer_id               VARCHAR(50),
    customer_unique_id        VARCHAR(50),
    customer_zip_code_prefix  VARCHAR(10),
    customer_city             VARCHAR(100),
    customer_state            CHAR(2)
);

CREATE TABLE src.olist_sellers_dataset (
    seller_id               VARCHAR(50),
    seller_zip_code_prefix  VARCHAR(10),
    seller_city             VARCHAR(100),
    seller_state            CHAR(2)
);

-- Attention : les colonnes Kaggle originales comportent la faute "lenght"
CREATE TABLE src.olist_products_dataset (
    product_id                  VARCHAR(50),
    product_category_name       VARCHAR(100),
    product_name_lenght         NUMERIC(10, 2),
    product_description_lenght  NUMERIC(10, 2),
    product_photos_qty          NUMERIC(10, 2),
    product_weight_g            NUMERIC(12, 2),
    product_length_cm           NUMERIC(10, 2),
    product_height_cm           NUMERIC(10, 2),
    product_width_cm            NUMERIC(10, 2)
);

CREATE TABLE src.product_category_name_translation (
    product_category_name          VARCHAR(100),
    product_category_name_english  VARCHAR(100)
);

-- ============================================================================
-- 2. SCHÉMA STAGING (PRÉPARATION, RÉFÉRENTIEL, REJETS & AUDIT QUALITÉ)
-- ============================================================================

-- Référentiel officiel des 27 unités fédératives du Brésil (26 États + DF)
CREATE TABLE staging.ref_etats_bresil (
    etat           CHAR(2) PRIMARY KEY,
    nom_etat       VARCHAR(60) NOT NULL,
    region_bresil  VARCHAR(30) NOT NULL
);

INSERT INTO staging.ref_etats_bresil (etat, nom_etat, region_bresil) VALUES
    ('AC', 'Acre',                'Norte'),
    ('AL', 'Alagoas',             'Nordeste'),
    ('AP', 'Amapá',               'Norte'),
    ('AM', 'Amazonas',            'Norte'),
    ('BA', 'Bahia',               'Nordeste'),
    ('CE', 'Ceará',               'Nordeste'),
    ('DF', 'Distrito Federal',    'Centro-Oeste'),
    ('ES', 'Espírito Santo',      'Sudeste'),
    ('GO', 'Goiás',               'Centro-Oeste'),
    ('MA', 'Maranhão',            'Nordeste'),
    ('MT', 'Mato Grosso',         'Centro-Oeste'),
    ('MS', 'Mato Grosso do Sul',  'Centro-Oeste'),
    ('MG', 'Minas Gerais',        'Sudeste'),
    ('PA', 'Pará',                'Norte'),
    ('PB', 'Paraíba',             'Nordeste'),
    ('PR', 'Paraná',              'Sul'),
    ('PE', 'Pernambuco',          'Nordeste'),
    ('PI', 'Piauí',               'Nordeste'),
    ('RJ', 'Rio de Janeiro',      'Sudeste'),
    ('RN', 'Rio Grande do Norte', 'Nordeste'),
    ('RS', 'Rio Grande do Sul',   'Sul'),
    ('RO', 'Rondônia',            'Norte'),
    ('RR', 'Roraima',             'Norte'),
    ('SC', 'Santa Catarina',      'Sul'),
    ('SP', 'São Paulo',           'Sudeste'),
    ('SE', 'Sergipe',             'Nordeste'),
    ('TO', 'Tocantins',           'Norte');

-- Table centrale des lignes rejetées lors de l'ETL
CREATE TABLE staging.rejets (
    rejet_id      BIGSERIAL PRIMARY KEY,
    table_source  VARCHAR(80) NOT NULL,
    cle_metier    VARCHAR(120),
    motif_rejet   VARCHAR(255) NOT NULL,
    details       JSONB,
    date_rejet    TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- Table d'archivage des résultats de l'audit qualité (défaut / nombre / règle)
CREATE TABLE staging.audit_qualite_resultats (
    audit_id          SERIAL PRIMARY KEY,
    defaut            VARCHAR(180) NOT NULL,
    nombre            BIGINT NOT NULL,
    regle_traitement  TEXT NOT NULL,
    date_audit        TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- Tables de préparation intermédiaires (alimentées par 02_sql/etl.sql)
CREATE TABLE staging.stg_orders (
    order_id                       VARCHAR(50) PRIMARY KEY,
    customer_id                    VARCHAR(50) NOT NULL,
    customer_unique_id             VARCHAR(50),
    order_status                   VARCHAR(30) NOT NULL,
    order_purchase_timestamp       TIMESTAMP NOT NULL,
    order_approved_at              TIMESTAMP,
    order_delivered_carrier_date   TIMESTAMP,
    order_delivered_customer_date  TIMESTAMP,
    order_estimated_delivery_date  TIMESTAMP,
    delai_livraison_jours          NUMERIC(8, 2),
    retard_jours                   NUMERIC(8, 2),
    est_en_retard                  SMALLINT CHECK (est_en_retard IS NULL OR est_en_retard IN (0, 1))
);

CREATE TABLE staging.stg_order_items (
    order_id             VARCHAR(50) NOT NULL,
    order_item_id        INTEGER NOT NULL,
    product_id           VARCHAR(50) NOT NULL,
    seller_id            VARCHAR(50) NOT NULL,
    shipping_limit_date  TIMESTAMP,
    price                NUMERIC(10, 2) NOT NULL CHECK (price >= 0),
    freight_value        NUMERIC(10, 2) NOT NULL CHECK (freight_value >= 0),
    PRIMARY KEY (order_id, order_item_id)
);

CREATE TABLE staging.stg_payments_agg (
    order_id                 VARCHAR(50) PRIMARY KEY,
    mode_paiement_principal  VARCHAR(40) NOT NULL,
    nb_paiements             INTEGER NOT NULL CHECK (nb_paiements >= 1),
    nb_echeances_max         INTEGER NOT NULL CHECK (nb_echeances_max >= 0),
    est_multi_paiement       BOOLEAN NOT NULL,
    montant_paye_total       NUMERIC(12, 2) NOT NULL CHECK (montant_paye_total >= 0)
);

CREATE TABLE staging.stg_reviews_dedup (
    order_id              VARCHAR(50) PRIMARY KEY,
    review_id             VARCHAR(50),
    note_client           SMALLINT NOT NULL CHECK (note_client BETWEEN 1 AND 5),
    nb_avis_source        INTEGER NOT NULL CHECK (nb_avis_source >= 1),
    review_creation_date  TIMESTAMP
);

CREATE TABLE staging.stg_products_clean (
    product_id    VARCHAR(50) PRIMARY KEY,
    categorie_pt  VARCHAR(100),
    categorie_en  VARCHAR(100) NOT NULL,
    poids_g       NUMERIC(10, 2),
    longueur_cm   NUMERIC(8, 2),
    hauteur_cm    NUMERIC(8, 2),
    largeur_cm    NUMERIC(8, 2),
    volume_cm3    NUMERIC(14, 2),
    nb_photos     INTEGER
);

CREATE TABLE staging.stg_customers_clean (
    customer_unique_id  VARCHAR(50) PRIMARY KEY,
    zip_code_prefix     VARCHAR(10),
    ville_client        VARCHAR(100),
    etat_client         CHAR(2)
);

CREATE TABLE staging.stg_sellers_clean (
    seller_id        VARCHAR(50) PRIMARY KEY,
    zip_code_prefix  VARCHAR(10),
    ville_vendeur    VARCHAR(100),
    etat_vendeur     CHAR(2)
);

-- ============================================================================
-- 3. SCHÉMA DW (ENTREPÔT DE DONNÉES — SCHÉMA EN ÉTOILE)
-- ============================================================================

-- 3.1 Dimension Date (Role-Playing : achat, livraison, date estimée)
CREATE TABLE dw.dim_date (
    date_sk        INTEGER PRIMARY KEY,         -- Format YYYYMMDD, ou -1 si inconnue
    date_complete  DATE UNIQUE,                 -- NULL uniquement pour la sentinelle -1
    annee          SMALLINT,
    trimestre      SMALLINT CHECK (trimestre IS NULL OR trimestre BETWEEN 1 AND 4),
    mois           SMALLINT CHECK (mois IS NULL OR mois BETWEEN 1 AND 12),
    nom_mois       VARCHAR(20),
    annee_mois     CHAR(7),                     -- Format 'YYYY-MM'
    semaine        SMALLINT CHECK (semaine IS NULL OR semaine BETWEEN 1 AND 53),
    jour           SMALLINT CHECK (jour IS NULL OR jour BETWEEN 1 AND 31),
    jour_semaine   SMALLINT CHECK (jour_semaine IS NULL OR jour_semaine BETWEEN 1 AND 7),
    nom_jour       VARCHAR(20),
    est_weekend    BOOLEAN
);

-- Ligne sentinelle pour dates absentes (ex. commande annulée ou non livrée)
INSERT INTO dw.dim_date (
    date_sk, date_complete, annee, trimestre, mois, nom_mois,
    annee_mois, semaine, jour, jour_semaine, nom_jour, est_weekend
) VALUES (
    -1, NULL, NULL, NULL, NULL, 'Inconnue',
    NULL, NULL, NULL, NULL, 'Inconnu', NULL
);

-- Pré-alimentation complète du calendrier (2016-01-01 à 2020-12-31)
INSERT INTO dw.dim_date (
    date_sk, date_complete, annee, trimestre, mois, nom_mois,
    annee_mois, semaine, jour, jour_semaine, nom_jour, est_weekend
)
SELECT
    TO_CHAR(d, 'YYYYMMDD')::INTEGER AS date_sk,
    d::DATE AS date_complete,
    EXTRACT(YEAR FROM d)::SMALLINT AS annee,
    EXTRACT(QUARTER FROM d)::SMALLINT AS trimestre,
    EXTRACT(MONTH FROM d)::SMALLINT AS mois,
    (ARRAY[
        'Janvier', 'Février', 'Mars', 'Avril', 'Mai', 'Juin',
        'Juillet', 'Août', 'Septembre', 'Octobre', 'Novembre', 'Décembre'
    ])[EXTRACT(MONTH FROM d)::INT] AS nom_mois,
    TO_CHAR(d, 'YYYY-MM') AS annee_mois,
    EXTRACT(WEEK FROM d)::SMALLINT AS semaine,
    EXTRACT(DAY FROM d)::SMALLINT AS jour,
    EXTRACT(ISODOW FROM d)::SMALLINT AS jour_semaine,
    (ARRAY[
        'Lundi', 'Mardi', 'Mercredi', 'Jeudi', 'Vendredi', 'Samedi', 'Dimanche'
    ])[EXTRACT(ISODOW FROM d)::INT] AS nom_jour,
    (EXTRACT(ISODOW FROM d) IN (6, 7)) AS est_weekend
FROM GENERATE_SERIES('2016-01-01'::DATE, '2020-12-31'::DATE, INTERVAL '1 day') AS gs(d);

-- 3.2 Dimension Géographie (Role-Playing : client et vendeur)
CREATE TABLE dw.dim_geographie (
    geo_sk           SERIAL PRIMARY KEY,
    zip_code_prefix  VARCHAR(10) NOT NULL,
    ville            VARCHAR(100) NOT NULL,
    etat             CHAR(2) NOT NULL,
    nom_etat         VARCHAR(60) NOT NULL,
    region_bresil    VARCHAR(30) NOT NULL,
    CONSTRAINT uq_dim_geographie UNIQUE (zip_code_prefix, ville, etat)
);

INSERT INTO dw.dim_geographie (geo_sk, zip_code_prefix, ville, etat, nom_etat, region_bresil)
VALUES (-1, '00000', 'inconnue', 'NA', 'Inconnu', 'Inconnue');

-- 3.3 Dimension Client (1 ligne par client unique : customer_unique_id)
CREATE TABLE dw.dim_client (
    client_sk           SERIAL PRIMARY KEY,
    customer_unique_id  VARCHAR(50) NOT NULL UNIQUE,
    zip_code_prefix     VARCHAR(10),
    ville_client        VARCHAR(100),
    etat_client         CHAR(2)
);

INSERT INTO dw.dim_client (client_sk, customer_unique_id, zip_code_prefix, ville_client, etat_client)
VALUES (-1, 'UNKNOWN', '00000', 'inconnue', 'NA');

-- 3.4 Dimension Vendeur
CREATE TABLE dw.dim_vendeur (
    vendeur_sk       SERIAL PRIMARY KEY,
    seller_id        VARCHAR(50) NOT NULL UNIQUE,
    zip_code_prefix  VARCHAR(10),
    ville_vendeur    VARCHAR(100),
    etat_vendeur     CHAR(2)
);

INSERT INTO dw.dim_vendeur (vendeur_sk, seller_id, zip_code_prefix, ville_vendeur, etat_vendeur)
VALUES (-1, 'UNKNOWN', '00000', 'inconnue', 'NA');

-- 3.5 Dimension Produit (catégories traduites en anglais)
CREATE TABLE dw.dim_produit (
    produit_sk    SERIAL PRIMARY KEY,
    product_id    VARCHAR(50) NOT NULL UNIQUE,
    categorie_pt  VARCHAR(100),
    categorie_en  VARCHAR(100) NOT NULL DEFAULT 'unknown',
    poids_g       NUMERIC(10, 2) CHECK (poids_g IS NULL OR poids_g >= 0),
    longueur_cm   NUMERIC(8, 2)  CHECK (longueur_cm IS NULL OR longueur_cm >= 0),
    hauteur_cm    NUMERIC(8, 2)  CHECK (hauteur_cm IS NULL OR hauteur_cm >= 0),
    largeur_cm    NUMERIC(8, 2)  CHECK (largeur_cm IS NULL OR largeur_cm >= 0),
    volume_cm3    NUMERIC(14, 2) CHECK (volume_cm3 IS NULL OR volume_cm3 >= 0),
    nb_photos     INTEGER        CHECK (nb_photos IS NULL OR nb_photos >= 0)
);

INSERT INTO dw.dim_produit (produit_sk, product_id, categorie_pt, categorie_en)
VALUES (-1, 'UNKNOWN', 'inconnu', 'unknown');

-- 3.6 Dimension Statut de Commande
CREATE TABLE dw.dim_statut (
    statut_sk     SERIAL PRIMARY KEY,
    order_status  VARCHAR(30) NOT NULL UNIQUE,
    libelle_fr    VARCHAR(60) NOT NULL,
    est_livree    BOOLEAN NOT NULL DEFAULT FALSE,
    est_annulee   BOOLEAN NOT NULL DEFAULT FALSE
);

INSERT INTO dw.dim_statut (statut_sk, order_status, libelle_fr, est_livree, est_annulee) VALUES
    (-1, 'unknown',     'Inconnu',      FALSE, FALSE);

INSERT INTO dw.dim_statut (order_status, libelle_fr, est_livree, est_annulee) VALUES
    ('delivered',   'Livrée',       TRUE,  FALSE),
    ('shipped',     'Expédiée',     FALSE, FALSE),
    ('canceled',    'Annulée',      FALSE, TRUE),
    ('unavailable', 'Indisponible', FALSE, TRUE),
    ('invoiced',    'Facturée',     FALSE, FALSE),
    ('processing',  'En traitement',FALSE, FALSE),
    ('created',     'Créée',        FALSE, FALSE),
    ('approved',    'Approuvée',    FALSE, FALSE);

-- 3.7 Dimension Paiement (profil paiement de la commande — utile BI & Défi IA)
CREATE TABLE dw.dim_paiement (
    paiement_sk              SERIAL PRIMARY KEY,
    mode_paiement_principal  VARCHAR(40) NOT NULL,
    nb_echeances_max         INTEGER NOT NULL DEFAULT 1 CHECK (nb_echeances_max >= 0),
    est_multi_paiement       BOOLEAN NOT NULL DEFAULT FALSE,
    CONSTRAINT uq_dim_paiement UNIQUE (mode_paiement_principal, nb_echeances_max, est_multi_paiement)
);

INSERT INTO dw.dim_paiement (paiement_sk, mode_paiement_principal, nb_echeances_max, est_multi_paiement)
VALUES (-1, 'unknown', 0, FALSE);

-- 3.8 Table de Faits Centrale : dw.fact_ventes
--     Grain : 1 ligne par article commandé (order_id, order_item_id)
CREATE TABLE dw.fact_ventes (
    vente_sk               BIGSERIAL PRIMARY KEY,

    -- Clés étrangères vers les dimensions (Role-playing sur date ×3 et geo ×2)
    date_achat_sk          INTEGER NOT NULL DEFAULT -1,
    date_livraison_sk      INTEGER NOT NULL DEFAULT -1,
    date_estimee_sk        INTEGER NOT NULL DEFAULT -1,
    client_sk              INTEGER NOT NULL DEFAULT -1,
    vendeur_sk             INTEGER NOT NULL DEFAULT -1,
    produit_sk             INTEGER NOT NULL DEFAULT -1,
    geo_client_sk          INTEGER NOT NULL DEFAULT -1,
    geo_vendeur_sk         INTEGER NOT NULL DEFAULT -1,
    statut_sk              INTEGER NOT NULL DEFAULT -1,
    paiement_sk            INTEGER NOT NULL DEFAULT -1,

    -- Clés dégénérées (garantissent le grain et le dédoublonnage par commande)
    order_id               VARCHAR(50) NOT NULL,
    order_item_id          INTEGER NOT NULL CHECK (order_item_id >= 1),

    -- Mesures additives (niveau article)
    prix                   NUMERIC(10, 2) NOT NULL CHECK (prix >= 0),
    frais_port             NUMERIC(10, 2) NOT NULL CHECK (frais_port >= 0),
    montant_ligne          NUMERIC(12, 2) GENERATED ALWAYS AS (prix + frais_port) STORED,
    quantite               SMALLINT NOT NULL DEFAULT 1 CHECK (quantite > 0),

    -- Mesures non-additives / niveau commande (dédoublonner sur order_id avant AVG/SUM)
    delai_livraison_jours  NUMERIC(8, 2),
    retard_jours           NUMERIC(8, 2),
    est_en_retard          SMALLINT CHECK (est_en_retard IS NULL OR est_en_retard IN (0, 1)),
    note_client            SMALLINT CHECK (note_client IS NULL OR note_client BETWEEN 1 AND 5),
    meme_etat              SMALLINT CHECK (meme_etat IS NULL OR meme_etat IN (0, 1)),
    montant_paye_commande  NUMERIC(12, 2) CHECK (montant_paye_commande IS NULL OR montant_paye_commande >= 0),

    -- Unicité du grain
    CONSTRAINT uq_fact_ventes_grain UNIQUE (order_id, order_item_id),

    -- Intégrité référentielle complète
    CONSTRAINT fk_fact_date_achat     FOREIGN KEY (date_achat_sk)     REFERENCES dw.dim_date(date_sk),
    CONSTRAINT fk_fact_date_livraison FOREIGN KEY (date_livraison_sk) REFERENCES dw.dim_date(date_sk),
    CONSTRAINT fk_fact_date_estimee   FOREIGN KEY (date_estimee_sk)   REFERENCES dw.dim_date(date_sk),
    CONSTRAINT fk_fact_client         FOREIGN KEY (client_sk)         REFERENCES dw.dim_client(client_sk),
    CONSTRAINT fk_fact_vendeur        FOREIGN KEY (vendeur_sk)        REFERENCES dw.dim_vendeur(vendeur_sk),
    CONSTRAINT fk_fact_produit        FOREIGN KEY (produit_sk)        REFERENCES dw.dim_produit(produit_sk),
    CONSTRAINT fk_fact_geo_client     FOREIGN KEY (geo_client_sk)     REFERENCES dw.dim_geographie(geo_sk),
    CONSTRAINT fk_fact_geo_vendeur    FOREIGN KEY (geo_vendeur_sk)    REFERENCES dw.dim_geographie(geo_sk),
    CONSTRAINT fk_fact_statut         FOREIGN KEY (statut_sk)         REFERENCES dw.dim_statut(statut_sk),
    CONSTRAINT fk_fact_paiement       FOREIGN KEY (paiement_sk)       REFERENCES dw.dim_paiement(paiement_sk)
);

-- 3.9 Table de Réintégration IA (Défi final : prédiction du mécontentement)
CREATE TABLE dw.score_mecontentement (
    order_id        VARCHAR(50) PRIMARY KEY,
    probabilite     NUMERIC(5, 4) NOT NULL CHECK (probabilite >= 0 AND probabilite <= 1),
    classe_predite  SMALLINT NOT NULL CHECK (classe_predite IN (0, 1)),
    date_calcul     TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- ============================================================================
-- 4. VUES ROLE-PLAYING (Simplification SQL & Power BI)
-- ============================================================================

CREATE VIEW dw.v_dim_date_achat AS
SELECT
    date_sk        AS date_achat_sk,
    date_complete  AS date_achat,
    annee          AS annee_achat,
    trimestre      AS trimestre_achat,
    mois           AS mois_achat,
    nom_mois       AS nom_mois_achat,
    annee_mois     AS annee_mois_achat,
    semaine        AS semaine_achat,
    jour           AS jour_achat,
    nom_jour       AS nom_jour_achat,
    est_weekend    AS est_weekend_achat
FROM dw.dim_date;

CREATE VIEW dw.v_dim_date_livraison AS
SELECT
    date_sk        AS date_livraison_sk,
    date_complete  AS date_livraison,
    annee          AS annee_livraison,
    trimestre      AS trimestre_livraison,
    mois           AS mois_livraison,
    nom_mois       AS nom_mois_livraison,
    annee_mois     AS annee_mois_livraison
FROM dw.dim_date;

CREATE VIEW dw.v_dim_date_estimee AS
SELECT
    date_sk        AS date_estimee_sk,
    date_complete  AS date_estimee,
    annee          AS annee_estimee,
    mois           AS mois_estimee,
    annee_mois     AS annee_mois_estimee
FROM dw.dim_date;

CREATE VIEW dw.v_dim_geo_client AS
SELECT
    geo_sk           AS geo_client_sk,
    zip_code_prefix  AS zip_client,
    ville            AS ville_client,
    etat             AS etat_client,
    nom_etat         AS nom_etat_client,
    region_bresil    AS region_client
FROM dw.dim_geographie;

CREATE VIEW dw.v_dim_geo_vendeur AS
SELECT
    geo_sk           AS geo_vendeur_sk,
    zip_code_prefix  AS zip_vendeur,
    ville            AS ville_vendeur,
    etat             AS etat_vendeur,
    nom_etat         AS nom_etat_vendeur,
    region_bresil    AS region_vendeur
FROM dw.dim_geographie;

-- ============================================================================
-- 5. INDEX DE PERFORMANCE (Jointures analytiques, Power BI & extraction ML)
-- ============================================================================

CREATE INDEX idx_fact_date_achat     ON dw.fact_ventes (date_achat_sk);
CREATE INDEX idx_fact_date_livraison ON dw.fact_ventes (date_livraison_sk);
CREATE INDEX idx_fact_date_estimee   ON dw.fact_ventes (date_estimee_sk);
CREATE INDEX idx_fact_client         ON dw.fact_ventes (client_sk);
CREATE INDEX idx_fact_vendeur        ON dw.fact_ventes (vendeur_sk);
CREATE INDEX idx_fact_produit        ON dw.fact_ventes (produit_sk);
CREATE INDEX idx_fact_geo_client     ON dw.fact_ventes (geo_client_sk);
CREATE INDEX idx_fact_geo_vendeur    ON dw.fact_ventes (geo_vendeur_sk);
CREATE INDEX idx_fact_statut         ON dw.fact_ventes (statut_sk);
CREATE INDEX idx_fact_paiement       ON dw.fact_ventes (paiement_sk);
CREATE INDEX idx_fact_order_id       ON dw.fact_ventes (order_id);

CREATE INDEX idx_score_probabilite   ON dw.score_mecontentement (probabilite DESC);

COMMIT;
