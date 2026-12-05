import React, { useEffect, useState } from "react";
import {
  Bar,
  BarChart,
  CartesianGrid,
  Cell,
  Pie,
  PieChart,
  ResponsiveContainer,
  Tooltip,
  XAxis,
  YAxis,
} from "recharts";
import { apiRequest } from "../services/api";
import type { AnalyticsOverview } from "../types/api";

const CHART_COLORS = ["#5478D4", "#E5484D", "#16856B", "#D97706", "#8B5CF6", "#64748B"];

export const AnalyticsPage: React.FC = () => {
  const [data, setData] = useState<AnalyticsOverview | null>(null);
  const [auditLogs, setAuditLogs] = useState<
    Array<{ id: string; action: string; actor_role: string | null; resource_type: string; created_at: string }>
  >([]);

  useEffect(() => {
    apiRequest<AnalyticsOverview>("/analytics/overview").then(setData).catch(() => {});
    apiRequest<
      Array<{ id: string; action: string; actor_role: string | null; resource_type: string; created_at: string }>
    >("/admin/audit-logs")
      .then(setAuditLogs)
      .catch(() => {});
  }, []);

  if (!data) {
    return <div className="text-sm text-slate-400">Loading analytics...</div>;
  }

  const cards = [
    { label: "Total Incidents", value: data.summary.total_incidents },
    { label: "Active Incidents", value: data.summary.active_incidents },
    { label: "Resolved Incidents", value: data.summary.resolved_incidents },
    { label: "Verified Responders", value: data.summary.verified_responders },
    { label: "Avg Ack Time (sec)", value: data.response_time_metrics.avg_acknowledgement_seconds },
    { label: "Avg Resolution (sec)", value: data.response_time_metrics.avg_resolution_seconds },
  ];

  const categoryChartData = Object.entries(data.breakdowns.by_category).map(([name, count]) => ({
    name: name.replace("_", " ").toUpperCase(),
    count,
  }));

  const severityChartData = Object.entries(data.breakdowns.by_severity).map(([name, value]) => ({
    name: name.toUpperCase(),
    value,
  }));

  return (
    <div className="space-y-6">
      <h2 className="text-xl font-bold">Response-Time &amp; Operational Analytics</h2>
      <div className="grid grid-cols-2 md:grid-cols-3 lg:grid-cols-6 gap-4">
        {cards.map((c) => (
          <div key={c.label} className="bg-slate-900 border border-slate-800 rounded-xl p-4">
            <div className="text-xs text-slate-400">{c.label}</div>
            <div className="text-2xl font-bold mt-1">{c.value}</div>
          </div>
        ))}
      </div>

      <div className="grid grid-cols-1 lg:grid-cols-2 gap-5">
        <div className="bg-slate-900 border border-slate-800 rounded-xl p-4 space-y-3">
          <h3 className="font-semibold text-sm">Incidents by Emergency Category</h3>
          <div className="h-64">
            <ResponsiveContainer width="100%" height="100%">
              <BarChart data={categoryChartData}>
                <CartesianGrid strokeDasharray="3 3" stroke="#1e293b" />
                <XAxis dataKey="name" tick={{ fill: "#94a3b8", fontSize: 10 }} />
                <YAxis tick={{ fill: "#94a3b8", fontSize: 11 }} allowDecimals={false} />
                <Tooltip contentStyle={{ backgroundColor: "#0f172a", borderColor: "#334155" }} />
                <Bar dataKey="count" fill="#5478D4" radius={[6, 6, 0, 0]} />
              </BarChart>
            </ResponsiveContainer>
          </div>
        </div>

        <div className="bg-slate-900 border border-slate-800 rounded-xl p-4 space-y-3">
          <h3 className="font-semibold text-sm">Incidents by Advisory Severity</h3>
          <div className="h-64">
            <ResponsiveContainer width="100%" height="100%">
              <PieChart>
                <Pie
                  data={severityChartData}
                  dataKey="value"
                  nameKey="name"
                  outerRadius={88}
                  label
                >
                  {severityChartData.map((_, i) => (
                    <Cell key={i} fill={CHART_COLORS[i % CHART_COLORS.length]} />
                  ))}
                </Pie>
                <Tooltip contentStyle={{ backgroundColor: "#0f172a", borderColor: "#334155" }} />
              </PieChart>
            </ResponsiveContainer>
          </div>
        </div>
      </div>

      <div className="bg-slate-900 border border-slate-800 rounded-xl p-4 space-y-2">
        <h3 className="font-semibold text-sm">Recent Security &amp; Audit Logs</h3>
        <div className="max-h-64 overflow-y-auto divide-y divide-slate-800 text-xs">
          {auditLogs.slice(0, 25).map((l) => (
            <div key={l.id} className="py-2 flex justify-between text-slate-300">
              <span>
                <strong className="text-sky-300">{l.action}</strong> ({l.resource_type}) — {l.actor_role ?? "ANON"}
              </span>
              <span className="text-slate-500">{new Date(l.created_at).toLocaleString()}</span>
            </div>
          ))}
        </div>
      </div>
    </div>
  );
};
