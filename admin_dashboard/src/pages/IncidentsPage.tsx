import React, { useCallback, useEffect, useState } from "react";
import { RefreshCw, Send } from "lucide-react";
import { apiRequest } from "../services/api";
import type { IncidentItem } from "../types/api";

export const IncidentsPage: React.FC = () => {
  const [incidents, setIncidents] = useState<IncidentItem[]>([]);
  const [statusFilter, setStatusFilter] = useState("");
  const [message, setMessage] = useState<string | null>(null);

  const load = useCallback(async () => {
    const q = statusFilter ? `?status_filter=${statusFilter}` : "";
    const data = await apiRequest<IncidentItem[]>(`/incidents${q}`);
    setIncidents(data);
  }, [statusFilter]);

  useEffect(() => {
    load().catch((e) => setMessage(e.message));
    const handler = () => load().catch(() => {});
    window.addEventListener("aers:ws-event", handler);
    return () => window.removeEventListener("aers:ws-event", handler);
  }, [load]);

  const manualDispatch = async (incidentId: string) => {
    setMessage(null);
    try {
      await apiRequest("/dispatch/manual", {
        method: "POST",
        body: JSON.stringify({ incident_id: incidentId }),
      });
      setMessage(`Manual dispatch offered for incident ${incidentId}`);
      await load();
    } catch (e) {
      setMessage(e instanceof Error ? e.message : "Dispatch failed");
    }
  };

  return (
    <div className="space-y-4">
      <div className="flex items-center justify-between">
        <div>
          <h2 className="text-xl font-bold">Live Incident Monitoring</h2>
          <p className="text-xs text-slate-400">Real-time WebSocket updates &amp; manual dispatch controls</p>
        </div>
        <div className="flex items-center gap-3">
          <select
            value={statusFilter}
            onChange={(e) => setStatusFilter(e.target.value)}
            className="bg-slate-900 border border-slate-700 rounded-lg px-3 py-1.5 text-sm"
          >
            <option value="">All Statuses</option>
            <option value="reported">Reported</option>
            <option value="dispatching">Dispatching</option>
            <option value="assigned">Assigned</option>
            <option value="en_route">En Route</option>
            <option value="no_responder">No Responder</option>
            <option value="resolved">Resolved</option>
          </select>
          <button
            onClick={() => load()}
            className="flex items-center gap-2 px-3 py-1.5 bg-slate-800 hover:bg-slate-700 rounded-lg text-sm"
          >
            <RefreshCw className="w-4 h-4" /> Refresh
          </button>
        </div>
      </div>

      {message && (
        <div className="bg-slate-900 border border-slate-700 text-xs px-4 py-2 rounded-lg text-sky-300">
          {message}
        </div>
      )}

      <div className="bg-slate-900 border border-slate-800 rounded-xl overflow-x-auto">
        <table className="w-full text-sm text-left">
          <thead className="bg-slate-950/60 text-xs text-slate-400 uppercase">
            <tr>
              <th className="px-4 py-3">Incident</th>
              <th className="px-4 py-3">Category</th>
              <th className="px-4 py-3">Severity</th>
              <th className="px-4 py-3">Status</th>
              <th className="px-4 py-3">GPS Flags</th>
              <th className="px-4 py-3">Actions</th>
            </tr>
          </thead>
          <tbody className="divide-y divide-slate-800">
            {incidents.map((inc) => (
              <tr key={inc.id} className="hover:bg-slate-800/40">
                <td className="px-4 py-3">
                  <div className="font-medium">{inc.title}</div>
                  <div className="text-xs text-slate-400">
                    {inc.latitude.toFixed(4)}, {inc.longitude.toFixed(4)} •{" "}
                    {new Date(inc.created_at).toLocaleString()}
                  </div>
                </td>
                <td className="px-4 py-3 uppercase text-xs font-semibold">{inc.category}</td>
                <td className="px-4 py-3">
                  <span className="px-2 py-0.5 rounded bg-red-500/20 text-red-300 text-xs uppercase">
                    {inc.severity}
                  </span>
                </td>
                <td className="px-4 py-3">
                  <span className="px-2 py-0.5 rounded bg-slate-800 text-slate-200 text-xs">
                    {inc.status}
                  </span>
                </td>
                <td className="px-4 py-3 text-xs text-amber-300">
                  {inc.is_low_accuracy ? "Low Acc " : ""}
                  {inc.is_location_stale ? "Stale " : ""}
                  {!inc.is_low_accuracy && !inc.is_location_stale ? "Clean GPS" : ""}
                </td>
                <td className="px-4 py-3">
                  {inc.status !== "resolved" && inc.status !== "cancelled" && (
                    <button
                      onClick={() => manualDispatch(inc.id)}
                      className="inline-flex items-center gap-1 px-2.5 py-1 bg-indigo-600 hover:bg-indigo-500 rounded text-xs font-medium"
                    >
                      <Send className="w-3 h-3" /> Dispatch
                    </button>
                  )}
                </td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>
    </div>
  );
};
