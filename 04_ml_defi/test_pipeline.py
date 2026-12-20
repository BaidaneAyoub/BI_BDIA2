"""Tests locaux sans base de données : python -m unittest discover -s 04_ml_defi."""
import unittest

import pandas as pd

from pipeline_ml import FEATURES, choose_threshold, prior_risk, scoring_orders, split
from write_scores_to_dw import validate_scores, write_scores


class PipelineTests(unittest.TestCase):
    def test_timing(self):
        rows = []
        for month in ("04", "05", "07"):
            for label in (0, 1):
                rows.append((f"2018-{month}-01", f"2018-{month}-02", False, label))
        rows.extend([
            ("2018-04-30", "2018-05-01", False, 1),  # réponse trop tardive
            ("2018-06-30", "2018-07-01", False, 0),
            ("2018-07-03", "2018-07-02", True, 1),   # déjà notée
            (None, "2018-07-02", False, 1),
            ("2018-07-04", None, None, None),        # BI uniquement
        ])
        data = pd.DataFrame(rows, columns=["date_livraison", "derniere_reponse",
                                           "deja_notee", "mecontent"])
        for col in ["date_livraison", "derniere_reponse"]:
            data[col] = pd.to_datetime(data[col])
        train, valid, test, recent = split(data)
        self.assertEqual(list(train.index), [0, 1])
        self.assertEqual(list(valid.index), [2, 3])
        self.assertEqual(list(test.index), [4, 5])
        self.assertEqual(list(recent.index), [4, 5, 10])
        self.assertTrue(set(FEATURES).isdisjoint(data.columns))

    def test_scoring_without_training_data_or_labels(self):
        data = pd.DataFrame({
            "date_livraison": pd.to_datetime(["2018-06-30", "2018-07-01", "2018-07-02",
                                              "2018-07-03", None]),
            "deja_notee": pd.array([False, False, True, None, False], dtype="boolean"),
        })
        self.assertEqual(list(scoring_orders(data).index), [1, 3])

    def test_prior_reviews_only(self):
        # Deux articles du même vendeur, une réponse antidatée, une à la
        # date d'achat et une après le gel de l'historique.
        items = pd.DataFrame({
            "order_id": list("aabcde"), "vendeur_sk": [1] * 6,
            "reponse": pd.to_datetime(["2018-01-02", "2018-01-02", "2018-02-01",
                                       "2018-01-05", "2018-05-02", None]),
            "negatif": [1, 1, 0, 1, 1, None],
            "note": [1, 1, 4, 1, 1, None],
        })
        purchases = pd.DataFrame({
            "order_id": list("abcde"),
            "date_achat": pd.to_datetime(["2018-01-01", "2018-01-20", "2018-02-01",
                                          "2018-04-25", "2018-07-01"]),
        })
        result = prior_risk(items, purchases, "vendeur", 10)
        self.assertEqual(list(result.avis_vendeur), [0, 1, 1, 2, 2])
        self.assertAlmostEqual(result.loc["e", "risque_vendeur"], 2 / 12)

    def test_recent_history_window(self):
        # La première note basse disparaît de la fenêtre des 25 derniers avis.
        purchases = pd.DataFrame({"order_id": range(27),
                                  "date_achat": pd.date_range("2018-01-01", periods=27)})
        items = purchases[["order_id"]].copy()
        items["reponse"] = purchases.date_achat + pd.Timedelta(hours=6)
        items["vendeur_sk"] = 1
        items["negatif"] = [1] + [0] * 26
        items["note"] = [1] + [5] * 26
        result = prior_risk(items, purchases, "vendeur", 10)
        self.assertAlmostEqual(result.loc[25, "recent_vendeur"], 2 / 35)
        self.assertAlmostEqual(result.loc[26, "recent_vendeur"], 1 / 35)
        self.assertAlmostEqual(result.loc[26, "qualite_vendeur"], (41 + 126) / 36)

    def test_recall_constraint(self):
        labels = [1, 0, 0, 0, 1]
        prob = [.9, .8, .7, .6, .1]
        self.assertEqual(choose_threshold(labels, prob)[0], .9)
        self.assertEqual(choose_threshold(labels, prob, .8)[0], .1)

    def test_invalid_batch_before_connection(self):
        cols = ["order_id", "probabilite", "classe_predite"]
        row = ("a", .2, 1)
        for batch in ([], [row, row], [(None, .5, 1)], [("a", 1.1, 1)],
                      [("a", .1, 2)], [("a", None, 1)]):
            with self.subTest(batch=batch), self.assertRaises(ValueError):
                write_scores(pd.DataFrame(batch, columns=cols), engine=object())
            with self.subTest(check=batch), self.assertRaises(ValueError):
                validate_scores(pd.DataFrame(batch, columns=cols))
