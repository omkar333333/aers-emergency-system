import math
from typing import List, Optional, Tuple
from sqlalchemy import text
from sqlalchemy.orm import Session

from app.models.enums import ResponderStatus, VerificationStatus
from app.models.models import Responder

EARTH_RADIUS_METERS = 6371000.0


def haversine_distance_meters(lat1: float, lon1: float, lat2: float, lon2: float) -> float:
    """Great-circle distance in meters using Haversine formula."""
    phi1 = math.radians(lat1)
    phi2 = math.radians(lat2)
    d_phi = math.radians(lat2 - lat1)
    d_lam = math.radians(lon2 - lon1)
    a = math.sin(d_phi / 2.0) ** 2 + math.cos(phi1) * math.cos(phi2) * math.sin(d_lam / 2.0) ** 2
    c = 2.0 * math.atan2(math.sqrt(a), math.sqrt(1.0 - a))
    return EARTH_RADIUS_METERS * c


def estimate_eta_seconds(distance_meters: float, avg_speed_mps: float = 11.1) -> int:
    """Estimate ETA in seconds (~40 km/h urban emergency average + 45s mobilization)."""
    travel = int(distance_meters / max(avg_speed_mps, 2.0))
    return max(30, travel + 45)


def find_nearby_verified_responders(
    db: Session,
    latitude: float,
    longitude: float,
    radius_meters: float = 15000.0,
    exclude_responder_ids: Optional[set[str]] = None,
    preferred_type: Optional[str] = None,
    limit: int = 10,
) -> List[Tuple[Responder, float, int]]:
    """
    Query verified, available responders near (latitude, longitude).
    Uses PostGIS ST_DWithin + ST_Distance on PostgreSQL and Haversine fallback on SQLite.
    """
    exclude_ids = exclude_responder_ids or set()
    dialect_name = db.bind.dialect.name if db.bind else "sqlite"

    if dialect_name == "postgresql":
        # Real PostGIS spatial query leveraging the GiST index on current_location_geog
        sql = text(
            """
            SELECT r.id,
                   ST_Distance(
                       r.current_location_geog,
                       ST_SetSRID(ST_MakePoint(:lon, :lat), 4326)::geography
                   ) AS dist_m
            FROM responders r
            WHERE r.verification_status = :verified
              AND r.availability_status = :available
              AND r.current_location_geog IS NOT NULL
              AND ST_DWithin(
                  r.current_location_geog,
                  ST_SetSRID(ST_MakePoint(:lon, :lat), 4326)::geography,
                  :radius
              )
            ORDER BY dist_m ASC
            LIMIT :lim
            """
        )
        rows = db.execute(
            sql,
            {
                "lat": latitude,
                "lon": longitude,
                "verified": VerificationStatus.VERIFIED.value,
                "available": ResponderStatus.AVAILABLE.value,
                "radius": radius_meters,
                "lim": limit * 3,
            },
        ).fetchall()
        results: List[Tuple[Responder, float, int]] = []
        for row in rows:
            if row.id in exclude_ids:
                continue
            resp = db.get(Responder, row.id)
            if resp is None:
                continue
            dist = float(row.dist_m)
            results.append((resp, dist, estimate_eta_seconds(dist)))
        if preferred_type:
            results.sort(key=lambda item: (0 if item[0].responder_type == preferred_type else 1, item[1]))
        return results[:limit]

    # Portable SQLite fallback
    candidates = (
        db.query(Responder)
        .filter(
            Responder.verification_status == VerificationStatus.VERIFIED,
            Responder.availability_status == ResponderStatus.AVAILABLE,
            Responder.current_latitude.is_not(None),
            Responder.current_longitude.is_not(None),
        )
        .all()
    )
    results = []
    for resp in candidates:
        if resp.id in exclude_ids:
            continue
        dist = haversine_distance_meters(
            latitude, longitude, resp.current_latitude, resp.current_longitude  # type: ignore[arg-type]
        )
        if dist <= radius_meters:
            results.append((resp, dist, estimate_eta_seconds(dist)))

    results.sort(
        key=lambda item: (
            0 if (preferred_type and item[0].responder_type == preferred_type) else 1,
            item[1],
        )
    )
    return results[:limit]
