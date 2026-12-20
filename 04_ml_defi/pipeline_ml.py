"""Prévision à la livraison sur l'instantané Olist de 2016 à 2018."""
import os
from pathlib import Path

import numpy as np
import pandas as pd
from dotenv import load_dotenv
from sklearn.compose import ColumnTransformer
from sklearn.ensemble import HistGradientBoostingClassifier, RandomForestClassifier
from sklearn.impute import SimpleImputer
from sklearn.metrics import precision_recall_curve
from sklearn.pipeline import make_pipeline
from sklearn.preprocessing import OneHotEncoder
from sklearn.tree import DecisionTreeClassifier
from sqlalchemy import create_engine, text

HERE = Path(__file__).resolve().parent
VALIDATION = pd.Timestamp("2018-05-01")
TEST = pd.Timestamp("2018-07-01")
NUM = ["delai_livraison", "retard", "frais_port_total", "prix_total",
       "nb_articles", "nb_vendeurs", "nb_echeances", "meme_etat"]
CAT = ["categorie_principale", "mode_paiement"]
BASE = NUM + CAT
EXTRA = ["nb_produits", "nb_categories", "poids_g", "volume_cm3", "photos_min",
         "preparation", "transport", "retard_expedition", "jour_livraison",
         "heure_livraison", "prix_unitaire", "port_unitaire", "part_port",
         "delai_promis", "articles_repetes", "description_min", "titre_min",
         "commandes_24h", "attente_approbation", "delai_expedition_prevu", "attente_vendeur"]
HISTORY = ["risque_vendeur", "risque_produit", "avis_vendeur", "avis_produit",
           "qualite_vendeur", "qualite_produit", "recent_vendeur", "recent_produit"]
FEATURES = BASE + EXTRA + HISTORY


def prior_risk(items, purchases, entity, strength):
    """Risque maximal parmi les entités du panier, avant le jour d'achat."""
    key = entity + "_sk"
    links = items.drop_duplicates(["order_id", key]).merge(purchases, on="order_id")
    queries = links[["order_id", key, "date_achat"]].sort_values("date_achat")
    # Une réponse antidatée ne doit jamais contribuer au risque de sa propre commande.
    observed = (links.reponse >= links.date_achat) & (links.reponse < VALIDATION)
    events = links[observed].sort_values(["reponse", "order_id"]).copy()
    groups = events.groupby(key)
    events["n"] = groups.cumcount() + 1
    events["bad"] = groups.negatif.cumsum()
    events["total"] = groups.note.cumsum()
    events["recent"] = (events.bad - groups.bad.shift(25, fill_value=0) + 1) / (events.n.clip(upper=25) + 10)
    history = pd.merge_asof(queries, events[[key, "reponse", "n", "bad", "total", "recent"]],
                            left_on="date_achat", right_on="reponse", by=key,
                            allow_exact_matches=False)
    n = history.n.fillna(0)
    # Lissage vers un a priori fixe de 10 % pour les petits effectifs.
    history["risque_" + entity] = (history.bad.fillna(0) + .1 * strength) / (n + strength)
    history["avis_" + entity] = n
    history["qualite_" + entity] = (history.total.fillna(0) + 4.1 * strength) / (n + strength)
    history["recent_" + entity] = history.recent.fillna(.1)
    return history.groupby("order_id").agg({"risque_" + entity: "max", "avis_" + entity: "min",
                                            "qualite_" + entity: "min", "recent_" + entity: "max"})


def enrich(data, timing, context, items):
    df = data.merge(timing, on="order_id", how="left", validate="one_to_one")
    df = df.merge(context, on="order_id", how="left", validate="one_to_one")
    for col in ["date_achat", "date_livraison"]:
        df[col] = pd.to_datetime(df[col]).astype("datetime64[ns]")
    items = items.copy()
    items["reponse"] = pd.to_datetime(items.reponse).astype("datetime64[ns]")
    for entity, strength in [("vendeur", 25), ("produit", 8)]:
        risks = prior_risk(items, df[["order_id", "date_achat"]], entity, strength)
        df = df.join(risks, on="order_id", validate="one_to_one")
    df["prix_unitaire"] = df.prix_total / df.nb_articles
    df["port_unitaire"] = df.frais_port_total / df.nb_articles
    df["part_port"] = df.frais_port_total / (df.frais_port_total + df.prix_total).replace(0, np.nan)
    df["delai_promis"] = df.delai_livraison - df.retard
    df["articles_repetes"] = df.nb_articles - df.nb_produits
    return df

# Le DW ne contient pas l'heure des réponses. Ces dates servent uniquement
# à définir la population et la disponibilité des étiquettes à chaque coupure.
TIMING = """
SELECT o.order_id,
       min(r.review_answer_timestamp) <= o.order_delivered_customer_date AS deja_notee,
       max(r.review_answer_timestamp) AS derniere_reponse
FROM staging.stg_orders o
JOIN src.olist_order_reviews_dataset r USING (order_id)
WHERE r.review_score BETWEEN 1 AND 5
GROUP BY o.order_id, o.order_delivered_customer_date
"""


