import clsx from "clsx";

type Status = string;

const STATUS_CONFIG: Record<
  string,
  { label: string; className: string }
> = {
  // Vehicle statuses
  available: { label: "Available", className: "bg-green-100 text-green-800" },
  dispatched: { label: "Dispatched", className: "bg-blue-100 text-blue-800" },
  in_transit: { label: "In Transit", className: "bg-indigo-100 text-indigo-800" },
  maintenance: { label: "Maintenance", className: "bg-orange-100 text-orange-800" },
  retired: { label: "Retired", className: "bg-gray-100 text-gray-500" },

  // Driver statuses
  on_shift: { label: "On Shift", className: "bg-blue-100 text-blue-800" },
  off_shift: { label: "Off Shift", className: "bg-gray-100 text-gray-600" },
  suspended: { label: "Suspended", className: "bg-red-100 text-red-700" },

  // Route statuses
  draft: { label: "Draft", className: "bg-gray-100 text-gray-600" },
  optimizing: { label: "Optimizing", className: "bg-purple-100 text-purple-700" },
  ready: { label: "Ready", className: "bg-teal-100 text-teal-700" },
  in_progress: { label: "In Progress", className: "bg-blue-100 text-blue-800" },
  completed: { label: "Completed", className: "bg-green-100 text-green-800" },
  cancelled: { label: "Cancelled", className: "bg-red-100 text-red-700" },

  // Segment statuses
  pending: { label: "Pending", className: "bg-gray-100 text-gray-600" },
  arrived: { label: "Arrived", className: "bg-yellow-100 text-yellow-800" },
  departed: { label: "Departed", className: "bg-green-100 text-green-800" },
  skipped: { label: "Skipped", className: "bg-red-100 text-red-600" },

  // Live route status
  on_route: { label: "On Route", className: "bg-green-100 text-green-800" },
  off_route: { label: "Off Route", className: "bg-red-100 text-red-700" },
  idle: { label: "Idle", className: "bg-gray-100 text-gray-500" },
  unknown: { label: "Unknown", className: "bg-gray-100 text-gray-400" },
};

interface StatusBadgeProps {
  status: Status;
  size?: "sm" | "md";
}

export default function StatusBadge({ status, size = "sm" }: StatusBadgeProps) {
  const config = STATUS_CONFIG[status] ?? {
    label: status.replace(/_/g, " "),
    className: "bg-gray-100 text-gray-600",
  };

  return (
    <span
      className={clsx(
        "inline-flex items-center rounded-full font-medium whitespace-nowrap",
        config.className,
        {
          "px-2 py-0.5 text-xs": size === "sm",
          "px-3 py-1 text-sm": size === "md",
        }
      )}
    >
      {config.label}
    </span>
  );
}
