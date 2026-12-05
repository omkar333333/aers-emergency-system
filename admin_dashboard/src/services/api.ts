const API_BASE = import.meta.env.VITE_API_BASE_URL || "http://localhost:8000/api/v1";

export function getStoredToken(): string | null {
  return sessionStorage.getItem("aers_admin_token");
}

export function setStoredTokens(access: string, refresh: string): void {
  sessionStorage.setItem("aers_admin_token", access);
  sessionStorage.setItem("aers_admin_refresh", refresh);
}

export function clearStoredTokens(): void {
  sessionStorage.removeItem("aers_admin_token");
  sessionStorage.removeItem("aers_admin_refresh");
}

export async function apiRequest<T>(
  path: string,
  options: RequestInit = {}
): Promise<T> {
  const token = getStoredToken();
  const headers: Record<string, string> = {
    "Content-Type": "application/json",
    ...(options.headers as Record<string, string> | undefined),
  };
  if (token) {
    headers["Authorization"] = `Bearer ${token}`;
  }

  const res = await fetch(`${API_BASE}${path}`, {
    ...options,
    headers,
  });

  if (res.status === 401) {
    clearStoredTokens();
    throw new Error("Session expired or unauthorized. Please sign in again.");
  }

  if (!res.ok) {
    let msg = `Request failed (${res.status})`;
    try {
      const body = await res.json();
      if (body.detail) msg = String(body.detail);
    } catch {
      // ignore json parse error
    }
    throw new Error(msg);
  }

  if (res.status === 204) return undefined as T;
  return res.json() as Promise<T>;
}