def get_engine():
    load_dotenv(HERE.parent / ".env")
    return create_engine(os.getenv("DATABASE_URL", "postgresql+psycopg2:///olist_bi"))


def extract(engine):
    query = (HERE / "extract_ml_data.sql").read_text(encoding="utf-8")
    with engine.connect() as conn:
        data = pd.read_sql(query, conn, parse_dates=["date_achat", "date_livraison"])
        timing = pd.read_sql(TIMING, conn, parse_dates=["derniere_reponse"])
        context = pd.read_sql((HERE / "contexte_livraison.sql").read_text(), conn)
        items = pd.read_sql(text((HERE / "historique.sql").read_text()), conn,
                            params={"cutoff": VALIDATION.to_pydatetime()})
    return enrich(data, timing, context, items)


def eligible_orders(data):
    # Sans avis, une commande peut être scorée mais pas évaluée.
    already_rated = data.deja_notee.eq(True).fillna(False)
    return data.loc[data.date_livraison.notna() & ~already_rated]


def scoring_orders(data):
    """Sélectionner les livraisons à scorer sans exiger de notes ni de jeu d'entraînement."""
    return eligible_orders(data.loc[data.date_livraison >= TEST])


def split(data):
    eligible = eligible_orders(data)
    date = eligible.date_livraison
    known = eligible.mecontent.notna()
    train = eligible[known & (date < VALIDATION) & (eligible.derniere_reponse < VALIDATION)]
    valid = eligible[known & (date >= VALIDATION) & (date < TEST)
                     & (eligible.derniere_reponse < TEST)]
    recent = scoring_orders(data)
    test = recent[recent.mecontent.notna()]
    for part in (train, valid, test):
        if part.mecontent.nunique() != 2:
            raise ValueError("Les deux classes sont requises dans chaque période Olist.")
    return train, valid, test, recent


def candidates():
    """Grille déterministe. La référence conserve exactement ses 10 entrées."""
    yield "Référence", BASE, RandomForestClassifier(n_estimators=120, min_samples_leaf=15,
                                                    max_depth=14, n_jobs=4, random_state=42)
    for depth, leaf in [(4, 80), (6, 150), (9, 60)]:
        yield f"Arbre {depth}/{leaf}", FEATURES, DecisionTreeClassifier(
            max_depth=depth, min_samples_leaf=leaf, random_state=42)
    for depth, leaf, frac in [(14, 15, "sqrt"), (12, 40, .4), (18, 8, .25)]:
        yield f"Forêt {depth}/{leaf}", FEATURES, RandomForestClassifier(
            n_estimators=120, max_depth=depth, min_samples_leaf=leaf,
            max_features=frac, n_jobs=4, random_state=42)
    for leaves, iters, rate in [(7, 100, .06), (15, 120, .05), (31, 100, .05)]:
        yield f"Boosting {leaves}/{iters}", FEATURES, HistGradientBoostingClassifier(
            max_leaf_nodes=leaves, max_iter=iters, learning_rate=rate, l2_regularization=5,
            early_stopping=False, random_state=42)


def choose_threshold(y, prob, min_recall=0):
    precision, recall, thresholds = precision_recall_curve(y, prob)
    f1 = 2 * precision * recall / np.maximum(precision + recall, 1e-12)
    best = np.where(recall[:-1] >= min_recall, f1[:-1], -1).argmax()
    return thresholds[best], precision[best], recall[best], f1[best]


def fit_models(train, valid, min_recall=.40):
    models, rows = {}, []
    for name, features, estimator in candidates():
        prep = ColumnTransformer([
            ("num", SimpleImputer(strategy="median"), [c for c in features if c not in CAT]),
            ("cat", OneHotEncoder(handle_unknown="ignore", sparse_output=False), CAT),
        ], verbose_feature_names_out=False)
        model = make_pipeline(prep, estimator)
        model.fit(train[FEATURES], train.mecontent.astype(int))
        prob = model.predict_proba(valid[FEATURES])[:, 1]
        unconstrained = choose_threshold(valid.mecontent, prob)
        result = unconstrained if name == "Référence" else choose_threshold(valid.mecontent, prob, min_recall)
        rows.append((name, *result, unconstrained[-1], unconstrained[2], unconstrained[0]))
        models[name] = model
    metrics = pd.DataFrame(rows, columns=["modèle", "seuil", "précision", "rappel", "F1",
                                         "F1 libre", "rappel libre", "seuil libre"])
    return models, metrics.set_index("modèle").sort_values("F1", ascending=False)


def predict(model, threshold, data):
    p = model.predict_proba(data[FEATURES])[:, 1]
    return pd.DataFrame({"order_id": data.order_id, "probabilite": p.round(4),
                         "classe_predite": (p >= threshold).astype(int)})
