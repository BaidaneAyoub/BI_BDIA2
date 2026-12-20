"""Publier les scores d’un des trois modèles sauvegardés."""
import argparse
import pandas as pd

from modeles import NAMES, load_scores
from pipeline_ml import extract, get_engine, split


def write_scores(df_scores: pd.DataFrame, engine=None) -> None:
    scores = df_scores[["order_id", "probabilite", "classe_predite"]]
    if (scores.empty or scores.isna().any().any() or not scores.order_id.is_unique
            or not scores.probabilite.between(0, 1).all()
            or not scores.classe_predite.isin([0, 1]).all()):
        raise ValueError("Lot vide, incomplet, dupliqué ou hors limites.")
    engine = engine if engine is not None else get_engine()
    # Une erreur annule le remplacement entier. date_calcul est fourni par PostgreSQL.
    with engine.begin() as conn:
        conn.exec_driver_sql("TRUNCATE TABLE dw.score_mecontentement")
        scores.to_sql("score_mecontentement", con=conn, schema="dw", if_exists="append",
                      index=False, chunksize=2000)
        count = conn.exec_driver_sql("SELECT count(*) FROM dw.score_mecontentement").scalar_one()
        if count != len(scores):
            raise RuntimeError("Nombre de scores incohérent.")
    print(f"[OK] {count} scores écrits dans dw.score_mecontentement.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--model", choices=NAMES, default="decision_tree")
    parser.add_argument("--check", action="store_true", help="Calculer sans écrire dans le DW")
    args = parser.parse_args()
    engine = get_engine()
    _, _, _, recent = split(extract(engine))
    scores = load_scores(args.model, recent)
    print(f"{args.model} · {len(scores)} commandes · {scores.classe_predite.sum()} alertes")
    if not args.check:
        write_scores(scores, engine)
