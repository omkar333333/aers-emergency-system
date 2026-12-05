from collections import Counter
from pathlib import Path
from typing import List, Tuple

import numpy as np
import pandas as pd
from sklearn.cluster import DBSCAN, KMeans
from sqlalchemy.orm import Session

from app.core.config import get_settings
from app.ml.dataset_generator import DATASET_LABEL, generate_synthetic_dataset
from app.models.models import Incident
from app.schemas.ml import HotspotPoint, HotspotResponse

SEVERITY_WEIGHT = {"low": 1.0, "medium": 2.0, "high": 3.0, "critical": 4.0}


def detect_hotspots(
    db: Session,
    algorithm: str = "dbscan",
    eps_km: float = 2.5,
    min_samples: int = 3,
    n_clusters: int = 5,
    include_synthetic_baseline: bool = True,
) -> HotspotResponse:
    """
    Detect geographic emergency hotspots using DBSCAN (haversine) or K-Means.
    Combines live database incidents with the documented synthetic baseline when
    live incident count is below clustering thresholds (labeled transparently).
    """
    incidents = db.query(Incident).all()
    records = [
        {
            "latitude": inc.latitude,
            "longitude": inc.longitude,
            "category": inc.category.value,
            "severity": inc.severity.value,
        }
        for inc in incidents
    ]

    if len(records) >= 10 and not include_synthetic_baseline:
        data_label = f"LIVE_DB_INCIDENTS ({len(records)} records)"
    elif len(records) > 0 and include_synthetic_baseline:
        settings = get_settings()
        csv_path = Path(settings.ML_ARTIFACTS_DIR) / "synthetic_emergency_dataset.csv"
        if csv_path.exists():
            syn_df = pd.read_csv(csv_path).head(300)
        else:
            syn_df, _ = generate_synthetic_dataset(n_samples=300, seed=42)
        for _, row in syn_df.iterrows():
            records.append(
                {
                    "latitude": float(row["latitude"]),
                    "longitude": float(row["longitude"]),
                    "category": str(row["category"]),
                    "severity": str(row["severity"]),
                }
            )
        data_label = f"HYBRID_LIVE_PLUS_{DATASET_LABEL} ({len(incidents)} live + {len(syn_df)} synthetic)"
    else:
        settings = get_settings()
        csv_path = Path(settings.ML_ARTIFACTS_DIR) / "synthetic_emergency_dataset.csv"
        if csv_path.exists():
            syn_df = pd.read_csv(csv_path).head(500)
        else:
            syn_df, _ = generate_synthetic_dataset(n_samples=500, seed=42)
        records = [
            {
                "latitude": float(r["latitude"]),
                "longitude": float(r["longitude"]),
                "category": str(r["category"]),
                "severity": str(r["severity"]),
            }
            for _, r in syn_df.iterrows()
        ]
        data_label = f"{DATASET_LABEL}_BASELINE ({len(records)} synthetic records)"

    if not records:
        return HotspotResponse(
            algorithm=algorithm,
            total_incidents_analyzed=0,
            noise_points=0,
            hotspots=[],
            data_source_label=data_label,
        )

    df = pd.DataFrame(records)
    coords = df[["latitude", "longitude"]].to_numpy()

    algo = algorithm.lower()
    noise_points = 0
    if algo == "kmeans":
        k = min(max(1, n_clusters), len(df))
        model = KMeans(n_clusters=k, n_init=10, random_state=42)
        labels = model.fit_predict(coords)
    else:
        algo = "dbscan"
        eps_rad = max(eps_km, 0.2) / 6371.0
        effective_min = min(min_samples, max(2, len(df) // 10))
        model = DBSCAN(eps=eps_rad, min_samples=effective_min, metric="haversine")
        labels = model.fit_predict(np.radians(coords))
        noise_points = int(np.sum(labels == -1))

    df["cluster"] = labels
    hotspots: List[HotspotPoint] = []
    for cid in sorted(set(labels)):
        if cid == -1:
            continue
        sub = df[df["cluster"] == cid]
        dom_cat = Counter(sub["category"]).most_common(1)[0][0]
        avg_sev = float(np.mean([SEVERITY_WEIGHT.get(s, 2.0) for s in sub["severity"]]))
        hotspots.append(
            HotspotPoint(
                cluster_id=int(cid),
                algorithm=algo,
                center_latitude=round(float(sub["latitude"].mean()), 6),
                center_longitude=round(float(sub["longitude"].mean()), 6),
                incident_count=int(len(sub)),
                dominant_category=dom_cat,
                avg_severity_score=round(avg_sev, 2),
            )
        )

    hotspots.sort(key=lambda h: h.incident_count, reverse=True)
    return HotspotResponse(
        algorithm=algo,
        total_incidents_analyzed=len(df),
        noise_points=noise_points,
        hotspots=hotspots,
        data_source_label=data_label,
    )
