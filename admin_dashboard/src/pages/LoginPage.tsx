import React, { useState } from "react";
import { ShieldAlert } from "lucide-react";
import { useAuth } from "../context/AuthContext";
import { DisclaimerBanner } from "../components/DisclaimerBanner";

export const LoginPage: React.FC = () => {
  const { login } = useAuth();
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [error, setError] = useState<string | null>(null);
  const [submitting, setSubmitting] = useState(false);

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    setError(null);
    setSubmitting(true);
    try {
      await login(email, password);
    } catch (err) {
      setError(err instanceof Error ? err.message : "Login failed");
    } finally {
      setSubmitting(false);
    }
  };

  return (
    <div className="min-h-screen flex items-center justify-center bg-slate-950 p-4">
      <div className="w-full max-w-md bg-slate-900 border border-slate-800 rounded-2xl p-6 space-y-5">
        <div className="flex items-center gap-3">
          <ShieldAlert className="w-8 h-8 text-red-500" />
          <div>
            <h1 className="text-xl font-bold">AERS Admin Login</h1>
            <p className="text-xs text-slate-400">Role-Based Access Control (ADMIN)</p>
          </div>
        </div>
        <DisclaimerBanner />
        <form onSubmit={handleSubmit} className="space-y-4">
          <div>
            <label className="block text-xs text-slate-400 mb-1">Admin Email</label>
            <input
              type="email"
              required
              value={email}
              onChange={(e) => setEmail(e.target.value)}
              className="w-full px-3 py-2 bg-slate-950 border border-slate-700 rounded-lg text-sm"
              placeholder="admin@demo.ers.local"
            />
          </div>
          <div>
            <label className="block text-xs text-slate-400 mb-1">Password</label>
            <input
              type="password"
              required
              value={password}
              onChange={(e) => setPassword(e.target.value)}
              className="w-full px-3 py-2 bg-slate-950 border border-slate-700 rounded-lg text-sm"
              placeholder="••••••••"
            />
          </div>
          {error && <p className="text-xs text-rose-400">{error}</p>}
          <button
            type="submit"
            disabled={submitting}
            className="w-full py-2.5 bg-red-600 hover:bg-red-500 rounded-lg text-sm font-semibold disabled:opacity-50"
          >
            {submitting ? "Signing in..." : "Sign In to Command Center"}
          </button>
        </form>
        <button
          type="button"
          onClick={() => {
            setEmail("admin@demo.ers.local");
            setPassword("Admin@12345");
          }}
          className="w-full py-2 border border-slate-700 hover:bg-slate-800 rounded-lg text-xs text-slate-300"
        >
          Fill Demo Admin Credentials
        </button>
      </div>
    </div>
  );
};
