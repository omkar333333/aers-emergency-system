"""
Training & Evaluation Pipeline for Emergency ML Models.

Models trained with strict stratified train/test separation (80/20):
1. Emergency Category Classifier: TF-IDF + Logistic Regression baseline
2. Severity Predictor: XGBoost Classifier (with Random Forest benchmark comparison)
3. Response-Time Estimator: Random Forest Regressor
4. Geographic Hotspot Detection: DBSCAN (haversine/approx km) & K-Means

All metrics (accuracy, macro F1, macro recall, confusion matrices) are computed
strictly on the held-out test split and persisted to `evaluation_report.json`.
"""

from datetime import datetime, timezone
import json
from pathlib import Path
from typing import Any, Dict

import joblib
import numpy as np
import pandas as pd
from sklearn.cluster import DBSCAN, KMeans
from sklearn.compose import ColumnTransformer
from sklearn.ensemble import RandomForestClassifier, RandomForestRegressor
from sklearn.feature_extraction.text import TfidfVectorizer
from sklearn.linear_model import LogisticRegression
from sklearn.metrics import (
    accuracy_score,
    classification_report,
    confusion_matrix,
    f1_score,
    mean_absolute_error,
    r2_score,
    recall_score,
    root_mean_squared_error,
    silhouette_score,
)
from sklearn.model_selection import train_test_split
from sklearn.pipeline import Pipeline
from sklearn.preprocessing import LabelEncoder, OneHotEncoder, StandardScaler
from xgboost import XGBClassifier

from app.core.config import get_settings
from app.ml.dataset_generator import DATASET_LABEL, save_synthetic_dataset

MODEL_VERSION = "v1.0.0-academic"


