import React, { useEffect, useState } from "react";
import { apiRequest } from "../services/api";
import type { UserItem } from "../types/api";

export const UsersPage: React.FC = () => {
  const [users, setUsers] = useState<UserItem[]>([]);

  const load = () => {
    apiRequest<UserItem[]>("/admin/users").then(setUsers).catch(() => {});
  };

  useEffect(() => {
    load();
  }, []);

  const toggleActive = async (u: UserItem) => {
    await apiRequest(`/admin/users/${u.id}`, {
      method: "PATCH",
      body: JSON.stringify({ is_active: !u.is_active }),
    });
    load();
  };

  return (
    <div className="space-y-4">
      <h2 className="text-xl font-bold">User &amp; RBAC Account Management</h2>
      <div className="bg-slate-900 border border-slate-800 rounded-xl overflow-x-auto">
        <table className="w-full text-sm text-left">
          <thead className="bg-slate-950/60 text-xs text-slate-400 uppercase">
            <tr>
              <th className="px-4 py-3">Name / Email</th>
              <th className="px-4 py-3">Phone</th>
              <th className="px-4 py-3">Role</th>
              <th className="px-4 py-3">Location Consent</th>
              <th className="px-4 py-3">Status</th>
              <th className="px-4 py-3">Action</th>
            </tr>
          </thead>
          <tbody className="divide-y divide-slate-800">
            {users.map((u) => (
              <tr key={u.id}>
                <td className="px-4 py-3">
                  <div className="font-medium">{u.full_name}</div>
                  <div className="text-xs text-slate-400">{u.email}</div>
                </td>
                <td className="px-4 py-3 text-xs">{u.phone}</td>
                <td className="px-4 py-3 text-xs font-semibold">{u.role}</td>
                <td className="px-4 py-3 text-xs">
                  {u.location_consent_granted ? "Granted" : "Not granted"}
                </td>
                <td className="px-4 py-3">
                  <span
                    className={`px-2 py-0.5 rounded text-xs ${
                      u.is_active ? "bg-emerald-500/20 text-emerald-300" : "bg-rose-500/20 text-rose-300"
                    }`}
                  >
                    {u.is_active ? "Active" : "Suspended"}
                  </span>
                </td>
                <td className="px-4 py-3">
                  <button
                    onClick={() => toggleActive(u)}
                    className="px-2.5 py-1 bg-slate-800 hover:bg-slate-700 rounded text-xs"
                  >
                    {u.is_active ? "Deactivate" : "Reactivate"}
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
