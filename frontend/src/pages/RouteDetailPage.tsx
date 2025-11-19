import { useParams } from "react-router-dom";
import { useQuery } from "@tanstack/react-query";
import { apiGet } from "@/api/client";
import type { Route } from "@/types";
import StatusBadge from "@/components/StatusBadge";
import { format, parseISO, formatDuration, intervalToDuration } from "date-fns";

export default function RouteDetailPage() {
  const { routeId } = useParams<{ routeId: string }>();

  const routeQuery = useQuery({
    queryKey: ["route", routeId],
    queryFn: () => apiGet<Route>(`/routes/${routeId}`),
    enabled: !!routeId,
  });

  const segmentsQuery = useQuery({
    queryKey: ["route-segments", routeId],
    queryFn: () => apiGet<Route["segments"]>(`/routes/${routeId}/segments`),
    enabled: !!routeId,
  });

  const route = routeQuery.data;
  const segments = segmentsQuery.data ?? [];

  if (routeQuery.isLoading) {
    return (
      <div className="p-6">
        <div className="h-8 w-48 bg-gray-200 rounded animate-pulse mb-4" />
        <div className="h-4 w-64 bg-gray-100 rounded animate-pulse" />
      </div>
    );
  }

  if (!route) {
    return (
      <div className="p-6 text-center text-gray-400">
        <p>Route not found.</p>
      </div>
    );
  }

  const duration = route.totalDurationS
    ? formatDuration(intervalToDuration({ start: 0, end: route.totalDurationS * 1000 }), {
        format: ["hours", "minutes"],
      })
    : null;

  return (
    <div className="p-6 max-w-5xl mx-auto">
      {/* Header */}
      <div className="flex items-start justify-between mb-6">
        <div>
          <div className="flex items-center gap-3 mb-1">
            <h1 className="text-2xl font-bold text-gray-900">
              {route.name || `Route ${route.id.slice(0, 8)}`}
            </h1>
            <StatusBadge status={route.status} />
          </div>
          <p className="text-sm text-gray-500">
            Planned for {format(parseISO(route.plannedDate), "EEEE, MMMM d, yyyy")}
          </p>
        </div>

        <div className="flex gap-2">
          {route.status === "ready" && (
            <button className="bg-blue-600 text-white text-sm font-medium px-4 py-2 rounded-lg hover:bg-blue-700 transition-colors">
              Dispatch Route
            </button>
          )}
          {route.status === "draft" && (
            <button className="bg-purple-600 text-white text-sm font-medium px-4 py-2 rounded-lg hover:bg-purple-700 transition-colors">
              Optimize
            </button>
          )}
        </div>
      </div>

      {/* Stats */}
      <div className="grid grid-cols-2 md:grid-cols-4 gap-4 mb-8">
        <StatCard label="Total Stops" value={route.totalStops} />
        <StatCard
          label="Distance"
          value={route.totalDistanceM ? `${(route.totalDistanceM / 1000).toFixed(1)} km` : "—"}
        />
        <StatCard label="Duration" value={duration ?? "—"} />
        <StatCard
          label="Total Demand"
          value={route.totalDemandKg ? `${Number(route.totalDemandKg).toLocaleString()} kg` : "—"}
        />
      </div>

      {/* Segments */}
      <div className="bg-white rounded-xl border border-gray-200 shadow-sm">
        <div className="px-6 py-4 border-b border-gray-100">
          <h2 className="font-semibold text-gray-900">Route Segments</h2>
          <p className="text-sm text-gray-500 mt-0.5">
            {segments.length} segment{segments.length !== 1 ? "s" : ""}
          </p>
        </div>

        {segmentsQuery.isLoading ? (
          <div className="p-6 text-gray-400 text-sm">Loading segments...</div>
        ) : segments.length === 0 ? (
          <div className="p-6 text-gray-400 text-sm">
            No segments yet. Optimize the route to generate a plan.
          </div>
        ) : (
          <div className="divide-y divide-gray-100">
            {segments.map((seg) => (
              <div key={seg?.id} className="px-6 py-4 flex items-center gap-4">
                <div className="w-8 h-8 rounded-full bg-blue-100 text-blue-700 text-sm font-bold flex items-center justify-center flex-shrink-0">
                  {seg?.sequenceNumber}
                </div>
                <div className="flex-1 min-w-0">
                  <p className="font-medium text-gray-900 text-sm">
                    {seg?.fromStop?.name ?? "—"} → {seg?.toStop?.name ?? "—"}
                  </p>
                  <p className="text-xs text-gray-400 mt-0.5">
                    Planned arrival: {seg?.plannedArrival
                      ? format(parseISO(seg.plannedArrival), "HH:mm")
                      : "—"}
                  </p>
                </div>
                <div className="text-right text-sm text-gray-500">
                  <p>{seg?.distanceM ? `${(seg.distanceM / 1000).toFixed(1)} km` : "—"}</p>
                </div>
                <StatusBadge status={seg?.status ?? "pending"} />
              </div>
            ))}
          </div>
        )}
      </div>
    </div>
  );
}

function StatCard({ label, value }: { label: string; value: string | number }) {
  return (
    <div className="bg-gray-50 rounded-xl p-4 border border-gray-200">
      <p className="text-xs font-medium text-gray-400 uppercase tracking-wide mb-1">{label}</p>
      <p className="text-xl font-bold text-gray-900">{value}</p>
    </div>
  );
}
