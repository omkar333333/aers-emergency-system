import React from "react";
import { BrowserRouter, Navigate, Route, Routes } from "react-router-dom";
import { Layout } from "./components/Layout";
import { AuthProvider, useAuth } from "./context/AuthContext";
import { AnalyticsPage } from "./pages/AnalyticsPage";
import { IncidentsPage } from "./pages/IncidentsPage";
import { LiveMapPage } from "./pages/LiveMapPage";
import { LoginPage } from "./pages/LoginPage";
import { MlReportsPage } from "./pages/MlReportsPage";
import { RespondersPage } from "./pages/RespondersPage";
import { UsersPage } from "./pages/UsersPage";

const ProtectedRoutes: React.FC = () => {
  const { user, loading } = useAuth();
  if (loading) {
    return <div className="min-h-screen flex items-center justify-center text-slate-400">Loading...</div>;
  }
  if (!user) {
    return <LoginPage />;
  }
  return (
    <Routes>
      <Route element={<Layout />}>
        <Route path="/" element={<IncidentsPage />} />
        <Route path="/map" element={<LiveMapPage />} />
        <Route path="/responders" element={<RespondersPage />} />
        <Route path="/users" element={<UsersPage />} />
        <Route path="/analytics" element={<AnalyticsPage />} />
        <Route path="/ml-reports" element={<MlReportsPage />} />
      </Route>
      <Route path="*" element={<Navigate to="/" replace />} />
    </Routes>
  );
};

export const App: React.FC = () => {
  return (
    <AuthProvider>
      <BrowserRouter>
        <ProtectedRoutes />
      </BrowserRouter>
    </AuthProvider>
  );
};

export default App;
