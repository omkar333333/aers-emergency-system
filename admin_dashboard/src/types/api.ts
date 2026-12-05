export type UserRole = "USER" | "RESPONDER" | "ADMIN";

export interface UserItem {
  id: string;
  email: string;
  phone: string;
  full_name: string;
  role: UserRole;
  is_active: boolean;
  location_consent_granted: boolean;
  created_at: string;
}

export interface ResponderItem {
  id: string;
  user_id: string;
  responder_type: string;
  badge_or_license_no: string;
  organization: string;
  verification_status: "pending" | "verified" | "rejected" | "suspended";
  availability_status: "offline" | "available" | "busy" | "on_scene";
  current_latitude: number | null;
  current_longitude: number | null;
  is_simulated: boolean;
  created_at: string;
}

export interface IncidentItem {
  id: string;
  reporter_id: string;
  category: string;
  status: string;
  severity: string;
  title: string;
  description: string | null;
  latitude: number;
  longitude: number;
  accuracy_meters: number | null;
  is_location_stale: boolean;
  is_low_accuracy: boolean;
  is_demo: boolean;
  sos_triggered_at: string;
  created_at: string;
}

export interface AnalyticsOverview {
  summary: {
    total_users: number;
    total_incidents: number;
    active_incidents: number;
    resolved_incidents: number;
    no_responder_incidents: number;
    total_responders: number;
    verified_responders: number;
    available_responders: number;
    total_dispatches: number;
    accepted_dispatches: number;
    rejected_dispatches: number;
  };
  response_time_metrics: {
    avg_acknowledgement_seconds: number;
    avg_resolution_seconds: number;
    avg_predicted_eta_seconds: number;
    measured_acknowledgements: number;
    measured_resolutions: number;
  };
  breakdowns: {
    by_category: Record<string, number>;
    by_status: Record<string, number>;
    by_severity: Record<string, number>;
  };
  heatmap_points: Array<{
    id: string;
    latitude: number;
    longitude: number;
    category: string;
    severity: string;
    status: string;
    weight: number;
  }>;
}

export interface HotspotItem {
  cluster_id: number;
  algorithm: string;
  center_latitude: number;
  center_longitude: number;
  incident_count: number;
  dominant_category: string;
  avg_severity_score: number;
}

export interface HotspotResponse {
  algorithm: string;
  total_incidents_analyzed: number;
  noise_points: number;
  hotspots: HotspotItem[];
  data_source_label: string;
}

export interface MLReport {
  generated_at: string;
  dataset_notice: string;
  dataset_size: number;
  train_size: number;
  test_size: number;
  category_model: {
    algorithm: string;
    labels: string[];
    accuracy: number;
    macro_f1: number;
    macro_recall: number;
    confusion_matrix: number[][];
  };
  severity_model: {
    selected_algorithm: string;
    benchmark_comparison: Record<string, { macro_f1: number; macro_recall: number }>;
    labels: string[];
    accuracy: number;
    macro_f1: number;
    macro_recall: number;
    confusion_matrix: number[][];
  };
  response_time_model: {
    algorithm: string;
    mae_seconds: number;
    rmse_seconds: number;
    r2_score: number;
  };
  hotspot_summary: Record<string, unknown>;
}
