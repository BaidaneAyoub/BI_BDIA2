"""Comparaison hors ligne. Aucune écriture dans le DW."""
import numpy as np
import pandas as pd
from sklearn.compose import ColumnTransformer
from sklearn.metrics import average_precision_score, confusion_matrix
from sklearn.ensemble import ExtraTreesClassifier, HistGradientBoostingClassifier
from sklearn.tree import DecisionTreeClassifier
from sklearn.impute import SimpleImputer
from sklearn.linear_model import LogisticRegression
from sklearn.pipeline import make_pipeline
from sklearn.preprocessing import OneHotEncoder, StandardScaler

from pipeline_ml import CAT, FEATURES, HERE, candidates, choose_threshold, extract, get_engine, split


def prepare(train, *others):
    """Conserver les mêmes modalités dans les trois périodes, apprises sur train."""
    frames = [d[FEATURES].copy() for d in (train, *others)]
    for col in CAT:
        categories = sorted(train[col].dropna().unique()) + ["__autre__"]
        for frame in frames:
            known = frame[col].where(frame[col].isin(categories), "__autre__")
            frame[col] = pd.Categorical(known, categories=categories)
    return frames


def grid(families=("XGBoost", "LightGBM", "CatBoost")):
    """Grille des trois implémentations à variables catégorielles natives."""
    # Deux complexités, avec et sans pondération de la classe rare.
    for depth, rounds in [(3, 130), (6, 180)]:
        for weight in (1, 3):
            common = dict(n_estimators=rounds, learning_rate=.05, max_depth=depth,
                          scale_pos_weight=weight, random_state=42, n_jobs=3)
            if "XGBoost" in families:
                from xgboost import XGBClassifier
                yield "XGBoost", depth, rounds, weight, XGBClassifier(
                    **common, tree_method="hist", enable_categorical=True, min_child_weight=15,
                    reg_lambda=5, subsample=.9, colsample_bytree=.85)
            if "LightGBM" in families:
                from lightgbm import LGBMClassifier
                yield "LightGBM", depth, rounds, weight, LGBMClassifier(
                    **common, num_leaves=min(31, 2**depth), min_child_samples=80,
                    reg_lambda=5, colsample_bytree=.85, verbosity=-1, deterministic=True,
                    force_col_wise=True)
            if "CatBoost" in families:
                from catboost import CatBoostClassifier
                yield "CatBoost", depth, rounds, weight, CatBoostClassifier(
                    iterations=rounds, depth=depth, learning_rate=.05, l2_leaf_reg=5,
                    scale_pos_weight=weight, random_seed=42, thread_count=3,
                    cat_features=CAT, verbose=False, allow_writing_files=False)


def sklearn_grid():
    # Réexécuter les modèles retenus précédemment pour comparer à budget égal.
    for name, _, model in candidates():
        if name == "Arbre 4/80":
            yield "Arbre", 4, 1, 1, model
        if name == "Boosting 7/100":
            yield "HistGradientBoosting", None, 100, 1, model
    # Deux alternatives aux modèles de boosting, avec le même protocole.
    for weight in (1, 3):
        for c in (.1, 1.):
            # sklearn 1.10 introduit alpha = 1/C.
            penalty = {"alpha": 1 / c} if "alpha" in LogisticRegression().get_params() else {"C": c}
            yield "Logistique", None, f"C={c}", weight, LogisticRegression(
                **penalty, max_iter=500, class_weight={0: 1, 1: weight}, random_state=42)
        for depth in (10, 18):
            yield "ExtraTrees", depth, 150, weight, ExtraTreesClassifier(
                n_estimators=150, max_depth=depth, min_samples_leaf=8, n_jobs=3,
                class_weight={0: 1, 1: weight}, random_state=42)


def encode(model):
    num = SimpleImputer(strategy="median")
    if isinstance(model, LogisticRegression):
        num = make_pipeline(num, StandardScaler())
    prep = ColumnTransformer([
        ("num", num, [c for c in FEATURES if c not in CAT]),
        ("cat", OneHotEncoder(handle_unknown="ignore", sparse_output=False), CAT),
    ])
    return make_pipeline(prep, model)


def score(model, x, weight):
    # Annuler le décalage des cotes dû à la pondération avant la moyenne.
    # Les scores restent non calibrés. La transformation conserve leur classement.
    p = model.predict_proba(x)[:, 1].astype(float)
    return p / (p + weight * (1 - p))


def add_blend(scores):
    """Combinaison sans poids appris sur les résultats du test."""
    families = ["XGBoost", "LightGBM", "CatBoost"]
    if all(f in scores for f in families):
        scores["Moyenne"] = np.mean([scores[f] for f in families], axis=0)


def compare(train, valid, test, experiments):
    """Choisir un paramétrage par famille, puis mesurer sur la période récente."""
    x_train, x_valid, x_test = prepare(train, valid, test)
    winners, history = {}, []
    for family, depth, rounds, weight, model in experiments():
        if isinstance(model, (LogisticRegression, ExtraTreesClassifier,
                              DecisionTreeClassifier, HistGradientBoostingClassifier)):
            model = encode(model)
        model.fit(x_train, train.mecontent.astype(int))
        p = score(model, x_valid, weight)
        cut, precision, recall, f1 = choose_threshold(valid.mecontent, p, .40)
        history.append([family, depth, rounds, weight, cut, precision, recall, f1])
        print(f"{family} profondeur={depth} poids={weight} F1 validation={f1:.4f}", flush=True)
        if family not in winners or f1 > winners[family][0]:
            winners[family] = (f1, model, weight, p)

    # Les paramètres de chaque famille et les seuils sont figés avant le test.
    valid_scores = {k: v[3] for k, v in winners.items()}
    add_blend(valid_scores)
    rules = {k: choose_threshold(valid.mecontent, p, .40) for k, p in valid_scores.items()}
    test_scores = {k: score(m, x_test, w) for k, (_, m, w, _) in winners.items()}
    add_blend(test_scores)
    rows = []
    y = test.mecontent.to_numpy(dtype=int)
    for family, p in test_scores.items():
        cut, _, _, f1_valid = rules[family]
        _, fp, fn, tp = confusion_matrix(y, p >= cut, labels=[0, 1]).ravel()
        top = np.argsort(-p, kind="stable")[:1000]
        rows.append([family, f1_valid, cut, tp / max(1, tp + fp), tp / (tp + fn),
                     2 * tp / (2 * tp + fp + fn), tp, fp, fn,
                     average_precision_score(y, p), y[top].sum()])
    tuning = pd.DataFrame(history, columns=["modèle", "profondeur", "itérations_ou_C", "poids",
                                           "seuil", "précision_val", "rappel_val", "F1_val"])
    results = pd.DataFrame(rows, columns=["modèle", "F1_val", "seuil", "précision", "rappel",
                                          "F1", "VP", "FP", "FN", "AP", "VP_top_1000"])
    return tuning, results.sort_values("F1_val", ascending=False)


def all_models():
    yield from sklearn_grid()
    yield from grid()


def export_results(tuning, results):
    tuning.to_csv(HERE / "validation_boosting.csv", index=False, float_format="%.8f")
    results.to_csv(HERE / "test_boosting.csv", index=False, float_format="%.8f")
    print(results.round(4).to_string(index=False))


if __name__ == "__main__":
    train, valid, test, _ = split(extract(get_engine()))
    export_results(*compare(train, valid, test, all_models))
