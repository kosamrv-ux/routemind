import { useState } from "react";
import { useQuery } from "@tanstack/react-query";
import { apiGet } from "@/api/client";
import type { Driver, PaginatedResponse } from "@/types";
import StatusBadge from "@/components/StatusBadge";
import { formatDistanceToNow, parseISO, format } from "date-fns";

export default function DriversPage() {
  const [page, setPage] = useState(1);
  const [search, setSearch] = useState("");

  const driversQuery = useQuery({
    queryKey: ["drivers", page, search],
    queryFn: async () => {
      const params = new URLSearchParams({
        page: String(page),
        per_page: "24",
      });
      if (search) params.set("q", search);
      const res = await apiGet<PaginatedResponse<Driver>>(`/drivers?${params}`);
      return res;
    },
    staleTime: 30_000,
  });

  const drivers = driversQuery.data?.data ?? [];
  const meta = driversQuery.data?.meta;

  return (
    <div className="p-6">
      <div className="flex items-center justify-between mb-6">
        <div>
          <h1 className="text-2xl font-bold text-gray-900">Drivers</h1>
          {meta && (
            <p className="text-sm text-gray-500 mt-0.5">{meta.totalCount} drivers registered</p>
          )}
        </div>
        <button className="bg-blue-600 text-white text-sm font-medium px-4 py-2 rounded-lg hover:bg-blue-700 transition-colors">
          + Add Driver
        </button>
      </div>

      {/* Search */}
      <div className="mb-6">
        <input
          type="search"
          placeholder="Search by name or employee ID..."
          value={search}
          onChange={(e) => {
            setSearch(e.target.value);
            setPage(1);
          }}
          className="w-full max-w-sm px-3.5 py-2 border border-gray-300 rounded-lg text-sm focus:outline-none focus:ring-2 focus:ring-blue-500"
        />
      </div>

      {driversQuery.isLoading ? (
        <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-4">
          {Array.from({ length: 6 }).map((_, i) => (
            <div key={i} className="bg-gray-100 rounded-xl h-40 animate-pulse" />
          ))}
        </div>
      ) : drivers.length === 0 ? (
        <div className="text-center py-16 text-gray-400">
          <p>No drivers found</p>
        </div>
      ) : (
        <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-4">
          {drivers.map((driver) => (
            <DriverCard key={driver.id} driver={driver} />
          ))}
        </div>
      )}

      {meta && meta.totalPages > 1 && (
        <div className="flex items-center justify-center gap-2 mt-8">
          <button
            disabled={page === 1}
            onClick={() => setPage((p) => p - 1)}
            className="px-4 py-2 text-sm font-medium text-gray-700 bg-white border border-gray-300 rounded-lg hover:bg-gray-50 disabled:opacity-40 disabled:cursor-not-allowed"
          >
            Previous
          </button>
          <span className="text-sm text-gray-600">
            Page {meta.page} of {meta.totalPages}
          </span>
          <button
            disabled={page === meta.totalPages}
            onClick={() => setPage((p) => p + 1)}
            className="px-4 py-2 text-sm font-medium text-gray-700 bg-white border border-gray-300 rounded-lg hover:bg-gray-50 disabled:opacity-40 disabled:cursor-not-allowed"
          >
            Next
          </button>
        </div>
      )}
    </div>
  );
}

function DriverCard({ driver }: { driver: Driver }) {
  const initials = `${driver.firstName[0]}${driver.lastName[0]}`.toUpperCase();
  const score = driver.performanceScore;

  return (
    <div className="bg-white border border-gray-200 rounded-xl p-5 shadow-sm hover:shadow-md transition-shadow">
      <div className="flex items-start gap-3 mb-4">
        <div className="w-10 h-10 rounded-full bg-blue-100 text-blue-700 font-bold flex items-center justify-center text-sm flex-shrink-0">
          {initials}
        </div>
        <div className="flex-1 min-w-0">
          <div className="flex items-center justify-between gap-2">
            <h3 className="font-semibold text-gray-900 text-sm truncate">
              {driver.firstName} {driver.lastName}
            </h3>
            <StatusBadge status={driver.status} />
          </div>
          {driver.employeeId && (
            <p className="text-xs text-gray-400 mt-0.5">ID: {driver.employeeId}</p>
          )}
        </div>
      </div>

      <div className="grid grid-cols-2 gap-2 text-xs text-gray-600 mb-3">
        <div>
          <span className="text-gray-400 uppercase tracking-wide text-xs">License</span>
          <p className="font-medium">{driver.licenseClass ?? "—"}</p>
        </div>
        <div>
          <span className="text-gray-400 uppercase tracking-wide text-xs">Shift Hours</span>
          <p className="font-medium">{driver.maxShiftHours}h max</p>
        </div>
        <div>
          <span className="text-gray-400 uppercase tracking-wide text-xs">Routes Done</span>
          <p className="font-medium">{driver.totalRoutesCompleted.toLocaleString()}</p>
        </div>
        <div>
          <span className="text-gray-400 uppercase tracking-wide text-xs">License Exp.</span>
          <p className="font-medium">
            {driver.licenseExpiry
              ? format(parseISO(driver.licenseExpiry), "MMM yyyy")
              : "—"}
          </p>
        </div>
      </div>

      {score !== null && (
        <div className="mt-3">
          <div className="flex items-center justify-between mb-1">
            <span className="text-xs text-gray-400">Performance</span>
            <span className="text-xs font-semibold text-gray-700">
              {Number(score).toFixed(1)}/100
            </span>
          </div>
          <div className="h-1.5 bg-gray-100 rounded-full overflow-hidden">
            <div
              className={`h-full rounded-full transition-all ${
                Number(score) >= 80
                  ? "bg-green-500"
                  : Number(score) >= 60
                  ? "bg-yellow-400"
                  : "bg-red-400"
              }`}
              style={{ width: `${Math.min(Number(score), 100)}%` }}
            />
          </div>
        </div>
      )}
    </div>
  );
}
