import { useQuery } from "@tanstack/react-query";
import { apiGet } from "@/api/client";
import type { FleetStats, Route } from "@/types";
import { formatDistanceToNow, parseISO } from "date-fns";
import StatusBadge from "@/components/StatusBadge";
import clsx from "clsx";

function StatCard({
  label,
  value,
  unit,
  trend,
}: {
  label: string;
  value: number | string;
  unit?: string;
  trend?: "up" | "down" | "neutral";
}) {
  return (
    <div className="bg-white rounded-xl border border-gray-200 p-6 shadow-sm">
      <p className="text-sm font-medium text-gray-500 uppercase tracking-wide">{label}</p>
      <div className="mt-2 flex items-baseline gap-2">
        <span className="text-3xl font-bold text-gray-900">{value}</span>
        {unit && <span className="text-sm text-gray-500">{unit}</span>}
      </div>
      {trend && (
        <span
          className={clsx("mt-1 text-xs font-medium", {
            "text-green-600": trend === "up",
            "text-red-500": trend === "down",
            "text-gray-400": trend === "neutral",
          })}
        >
          {trend === "up" ? "▲" : trend === "down" ? "▼" : "—"}
        </span>
      )}
    </div>
  );
}

function RouteRow({ route }: { route: Route }) {
  return (
    <tr className="border-b border-gray-100 hover:bg-gray-50 transition-colors">
      <td className="py-3 px-4 font-medium text-gray-900">
        {route.name || `Route ${route.id.slice(0, 8)}`}
      </td>
      <td className="py-3 px-4 text-gray-600">{route.plannedDate}</td>
      <td className="py-3 px-4 text-gray-600">{route.totalStops}</td>
      <td className="py-3 px-4">
        {route.totalDistanceM
          ? `${(route.totalDistanceM / 1000).toFixed(1)} km`
          : "—"}
      </td>
      <td className="py-3 px-4">
        <StatusBadge status={route.status} />
      </td>
      <td className="py-3 px-4 text-gray-400 text-sm">
        {formatDistanceToNow(parseISO(route.updatedAt), { addSuffix: true })}
      </td>
    </tr>
  );
}

export default function DashboardPage() {
  const statsQuery = useQuery({
    queryKey: ["fleet-stats"],
    queryFn: () => apiGet<FleetStats>("/analytics/fleet-summary"),
    refetchInterval: 30_000,
  });

  const routesQuery = useQuery({
    queryKey: ["routes", "today"],
    queryFn: async () => {
      const today = new Date().toISOString().split("T")[0];
      const res = await apiGet<{ data: Route[] }>(
        `/routes?filter[planned_date]=${today}&sort=-inserted_at&per_page=10`
      );
      return (res as unknown as { data: Route[] }).data;
    },
    refetchInterval: 60_000,
  });

  const stats = statsQuery.data;
  const routes = routesQuery.data ?? [];

  return (
    <div className="p-6 space-y-6">
      <div>
        <h1 className="text-2xl font-bold text-gray-900">Fleet Dashboard</h1>
        <p className="text-sm text-gray-500 mt-1">
          Live overview — {new Date().toLocaleDateString("en-US", { weekday: "long", month: "long", day: "numeric" })}
        </p>
      </div>

      {/* KPI cards */}
      {statsQuery.isLoading ? (
        <div className="grid grid-cols-2 lg:grid-cols-3 xl:grid-cols-6 gap-4">
          {Array.from({ length: 6 }).map((_, i) => (
            <div key={i} className="bg-gray-100 rounded-xl h-28 animate-pulse" />
          ))}
        </div>
      ) : (
        <div className="grid grid-cols-2 lg:grid-cols-3 xl:grid-cols-6 gap-4">
          <StatCard label="Total Vehicles" value={stats?.activeVehicles ?? 0} />
          <StatCard label="On Route" value={stats?.vehiclesOnRoute ?? 0} trend="neutral" />
          <StatCard label="Routes Today" value={stats?.routesToday ?? 0} />
          <StatCard label="Completed" value={stats?.completedToday ?? 0} trend="up" />
          <StatCard
            label="On-Time Rate"
            value={stats ? `${(stats.onTimeRate * 100).toFixed(1)}` : "—"}
            unit="%"
            trend={stats && stats.onTimeRate >= 0.9 ? "up" : "down"}
          />
          <StatCard label="Pending Opt." value={stats?.pendingOptimization ?? 0} />
        </div>
      )}

      {/* Today's routes table */}
      <div className="bg-white rounded-xl border border-gray-200 shadow-sm">
        <div className="px-6 py-4 border-b border-gray-100 flex items-center justify-between">
          <h2 className="text-lg font-semibold text-gray-900">Today's Routes</h2>
          <a href="/routes" className="text-sm text-blue-600 hover:underline">
            View all
          </a>
        </div>

        {routesQuery.isLoading ? (
          <div className="p-6 text-gray-400 text-sm">Loading routes...</div>
        ) : routes.length === 0 ? (
          <div className="p-6 text-gray-400 text-sm">No routes scheduled for today.</div>
        ) : (
          <div className="overflow-x-auto">
            <table className="w-full text-sm">
              <thead>
                <tr className="text-left text-xs font-medium text-gray-500 uppercase tracking-wide border-b border-gray-100">
                  <th className="py-3 px-4">Name</th>
                  <th className="py-3 px-4">Date</th>
                  <th className="py-3 px-4">Stops</th>
                  <th className="py-3 px-4">Distance</th>
                  <th className="py-3 px-4">Status</th>
                  <th className="py-3 px-4">Updated</th>
                </tr>
              </thead>
              <tbody>
                {routes.map((route) => (
                  <RouteRow key={route.id} route={route} />
                ))}
              </tbody>
            </table>
          </div>
        )}
      </div>
    </div>
  );
}
