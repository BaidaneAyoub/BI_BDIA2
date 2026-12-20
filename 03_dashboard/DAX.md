# Mesures DAX — édition professionnelle

Les mesures sont intégrées dans le modèle.

## Ventes

### CA hors port
```dax
CA hors port = SUM(Ventes[prix])
```

### Commandes
```dax
Commandes = COALESCE(DISTINCTCOUNT(Ventes[order_id]),0)
```

### Articles
```dax
Articles = SUM(Ventes[quantite])
```

### Panier moyen
```dax
Panier moyen = DIVIDE([CA hors port], [Commandes])
```

### Port total
```dax
Port total = SUM(Ventes[frais_port])
```

### Montant payé
```dax
Montant payé = SUMX(VALUES(Ventes[order_id]), CALCULATE(MAX(Ventes[montant_paye_commande])))
```

### Délai moyen
```dax
Délai moyen = AVERAGEX(VALUES(Ventes[order_id]), CALCULATE(MAX(Ventes[delai_livraison_jours])))
```

### Note moyenne
```dax
Note moyenne = AVERAGEX(VALUES(Ventes[order_id]), CALCULATE(MAX(Ventes[note_client])))
```

### Note selon retard
```dax
Note selon retard = CALCULATE([Note moyenne], KEEPFILTERS(NOT ISBLANK(Ventes[retard_jours])))
```

### Commandes évaluables
```dax
Commandes évaluables = COALESCE(COUNTROWS(FILTER(VALUES(Ventes[order_id]), NOT ISBLANK(CALCULATE(MAX(Ventes[est_en_retard]))))),0)
```

### Commandes en retard
```dax
Commandes en retard = COALESCE(COUNTROWS(FILTER(VALUES(Ventes[order_id]), CALCULATE(MAX(Ventes[est_en_retard])) = 1)),0)
```

### Taux de retard
```dax
Taux de retard = DIVIDE([Commandes en retard], [Commandes évaluables])
```

### Avis disponibles
```dax
Avis disponibles = COALESCE(COUNTROWS(FILTER(VALUES(Ventes[order_id]), NOT ISBLANK(CALCULATE(MAX(Ventes[note_client]))))),0)
```

### CA mois précédent
```dax
CA mois précédent = VAR D = MAX('Dates achat'[date_achat]) RETURN IF(HASONEVALUE('Dates achat'[annee_mois_achat]) && NOT ISBLANK(D), CALCULATE([CA hors port], FILTER(ALL('Dates achat'), 'Dates achat'[date_achat] >= EOMONTH(D,-2)+1 && 'Dates achat'[date_achat] <= EOMONTH(D,-1))))
```

### Croissance CA
```dax
Croissance CA = DIVIDE([CA hors port] - [CA mois précédent], [CA mois précédent])
```

### Part CA catégorie
```dax
Part CA catégorie = DIVIDE([CA hors port], CALCULATE([CA hors port], REMOVEFILTERS(Produits[categorie_en])))
```

### Cible CA
```dax
Cible CA = VAR Mois = CALCULATETABLE(VALUES('Dates achat'[annee_mois_achat]), CROSSFILTER(Ventes[date_achat_sk], 'Dates achat'[date_achat_sk], BOTH)) RETURN 1000000 * COUNTROWS(FILTER(Mois, NOT ISBLANK('Dates achat'[annee_mois_achat])))
```

### Cible panier
```dax
Cible panier = 140
```

### Cible retard
```dax
Cible retard = 0.10
```

### Cible note
```dax
Cible note = 4.2
```

### Vendeur à surveiller
```dax
Vendeur à surveiller = IF([Commandes] >= 20 && NOT ISBLANK([Note moyenne]) && [Note moyenne] < 3, 1, BLANK())
```

### Commandes à surveiller
```dax
Commandes à surveiller = IF([Vendeur à surveiller]=1,[Commandes],BLANK())
```

### Note à surveiller
```dax
Note à surveiller = IF([Vendeur à surveiller]=1,[Note moyenne],BLANK())
```

### Couleur CA
```dax
Couleur CA = IF(ISBLANK([CA hors port]), "#7B8794", IF([CA hors port] >= [Cible CA], "#087E64", "#C43B47"))
```

### Statut CA
```dax
Statut CA = IF(ISBLANK([CA hors port]), "Non disponible", IF([CA hors port] >= [Cible CA], "Objectif atteint", "À surveiller"))
```

### Couleur panier
```dax
Couleur panier = IF(ISBLANK([Panier moyen]), "#7B8794", IF([Panier moyen] >= [Cible panier], "#087E64", "#C43B47"))
```

### Statut panier
```dax
Statut panier = IF(ISBLANK([Panier moyen]), "Non disponible", IF([Panier moyen] >= [Cible panier], "Objectif atteint", "À surveiller"))
```

### Couleur retard
```dax
Couleur retard = IF(ISBLANK([Taux de retard]), "#7B8794", IF([Taux de retard] <= [Cible retard], "#087E64", "#C43B47"))
```

### Statut retard
```dax
Statut retard = IF(ISBLANK([Taux de retard]), "Non disponible", IF([Taux de retard] <= [Cible retard], "Objectif atteint", "À surveiller"))
```

### Couleur note
```dax
Couleur note = IF(ISBLANK([Note moyenne]), "#7B8794", IF([Note moyenne] >= [Cible note], "#087E64", "#C43B47"))
```

