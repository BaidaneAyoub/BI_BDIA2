# Rapport de Projet — Informatique Décisionnelle (BI & IA)

> **École Nationale des Sciences Appliquées de Tétouan (ENSA Tétouan)**  
> **Filière :** Sciences des Données, Big Data & Intelligence Artificielle — **A.U. 2026–2027**  
> **Module :** Informatique Décisionnelle | **Encadrant :** Pr. N. EL AYAT  
> **Sujet :** Piloter une place de marché en ligne (*Brazilian E-Commerce Public Dataset by Olist*)  
> **Équipe :** Membre 1 (Architecte DW) • Membre 2 (Data Engineer ETL) • Membre 3 (Data Analyst & BI) • Membre 4 (Data Scientist IA)

> *Contrainte de format : **8 pages maximum** (budget indicatif ci-dessous).*

---

## 1. Contexte et Objectifs Métier *(Page 1 — Rédigé par M1)*

**Olist** est une place de marché brésilienne qui met en relation des milliers de petits commerçants, des acheteurs finaux et des transporteurs, sans détenir de stock propre. Le jeu de données réel et anonymisé publié sur Kaggle couvre environ **100 000 commandes** réalisées entre **2016 et 2018**, réparties sur **8 fichiers CSV** hétérogènes (`orders`, `order_items`, `payments`, `reviews`, `customers`, `sellers`, `products`, `category_translation`).

Notre mission d'équipe BI consiste à concevoir, alimenter et exploiter un entrepôt de données décisionnel sous **PostgreSQL** afin de répondre à quatre questions stratégiques de la direction :
1. **Ventes :** Comment évoluent le chiffre d'affaires (CA) et le panier moyen par mois, par catégorie et par région ?
2. **Livraison :** Les commandes arrivent-elles à temps ? Quelles régions sont les plus mal servies ?
3. **Satisfaction :** Les retards de livraison font-ils chuter les notes attribuées par les clients ?
4. **Vendeurs :** Quels vendeurs génèrent le plus de CA et lesquels posent problème ?

En complément, un **défi d'Intelligence Artificielle** vise à passer du constat à l'anticipation : détecter dès la livraison les commandes risquant une mauvaise note (`<= 2/5`) et réintégrer ces scores dans l'entrepôt (`dw.score_mecontentement`) pour alimenter le tableau de bord décisionnel.

---

## 2. Conception de l'Entrepôt de Données *(Pages 2–3 — Rédigé par M1)*

### 2.1 Justification de la Modélisation (Demi-page)
Pour répondre simultanément aux quatre axes décisionnels et alimenter le modèle prédictif sans recourir aux données brutes, nous adoptons une architecture de **Kimball en schéma en étoile** dans le schéma PostgreSQL `dw` autour d'une table de faits centrale `dw.fact_ventes`.

- **Processus métier et phrase de grain :** *« Une ligne de `dw.fact_ventes` représente un article commandé (`order_id`, `order_item_id`) vendu par un vendeur donné à un client donné dans le cadre d'une commande Olist. »* Le grain *article* a été préféré au grain *commande* car une commande multi-articles peut associer plusieurs catégories de produits et plusieurs vendeurs ; le grain commande perdrait cette granularité. Le grain *article* assure en outre une réconciliation exacte du CA (`SUM(prix)`) avec `olist_order_items_dataset`, tandis que les clés dégénérées (`order_id`, `order_item_id`) permettent de dédoublonner proprement les métriques au niveau commande (panier moyen, taux de retard, note moyenne).
- **Dimensions et rôles multiples (*Role-Playing*) :** Sept dimensions entourent `fact_ventes` : `dim_date`, `dim_client` (dédoublonnée sur `customer_unique_id`), `dim_vendeur`, `dim_produit` (catégories traduites en anglais), `dim_geographie` (États et 5 régions du Brésil), `dim_statut` et `dim_paiement` (profil de paiement pour le défi IA). Une **unique table `dim_date`** porte les trois rôles temporels via trois clés étrangères (`date_achat_sk`, `date_livraison_sk`, `date_estimee_sk`), et `dim_geographie` porte les deux rôles client et vendeur (`geo_client_sk`, `geo_vendeur_sk`). Une ligne sentinelle `sk = -1` (*Inconnu*) dans chaque dimension empêche toute perte de ligne lors des jointures internes (notamment pour les dates de livraison absentes).
- **Classification des mesures :** `prix`, `frais_port`, `montant_ligne` et `quantite` sont **additives** ; `delai_livraison_jours`, `retard_jours`, `note_client`, `montant_paye_commande`, `est_en_retard` (répétée par article, à dédoublonner par `order_id` avant de calculer le taux de retard) et `meme_etat` (indicateur binaire de proximité client–vendeur) sont **non-additives** au grain article ; tous les taux (`taux_retard`, `part_CA`, `evolution_MoM`) sont calculés strictement comme des **rapports de deux sommes**.

