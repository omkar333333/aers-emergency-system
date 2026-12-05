from datetime import datetime, timezone
import json
import logging
from pathlib import Path
from typing import Any, Dict, Optional

import joblib
import pandas as pd

from app.core.config import get_settings
from app.ml.train import MODEL_VERSION, train_and_evaluate

logger = logging.getLogger(__name__)


class AdvisoryMLService:
    """
    Lazy-loading advisory ML service.
    Guarantees ML failures never delay or block emergency SOS dispatch.
    """

    def __init__(self) -> None:
        self._loaded = False
        self._category_model = None
        self._severity_bundle = None
        self._rt_model = None
        self._report: Optional[Dict[str, Any]] = None

    def _artifacts_path(self) -> Path:
        return Path(get_settings().ML_ARTIFACTS_DIR)

    def ensure_loaded(self) -> None:
        if self._loaded:
            return
        art_dir = self._artifacts_path()
        cat_file = art_dir / "category_classifier.joblib"
        sev_file = art_dir / "severity_model.joblib"
        rt_file = art_dir / "response_time_model.joblib"
        rep_file = art_dir / "evaluation_report.json"

        if not (cat_file.exists() and sev_file.exists() and rt_file.exists() and rep_file.exists()):
            logger.info("ML artifacts not found in %s; training models...", art_dir)
            train_and_evaluate(art_dir)

        self._category_model = joblib.load(cat_file)
        self._severity_bundle = joblib.load(sev_file)
        self._rt_model = joblib.load(rt_file)
        self._report = json.loads(rep_file.read_text(encoding="utf-8"))
        self._loaded = True

    def get_evaluation_report(self) -> Dict[str, Any]:
        self.ensure_loaded()
        assert self._report is not None
        return self._report

    def predict_advisory(
        self,
        description: str,
        hour_of_day: Optional[int] = None,
        people_affected: int = 1,
        has_injury: bool = False,
        is_night: Optional[bool] = None,
        distance_km: float = 3.5,
    ) -> Dict[str, Any]:
        """Run advisory ML inference; falls back safely if text is minimal."""
        try:
            self.ensure_loaded()
            now_hour = hour_of_day if hour_of_day is not None else datetime.now(timezone.utc).hour
            night_flag = int(is_night if is_night is not None else (now_hour >= 22 or now_hour <= 5))
            text = (description or "SOS emergency assistance required").strip()

            cat_probs_arr = self._category_model.predict_proba([text])[0]
            cat_classes = list(self._category_model.classes_)
            cat_probs = {cls: round(float(p), 4) for cls, p in zip(cat_classes, cat_probs_arr)}
            pred_cat = max(cat_probs, key=cat_probs.get)  # type: ignore[arg-type]
            cat_conf = cat_probs[pred_cat]

            sev_df = pd.DataFrame(
                [
                    {
                        "description": text,
                        "category": pred_cat,
                        "hour_of_day": now_hour,
                        "is_night": night_flag,
                        "people_affected": people_affected,
                        "has_injury": int(has_injury),
                    }
                ]
            )
            X_sev = self._severity_bundle["preprocessor"].transform(sev_df)
            sev_probs_arr = self._severity_bundle["model"].predict_proba(X_sev)[0]
            sev_classes = list(self._severity_bundle["encoder"].classes_)
            sev_probs = {cls: round(float(p), 4) for cls, p in zip(sev_classes, sev_probs_arr)}
            pred_sev = max(sev_probs, key=sev_probs.get)  # type: ignore[arg-type]
            sev_conf = sev_probs[pred_sev]

            rt_df = pd.DataFrame(
                [
                    {
                        "category": pred_cat,
                        "severity": pred_sev,
                        "hour_of_day": now_hour,
                        "is_night": night_flag,
                        "distance_km": distance_km,
                    }
                ]
            )
            pred_eta = int(max(45, round(float(self._rt_model.predict(rt_df)[0]))))

            return {
                "predicted_category": pred_cat,
                "category_confidence": cat_conf,
                "category_probabilities": cat_probs,
                "predicted_severity": pred_sev,
                "severity_confidence": sev_conf,
                "severity_probabilities": sev_probs,
                "predicted_eta_seconds": pred_eta,
                "model_version": MODEL_VERSION,
                "is_advisory_only": True,
            }
        except Exception as exc:
            logger.exception("Advisory ML inference failed; returning safe non-blocking fallback: %s", exc)
            return {
                "predicted_category": "other",
                "category_confidence": 0.0,
                "category_probabilities": {"other": 1.0},
                "predicted_severity": "high",
                "severity_confidence": 0.0,
                "severity_probabilities": {"high": 1.0},
                "predicted_eta_seconds": 420,
                "model_version": "fallback-nonblocking",
                "is_advisory_only": True,
            }


advisory_ml_service = AdvisoryMLService()
