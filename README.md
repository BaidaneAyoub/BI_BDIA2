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
│  PostgreSQL — Schéma dw      │  Schéma en étoile (fact_ventes + 6 dimensions)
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
│   ├── audit_qualite.sql     # Requêtes d'audit qualité des données brutes
│   ├── etl.sql               # Transformation, chargement du DW, rejets et réconciliation
│   └── analyse.sql           # Requêtes analytiques (Ventes, Livraison, Satisfaction, Vendeurs)
├── 03_dashboard/             # Fichier Power BI (.pbix) et captures des pages
├── 04_ml_defi/               # Extraction SQL, Notebook Jupyter ML et script de scoring vers dw
├── 05_rapport_soutenance/    # Rapport final (8 pages max) et support de soutenance
└── data/raw/                 # Emplacement local des 8 fichiers CSV Kaggle (non versionnés)
```

---

## Installation et Exécution

### 1. Données sources
Télécharger le dataset [Brazilian E-Commerce Public Dataset by Olist](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce) sur Kaggle et placer les 8 fichiers `.csv` dans `data/raw/`.

### 2. Base PostgreSQL (scripts rejouables dans l'ordre)
```bash
createdb -U postgres olist_bi
psql -U postgres -d olist_bi -f 02_sql/creation.sql
# Importer les 8 CSV dans le schéma src
psql -U postgres -d olist_bi -f 02_sql/etl.sql
psql -U postgres -d olist_bi -f 02_sql/analyse.sql
```

### 3. Pipeline Machine Learning (Défi IA)
```bash
pip install -r 04_ml_defi/requirements.txt
# Exécuter le notebook dans 04_ml_defi/
python 04_ml_defi/write_scores_to_dw.py
```

### 4. Tableau de bord
Ouvrir le fichier `.pbix` situé dans `03_dashboard/` avec **Power BI Desktop** et actualiser la connexion PostgreSQL vers le schéma `dw`.
