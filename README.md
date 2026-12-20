# BI_BDIA2 — Piloter une Place de Marché en Ligne (Olist)

> **École Nationale des Sciences Appliquées de Tétouan (ENSA Tétouan)**  
> **Filière :** Sciences des Données, Big Data & IA — A.U. 2026–2027  
> **Stack :** PostgreSQL • SQL • Power BI Desktop • Python (`scikit-learn`)

---

## Contexte du Projet

**Olist** est une place de marché brésilienne mettant en relation des milliers de petits vendeurs, des clients et des transporteurs. À partir du jeu de données réel et anonymisé **Brazilian E-Commerce Public Dataset by Olist** (~100 000 commandes passées entre 2016 et 2018 réparties sur 8 fichiers CSV), ce projet met en place une chaîne décisionnelle complète (**Business Intelligence**) couplée à un module d'**Intelligence Artificielle**.

### Objectifs Métier
Répondre aux quatre axes stratégiques de la direction :
1. **Ventes :** Évolution du chiffre d'affaires et du panier moyen par mois, par catégorie et par région.
2. **Livraison :** Respect des délais de livraison et identification des États les plus mal servis.
3. **Satisfaction :** Impact des retards de livraison sur les notes attribuées par les clients.
4. **Vendeurs :** Classement des vendeurs par performance et détection des vendeurs à problème.

### Défi IA (Boucle BI ↔ IA)
Passer du constat à l'anticipation : prédire, **dès la livraison** (sans données post-avis), la probabilité qu'une commande reçoive une mauvaise note (`<= 2/5`), puis réintégrer les scores dans l'entrepôt (`dw.score_mecontentement`) pour alimenter une vue **« Clients à risque »** dans le tableau de bord.

---

## Architecture & Flux de Données

```text
Kaggle CSV (8 fichiers)
        │
        ▼
┌──────────────────────────────┐
│  PostgreSQL — Schéma src     │  Données brutes + contrôle qualité
└──────────────┬───────────────┘
               ▼
┌──────────────────────────────┐
│  PostgreSQL — Schéma staging │  Nettoyage, traduction PT→EN, dédoublonnage, table de rejets
└──────────────┬───────────────┘
               ▼
┌──────────────────────────────┐
│  PostgreSQL — Schéma dw      │  Schéma en étoile (fact_ventes + 7 dimensions)
└───────┬──────────────┬───────┘
        │              │
        ▼              ▼
  Analyse SQL &    Modèles ML (Python)
  Power BI         Arbre de décision / Random Forest
        ▲              │
        └──────────────┘  dw.score_mecontentement (Page « Clients à risque »)
```

---

## Structure du Dépôt

```text
BI_BDIA2/
├── 01_conception/            # Schéma en étoile (draw.io) et justification de la modélisation
├── 02_sql/                   # Scripts SQL rejouables dans l'ordre sur une base neuve
│   ├── creation.sql          # Création des schémas src, staging, dw et des tables
│   ├── import_src.sql        # Import transactionnel des huit CSV avec psql
│   ├── audit_qualite.sql     # Requêtes d'audit qualité des données brutes
│   ├── etl.sql               # Transformation, chargement du DW, rejets et réconciliation
│   ├── tests_m2.sql          # Contrôles du chargement sur le jeu Olist complet
│   └── analyse.sql           # Requêtes analytiques (Ventes, Livraison, Satisfaction, Vendeurs)
├── 03_dashboard/             # Fichier Power BI (.pbix) et captures des pages
├── 04_ml_defi/               # Extraction SQL, Notebook Jupyter ML et script de scoring vers dw
├── 05_rapport_soutenance/    # Rapport final (8 pages max) et support de soutenance
└── data/raw/                 # Emplacement local des 8 fichiers CSV Kaggle (non versionnés)
```

---

## Installation et Exécution

### 1. Données sources
Télécharger [Brazilian E-Commerce Public Dataset by Olist](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce) et extraire les CSV dans `data/raw/`, sauf `olist_geolocation_dataset.csv`. Les adresses des clients et des vendeurs suffisent pour la dimension géographique. Conserver les noms d'origine et les fichiers en local.

### 2. Base PostgreSQL (scripts rejouables dans l'ordre)
Depuis la racine du dépôt, utiliser **une base neuve dédiée**. `creation.sql` supprime et recrée les schémas `src`, `staging` et `dw`, y compris les scores ML. Arrêter en cas d'erreur de création de la base. Sous Windows, ajouter le répertoire `bin` de PostgreSQL au PATH de la session et définir `$env:PGCLIENTENCODING = 'UTF8'` dans PowerShell.

```bash
createdb -U postgres olist_bi
psql -X -v ON_ERROR_STOP=1 -U postgres -d olist_bi -f 02_sql/creation.sql -f 02_sql/import_src.sql -f 02_sql/audit_qualite.sql -f 02_sql/etl.sql -f 02_sql/tests_m2.sql
psql -X -v ON_ERROR_STOP=1 -U postgres -d olist_bi -f 02_sql/analyse.sql
```

Pour rejouer uniquement les transformations, exécuter `etl.sql` puis `tests_m2.sql` sur les sources déjà importées et auditées. L'ETL recharge les tables intermédiaires et les ventes dans une transaction. Il conserve les scores et l'audit. Si les sources changent, rejouer aussi l'import et l'audit, puis recalculer les scores. Les volumes de contrôle correspondent à la version Kaggle du projet.

`SELECT * FROM staging.reconciliation;` restitue les preuves de chargement. Les écarts attendus sont de **0 article et 0,00 R$**. Pour les indicateurs de livraison, d'avis et de paiement, regrouper par `order_id` avant de calculer les agrégats afin de compter chaque commande une seule fois.

Si une sauvegarde locale `data/olist_bi_m2.backup` est disponible, elle contient déjà les sources, l'audit et l'entrepôt chargé. Pour la restaurer dans **une autre base vide** avec PostgreSQL 16 ou 18, créer d'abord `olist_bi_m2` puis exécuter les deux commandes suivantes. Les sauvegardes et les CSV sont exclus de Git.

```bash
pg_restore -U postgres -d olist_bi_m2 --exit-on-error --no-owner --no-acl data/olist_bi_m2.backup
psql -X -v ON_ERROR_STOP=1 -U postgres -d olist_bi_m2 -f 02_sql/tests_m2.sql
```

### 3. Pipeline Machine Learning (Défi IA)
```bash
pip install -r 04_ml_defi/requirements.txt
# Exécuter le notebook dans 04_ml_defi/
python 04_ml_defi/write_scores_to_dw.py
```

### 4. Tableau de bord
Ouvrir le fichier `.pbix` situé dans `03_dashboard/` avec **Power BI Desktop** et actualiser la connexion PostgreSQL vers le schéma `dw`.