### 2.2 Schéma en Étoile (`dw`)

![Schéma en étoile Olist DW](../01_conception/schema_etoile.svg)

---

## 3. Construction, Contrôle Qualité et ETL *(Page 4 — M1 + M2)*

### 3.1 Architecture PostgreSQL en 3 Schémas *(M1)*
- **`src`** : 8 tables miroir des CSV Kaggle, sans contrainte bloquante afin d'absorber 100 % des lignes brutes.
- **`staging`** : tables intermédiaires nettoyées, référentiel des 27 États brésiliens (`ref_etats_bresil`), table d'audit (`audit_qualite_resultats`) et table de traçabilité des anomalies (`rejets`).
- **`dw`** : 7 dimensions avec clés de substitution, table de faits `fact_ventes` (10 clés étrangères, indexée), 5 vues *role-playing* et table `score_mecontentement`.

### 3.2 Audit des huit CSV Olist *(M1 et M2)*

| Défaut détecté dans `src` | Nombre | Règle de traitement appliquée dans `etl.sql` |
| :--- | :---: | :--- |
| Commandes sans livraison datée, dont statut livré | 2 965, dont 8 | Clé date −1, délai et retard NULL. Avertissement pour les 8 commandes marquées livrées. |
| Produits sans catégorie / sans traduction | 610 / 13 | Catégorie `unknown` / correspondance manuelle pour 3 produits de jeu et 10 appareils de cuisine. |
| Commandes avec plusieurs avis / sans avis | 547 / 768 | Dernier avis pour refléter l'opinion finale. Note NULL en l'absence d'avis. |
| Écart entre paiement et prix + port (non nul / > 0,01 R$) | 576 / 303 | Tolérance de **0,01 R$** (1 centavo) retenue pour absorber les 273 micro-écarts d'arrondi bancaire/échéances ; pour les 303 écarts réels, conserver le paiement séparément et calculer le CA hors port depuis `order_items`. |
| Commandes sans article / dates incohérentes ou montants invalides | 775 / 0 | Journaliser les motifs dans `staging.rejets`. |
| Écart entre `customer_id` et `customer_unique_id` distincts | 3 345 | Rattacher 99 441 identifiants à 96 096 clients uniques. |

### 3.3 Alimentation ETL et Preuves de Réconciliation *(M2)*
Après import dans `src`, nous regroupons les paiements et sélectionnons un avis par commande dans `staging` avant la jointure aux articles. Les clés de substitution relient chaque vente au client unique et à l'adresse de cet achat. Le délai compte les jours civils entre achat et livraison. Le retard mesure l'écart signé entre livraison réelle et date prévue.

| Contrôle dans `staging.reconciliation` | Source | Entrepôt | Écart |
| :--- | ---: | ---: | ---: |
| Articles lus = chargés + rejetés | 112 650 | 112 650 + 0 | 0 |
| CA hors port en R$ | 13 591 643,70 | 13 591 643,70 | 0,00 |

Les ventes couvrent **98 666 commandes**. Les 775 commandes sans article et les 8 avertissements concernent des commandes. Aucun article n'a été rejeté.

---

## 4. Analyses SQL et Enseignements Métier *(Page 5 — M3)*

Les neuf requêtes figurent dans [analyse.sql](../02_sql/analyse.sql). Référence : 112 650 articles, 98 666 commandes, 13 591 643,70 R$ de CA hors port et 137,75 R$ de panier moyen.

| Analyse | Résultat et enseignement |
| --- | --- |
| 1.1 CA mensuel et LAG | Novembre 2017 atteint 1 010 271,37 R$ (+52,10 % sur octobre). Septembre 2018 est incomplet (1 commande) : ne pas interpréter la chute finale comme une tendance. |
| 1.2 Top 10 catégories | Santé/beauté arrive première avec 1 258 681,34 R$ (9,26 %), devant montres/cadeaux (8,87 %). La contribution est répartie : éviter de dépendre d'une seule catégorie. |
| 1.3 ROLLUP | Le total global restitue 13 591 643,70 R$ sans double compte. Les sous-totaux État permettent d'identifier les marchés à approfondir par catégorie. |
| 2.1 Délai et retard | Globalement, 6 535 des 96 476 commandes évaluables sont en retard (6,77 %), délai moyen 12,50 jours. Comparer chaque État sur son propre dénominateur, pas sur une moyenne de taux. |
| 2.2 Cinq États mal servis | AL 21,41 %, MA 17,43 %, SE 15,22 %, PI 13,87 %, CE 13,76 %. AL est prioritaire pour le taux, CE mérite aussi attention (176 retards). |
| 3.1 Satisfaction | Avis moyens : 4,29/5 à temps contre 2,27/5 en retard. Cette association de 2,02 points ne prouve pas à elle seule un lien causal. |
| 3.2 Tranches de retard | Notes : 4,29 (0), 3,29 (1–3), 2,10 (4–7), 1,70 (>7 jours). Prioriser les retards les plus longs et informer les clients en amont. |
| 4.1 RANK vendeurs | En Bahia, le vendeur 53243585… est premier avec 222 776,05 R$ et 358 commandes. Comparer les vendeurs au sein de chaque État ; conserver les ex æquo. |
| 4.2 Surveillance | Sept vendeurs cumulent au moins 20 commandes et une note moyenne <3 ; 2eb702… a 202 commandes et 2,70/5. Un avis de commande multi-vendeurs ne permet pas d’attribuer seul la responsabilité. |

