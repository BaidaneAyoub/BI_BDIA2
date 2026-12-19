"""
04_ml_defi/write_scores_to_dw.py — Responsable : Membre 4 (Data Scientist)
Objectif : Écrire les prédictions du meilleur modèle dans dw.score_mecontentement
           (order_id, probabilite, classe_predite, date_calcul).
"""

import os
from datetime import datetime
import pandas as pd
from sqlalchemy import create_engine


def get_engine():
    db_url = os.getenv(
        "DATABASE_URL",
        "postgresql+psycopg2://postgres:postgres@localhost:5432/olist_bi",
    )
    return create_engine(db_url)


def write_scores(df_scores: pd.DataFrame) -> None:
    """
    df_scores doit contenir :
      - order_id (str)
      - probabilite (float entre 0 et 1)
      - classe_predite (int 0 ou 1)
    """
    required_cols = {"order_id", "probabilite", "classe_predite"}
    missing = required_cols - set(df_scores.columns)
    if missing:
        raise ValueError(f"Colonnes manquantes : {missing}")

    df_out = df_scores[["order_id", "probabilite", "classe_predite"]].copy()
    df_out["date_calcul"] = datetime.now()

    # Assertions qualité avant écriture
    assert df_out["probabilite"].between(0, 1).all(), "Probabilités hors [0, 1]"
    assert df_out["classe_predite"].isin([0, 1]).all(), "Classes hors {0, 1}"
    assert df_out["order_id"].notna().all(), "order_id contient des NULL"

    engine = get_engine()
    with engine.begin() as conn:
        conn.exec_driver_sql("TRUNCATE TABLE dw.score_mecontentement;")
        df_out.to_sql(
            "score_mecontentement",
            con=conn,
            schema="dw",
            if_exists="append",
            index=False,
        )
    print(f"[OK] {len(df_out)} scores écrits dans dw.score_mecontentement.")


if __name__ == "__main__":
    print("TODO [Membre 4] : charger les prédictions depuis le modèle puis appeler write_scores(df_scores).")
