import React, { useEffect, useState } from "react";
import { CheckCircle, XCircle } from "lucide-react";
import { apiRequest } from "../services/api";
import type { ResponderItem } from "../types/api";

export const RespondersPage: React.FC = () => {
  const [responders, setResponders] = useState<ResponderItem[]>([]);
  const [err, setErr] = useState<string | null>(null);

  const load = async () => {
    try {
      setResponders(await apiRequest<ResponderItem[]>("/admin/responders"));
    } catch (e) {
      setErr(e instanceof Error ? e.message : "Failed to load responders");
    }
  };

  useEffect(() => {
    load();
  }, []);

  const verify = async (id: string, verification_status: "verified" | "rejected" | "suspended") => {
    await apiRequest(`/admin/responders/${id}/verify`, {
      method: "PATCH",
      body: JSON.stringify({ verification_status }),
    });
    await load();
  };

  return (
    <div className="space-y-4">
      <h2 className="text-xl font-bold">Responder Verification &amp; Fleet Status</h2>
      {err && <p className="text-xs text-rose-400">{err}</p>}
      <div className="bg-slate-900 border border-slate-800 rounded-xl overflow-x-auto">
        <table className="w-full text-sm text-left">
          <thead className="bg-slate-950/60 text-xs text-slate-400 uppercase">
            <tr>
              <th className="px-4 py-3">Organization / Badge</th>
              <th className="px-4 py-3">Type</th>
              <th className="px-4 py-3">Verification</th>
              <th className="px-4 py-3">Availability</th>
              <th className="px-4 py-3">Mode</th>
              <th className="px-4 py-3">Actions</th>
            </tr>
          </thead>
          <tbody className="divide-y divide-slate-800">
            {responders.map((r) => (
              <tr key={r.id}>
                <td className="px-4 py-3">
                  <div className="font-medium">{r.organization}</div>
                  <div className="text-xs text-slate-400">{r.badge_or_license_no}</div>
                </td>
                <td className="px-4 py-3 uppercase text-xs">{r.responder_type}</td>
                <td className="px-4 py-3">
                  <span
                    className={`px-2 py-0.5 rounded text-xs uppercase ${
                      r.verification_status === "verified"
                        ? "bg-emerald-500/20 text-emerald-300"
                        : "bg-amber-500/20 text-amber-300"
                    }`}
                  >
                    {r.verification_status}
                  </span>
                </td>
                <td className="px-4 py-3 text-xs uppercase">{r.availability_status}</td>
                <td className="px-4 py-3 text-xs">{r.is_simulated ? "Demo Simulated" : "Live"}</td>
                <td className="px-4 py-3 flex gap-2">
                  <button
                    onClick={() => verify(r.id, "verified")}
                    className="inline-flex items-center gap-1 px-2 py-1 bg-emerald-600 hover:bg-emerald-500 rounded text-xs"
                  >
                    <CheckCircle className="w-3 h-3" /> Verify
                  </button>
                  <button
                    onClick={() => verify(r.id, "suspended")}
                    className="inline-flex items-center gap-1 px-2 py-1 bg-rose-700 hover:bg-rose-600 rounded text-xs"
                  >
                    <XCircle className="w-3 h-3" /> Suspend
                  </button>
                </td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>
    </div>
  );
};