---

## 5. Tableau de Bord Power BI et Recommandations Chiffrées *(Page 6 — M3)*

Le [projet Power BI](../03_dashboard/Olist.pbip) comprend Direction, Opérations, Clients à risque et une page complémentaire Ventes & vendeurs. Les KPI comptent les commandes distinctes et excluent les valeurs manquantes des moyennes et taux.

1. **Alagoas** : 85/397 retards (21,41 %), délai moyen 24,50 jours. Examiner les transporteurs/routes et viser <15 %, soit au plus 59 retards sur un volume comparable (au moins 26 retards évités).
2. **Retards >7 jours** : 2 782 avis, note moyenne 1,70/5. Déclencher des alertes et contacter les clients ; objectif de réduction de 20 % du nombre de commandes dans cette tranche à volume comparable.
3. **Vendeurs critiques** : accompagner les sept vendeurs ; exemple 2eb702… (202 commandes, 2,70/5). Audit qualité/logistique et cible ≥3/5 avant sortie du suivi, avec contrôle du volume.

Ces cibles sont proposées, non des gains déjà observés. Ajouter les [captures natives haute résolution](../03_dashboard/screenshots/) après actualisation et sauvegarde du PBIX sur Windows.

---

## 6. Défi Final IA : Prédire les Clients Mécontents *(Pages 7–8 — M4)*

- `[TODO M4]` **Préparation & EDA :** Extraction SQL depuis `dw` (1 ligne/commande livrée, cible `mecontent = 1` si `note <= 2`, zéro *data leakage*), taux de mécontents et déséquilibre de classes.
- `[TODO M4]` **Modélisation & Split Temporel :** Justification du split temporel vs aléatoire ; comparaison Arbre de décision vs Forêt aléatoire (matrice de confusion, précision, rappel, F1-score ; pourquoi l'accuracy seule est trompeuse ; métrique prioritaire pour le service client).
- `[TODO M4]` **Explicabilité :** Importance des variables et premières règles de l'arbre (rôle du retard de livraison).
- `[TODO M4 + M3]` **Réintégration BI ↔ IA :** Écriture dans `dw.score_mecontentement` et capture de la Page 3 **« Clients à risque »**.

---

## 7. Conclusion *(Fin Page 8 — Équipe)*

Ce projet met en œuvre une chaîne décisionnelle complète et reproductible autour du jeu de données réel **Olist** : de la modélisation en étoile (`dw.fact_ventes` et sept dimensions *role-playing*) à un pipeline PostgreSQL idempotent et intégralement réconcilié (**112 650 articles**, **98 666 commandes**, **13 591 643,70 R$** de CA hors port avec **0,00 R$** d'écart), jusqu'à l'exploitation analytique SQL, au tableau de bord **Power BI** et à la boucle proactive **BI ↔ IA**.

Les analyses montrent une forte croissance commerciale jusqu'en novembre 2017, un taux de retard global de **6,77 %** concentré sur certains États du Nordeste (jusqu'à **21,41 %** en Alagoas), une chute marquée de la satisfaction en cas de retard (**4,29/5** à temps contre **2,27/5** en retard, et **1,70/5** au-delà de 7 jours) ainsi que **7 vendeurs** nécessitant un suivi prioritaire. En réintégrant dans `dw.score_mecontentement` les scores prédictifs calculés dès la livraison (**13 819** livraisons récentes scorées hors apprentissage) pour alimenter la page **« Clients à risque »**, l'entrepôt passe du constat rétrospectif à l'action préventive du service client.

**Perspectives :** intégrer le suivi transporteur en temps réel avant livraison pour alerter encore plus tôt, calibrer le seuil d'alerte selon le coût réel de contact du service client, et automatiser le rafraîchissement quotidien de l'ETL et du scoring.
