import React, { useEffect, useState } from "react";
import { RefreshCw } from "lucide-react";
import { apiRequest } from "../services/api";
import type { MLReport } from "../types/api";

export const MlReportsPage: React.FC = () => {
  const [report, setReport] = useState<MLReport | null>(null);
  const [retraining, setRetraining] = useState(false);
  const [sampleText, setSampleText] = useState("Thick smoke and fire in 3rd floor apartment kitchen");
  const [prediction, setPrediction] = useState<Record<string, unknown> | null>(null);

  const load = () => {
    apiRequest<MLReport>("/ml/report").then(setReport).catch(() => {});
  };

  useEffect(() => {
    load();
  }, []);

  const handleRetrain = async () => {
    setRetraining(true);
    try {
      const updated = await apiRequest<MLReport>("/ml/retrain", { method: "POST" });
      setReport(updated);
    } finally {
      setRetraining(false);
    }
  };

  const runAdvisoryTest = async () => {
    const res = await apiRequest<Record<string, unknown>>("/ml/classify", {
      method: "POST",
      body: JSON.stringify({ description: sampleText, has_injury: true, people_affected: 2 }),
    });
    setPrediction(res);
  };

  if (!report) return <div className="text-sm text-slate-400">Loading ML Evaluation Report...</div>;

  return (
    <div className="space-y-6">
      <div className="flex items-center justify-between">
        <div>
          <h2 className="text-xl font-bold">Machine Learning Evaluation &amp; Advisory Reports</h2>
          <p className="text-xs text-amber-300">{report.dataset_notice}</p>
        </div>
        <button
          onClick={handleRetrain}
          disabled={retraining}
          className="flex items-center gap-2 px-3 py-1.5 bg-indigo-600 hover:bg-indigo-500 rounded-lg text-xs font-semibold disabled:opacity-50"
        >
          <RefreshCw className={`w-4 h-4 ${retraining ? "animate-spin" : ""}`} />
          {retraining ? "Retraining..." : "Re-run Train/Test Split"}
        </button>
      </div>

      <div className="grid grid-cols-1 md:grid-cols-3 gap-4">
        <div className="bg-slate-900 border border-slate-800 rounded-xl p-4 space-y-2">
          <div className="text-xs text-slate-400">Emergency Category Baseline</div>
          <div className="font-semibold text-sm">{report.category_model.algorithm}</div>
          <div className="text-xs text-slate-300">
            Test Split: {report.test_size} / {report.dataset_size} samples
          </div>
          <div className="flex gap-4 pt-2">
            <div>
              <div className="text-[11px] text-slate-400">Macro F1</div>
              <div className="text-xl font-bold text-emerald-400">{report.category_model.macro_f1}</div>
            </div>
            <div>
              <div className="text-[11px] text-slate-400">Macro Recall</div>
              <div className="text-xl font-bold text-sky-400">{report.category_model.macro_recall}</div>
            </div>
          </div>
        </div>

        <div className="bg-slate-900 border border-slate-800 rounded-xl p-4 space-y-2">
          <div className="text-xs text-slate-400">Severity Prediction Model</div>
          <div className="font-semibold text-sm">{report.severity_model.selected_algorithm}</div>
          <div className="text-xs text-slate-400">
            XGBoost vs RandomForest benchmarked on held-out test set
          </div>
          <div className="flex gap-4 pt-2">
            <div>
              <div className="text-[11px] text-slate-400">Macro F1</div>
              <div className="text-xl font-bold text-emerald-400">{report.severity_model.macro_f1}</div>
            </div>
            <div>
              <div className="text-[11px] text-slate-400">Macro Recall</div>
              <div className="text-xl font-bold text-sky-400">{report.severity_model.macro_recall}</div>
            </div>
          </div>
        </div>

        <div className="bg-slate-900 border border-slate-800 rounded-xl p-4 space-y-2">
          <div className="text-xs text-slate-400">Response-Time Regression</div>
          <div className="font-semibold text-sm">{report.response_time_model.algorithm}</div>
          <div className="flex gap-4 pt-2">
            <div>
              <div className="text-[11px] text-slate-400">MAE (sec)</div>
              <div className="text-xl font-bold text-amber-300">{report.response_time_model.mae_seconds}</div>
            </div>
            <div>
              <div className="text-[11px] text-slate-400">R² Score</div>
              <div className="text-xl font-bold text-sky-400">{report.response_time_model.r2_score}</div>
            </div>
          </div>
        </div>
      </div>

      <div className="grid grid-cols-1 lg:grid-cols-2 gap-4">
        {[
          { title: "Category Confusion Matrix", labels: report.category_model.labels, cm: report.category_model.confusion_matrix },
          { title: "Severity Confusion Matrix", labels: report.severity_model.labels, cm: report.severity_model.confusion_matrix },
        ].map((box) => (
          <div key={box.title} className="bg-slate-900 border border-slate-800 rounded-xl p-4 overflow-x-auto">
            <h3 className="font-semibold text-sm mb-3">{box.title}</h3>
            <table className="text-xs w-full text-center border-collapse">
              <thead>
                <tr>
                  <th className="p-1.5 text-left text-slate-400">Actual \ Pred</th>
                  {box.labels.map((l) => (
                    <th key={l} className="p-1.5 text-slate-400 uppercase">
                      {l.slice(0, 6)}
                    </th>
                  ))}
                </tr>
              </thead>
              <tbody>
                {box.cm.map((row, i) => (
                  <tr key={box.labels[i]} className="border-t border-slate-800">
                    <td className="p-1.5 text-left font-medium uppercase text-slate-300">
                      {box.labels[i]}
                    </td>
                    {row.map((val, j) => (
                      <td
                        key={j}
                        className={`p-1.5 ${i === j ? "bg-emerald-500/20 text-emerald-300 font-bold" : "text-slate-400"}`}
                      >
                        {val}
                      </td>
                    ))}
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        ))}
      </div>

      <div className="bg-slate-900 border border-slate-800 rounded-xl p-4 space-y-3">
        <h3 className="font-semibold text-sm">Interactive Advisory ML Triage Sandbox (Non-Blocking)</h3>
        <div className="flex gap-3">
          <input
            value={sampleText}
            onChange={(e) => setSampleText(e.target.value)}
            className="flex-1 px-3 py-2 bg-slate-950 border border-slate-700 rounded-lg text-sm"
          />
          <button
            onClick={runAdvisoryTest}
            className="px-4 py-2 bg-red-600 hover:bg-red-500 rounded-lg text-sm font-semibold"
          >
            Run Advisory Inference
          </button>
        </div>
        {prediction && (
          <pre className="text-xs bg-slate-950 p-3 rounded-lg border border-slate-800 overflow-x-auto">
            {JSON.stringify(prediction, null, 2)}
          </pre>
        )}
      </div>
    </div>
  );
};
