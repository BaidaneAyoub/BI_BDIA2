# Étape 1 — Conception de l'Entrepôt de Données (Justification & Spécifications)

> **Livrable Étape 1** — Schéma visuel : [`schema_etoile.drawio`](schema_etoile.drawio) | Aperçu vectoriel : [`schema_etoile.svg`](schema_etoile.svg)

---

## Synthèse de Justification (Demi-page prête pour le rapport)

Pour piloter la place de marché **Olist** sur les quatre axes exigés par la direction (**Ventes**, **Livraison**, **Satisfaction** et **Vendeurs**) tout en alimentant le modèle prédictif de mécontentement, nous adoptons une architecture décisionnelle de **Kimball en schéma en étoile** dans le schéma `dw` autour d'une table de faits centrale `dw.fact_ventes`.

**Choix du grain :** Le processus métier modélisé est *la ligne d'article vendu dans une commande*. La phrase de grain retenue est : **« Une ligne de `dw.fact_ventes` représente un article commandé (`order_id`, `order_item_id`) vendu par un vendeur donné à un client donné dans le cadre d'une commande »**. Contrairement à un grain « commande » — qui imposerait d'agréger ou de perdre l'information produit, catégorie et vendeur lorsqu'une commande contient plusieurs articles — le grain « article » permet de répondre à la totalité des analyses (CA par catégorie, classement des vendeurs par État, Top 10 catégories, ROLLUP État × catégorie) et garantit une réconciliation exacte du chiffre d'affaires avec `olist_order_items_dataset`. Le risque de double comptage sur les indicateurs de niveau commande (nombre de commandes, panier moyen, taux de retard, note moyenne) est maîtrisé grâce aux clés dégénérées (`order_id`, `order_item_id`) : les requêtes SQL et mesures DAX dédoublonnent sur `order_id` avant d'agréger ces indicateurs.

**Dimensions et rôles multiples :** Six dimensions cœur entourent `fact_ventes` (`dim_date`, `dim_client`, `dim_vendeur`, `dim_produit`, `dim_geographie`, `dim_statut`), complétées par `dim_paiement` afin de fournir les caractéristiques de paiement (`mode_paiement_principal`, `nb_echeances_max`) directement depuis `dw` pour le défi IA sans requêter `src`. Les trois dates clés d'une commande (**achat**, **livraison**, **date estimée**) sont modélisées via une **unique dimension `dim_date` à rôles multiples (*role-playing dimension*)** référencée par trois clés étrangères (`date_achat_sk`, `date_livraison_sk`, `date_estimee_sk`), avec une ligne sentinelle `date_sk = -1` pour les dates de livraison absentes (commandes annulées ou non livrées) afin d'éviter la perte de lignes lors des jointures internes. De même, `dim_geographie` joue deux rôles (`geo_client_sk` et `geo_vendeur_sk`), facilitant l'analyse régionale et le calcul de l'indicateur `meme_etat`. Chaque dimension utilise une **clé de substitution (*surrogate key*)** entière pour isoler l'entrepôt des identifiants sources (notamment la distinction `customer_id` par commande vs `customer_unique_id` par client réel). Enfin, la table `dw.score_mecontentement` boucle le cycle BI ↔ IA en réintégrant les scores prédits au niveau commande (`order_id`).

---

## Détail Complet des 5 Points de l'Étape 1

### 1. Indicateurs (KPIs) et Axes d'Analyse

| Question Métier | Indicateurs (KPIs) | Axes d'Analyse (Dimensions) |
| :--- | :--- | :--- |
| **1. Ventes** | Chiffre d'affaires (CA = $\sum \text{prix}$), frais de port, CA total (prix + port), nombre de commandes distinctes, panier moyen ($\text{CA} / \text{nb commandes}$), évolution mensuelle MoM (`LAG`), part du CA total (%) | Temps (`dim_date` — date d'achat : année, mois), Produit (`dim_produit` — catégorie EN), Géographie client (`dim_geographie` — État, région), Statut (`dim_statut`) |
| **2. Livraison** | Délai moyen de livraison (jours), retard moyen (jours), taux de commandes en retard ($\text{nb cmd retard} / \text{nb cmd livrées}$), volume de commandes livrées vs non livrées | Géographie client (`dim_geographie` — État, région), Temps (`dim_date` — achat, livraison, estimée), Statut (`dim_statut`) |
| **3. Satisfaction** | Note moyenne client (1 à 5), taux de clients mécontents (`note <= 2`), répartition des notes selon retard (à temps vs retard) et par tranches de retard (`0`, `1–3`, `4–7`, `>7` jours) | Indicateur retard / tranches de retard, Produit (`categorie_en`), Géographie (`etat`), Temps |
| **4. Vendeurs** | CA par vendeur, classement (`RANK()`) par État, nombre de commandes par vendeur, note moyenne par vendeur, taux de retard par vendeur, vendeurs critiques (`>= 20` commandes et `note < 3`) | Vendeur (`dim_vendeur`), Géographie vendeur (`geo_vendeur_sk` — État), Produit (`categorie_en`) |
| **5. Défi IA (Anticipation)** | Probabilité de mécontentement, classe prédite (`0/1`), nombre et liste des commandes à risque | Commande (`order_id`), Géographie client (`etat`), Produit (`categorie_en`), Paiement (`dim_paiement`) |

