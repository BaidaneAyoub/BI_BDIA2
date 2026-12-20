# Étape 4 — Tableau de bord Power BI Desktop (M3)

## Ouvrir le projet
1. Charger PostgreSQL selon le [README principal](../README.md) (base Olist complète, scripts M1/M2 sur une base dédiée). Ne pas relancer creation.sql sur une base contenant les scores M4.
2. Exécuter les neuf analyses et les contrôles en lecture seule depuis la racine :

```powershell
psql -X -v ON_ERROR_STOP=1 -U postgres -d olist_bi -f 02_sql/analyse.sql -f 02_sql/tests_m3.sql
```

3. Ouvrir **Olist.pbip** dans Power BI Desktop (projet PBIP et format PBIR ; activer les fonctionnalités de projet et de format de rapport amélioré si demandées par Desktop). Dans Transformer les données → Gérer les paramètres, vérifier `Serveur = localhost:5432` et `Base = olist_bi`. Modifier si nécessaire.
4. Actualiser, saisir les identifiants PostgreSQL locaux à l’invite, puis appliquer les modifications. Le modèle importe uniquement les tables et vues de `dw`. Aucun fichier CSV, instantané, cache ou mot de passe n'est livré dans ce dossier.
5. Après vérification, Fichier → Enregistrer sous → fichier Power BI Desktop **Olist.pbix** dans ce dossier. Conserver également le PBIP et ses deux dossiers pour modifier/versionner le rapport. Les identifiants restent locaux.

## Pages et critères
- **Direction** : CA hors port, panier moyen, taux de retard, note moyenne, cibles et couleurs d’alerte ; CA mensuel ; carte du Brésil par État. Les cibles indicatives sont 1 M R$ par mois actif, 140 R$ par panier, 10 % de retard maximum, 4,2/5 minimum ; à valider avec l’équipe. Carte SVG DAX hors ligne, couleurs selon les filtres ; les polygones ne sont pas cliquables.
- **Opérations** : filtres année, catégorie et État ; délais et satisfaction ; vendeurs à surveiller (au moins 20 commandes, note moyenne <3).
- **Clients à risque** : connexion à `dw.score_mecontentement`, jointure au grain article via order_id, filtres État/catégorie/date, comptages distincts, liste triée par probabilité décroissante, alertes selon `classe_predite` (pas de seuil artificiel).
- **Ventes & vendeurs** : page complémentaire (ventes, catégories, performance commerciale).

## Intégration M4
Suivre [les instructions M4](../04_ml_defi/README.md) dans la même base PostgreSQL : publier les scores avec `python 04_ml_defi/write_scores_to_dw.py` puis exécuter `04_ml_defi/tests_m4.sql`. Actualiser Power BI. Le pipeline M4 prévoit 13 819 livraisons admissibles depuis juillet 2018 sur l'instantané de référence ; seuls les scores publiés sont affichés. La page risque est volontairement vide si la table est vide. Une probabilité n'est pas une certitude ; classe 1 vise une note ≤2/5 à la livraison.

## Contrôles de référence (sans filtre)
| Indicateur | Valeur |
|---|---:|
| Articles | 112 650 |
| Commandes avec article | 98 666 |
| CA hors port | 13 591 643,70 R$ |
| Panier moyen | 137,75 R$ |
| Taux de retard | 6,77 % (6 535 / 96 476) |
| Délai moyen | 12,50 jours |
| Note moyenne | 4,10/5 |
| Vendeurs à surveiller | 7 |

CA = SUM(prix), toutes lignes ; commandes distinctes ; délais et notes dédupliqués par commande ; valeurs inconnues exclues des taux et moyennes. Voir [mesures DAX](DAX.md), [sources cartographiques](SOURCES_CARTE.md) et [validation](VALIDATION.md).

## Livrables à finaliser sous Windows
- `Olist.pbix` sauvegardé après actualisation réelle (pas un fichier renommé).
- Captures natives haute résolution des pages dans [screenshots](screenshots/README.md).
- [Rapport M3](../05_rapport_soutenance/rapport_structure.md) : résultats et recommandations intégrés ; ajouter les captures après vérification de Desktop.

Le code PBIP est livré, mais le PBIX final et les captures natives ne sont pas encore disponibles. Pour un PBIX créé depuis l'ancien ZIP en mode SNAPSHOT, préférer ouvrir ce PBIP PostgreSQL et enregistrer après actualisation, ou définir Mode=POSTGRES dans l'ancien PBIX avant l'actualisation.
