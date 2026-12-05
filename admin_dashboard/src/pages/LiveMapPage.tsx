import React, { useEffect, useState } from "react";
import { RefreshCw, ZoomIn, ZoomOut } from "lucide-react";
import { apiRequest } from "../services/api";
import type { AnalyticsOverview, HotspotResponse, ResponderItem } from "../types/api";

// Web Mercator slippy-map projection for OpenStreetMap tiles (zero API keys required)
function latLonToWorldPx(lat: number, lon: number, zoom: number) {
  const n = Math.pow(2, zoom);
  const tileSize = 256;
  const x = ((lon + 180) / 360) * n * tileSize;
  const latRad = (lat * Math.PI) / 180;
  const y =
    ((1 - Math.log(Math.tan(latRad) + 1 / Math.cos(latRad)) / Math.PI) / 2) *
    n *
    tileSize;
  return { x, y };
}

export const LiveMapPage: React.FC = () => {
  const [analytics, setAnalytics] = useState<AnalyticsOverview | null>(null);
  const [responders, setResponders] = useState<ResponderItem[]>([]);
  const [hotspots, setHotspots] = useState<HotspotResponse | null>(null);
  const [algo, setAlgo] = useState<"dbscan" | "kmeans">("dbscan");
  const [zoom, setZoom] = useState(11);

  const loadData = () => {
    apiRequest<AnalyticsOverview>("/analytics/overview").then(setAnalytics).catch(() => {});
    apiRequest<ResponderItem[]>("/admin/responders").then(setResponders).catch(() => {});
    apiRequest<HotspotResponse>(`/ml/hotspots?algorithm=${algo}`).then(setHotspots).catch(() => {});
  };

  useEffect(() => {
    loadData();
    const handler = () => loadData();
    window.addEventListener("aers:ws-event", handler);
    return () => window.removeEventListener("aers:ws-event", handler);
  }, [algo]);

  const points = analytics?.heatmap_points ?? [];
  const centerLat = points[0]?.latitude ?? 28.6139;
  const centerLon = points[0]?.longitude ?? 77.209;

  const width = 680;
  const height = 380;
  const centerPx = latLonToWorldPx(centerLat, centerLon, zoom);
  const originX = centerPx.x - width / 2;
  const originY = centerPx.y - height / 2;

  const minTileX = Math.floor(originX / 256);
  const maxTileX = Math.floor((originX + width) / 256);
  const minTileY = Math.floor(originY / 256);
  const maxTileY = Math.floor((originY + height) / 256);
  const maxTileIndex = Math.pow(2, zoom);

  const tiles: Array<{ tx: number; ty: number; left: number; top: number }> = [];
  for (let tx = minTileX; tx <= maxTileX; tx++) {
    for (let ty = minTileY; ty <= maxTileY; ty++) {
      if (ty < 0 || ty >= maxTileIndex) continue;
      const wrappedX = ((tx % maxTileIndex) + maxTileIndex) % maxTileIndex;
      tiles.push({
        tx: wrappedX,
        ty,
        left: tx * 256 - originX,
        top: ty * 256 - originY,
      });
    }
  }

  const projectToViewport = (lat: number, lon: number) => {
    const p = latLonToWorldPx(lat, lon, zoom);
    return { x: p.x - originX, y: p.y - originY };
  };

  return (
    <div className="space-y-5">
      <div className="flex items-center justify-between flex-wrap gap-3">
        <div>
          <h2 className="text-xl font-bold">Live OpenStreetMap Monitor &amp; Hotspots</h2>
          <p className="text-xs text-slate-400">
            Zero-API-Key OSM tiles, PostGIS incident pins, live responders, and {algo.toUpperCase()} hotspot clusters
          </p>
        </div>
        <div className="flex gap-2">
          <button
            onClick={() => setAlgo("dbscan")}
            className={`px-3 py-1.5 rounded-lg text-xs font-semibold ${
              algo === "dbscan" ? "bg-red-600 text-white" : "bg-slate-800 text-slate-300"
            }`}
          >
            DBSCAN Hotspots
          </button>
          <button
            onClick={() => setAlgo("kmeans")}
            className={`px-3 py-1.5 rounded-lg text-xs font-semibold ${
              algo === "kmeans" ? "bg-red-600 text-white" : "bg-slate-800 text-slate-300"
            }`}
          >
            K-Means Hotspots
          </button>
          <button
            onClick={loadData}
            className="px-3 py-1.5 rounded-lg text-xs bg-slate-800 hover:bg-slate-700 flex items-center gap-1"
          >
            <RefreshCw className="w-3.5 h-3.5" /> Refresh
          </button>
        </div>
      </div>

      <div className="grid grid-cols-1 lg:grid-cols-3 gap-5">
        <div className="lg:col-span-2 bg-slate-900 border border-slate-800 rounded-xl p-4 space-y-3">
          <div className="flex items-center justify-between text-xs text-slate-400">
            <span>
              Center: {centerLat.toFixed(4)}, {centerLon.toFixed(4)} • Zoom {zoom}
            </span>
            <span>{hotspots?.data_source_label}</span>
          </div>

          <div
            className="relative overflow-hidden rounded-lg border border-slate-800 bg-slate-950 select-none"
            style={{ width: "100%", maxWidth: width, height }}
          >
            {tiles.map((t) => (
              <img
                key={`${zoom}-${t.tx}-${t.ty}`}
                src={`https://tile.openstreetmap.org/${zoom}/${t.tx}/${t.ty}.png`}
                alt=""
                draggable={false}
                className="absolute w-64 h-64 opacity-70 pointer-events-none"
                style={{ left: t.left, top: t.top }}
              />
            ))}

            <svg viewBox={`0 0 ${width} ${height}`} className="absolute inset-0 w-full h-full">
              {hotspots?.hotspots.map((h) => {
                const p = projectToViewport(h.center_latitude, h.center_longitude);
                return (
                  <g key={`h-${h.cluster_id}`}>
                    <circle
                      cx={p.x}
                      cy={p.y}
                      r={Math.min(48, 16 + h.incident_count / 6)}
                      fill="rgba(239,68,68,0.22)"
                      stroke="#ef4444"
                      strokeWidth={2}
                    />
                    <text x={p.x + 8} y={p.y - 6} fill="#fecaca" fontSize="11" fontWeight="bold">
                      C{h.cluster_id} ({h.incident_count})
                    </text>
                  </g>
                );
              })}

              {points.map((pt) => {
                const p = projectToViewport(pt.latitude, pt.longitude);
                return <circle key={pt.id} cx={p.x} cy={p.y} r={5} fill="#f59e0b" stroke="#111" strokeWidth={1} />;
              })}

              {responders
                .filter((r) => r.current_latitude && r.current_longitude)
                .map((r) => {
                  const p = projectToViewport(r.current_latitude!, r.current_longitude!);
                  return (
                    <rect
                      key={r.id}
                      x={p.x - 5}
                      y={p.y - 5}
                      width={10}
                      height={10}
                      fill="#10b981"
                      stroke="#022c22"
                      strokeWidth={1}
                    />
                  );
                })}
            </svg>

            <div className="absolute right-2 top-2 flex flex-col gap-1">
              <button
                onClick={() => setZoom((z) => Math.min(17, z + 1))}
                className="p-1.5 bg-slate-900/90 border border-slate-700 rounded hover:bg-slate-800"
              >
                <ZoomIn className="w-4 h-4" />
              </button>
              <button
                onClick={() => setZoom((z) => Math.max(4, z - 1))}
                className="p-1.5 bg-slate-900/90 border border-slate-700 rounded hover:bg-slate-800"
              >
                <ZoomOut className="w-4 h-4" />
              </button>
            </div>
            <div className="absolute right-2 bottom-1 text-[10px] bg-slate-950/80 px-1.5 py-0.5 rounded text-slate-300">
              © OpenStreetMap contributors
            </div>
          </div>

          <div className="flex gap-5 text-xs text-slate-300 flex-wrap">
            <span className="flex items-center gap-1.5">
              <span className="w-3 h-3 rounded-full bg-amber-500 inline-block" /> Live Incidents ({points.length})
            </span>
            <span className="flex items-center gap-1.5">
              <span className="w-3 h-3 bg-emerald-500 inline-block" /> Responders ({responders.length})
            </span>
            <span className="flex items-center gap-1.5">
              <span className="w-3 h-3 rounded-full border border-red-500 bg-red-500/30 inline-block" />{" "}
              {algo.toUpperCase()} Hotspot Clusters ({hotspots?.hotspots.length ?? 0})
            </span>
          </div>
        </div>

        <div className="bg-slate-900 border border-slate-800 rounded-xl p-4 space-y-3">
          <h3 className="font-semibold text-sm">Detected Hotspots</h3>
          <div className="space-y-2 max-h-80 overflow-y-auto">
            {hotspots?.hotspots.map((h) => (
              <div key={h.cluster_id} className="p-3 bg-slate-950 rounded-lg border border-slate-800 text-xs space-y-1">
                <div className="flex justify-between font-semibold text-red-300">
                  <span>Cluster #{h.cluster_id}</span>
                  <span>{h.incident_count} incidents</span>
                </div>
                <div className="text-slate-400">
                  Center: {h.center_latitude.toFixed(4)}, {h.center_longitude.toFixed(4)}
                </div>
                <div className="text-slate-300">
                  Dominant: <span className="uppercase">{h.dominant_category}</span> • Avg Severity:{" "}
                  {h.avg_severity_score}
                </div>
              </div>
            ))}
          </div>
        </div>
      </div>
    </div>
  );
};
