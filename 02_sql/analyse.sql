-- ============================================================================
-- 02_sql/analyse.sql — Responsable : Membre 3 (Data Analyst & BI)
-- Objectif : Répondre aux 4 axes métier depuis dw
-- RAPPEL : Un taux (retard, part, évolution) = rapport de deux sommes,
--          JAMAIS une moyenne de taux.
-- ============================================================================

-- =========================
-- 1. VENTES
-- =========================
-- 1.1 CA, nombre de commandes et panier moyen par mois + évolution vs mois précédent (LAG)
-- TODO [Membre 3]

-- 1.2 Top 10 catégories par CA + leur part du CA total
-- TODO [Membre 3]

-- 1.3 CA par État et par catégorie avec sous-totaux (GROUP BY ROLLUP)
-- TODO [Membre 3]

-- =========================
-- 2. LIVRAISON
-- =========================
-- 2.1 Délai moyen de livraison et taux de commandes en retard par État du client
-- TODO [Membre 3]

-- 2.2 Top 5 États les plus mal servis
-- TODO [Membre 3]

-- =========================
-- 3. SATISFACTION
-- =========================
-- 3.1 Note moyenne selon que la commande est arrivée à temps ou en retard
-- TODO [Membre 3]

-- 3.2 Note moyenne par tranche de jours de retard (0, 1 à 3, 4 à 7, > 7)
-- TODO [Membre 3]

-- =========================
-- 4. VENDEURS
-- =========================
-- 4.1 Classement des vendeurs par CA avec RANK() à l'intérieur de chaque État
-- TODO [Membre 3]

-- 4.2 Vendeurs ayant au moins 20 commandes et une note moyenne < 3
-- TODO [Membre 3]