### Statut note
```dax
Statut note = IF(ISBLANK([Note moyenne]), "Non disponible", IF([Note moyenne] >= [Cible note], "Objectif atteint", "À surveiller"))
```

### Carte Brésil SVG
La mesure ImageUrl contient les 27 chemins géographiques simplifiés et calcule une couleur selon le CA relatif à l’État le plus important de la sélection. Le DAX complet est intégré dans model.bim.

### Commandes à temps
```dax
Commandes à temps = [Commandes évaluables] - [Commandes en retard]
```

### Taux à temps
```dax
Taux à temps = DIVIDE([Commandes à temps], [Commandes évaluables])
```

### Vendeurs surveillés
```dax
Vendeurs surveillés = COUNTROWS(FILTER(VALUES(Vendeurs[seller_id]), CALCULATE([Vendeur à surveiller]) = 1)) + 0
```

### Rang catégorie
```dax
Rang catégorie = IF(NOT ISBLANK([CA hors port]), RANKX(ALLSELECTED(Produits[categorie_en]), [CA hors port],,DESC,SKIP))
```

### Top 10 catégorie
```dax
Top 10 catégorie = IF(NOT ISBLANK([Rang catégorie]) && [Rang catégorie]<=10,1,BLANK())
```

### Rang retard État
```dax
Rang retard État = IF([Commandes évaluables]>0, RANKX(FILTER(ALLSELECTED('Géographie client'[etat_client]), CALCULATE([Commandes évaluables])>0), [Taux de retard],,DESC,SKIP))
```

### Top 5 retard
```dax
Top 5 retard = IF(NOT ISBLANK([Rang retard État]) && [Rang retard État]<=5,1,BLANK())
```

### Couleur tranche retard
```dax
Couleur tranche retard = SWITCH(SELECTEDVALUE(Ventes[Tranche retard]), "0 · À temps", "#0D9488", "1–3 jours", "#E59B35", "4–7 jours", "#EC795F", "> 7 jours", "#D84B59", "#94A3B8")
```

### Couleur taux État
```dax
Couleur taux État = IF(ISBLANK([Taux de retard]), "#94A3B8", IF([Taux de retard] > [Cible retard], "#D84B59", "#0D9488"))
```

### Rang vendeur
```dax
Rang vendeur = IF(ISINSCOPE(Vendeurs[seller_id]) && NOT ISBLANK([CA hors port]), RANKX(FILTER(CALCULATETABLE(VALUES(Vendeurs[seller_id]), REMOVEFILTERS(Vendeurs[seller_id])), NOT ISBLANK(CALCULATE([CA hors port]))), [CA hors port],,DESC,SKIP))
```

### Note à temps
```dax
Note à temps = CALCULATE([Note moyenne], KEEPFILTERS(Ventes[est_en_retard] = 0), KEEPFILTERS(NOT ISBLANK(Ventes[est_en_retard])))
```

### Note en retard
```dax
Note en retard = CALCULATE([Note moyenne], KEEPFILTERS(Ventes[est_en_retard] = 1))
```

### Écart satisfaction
```dax
Écart satisfaction = IF(NOT ISBLANK([Note à temps]) && NOT ISBLANK([Note en retard]), [Note à temps] - [Note en retard])
```

## Risques

### Commandes scorées
```dax
Commandes scorées = COALESCE(DISTINCTCOUNTNOBLANK(Risques[order_id]),0)
```

### Probabilité risque
```dax
Probabilité risque = MAX(Risques[probabilite])
```

### Classe prédite
```dax
Classe prédite = MAX(Risques[classe_predite])
```

### Commandes à risque
```dax
Commandes à risque = COALESCE(CALCULATE(DISTINCTCOUNTNOBLANK(Risques[order_id]), Risques[classe_predite]=1),0)
```

### Probabilité moyenne
```dax
Probabilité moyenne = AVERAGEX(VALUES(Risques[order_id]),CALCULATE(MAX(Risques[probabilite])))
```

### État commande
```dax
État commande = CONCATENATEX(CALCULATETABLE(VALUES('Géographie client'[etat_client]), CROSSFILTER(Risques[geo_client_sk], 'Géographie client'[geo_client_sk], BOTH)), 'Géographie client'[etat_client], ", ")
```

### Catégories commande
```dax
Catégories commande = CONCATENATEX(CALCULATETABLE(VALUES(Produits[categorie_en]), CROSSFILTER(Risques[produit_sk], Produits[produit_sk], BOTH)), Produits[categorie_en], ", ")
```

### Couverture scoring
```dax
Couverture scoring = DIVIDE([Commandes scorées], [Commandes])
```

### Part à risque
```dax
Part à risque = DIVIDE([Commandes à risque], [Commandes scorées])
```

### Risques état graphique
```dax
Risques état graphique = IF([Commandes scorées]>0,[Commandes à risque],BLANK())
```

### Scores état graphique
```dax
Scores état graphique = IF([Commandes scorées]>0,[Commandes scorées],BLANK())
```

### Couleur disponibilité
```dax
Couleur disponibilité = IF([Commandes scorées]>0,"#087E64","#B7791F")
```

### Disponibilité scores
```dax
Disponibilité scores = IF([Commandes scorées]=0, "Aucun score chargé", "Scores disponibles")
```

## Source

### Source des données
```dax
Source des données = SELECTEDVALUE('Source'[Mode actif])
```