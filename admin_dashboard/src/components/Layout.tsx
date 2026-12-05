import React, { useEffect, useState } from "react";
import { NavLink, Outlet } from "react-router-dom";
import {
  Activity,
  BarChart3,
  BrainCircuit,
  LogOut,
  MapPin,
  ShieldAlert,
  Truck,
  Users,
  Wifi,
  WifiOff,
} from "lucide-react";
import { useAuth } from "../context/AuthContext";
import { getStoredToken } from "../services/api";
import { AdminWebSocketClient } from "../services/ws";
import { DisclaimerBanner } from "./DisclaimerBanner";

const navItems = [
  { to: "/", label: "Incident Monitor", icon: ShieldAlert },
  { to: "/map", label: "Live Map & Hotspots", icon: MapPin },
  { to: "/responders", label: "Responders", icon: Truck },
  { to: "/users", label: "Users", icon: Users },
  { to: "/analytics", label: "Analytics", icon: BarChart3 },
  { to: "/ml-reports", label: "ML Reports", icon: BrainCircuit },
];

export const Layout: React.FC = () => {
  const { user, logout } = useAuth();
  const [wsConnected, setWsConnected] = useState(false);
  const [lastEvent, setLastEvent] = useState<string>("Listening for live SOS events...");

  useEffect(() => {
    const token = getStoredToken();
    if (!token) return;
    const client = new AdminWebSocketClient();
    client.connect(
      token,
      (evt) => {
        if (evt.event !== "pong") {
          setLastEvent(`${evt.event} @ ${new Date().toLocaleTimeString()}`);
          window.dispatchEvent(new CustomEvent("aers:ws-event", { detail: evt }));
        }
      },
      setWsConnected
    );
    return () => client.disconnect();
  }, []);

  return (
    <div className="min-h-screen flex bg-slate-950 text-slate-100">
      <aside className="w-64 bg-slate-900 border-r border-slate-800 flex flex-col">
        <div className="p-5 border-b border-slate-800 flex items-center gap-3">
          <Activity className="w-7 h-7 text-red-500" />
          <div>
            <h1 className="font-bold text-sm leading-tight">AERS Command</h1>
            <p className="text-[11px] text-slate-400">Admin &amp; Analytics</p>
          </div>
        </div>
        <nav className="flex-1 p-3 space-y-1">
          {navItems.map((item) => {
            const Icon = item.icon;
            return (
              <NavLink
                key={item.to}
                to={item.to}
                end={item.to === "/"}
                className={({ isActive }) =>
                  `flex items-center gap-3 px-3 py-2.5 rounded-lg text-sm font-medium transition ${
                    isActive
                      ? "bg-red-600/20 text-red-400 border border-red-500/30"
                      : "text-slate-300 hover:bg-slate-800"
                  }`
                }
              >
                <Icon className="w-4 h-4" />
                {item.label}
              </NavLink>
            );
          })}
        </nav>
        <div className="p-4 border-t border-slate-800 space-y-3 text-xs">
          <div className="flex items-center gap-2">
            {wsConnected ? (
              <Wifi className="w-4 h-4 text-emerald-400" />
            ) : (
              <WifiOff className="w-4 h-4 text-rose-400" />
            )}
            <span className={wsConnected ? "text-emerald-400" : "text-rose-400"}>
              {wsConnected ? "Live WebSocket Connected" : "WS Reconnecting..."}
            </span>
          </div>
          <p className="text-slate-400 truncate" title={lastEvent}>
            {lastEvent}
          </p>
          <div className="flex items-center justify-between pt-2 border-t border-slate-800">
            <span className="text-slate-300 truncate">{user?.full_name}</span>
            <button
              onClick={logout}
              className="text-slate-400 hover:text-red-400 flex items-center gap-1"
            >
              <LogOut className="w-4 h-4" /> Exit
            </button>
          </div>
        </div>
      </aside>
      <main className="flex-1 p-6 overflow-y-auto space-y-5">
        <DisclaimerBanner />
        <Outlet />
      </main>
    </div>
  );
};
