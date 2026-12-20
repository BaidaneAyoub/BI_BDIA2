# Étape 1 — Conception de l'Entrepôt de Données

Ce dossier contient l'ensemble des livrables de conception du Data Warehouse **Olist** (schéma `dw`).

## Fichiers du dossier
- [`schema_etoile.drawio`](schema_etoile.drawio) : Schéma en étoile éditable sous [draw.io / diagrams.net](https://app.diagrams.net/).
- [`schema_etoile.svg`](schema_etoile.svg) : Export vectoriel haute définition du schéma en étoile.
- [`justification.md`](justification.md) : Demi-page de justification prête pour le rapport + détail complet (KPIs/axes, choix du grain, dictionnaire du schéma, *role-playing* `dim_date`, classification des mesures).
- [`regles_qualite.md`](regles_qualite.md) : Matrice des 10 contrôles qualité (`audit_qualite.sql`) et règles de traitement convenues avec l'ETL.

## Aperçu du Schéma en Étoile

![Schéma en étoile Olist DW](schema_etoile.svg)
