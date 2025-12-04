import { useFleetStore } from "@/store/fleetStore";
import type { DriverAlertEvent } from "@/types";
import clsx from "clsx";

const ALERT_STYLES: Record<
  string,
  { bg: string; border: string; text: string; icon: string }
> = {
  critical: {
    bg: "bg-red-50",
    border: "border-red-300",
    text: "text-red-800",
    icon: "⚠",
  },
  warning: {
    bg: "bg-yellow-50",
    border: "border-yellow-300",
    text: "text-yellow-800",
    icon: "⚠",
  },
  info: {
    bg: "bg-blue-50",
    border: "border-blue-300",
    text: "text-blue-800",
    icon: "ℹ",
  },
};

function AlertItem({ alert }: { alert: DriverAlertEvent }) {
  const dismissAlert = useFleetStore((s) => s.dismissAlert);
  const style = ALERT_STYLES[alert.severity] || ALERT_STYLES.info;

  const alertMessage = () => {
    switch (alert.alertType) {
      case "off_route":
        return `Vehicle is ${alert.distanceFromRouteM?.toFixed(0) ?? "?"} m off route`;
      case "speeding":
        return `Vehicle is speeding at ${alert.speedKmh?.toFixed(0) ?? "?"} km/h`;
      case "missed_time_window":
        return "Vehicle missed delivery time window";
      default:
        return "Driver alert";
    }
  };

  return (
    <div
      className={clsx(
        "flex items-start gap-3 px-4 py-3 rounded-lg border text-sm",
        style.bg,
        style.border
      )}
    >
      <span className={clsx("text-base mt-0.5", style.text)}>{style.icon}</span>
      <div className="flex-1 min-w-0">
        <p className={clsx("font-medium", style.text)}>{alertMessage()}</p>
        <p className="text-xs text-gray-500 mt-0.5">
          Vehicle {alert.vehicleId.slice(0, 8)}{" "}
          · {new Date(alert.timestamp).toLocaleTimeString()}
        </p>
      </div>
      <button
        onClick={() => dismissAlert(alert.vehicleId, alert.timestamp)}
        className="text-gray-400 hover:text-gray-600 transition-colors text-base leading-none"
        title="Dismiss alert"
      >
        ×
      </button>
    </div>
  );
}

/**
 * Displays a stack of live driver alerts from the fleet store.
 * Alerts are added by the useFleetChannel hook when driver_alert
 * events arrive via the WebSocket channel.
 */
export default function AlertBanner() {
  const alerts = useFleetStore((s) => s.alerts);

  if (alerts.length === 0) return null;

  return (
    <div className="fixed top-4 right-4 z-50 w-80 space-y-2 max-h-80 overflow-y-auto">
      {alerts.slice(0, 5).map((alert) => (
        <AlertItem key={`${alert.vehicleId}-${alert.timestamp}`} alert={alert} />
      ))}
      {alerts.length > 5 && (
        <p className="text-xs text-gray-500 text-center">
          +{alerts.length - 5} more alerts
        </p>
      )}
    </div>
  );
}
