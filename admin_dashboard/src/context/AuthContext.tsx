import React, { createContext, useContext, useEffect, useState } from "react";
import { apiRequest, clearStoredTokens, getStoredToken, setStoredTokens } from "../services/api";
import type { UserItem } from "../types/api";

interface AuthContextValue {
  user: UserItem | null;
  loading: boolean;
  login: (email: string, password: string) => Promise<void>;
  logout: () => void;
}

const AuthContext = createContext<AuthContextValue | undefined>(undefined);

export const AuthProvider: React.FC<{ children: React.ReactNode }> = ({ children }) => {
  const [user, setUser] = useState<UserItem | null>(null);
  const [loading, setLoading] = useState(true);

  useEffect(() => {
    const token = getStoredToken();
    if (!token) {
      setLoading(false);
      return;
    }
    apiRequest<UserItem>("/auth/me")
      .then((u) => {
        if (u.role !== "ADMIN") {
          clearStoredTokens();
          setUser(null);
        } else {
          setUser(u);
        }
      })
      .catch(() => {
        clearStoredTokens();
        setUser(null);
      })
      .finally(() => setLoading(false));
  }, []);

  const login = async (email: string, password: string) => {
    const tok = await apiRequest<{
      access_token: string;
      refresh_token: string;
      role: string;
    }>("/auth/login", {
      method: "POST",
      body: JSON.stringify({ email, password }),
    });
    if (tok.role !== "ADMIN") {
      throw new Error("Access denied: ADMIN role required for dashboard.");
    }
    setStoredTokens(tok.access_token, tok.refresh_token);
    const me = await apiRequest<UserItem>("/auth/me");
    setUser(me);
  };

  const logout = () => {
    clearStoredTokens();
    setUser(null);
  };

  return (
    <AuthContext.Provider value={{ user, loading, login, logout }}>
      {children}
    </AuthContext.Provider>
  );
};

export function useAuth(): AuthContextValue {
  const ctx = useContext(AuthContext);
  if (!ctx) throw new Error("useAuth must be used inside AuthProvider");
  return ctx;
}
