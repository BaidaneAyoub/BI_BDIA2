# Support de Soutenance — Plan Détaillé (10 Minutes • 4 Membres)

> **Durée totale :** 10 minutes précises (~1 min par slide) — **2 min 30 par membre**.  
> Tous les chiffres ci-dessous sont vérifiés sur la branche `main` (PostgreSQL 16 + jeux de tests M1/M2/M3/M4).

| Slide | Titre & Contenu Clé (Chiffres Réels) | Responsable | Durée |
| :---: | :--- | :---: | :---: |
| **1** | **Page de titre & Contexte :** Place de marché Olist (2016–2018, 8 CSV, ~100 000 commandes), les 4 questions métier (Ventes, Livraison, Satisfaction, Vendeurs) et le défi IA proactif. | **M1** | 0:45 |
| **2** | **Conception de l'Entrepôt (`dw`) :** Grain *article commandé* (`order_id`, `order_item_id`) vs commande, schéma en étoile (`schema_etoile.svg`), *role-playing* `dim_date` (×3) et `dim_geographie` (×2), sentinelle `-1`, classification des mesures (dont `est_en_retard` et `meme_etat` non-additives au grain article). | **M1** | 1:00 |
| **3** | **Qualité des Données (`src` → `staging` → `dw`) :** Architecture 3 schémas + résultats clés d'audit : 2 965 commandes sans livraison (dont 8 `delivered`), 610 produits sans catégorie + 13 sans traduction, 547 multi-avis, **576** écarts de paiement non nuls dont **303** > **0,01 R$** (tolérance 1 centavo justifiée). | **M1** | 0:45 |
| **4** | **Pipeline ETL & Nettoyage (`etl.sql`) :** Rejouable dans l'ordre exact (`creation.sql` → `etl.sql` → `analyse.sql`), dédoublonnage `customer_unique_id` (96 096 clients), dernier avis retenu, traduction manuelle des 13 produits, table `staging.rejets` (775 sans article + 8 livrées sans date). | **M2** | 1:15 |
| **5** | **Preuves de Réconciliation & Tests :** **112 650 / 112 650** articles chargés (écart = 0), **CA = 13 591 643,70 R$** (écart = **0,00 R$**), 98 666 commandes avec article ; tests M1 (12/12) et M2 (8/8) 100 % `[PASS]`. | **M2** | 1:15 |
| **6** | **Résultats Analytiques SQL (`analyse.sql`) :** Pic nov. 2017 (**1,01 M R$**, +52,10 %), Top 10 (Santé/Beauté 9,26 %), retard global **6,77 %** (délai moyen 12,50 j), Top 5 États mal servis (**AL 21,41 %**, MA 17,43 %, SE 15,22 %, PI 13,87 %, CE 13,76 %), chute de note (**4,29 → 2,27**, **1,70** si >7 j), **7 vendeurs** critiques (`>= 20` cmd & note `< 3`). | **M3** | 1:00 |
| **7** | **Démonstration Dashboard Power BI :** Pages **« Direction »** (KPIs + alertes, CA mensuel, carte Brésil), **« Opérations »** (filtres, retard vs note, 7 vendeurs) et **« Ventes & vendeurs »** (`Olist.pbix` + captures). | **M3** | 1:00 |
| **8** | **Défi IA — Modélisation & Évaluation :** Extraction depuis `dw` sans *data leakage*, split temporel (train < mai 2018, valid mai–juin, test ≥ juillet 2018 : 13 746 commandes, 8,23 % mécontents), comparaison Arbre / Forêt / Boosting (F1, précision, **rappel** prioritaire vs exactitude trompeuse). | **M4** | 1:15 |
| **9** | **Explicabilité & Boucle BI ↔ IA :** Importance des variables (nb articles, nb vendeurs, délai effectif, historique vendeur), règles d'arbre, réintégration des **13 819 scores** dans `dw.score_mecontentement` → Page 3 **« Clients à risque »**. | **M4** | 1:15 |
| **10** | **3 Recommandations Chiffrées & Conclusion :** (1) Alagoas < 15 % de retard (≥ 26 retards évités), (2) alerte proactive sur retards > 7 j (−20 % de volume), (3) accompagnement des 7 vendeurs critiques (cible ≥ 3/5) + conclusion globale. | **M3** (ou collectif) | 0:30 |

## Checklist avant la soutenance
- [ ] `03_dashboard/Olist.pbix` sauvegardé après actualisation complète (y compris `dw.score_mecontentement`) + captures HD dans `03_dashboard/screenshots/`.
- [ ] Rapport PDF final exporté (strictement **≤ 8 pages**) avec Section 6 (M4) complétée et captures intégrées.
- [ ] Répétition chronométrée (objectif : **9 min 30** pour garder 30 s de marge).
- [ ] Connaître les chiffres clés par cœur : **13,59 M R$**, panier **137,75 R$**, retard **6,77 %**, note **4,10/5** (**4,29** vs **2,27**), **7** vendeurs critiques, **13 819** livraisons scorées.
