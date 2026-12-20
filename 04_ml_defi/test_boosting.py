"""Tests du protocole de comparaison, sans chargement du DW."""
import unittest

import numpy as np
import pandas as pd

from comparaison_boosting import add_blend, prepare, score
from pipeline_ml import CAT, FEATURES


class BoostingTests(unittest.TestCase):
    def test_unknown_category(self):
        train = pd.DataFrame({c: [0., 1.] for c in FEATURES})
        valid = train.copy()
        for col in CAT:
            train[col] = ["a", "b"]
            valid[col] = ["b", "nouveau"]
        a, b = prepare(train, valid)
        for col in CAT:
            self.assertEqual(a[col].dtype, b[col].dtype)
            self.assertEqual(b[col].iloc[1], "__autre__")
            self.assertNotIn("nouveau", a[col].cat.categories)

    def test_weight_correction(self):
        class Example:
            def predict_proba(self, x):
                return np.array([[1., 0.], [.25, .75], [0., 1.]])

        np.testing.assert_allclose(score(Example(), None, 3), [0., .5, 1.])

    def test_blend_uses_three_boosters_only(self):
        scores = {"Arbre": [1.], "XGBoost": [.1], "LightGBM": [.2], "CatBoost": [.3]}
        add_blend(scores)
        np.testing.assert_allclose(scores["Moyenne"], [.2])
