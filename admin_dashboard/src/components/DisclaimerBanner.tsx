import React from "react";
import { AlertTriangle } from "lucide-react";

export const DisclaimerBanner: React.FC = () => {
  return (
    <div className="bg-amber-950/70 border border-amber-600/50 text-amber-200 px-4 py-2 rounded-lg flex items-center gap-3 text-xs">
      <AlertTriangle className="w-4 h-4 text-amber-400 shrink-0" />
      <span>
        <strong>Academic Prototype &amp; Demo Mode:</strong> Not connected to official emergency dispatch.
        For real emergencies in India, dial <strong>112</strong> immediately. ML insights are advisory only.
      </span>
    </div>
  );
};