---

### 2. Processus Métier, Phrase de Grain et Discussion Comparative

- **Processus métier :** Exécution et livraison des lignes de commande sur la place de marché Olist.
- **Phrase de grain retenue :** *« Une ligne de `dw.fact_ventes` correspond à un article commandé (`order_id`, `order_item_id`) dans une commande Olist. »*

#### Comparaison des deux choix de grain possibles

| Critère | Option A : 1 ligne par commande (`order_id`) | Option B : 1 ligne par article commandé (`order_id`, `order_item_id`) *(Retenue)* |
| :--- | :--- | :--- |
| **Analyse par produit / catégorie** | Impossible sans perte d'info dès qu'une commande a plusieurs catégories. | Exacte : chaque article possède son `produit_sk` et sa catégorie. |
| **Analyse par vendeur** | Impossible si une commande implique plusieurs vendeurs distincts. | Exacte : chaque article possède son `vendeur_sk`. |
| **Réconciliation du CA source** | Nécessite pré-agrégation de `order_items`. | Directe : `SUM(fact_ventes.prix) = SUM(src.order_items.price)`. |
| **Métriques niveau commande (note, retard, panier)** | Directes (pas de répétition). | Répétées sur chaque article de la commande → requiert un dédoublonnage par `order_id` (`DISTINCT` / CTE par commande) avant d'agréger. |
| **Support du Défi IA (1 ligne/commande)** | Direct. | Simple via `GROUP BY order_id` sur `dw.fact_ventes` (tout en permettant de calculer `nb_articles`, `nb_vendeurs`, `categorie_principale` !). |

**Conclusion :** Le grain le plus fin (*article commandé*) est strictement supérieur : on peut toujours remonter au grain commande par `GROUP BY order_id`, alors que l'inverse est impossible.

---

### 3. Architecture du Schéma en Étoile (`dw`)

- **Table de faits :** `dw.fact_ventes`
  - **Clé de substitution :** `vente_sk` (`BIGSERIAL PRIMARY KEY`)
  - **Clés étrangères (10) :** `date_achat_sk`, `date_livraison_sk`, `date_estimee_sk`, `client_sk`, `vendeur_sk`, `produit_sk`, `geo_client_sk`, `geo_vendeur_sk`, `statut_sk`, `paiement_sk`
  - **Clés dégénérées :** `order_id`, `order_item_id` avec contrainte `UNIQUE (order_id, order_item_id)`
  - **Mesures :** `prix`, `frais_port`, `montant_ligne`, `quantite`, `delai_livraison_jours`, `retard_jours`, `est_en_retard`, `note_client`, `meme_etat`, `montant_paye_commande`
- **Dimensions (7) :**
  1. `dw.dim_date` : calendrier complet + ligne sentinelle `date_sk = -1` (*Date inconnue / Non livrée*).
  2. `dw.dim_client` : 1 ligne par client réel (`customer_unique_id`), isolé des multiples `customer_id` par commande.
  3. `dw.dim_vendeur` : 1 ligne par vendeur (`seller_id`).
  4. `dw.dim_produit` : 1 ligne par produit (`product_id`) avec catégorie originale (`categorie_pt`), catégorie traduite (`categorie_en`, `'unknown'` si vide / sans traduction), poids et dimensions.
  5. `dw.dim_geographie` : référentiel géographique brésilien (`zip_code_prefix`, `ville`, `etat`, `nom_etat`, `region_bresil` : Norte, Nordeste, Centro-Oeste, Sudeste, Sul).
  6. `dw.dim_statut` : statuts Olist traduits en français + indicateurs booléens (`est_livree`, `est_annulee`).
  7. `dw.dim_paiement` : profil de paiement de la commande (`mode_paiement_principal`, `nb_echeances_max`, `est_multi_paiement`), indispensable pour le Défi IA depuis `dw`.
- **Table de réintégration IA :** `dw.score_mecontentement` (`order_id`, `probabilite`, `classe_predite`, `date_calcul`).
- **Convention sentinelle :** Chaque dimension contient une ligne `sk = -1` (*Inconnu / Non renseigné*) afin que les `INNER JOIN` ne perdent jamais de faits.

