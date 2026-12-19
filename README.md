# BI_BDIA2 — Projet BI & IA : Piloter une place de marché en ligne (Olist)

> **ENSA Tétouan — Sciences des Données, Big Data & IA (A.U. 2026–2027)**  
> Équipe de **4 membres** | PostgreSQL • Power BI Desktop • Python (`scikit-learn`)

---

## Page Interactive de Répartition de l'Équipe

Ouvrez [`docs/repartition_equipe.html`](docs/repartition_equipe.html) directement dans votre navigateur pour consulter :
- La répartition complète des tâches et **tests de validation** des 4 membres (avec checklists cochables sauvegardées).
- Les commandes GitHub prêtes à copier-coller.
- Le planning sur 4 semaines et la checklist des livrables finaux.

---

## Répartition de l'Équipe (4 Membres)

| Membre | Rôle | Branche Git | Dossiers / Fichiers principaux |
| :--- | :--- | :--- | :--- |
| **Membre 1** | Architecte Data Warehouse & Qualité | `feature/m1-dw-design` | `01_conception/`, `02_sql/creation.sql`, `02_sql/audit_qualite.sql`, `05_rapport_soutenance/` |
| **Membre 2** | Data Engineer (Nettoyage & ETL) | `feature/m2-etl-cleaning` | `02_sql/etl.sql`, chargement `data/raw/` → `src` → `staging` → `dw`, réconciliation |
| **Membre 3** | Data Analyst & Développeur BI | `feature/m3-sql-dashboard` | `02_sql/analyse.sql`, `03_dashboard/` (Power BI Desktop + captures) |
| **Membre 4** | Data Scientist (Défi IA & Scoring) | `feature/m4-ml-scoring` | `04_ml_defi/` (Notebook Jupyter + `write_scores_to_dw.py` → `dw.score_mecontentement`) |

---

## Structure du Dépôt

```text
BI_BDIA2/
├── .gitignore
├── README.md
├── docs/
│   └── repartition_equipe.html         # Tableau de suivi interactif de l'équipe
├── 01_conception/                      # [Membre 1] Schéma en étoile (draw.io) + justification
├── 02_sql/                             # [Membres 1, 2, 3] Scripts SQL rejouables dans l'ordre
│   ├── creation.sql                    # [Membre 1] Schémas src, staging, dw + tables
│   ├── audit_qualite.sql               # [Membre 1] Contrôle qualité sur src
│   ├── etl.sql                         # [Membre 2] Nettoyage, ETL, rejets & réconciliation
│   └── analyse.sql                     # [Membre 3] Requêtes analytiques (4 axes métier)
├── 03_dashboard/                       # [Membre 3] Fichier Power BI (.pbix) + captures
│   └── screenshots/
├── 04_ml_defi/                         # [Membre 4] Notebook ML + script réintégration DW
│   ├── extract_ml_data.sql
│   ├── write_scores_to_dw.py
│   └── requirements.txt
├── 05_rapport_soutenance/              # [Équipe] Rapport (8 pages max) + Slides (10 min)
└── data/
    └── raw/                            # Placer ici les 8 CSV Kaggle (ignorés par Git)
```

---

## Démarrage Rapide (Chaque Membre)

### 1. Cloner le dépôt et créer sa branche
```bash
git clone https://github.com/BaidaneAyoub/BI_BDIA2.git
cd BI_BDIA2
git checkout -b feature/mX-nom-tache
```

### 2. Télécharger les données Kaggle (localement)
Téléchargez le dataset **Brazilian E-Commerce Public Dataset by Olist** sur Kaggle et placez les 8 fichiers `.csv` dans `data/raw/` (ce dossier est dans `.gitignore` pour ne pas surcharger GitHub).

### 3. Rejouer les scripts SQL sur une base PostgreSQL neuve
```bash
psql -U postgres -d olist_bi -f 02_sql/creation.sql
# Charger les CSV dans le schéma src
psql -U postgres -d olist_bi -f 02_sql/etl.sql
psql -U postgres -d olist_bi -f 02_sql/analyse.sql
```

### 4. Exécuter le pipeline ML (Défi IA)
```bash
pip install -r 04_ml_defi/requirements.txt
# Exécuter le notebook dans 04_ml_defi/
python 04_ml_defi/write_scores_to_dw.py
```

---

## Workflow GitHub & Ordre de Merge

1. `main` contient uniquement les versions validées et testées.
2. Chaque membre travaille sur sa branche `feature/mX-...` et ouvre une **Pull Request** vers `dev` (puis `dev` → `main`).
3. **Ordre de synchronisation :**
   - **M1** merge `creation.sql` → **M2** peut implémenter `etl.sql`.
   - **M2** merge `etl.sql` (réconciliation = 0 écart) → **M3** et **M4** travaillent en parallèle.
   - **M4** merge le scoring (`dw.score_mecontentement`) → **M3** ajoute la Page 3 « Clients à risque » au dashboard.
