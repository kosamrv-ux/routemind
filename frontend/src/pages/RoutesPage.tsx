import { useState } from "react";
import { useQuery } from "@tanstack/react-query";
import { Link } from "react-router-dom";
import { apiGet } from "@/api/client";
import type { Route, PaginatedResponse, RouteStatus } from "@/types";
import StatusBadge from "@/components/StatusBadge";
import { format, parseISO } from "date-fns";

type StatusFilter = RouteStatus | "all";

const STATUS_FILTERS: { label: string; value: StatusFilter }[] = [
  { label: "All", value: "all" },
  { label: "Draft", value: "draft" },
  { label: "Ready", value: "ready" },
  { label: "In Progress", value: "in_progress" },
  { label: "Completed", value: "completed" },
];

export default function RoutesPage() {
  const [statusFilter, setStatusFilter] = useState<StatusFilter>("all");
  const [dateFilter, setDateFilter] = useState(
    new Date().toISOString().split("T")[0]
  );

  const routesQuery = useQuery({
    queryKey: ["routes", statusFilter, dateFilter],
    queryFn: async () => {
      const params = new URLSearchParams({ per_page: "50" });
      if (statusFilter !== "all") params.set("filter[status]", statusFilter);
      if (dateFilter) params.set("filter[planned_date]", dateFilter);
      return apiGet<PaginatedResponse<Route>>(`/routes?${params}`);
    },
  });

  const routes = routesQuery.data?.data ?? [];

  return (
    <div className="p-6">
      <div className="flex items-center justify-between mb-6">
        <h1 className="text-2xl font-bold text-gray-900">Routes</h1>
        <button className="bg-blue-600 text-white text-sm font-medium px-4 py-2 rounded-lg hover:bg-blue-700 transition-colors">
          + Plan Route
        </button>
      </div>

      {/* Filters */}
      <div className="flex flex-wrap gap-3 mb-6">
        <input
          type="date"
          value={dateFilter}
          onChange={(e) => setDateFilter(e.target.value)}
          className="px-3 py-1.5 border border-gray-300 rounded-lg text-sm focus:outline-none focus:ring-2 focus:ring-blue-500"
        />
        <div className="flex gap-1 bg-gray-100 p-1 rounded-lg">
          {STATUS_FILTERS.map((f) => (
            <button
              key={f.value}
              onClick={() => setStatusFilter(f.value)}
              className={
                statusFilter === f.value
                  ? "px-3 py-1 text-sm font-medium rounded-md bg-white text-gray-900 shadow-sm"
                  : "px-3 py-1 text-sm font-medium rounded-md text-gray-600 hover:text-gray-900"
              }
            >
              {f.label}
            </button>
          ))}
        </div>
      </div>

      {/* Routes table */}
      <div className="bg-white rounded-xl border border-gray-200 shadow-sm overflow-hidden">
        {routesQuery.isLoading ? (
          <div className="p-8 text-center text-gray-400 text-sm">Loading routes...</div>
        ) : routes.length === 0 ? (
          <div className="p-8 text-center text-gray-400">
            <p className="text-lg">No routes found</p>
            <p className="text-sm mt-1">Try changing the date or status filter</p>
          </div>
        ) : (
          <table className="w-full text-sm">
            <thead className="border-b border-gray-100">
              <tr className="text-left text-xs font-medium text-gray-500 uppercase tracking-wide">
                <th className="py-3 px-4">Route</th>
                <th className="py-3 px-4">Date</th>
                <th className="py-3 px-4">Stops</th>
                <th className="py-3 px-4">Distance</th>
                <th className="py-3 px-4">Duration</th>
                <th className="py-3 px-4">Status</th>
                <th className="py-3 px-4">Dispatched</th>
                <th className="py-3 px-4"></th>
              </tr>
            </thead>
            <tbody>
              {routes.map((route) => (
                <RouteRow key={route.id} route={route} />
              ))}
            </tbody>
          </table>
        )}
      </div>
    </div>
  );
}

function RouteRow({ route }: { route: Route }) {
  const durationHours = route.totalDurationS
    ? Math.floor(route.totalDurationS / 3600)
    : null;
  const durationMinutes = route.totalDurationS
    ? Math.floor((route.totalDurationS % 3600) / 60)
    : null;

  return (
    <tr className="border-b border-gray-100 hover:bg-gray-50 transition-colors">
      <td className="py-3 px-4">
        <Link
          to={`/routes/${route.id}`}
          className="font-medium text-gray-900 hover:text-blue-600 transition-colors"
        >
          {route.name || `Route ${route.id.slice(0, 8)}`}
        </Link>
      </td>
      <td className="py-3 px-4 text-gray-600">
        {format(parseISO(route.plannedDate), "MMM d, yyyy")}
      </td>
      <td className="py-3 px-4 text-gray-600">{route.totalStops}</td>
      <td className="py-3 px-4 text-gray-600">
        {route.totalDistanceM
          ? `${(route.totalDistanceM / 1000).toFixed(1)} km`
          : "—"}
      </td>
      <td className="py-3 px-4 text-gray-600">
        {durationHours !== null && durationMinutes !== null
          ? `${durationHours}h ${durationMinutes}m`
          : "—"}
      </td>
      <td className="py-3 px-4">
        <StatusBadge status={route.status} />
      </td>
      <td className="py-3 px-4 text-gray-500 text-xs">
        {route.dispatchedAt
          ? format(parseISO(route.dispatchedAt), "HH:mm")
          : "—"}
      </td>
      <td className="py-3 px-4">
        <Link
          to={`/routes/${route.id}`}
          className="text-blue-600 hover:text-blue-800 font-medium text-xs"
        >
          Details
        </Link>
      </td>
    </tr>
  );
}