---

### 4. Modélisation Multi-Rôles des Dates (*Role-Playing Dimension*)

Une commande comporte trois dates métier distinctes :
1. **Date d'achat** (`order_purchase_timestamp`) → `date_achat_sk`
2. **Date de livraison effective** (`order_delivered_customer_date`) → `date_livraison_sk` (`-1` si non livrée)
3. **Date de livraison estimée** (`order_estimated_delivery_date`) → `date_estimee_sk`

Plutôt que de dupliquer physiquement trois tables calendaires identiques :
- Une **seule table physique `dw.dim_date`** est stockée et maintenue.
- `dw.fact_ventes` contient **trois clés étrangères** pointant toutes vers `dw.dim_date(date_sk)`.
- En SQL, on effectue plusieurs jointures avec des alias distincts (`da`, `dl`, `de`) ou via les **vues logiques dédiées** créées dans `creation.sql` : `dw.v_dim_date_achat`, `dw.v_dim_date_livraison`, `dw.v_dim_date_estimee`.
- Dans **Power BI**, on peut soit utiliser une relation active (`date_achat_sk`) + deux relations inactives activées via `USERELATIONSHIP()`, soit importer les vues role-playing selon le besoin d'analyse simultanée.

---

### 5. Classification des Mesures

| Mesure | Type | Justification & Règle d'Agrégation Correcte |
| :--- | :--- | :--- |
| **`prix`** | **Additive** | Peut être sommée (`SUM(prix)`) sur toutes les dimensions (temps, produit, vendeur, client, État) pour obtenir le CA exact. |
| **`frais_port`** | **Additive** | Sommable (`SUM(frais_port)`) sur toutes les dimensions sans ambiguïté. |
| **`montant_ligne`** (`prix + frais_port`) | **Additive** | Sommable sur toutes les dimensions. |
| **`quantite`** (`= 1`) | **Additive** | Sommable (`SUM(quantite)`) pour obtenir le nombre total d'articles vendus. |
| **`montant_paye_commande`** | **Non-additive** *(au grain article)* | Attribut au niveau commande répété sur chaque article : **ne jamais faire `SUM()` directement sur `fact_ventes`** ; dédoublonner par `order_id` avant de sommer. |
| **`delai_livraison_jours`** | **Non-additive** | Une durée ne s'additionne pas entre commandes ; on calcule une moyenne au niveau commande (`AVG` après dédoublonnage sur `order_id`, sur commandes livrées uniquement). |
| **`retard_jours`** | **Non-additive** | Différence en jours (`livraison - estimée`) ; s'analyse par moyenne, médiane ou distribution par tranches après dédoublonnage par `order_id`. |
| **`note_client`** (`1` à `5`) | **Non-additive** | Un score ordinal ne s'additionne pas ; on calcule `AVG(note_client)` au niveau commande distincte (`order_id`) pour ne pas sur-pondérer les commandes multi-articles. |
| **`est_en_retard`** (`0` ou `1`) | **Non-additive** *(au grain article — indicateur binaire niveau commande)* | Sa valeur (`0` = à temps, `1` = en retard, `NULL` = non livrée) est répétée sur chaque article d'une même commande. **Ne jamais sommer directement sur `dw.fact_ventes`** : il faut impérativement **dédoublonner par `order_id`** (sur commandes livrées) avant de compter les commandes en retard et de calculer le taux de retard (`SUM(est_en_retard) / COUNT(*)`). |
| **`meme_etat`** (`0` ou `1`) | **Non-additive** *(indicateur binaire client–vendeur)* | Vaut `1` si l'État du client (`geo_client_sk`) est identique à l'État du vendeur (`geo_vendeur_sk`), `0` sinon (`NULL` si une géographie est inconnue `-1`). Ne s'additionne pas brute comme un montant : on calcule une proportion (`SUM(meme_etat) / COUNT(*)` au grain article), et au grain commande (Défi IA) on agrège par `order_id` (ex. `MIN(meme_etat)` ou `MAX(meme_etat)` lorsqu'une commande implique plusieurs vendeurs). |
| **KPIs dérivés : `panier_moyen`, `taux_retard`, `part_CA`, `evolution_MoM`** | **Non-additifs (Ratios)** | **Règle d'or BI :** toujours calculer comme un **rapport de deux sommes** (ex. `SUM(prix) / COUNT(DISTINCT order_id)` ou `SUM(cmd_retard) / SUM(cmd_livrees)` après dédoublonnage sur `order_id`), **jamais** comme une moyenne de taux. |
