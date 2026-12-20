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
│   ├── etl.sql               # Import initial, audit, transformation et réconciliation
│   ├── tests_m2.sql          # Contrôles du chargement sur le jeu Olist complet
│   └── analyse.sql           # Requêtes analytiques (Ventes, Livraison, Satisfaction, Vendeurs)
├── 03_dashboard/             # Fichier Power BI (.pbix) et captures des pages
├── 04_ml_defi/               # Extraction SQL, Notebook Jupyter ML et script de scoring vers dw
├── 05_rapport_soutenance/    # Rapport final (8 pages max) et support de soutenance
└── data/raw/                 # Emplacement local des 8 fichiers CSV Kaggle (non versionnés)
```

---

## Installation et Exécution

### Démarrage du membre 3 sous Windows

Le dépôt contient les scripts SQL et les tests. Chaque membre crée sa propre base locale avec les CSV Kaggle. Aucun accès au PC ou aux identifiants du membre 2 n'est nécessaire.

1. Installer [PostgreSQL pour Windows](https://www.postgresql.org/download/windows/) (versions 16 et 18 testées). Sélectionner le serveur et les outils en ligne de commande (`psql`, `createdb`). L'installateur propose aussi **pgAdmin 4**, facultatif pour explorer les tables. Noter le port choisi et conserver le mot de passe local de `postgres`.
2. Installer [Power BI Desktop](https://learn.microsoft.com/fr-fr/power-bi/fundamentals/desktop-get-the-desktop). La version actuelle inclut le [connecteur PostgreSQL](https://learn.microsoft.com/fr-fr/power-query/connectors/postgresql). Python est réservé au défi IA du membre 4.
3. Récupérer la dernière version de `main`, puis travailler sur `feature/m3-sql-dashboard`. Suivre les étapes 1 et 2 ci-dessous pour charger les données. Passer ensuite à l'étape 4 pour le tableau de bord.

### 1. Données sources
Télécharger [Brazilian E-Commerce Public Dataset by Olist](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce) et extraire les CSV dans `data/raw/`, sauf `olist_geolocation_dataset.csv`. Les adresses des clients et des vendeurs suffisent pour la dimension géographique. Conserver les noms d'origine et les fichiers en local.

### 2. Base PostgreSQL (scripts rejouables dans l'ordre)
Ouvrir PowerShell à la racine du dépôt. Les trois scripts s'exécutent dans l'ordre **`creation.sql` → `etl.sql` → `analyse.sql`**. Utiliser **psql** dans le terminal pour les commandes `\ir` et `\copy`. Conserver les fichiers auxiliaires dans `02_sql/` et les huit CSV dans `data/raw/`.

Utiliser **une base neuve dédiée** car `creation.sql` supprime et recrée les schémas `src`, `staging` et `dw`, y compris les scores ML. Adapter la version et le port à l'installation locale.

```powershell
$env:Path = "C:\Program Files\PostgreSQL\18\bin;$env:Path"
$env:PGCLIENTENCODING = 'UTF8'
$env:PGHOST = 'localhost'
$env:PGPORT = '5432'
createdb -U postgres -E UTF8 -T template0 olist_bi
if ($LASTEXITCODE -eq 0) {
    psql -X -v ON_ERROR_STOP=1 -U postgres -d olist_bi -f 02_sql/creation.sql -f 02_sql/etl.sql -f 02_sql/analyse.sql
    if ($LASTEXITCODE -eq 0) {
        psql -X -v ON_ERROR_STOP=1 -U postgres -d olist_bi -f 02_sql/tests_m2.sql
    }
}
```

Vérifier les huit messages `[PASS] M2` et les totaux de `staging.reconciliation` avant de connecter Power BI. Si la base existe déjà, le bloc ci-dessus la conserve. Vérifier son contenu avant tout rechargement.

| Articles chargés | Commandes avec article | CA hors port | Écart articles | Écart CA |
| ---: | ---: | ---: | ---: | ---: |
| 112 650 | 98 666 | 13 591 643,70 R$ | 0 | 0,00 R$ |

**Pour les membres 3 et 4 ayant déjà chargé la base**, aucune réinitialisation n'est nécessaire. Pour rejouer la transformation et les contrôles sur cette base, utiliser `psql -X -v ON_ERROR_STOP=1 -U postgres -d olist_bi -f 02_sql/etl.sql -f 02_sql/tests_m2.sql` en adaptant le nom de la base.

- Si les huit tables de `src` sont vides, `etl.sql` appelle `import_src.sql`. Un CSV manquant ou un volume inattendu annule l'import complet.
- Si les huit tables contiennent des données, l'ETL les réutilise sans lire les CSV. Si seules certaines tables sont vides, il s'arrête avant de modifier la base.
- L'ETL exécute `audit_qualite.sql` et recharge les données préparées et les ventes dans une même transaction. Il préserve les scores ML. Pour remplacer volontairement les sources, exécuter `import_src.sql` puis `etl.sql` et recalculer les scores.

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
1. Compléter [les analyses SQL](02_sql/analyse.sql) et les exécuter avec `psql -X -v ON_ERROR_STOP=1 -U postgres -d olist_bi -f 02_sql/analyse.sql` dans la même session PowerShell.
2. Dans Power BI Desktop, choisir **Obtenir des données → Base de données PostgreSQL**. Saisir `localhost:5432` (adapter le port) et `olist_bi`, choisir **Importer** et utiliser les identifiants PostgreSQL locaux.
3. Charger `dw.fact_ventes` et les dimensions de `dw`. Pour les dates et les lieux, les vues `v_dim_date_achat`, `v_dim_date_livraison`, `v_dim_date_estimee`, `v_dim_geo_client` et `v_dim_geo_vendeur` distinguent les rôles. Vérifier les relations plusieurs-à-un sur les clés `*_sk`.
4. Créer le fichier `.pbix` dans [03_dashboard](03_dashboard/README.md). Les pages **Direction** et **Opérations** sont réalisables dès le chargement. La page **Clients à risque** attend les scores de M4 dans `dw.score_mecontentement`.