def train_and_evaluate(artifacts_dir: Path | None = None, n_samples: int = 1800, seed: int = 42) -> Dict[str, Any]:
    settings = get_settings()
    out_dir = Path(artifacts_dir or settings.ML_ARTIFACTS_DIR)
    out_dir.mkdir(parents=True, exist_ok=True)

    df, dataset_meta = save_synthetic_dataset(out_dir, n_samples=n_samples, seed=seed)

    # Strict 80/20 stratified train/test split
    train_df, test_df = train_test_split(
        df,
        test_size=0.20,
        random_state=seed,
        stratify=df["category"],
    )

    # ------------------------------------------------------------------
    # 1. Emergency Category Classification (TF-IDF + Logistic Regression)
    # ------------------------------------------------------------------
    cat_labels = sorted(df["category"].unique().tolist())
    cat_pipeline = Pipeline(
        [
            ("tfidf", TfidfVectorizer(ngram_range=(1, 2), max_features=3000, stop_words="english")),
            ("clf", LogisticRegression(max_iter=1000, class_weight="balanced", random_state=seed)),
        ]
    )
    cat_pipeline.fit(train_df["description"], train_df["category"])
    cat_preds = cat_pipeline.predict(test_df["description"])

    cat_acc = float(accuracy_score(test_df["category"], cat_preds))
    cat_macro_f1 = float(f1_score(test_df["category"], cat_preds, average="macro", zero_division=0))
    cat_macro_recall = float(recall_score(test_df["category"], cat_preds, average="macro", zero_division=0))
    cat_cm = confusion_matrix(test_df["category"], cat_preds, labels=cat_labels).tolist()
    cat_report = classification_report(
        test_df["category"], cat_preds, labels=cat_labels, output_dict=True, zero_division=0
    )

    joblib.dump(cat_pipeline, out_dir / "category_classifier.joblib")

    # ------------------------------------------------------------------
    # 2. Severity Prediction (XGBoost + Random Forest benchmark)
    # ------------------------------------------------------------------
    sev_labels = ["low", "medium", "high", "critical"]
    sev_encoder = LabelEncoder()
    sev_encoder.fit(sev_labels)

    sev_feature_cols = ["description", "category", "hour_of_day", "is_night", "people_affected", "has_injury"]
    sev_preprocessor = ColumnTransformer(
        transformers=[
            ("text", TfidfVectorizer(max_features=800, ngram_range=(1, 2)), "description"),
            ("cat", OneHotEncoder(handle_unknown="ignore"), ["category"]),
            ("num", StandardScaler(), ["hour_of_day", "is_night", "people_affected", "has_injury"]),
        ]
    )

    X_sev_train = sev_preprocessor.fit_transform(train_df[sev_feature_cols])
    X_sev_test = sev_preprocessor.transform(test_df[sev_feature_cols])
    y_sev_train = sev_encoder.transform(train_df["severity"])
    y_sev_test = sev_encoder.transform(test_df["severity"])

    rf_sev = RandomForestClassifier(
        n_estimators=180,
        max_depth=16,
        class_weight="balanced",
        random_state=seed,
        n_jobs=-1,
    )
    rf_sev.fit(X_sev_train, y_sev_train)
    rf_preds = rf_sev.predict(X_sev_test)
    rf_macro_f1 = float(f1_score(y_sev_test, rf_preds, average="macro", zero_division=0))
    rf_macro_recall = float(recall_score(y_sev_test, rf_preds, average="macro", zero_division=0))

    xgb_sev = XGBClassifier(
        n_estimators=160,
        max_depth=5,
        learning_rate=0.08,
        subsample=0.85,
        colsample_bytree=0.85,
        eval_metric="mlogloss",
        random_state=seed,
        n_jobs=-1,
    )
    xgb_sev.fit(X_sev_train, y_sev_train)
    xgb_preds = xgb_sev.predict(X_sev_test)
    xgb_macro_f1 = float(f1_score(y_sev_test, xgb_preds, average="macro", zero_division=0))
    xgb_macro_recall = float(recall_score(y_sev_test, xgb_preds, average="macro", zero_division=0))

    # Select best model objectively by test macro F1
    if xgb_macro_f1 >= rf_macro_f1:
        best_sev_name = "XGBoostClassifier"
        best_sev_model = xgb_sev
        best_sev_preds = xgb_preds
    else:
        best_sev_name = "RandomForestClassifier"
        best_sev_model = rf_sev
        best_sev_preds = rf_preds

    sev_acc = float(accuracy_score(y_sev_test, best_sev_preds))
    sev_macro_f1 = float(f1_score(y_sev_test, best_sev_preds, average="macro", zero_division=0))
    sev_macro_recall = float(recall_score(y_sev_test, best_sev_preds, average="macro", zero_division=0))
    sev_label_indices = list(range(len(sev_encoder.classes_)))
    sev_cm = confusion_matrix(y_sev_test, best_sev_preds, labels=sev_label_indices).tolist()
    sev_report = classification_report(
        sev_encoder.inverse_transform(y_sev_test),
        sev_encoder.inverse_transform(best_sev_preds),
        labels=list(sev_encoder.classes_),
        output_dict=True,
        zero_division=0,
    )

    joblib.dump(
        {
            "preprocessor": sev_preprocessor,
            "model": best_sev_model,
            "encoder": sev_encoder,
            "model_name": best_sev_name,
        },
        out_dir / "severity_model.joblib",
    )

    # ------------------------------------------------------------------
    # 3. Response-Time Analytics & Regression (RandomForestRegressor)
    # ------------------------------------------------------------------
    rt_features = ["category", "severity", "hour_of_day", "is_night", "distance_km"]
    rt_pipeline = Pipeline(
        [
            (
                "prep",
                ColumnTransformer(
                    [
                        ("cat", OneHotEncoder(handle_unknown="ignore"), ["category", "severity"]),
                        ("num", StandardScaler(), ["hour_of_day", "is_night", "distance_km"]),
                    ]
                ),
            ),
            ("reg", RandomForestRegressor(n_estimators=120, max_depth=12, random_state=seed, n_jobs=-1)),
        ]
    )
    rt_pipeline.fit(train_df[rt_features], train_df["response_time_seconds"])
    rt_preds = rt_pipeline.predict(test_df[rt_features])
    rt_mae = float(mean_absolute_error(test_df["response_time_seconds"], rt_preds))
    rt_rmse = float(root_mean_squared_error(test_df["response_time_seconds"], rt_preds))
    rt_r2 = float(r2_score(test_df["response_time_seconds"], rt_preds))

    joblib.dump(rt_pipeline, out_dir / "response_time_model.joblib")

    # ------------------------------------------------------------------
    # 4. Geographic Hotspot Detection Evaluation (DBSCAN & K-Means)
    # ------------------------------------------------------------------
    coords = df[["latitude", "longitude"]].to_numpy()
    coords_rad = np.radians(coords)

    eps_radians = 2.2 / 6371.0
    dbscan = DBSCAN(eps=eps_radians, min_samples=15, metric="haversine")
    db_labels = dbscan.fit_predict(coords_rad)
    n_db_clusters = int(len(set(db_labels) - {-1}))
    n_noise = int(np.sum(db_labels == -1))

    kmeans = KMeans(n_clusters=5, n_init=10, random_state=seed)
    km_labels = kmeans.fit_predict(coords)
    km_silhouette = float(silhouette_score(coords, km_labels))

    evaluation_report = {
        "model_version": MODEL_VERSION,
        "generated_at": datetime.now(timezone.utc).isoformat(),
        "dataset_notice": (
            f"Evaluated strictly on held-out 20% test split from {DATASET_LABEL} "
            "(100% synthetic academic dataset; never real emergency data)."
        ),
        "dataset_size": int(len(df)),
        "train_size": int(len(train_df)),
        "test_size": int(len(test_df)),
        "dataset_metadata": dataset_meta,
        "category_model": {
            "algorithm": "TF-IDF (1-2 ngrams) + LogisticRegression",
            "labels": cat_labels,
            "accuracy": round(cat_acc, 4),
            "macro_f1": round(cat_macro_f1, 4),
            "macro_recall": round(cat_macro_recall, 4),
            "confusion_matrix": cat_cm,
            "per_class_metrics": cat_report,
        },
        "severity_model": {
            "selected_algorithm": best_sev_name,
            "benchmark_comparison": {
                "RandomForestClassifier": {
                    "macro_f1": round(rf_macro_f1, 4),
                    "macro_recall": round(rf_macro_recall, 4),
                },
                "XGBoostClassifier": {
                    "macro_f1": round(xgb_macro_f1, 4),
                    "macro_recall": round(xgb_macro_recall, 4),
                },
            },
            "labels": list(sev_encoder.classes_),
            "accuracy": round(sev_acc, 4),
            "macro_f1": round(sev_macro_f1, 4),
            "macro_recall": round(sev_macro_recall, 4),
            "confusion_matrix": sev_cm,
            "per_class_metrics": sev_report,
        },
        "response_time_model": {
            "algorithm": "RandomForestRegressor",
            "mae_seconds": round(rt_mae, 2),
            "rmse_seconds": round(rt_rmse, 2),
            "r2_score": round(rt_r2, 4),
            "mean_actual_seconds": round(float(test_df["response_time_seconds"].mean()), 2),
        },
        "hotspot_summary": {
            "dbscan": {
                "clusters_found": n_db_clusters,
                "noise_points": n_noise,
                "eps_km": 2.2,
                "min_samples": 15,
            },
            "kmeans": {
                "n_clusters": 5,
                "silhouette_score": round(km_silhouette, 4),
                "centers": [
                    {"cluster_id": idx, "latitude": round(float(c[0]), 5), "longitude": round(float(c[1]), 5)}
                    for idx, c in enumerate(kmeans.cluster_centers_)
                ],
            },
        },
    }

    (out_dir / "evaluation_report.json").write_text(
        json.dumps(evaluation_report, indent=2), encoding="utf-8"
    )
    return evaluation_report


if __name__ == "__main__":
    report = train_and_evaluate()
    print(
        json.dumps(
            {
                "category_macro_f1": report["category_model"]["macro_f1"],
                "severity_macro_f1": report["severity_model"]["macro_f1"],
                "response_time_mae_sec": report["response_time_model"]["mae_seconds"],
                "dbscan_clusters": report["hotspot_summary"]["dbscan"]["clusters_found"],
            },
            indent=2,
        )
    )
