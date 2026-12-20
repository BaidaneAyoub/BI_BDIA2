"""Exporter et utiliser les trois modèles du classement de test publié."""
import json
from importlib.metadata import version

import joblib
import pandas as pd
from sklearn.metrics import confusion_matrix

from comparaison_boosting import encode, grid, prepare, sklearn_grid
from pipeline_ml import CAT, FEATURES, HERE, choose_threshold, extract, get_engine, predict, split

ROOT = HERE / "models"
NAMES = {"decision_tree": "Arbre", "extra_trees": "ExtraTrees", "xgboost": "XGBoost"}


def selected():
    for family, depth, _, weight, model in sklearn_grid():
        if family == "Arbre":
            yield "decision_tree", encode(model)
        elif family == "ExtraTrees" and depth == 18 and weight == 1:
            yield "extra_trees", encode(model)
    for _, depth, _, weight, model in grid(("XGBoost",)):
        if depth == 3 and weight == 1:
            yield "xgboost", model


def load_scores(name, data, root=ROOT):
    """Utiliser uniquement les fichiers joblib provenant d'une source de confiance."""
    if name not in NAMES:
        raise ValueError(f"Modèle inconnu : {name}")
    folder = root / name
    meta = json.loads((folder / "metadata.json").read_text(encoding="utf-8"))
    if meta["features"] != FEATURES or meta["name"] != name:
        raise ValueError("Modèle incompatible avec le schéma des variables")
    x = data[FEATURES].copy()
    for col, categories in meta["categories"].items():
        x[col] = pd.Categorical(x[col].where(x[col].isin(categories), "__autre__"),
                                categories=categories)
    if name == "xgboost":
        from xgboost import XGBClassifier
        model = XGBClassifier(n_jobs=3)
        model.load_model(folder / "model.json")
    else:
        if version("scikit-learn") != meta["versions"]["scikit-learn"]:
            raise RuntimeError("Installer la version de scikit-learn indiquée dans metadata.json")
        model = joblib.load(folder / "model.joblib")
    x["order_id"] = data.order_id
    return predict(model, meta["threshold"], x)


def export(data, root=ROOT):
    train, valid, test, recent = split(data)
    x_train, x_valid, x_test, x_recent = prepare(train, valid, test, recent)
    expected = pd.read_csv(HERE / "test_boosting.csv").set_index("modèle")
    for name, model in selected():
        model.fit(x_train, train.mecontent.astype(int))
        cut, _, _, _ = choose_threshold(valid.mecontent, model.predict_proba(x_valid)[:, 1], .40)
        pred = model.predict_proba(x_test)[:, 1] >= cut
        _, fp, fn, tp = confusion_matrix(test.mecontent, pred, labels=[0, 1]).ravel()
        row = expected.loc[NAMES[name]]
        if (tp, fp, fn) != (row.VP, row.FP, row.FN):
            raise ValueError(f"Résultats différents du classement pour {name}")
        folder = root / name
        folder.mkdir(parents=True, exist_ok=True)
        packages = ["pandas", "numpy", "scipy", "scikit-learn", "joblib"]
        versions = {p: version(p) for p in packages}
        if name == "xgboost":
            import xgboost
            versions["xgboost"] = xgboost.__version__
            model.save_model(folder / "model.json")
        else:
            joblib.dump(model, folder / "model.joblib", compress=3)
        meta = dict(name=name, threshold=float(cut), features=FEATURES, versions=versions,
                    categories={k: x_train[k].cat.categories.tolist() for k in CAT},
                    test=dict(tp=int(tp), fp=int(fp), fn=int(fn), f1=float(row.F1)))
        (folder / "metadata.json").write_text(
            json.dumps(meta, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        restored = load_scores(name, recent, root)
        before = predict(model, cut, x_recent.assign(order_id=recent.order_id))
        pd.testing.assert_frame_equal(before, restored)
        print(f"{name} : {len(restored)} scores identiques après relecture, F1={row.F1:.4f}",
              flush=True)


if __name__ == "__main__":
    export(extract(get_engine()))
