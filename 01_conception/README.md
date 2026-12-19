# Étape 1 — Conception de l'Entrepôt (Membre 1)

## Livrables attendus
- `schema_etoile.drawio` (+ export PNG/PDF pour le rapport)
- `justification.md` (demi-page de justification)

## Checklist de Conception
1. **Indicateurs & Axes d'analyse** répondant aux 4 questions (Ventes, Livraison, Satisfaction, Vendeurs).
2. **Processus métier & Phrase de grain** : discuter *1 ligne par commande* vs *1 ligne par article commandé* (recommandé : 1 ligne par article commandé pour analyser par produit, catégorie et vendeur).
3. **Schéma en étoile** :
   - Table de faits : `fact_ventes` (`prix`, `frais_port`, `delai_livraison`, `retard`, `note`, ...)
   - Dimensions : `dim_date`, `dim_client`, `dim_vendeur`, `dim_produit`, `dim_geographie`, `dim_statut`
4. **Role-playing dimension (`dim_date`)** : 3 clés étrangères dans `fact_ventes` (`date_achat_sk`, `date_livraison_sk`, `date_estimee_sk`) pointant vers une seule table `dim_date`.
5. **Classification des mesures** :
   - Additives : `prix`, `frais_port`, `quantite`
   - Semi-additives / Non-additives : `delai_livraison`, `retard`, `note`, `panier_moyen`, `taux_retard`
