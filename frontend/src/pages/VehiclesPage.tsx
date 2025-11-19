import { useState } from "react";
import { useQuery, useMutation, useQueryClient } from "@tanstack/react-query";
import { listVehicles, retireVehicle } from "@/api/vehicles";
import type { Vehicle, VehicleStatus } from "@/types";
import StatusBadge from "@/components/StatusBadge";
import { formatDistanceToNow, parseISO } from "date-fns";

type FilterStatus = VehicleStatus | "all";

const STATUS_TABS: { label: string; value: FilterStatus }[] = [
  { label: "All", value: "all" },
  { label: "Available", value: "available" },
  { label: "In Transit", value: "in_transit" },
  { label: "Dispatched", value: "dispatched" },
  { label: "Maintenance", value: "maintenance" },
];

function VehicleCard({
  vehicle,
  onRetire,
}: {
  vehicle: Vehicle;
  onRetire: (id: string) => void;
}) {
  return (
    <div className="bg-white border border-gray-200 rounded-xl p-5 shadow-sm hover:shadow-md transition-shadow">
      <div className="flex items-start justify-between mb-3">
        <div>
          <h3 className="font-semibold text-gray-900 text-base">
            {vehicle.plateNumber ?? "No plate"}
          </h3>
          <p className="text-sm text-gray-500">
            {[vehicle.year, vehicle.make, vehicle.model].filter(Boolean).join(" ") ||
              vehicle.vehicleType.replace("_", " ")}
          </p>
        </div>
        <StatusBadge status={vehicle.status} />
      </div>

      <div className="grid grid-cols-2 gap-2 text-sm text-gray-600 mb-4">
        <div>
          <span className="text-gray-400 text-xs uppercase tracking-wide">Type</span>
          <p className="font-medium capitalize">{vehicle.vehicleType.replace("_", " ")}</p>
        </div>
        <div>
          <span className="text-gray-400 text-xs uppercase tracking-wide">Capacity</span>
          <p className="font-medium">{vehicle.capacityKg.toLocaleString()} kg</p>
        </div>
        <div>
          <span className="text-gray-400 text-xs uppercase tracking-wide">Fuel</span>
          <p className="font-medium capitalize">{vehicle.fuelType}</p>
        </div>
        <div>
          <span className="text-gray-400 text-xs uppercase tracking-wide">Last seen</span>
          <p className="font-medium">
            {vehicle.lastGpsAt
              ? formatDistanceToNow(parseISO(vehicle.lastGpsAt), { addSuffix: true })
              : "Never"}
          </p>
        </div>
      </div>

      {vehicle.currentDriver && (
        <div className="bg-blue-50 rounded-lg p-2.5 mb-3 text-sm">
          <span className="text-blue-600 font-medium">Driver: </span>
          <span className="text-blue-800">
            {vehicle.currentDriver.firstName} {vehicle.currentDriver.lastName}
          </span>
        </div>
      )}

      <div className="flex gap-2 pt-2 border-t border-gray-100">
        <a
          href={`/map?vehicle=${vehicle.id}`}
          className="flex-1 text-center text-sm text-blue-600 hover:text-blue-800 font-medium py-1.5 rounded-lg hover:bg-blue-50 transition-colors"
        >
          Track
        </a>
        {vehicle.status === "available" && (
          <button
            onClick={() => onRetire(vehicle.id)}
            className="text-sm text-red-500 hover:text-red-700 font-medium py-1.5 px-3 rounded-lg hover:bg-red-50 transition-colors"
          >
            Retire
          </button>
        )}
      </div>
    </div>
  );
}

export default function VehiclesPage() {
  const [statusFilter, setStatusFilter] = useState<FilterStatus>("all");
  const [page, setPage] = useState(1);
  const queryClient = useQueryClient();

  const vehiclesQuery = useQuery({
    queryKey: ["vehicles", statusFilter, page],
    queryFn: () =>
      listVehicles({
        status: statusFilter === "all" ? undefined : statusFilter,
        page,
        perPage: 24,
      }),
  });

  const retireMutation = useMutation({
    mutationFn: retireVehicle,
    onSuccess: () => {
      queryClient.invalidateQueries({ queryKey: ["vehicles"] });
    },
  });

  const vehicles = vehiclesQuery.data?.data ?? [];
  const meta = vehiclesQuery.data?.meta;

  return (
    <div className="p-6">
      <div className="flex items-center justify-between mb-6">
        <div>
          <h1 className="text-2xl font-bold text-gray-900">Vehicles</h1>
          {meta && (
            <p className="text-sm text-gray-500 mt-0.5">
              {meta.totalCount} vehicles in fleet
            </p>
          )}
        </div>
        <button className="bg-blue-600 text-white text-sm font-medium px-4 py-2 rounded-lg hover:bg-blue-700 transition-colors">
          + Add Vehicle
        </button>
      </div>

      {/* Status filter tabs */}
      <div className="flex gap-1 mb-6 bg-gray-100 p-1 rounded-lg w-fit">
        {STATUS_TABS.map((tab) => (
          <button
            key={tab.value}
            onClick={() => {
              setStatusFilter(tab.value);
              setPage(1);
            }}
            className={
              statusFilter === tab.value
                ? "px-4 py-1.5 text-sm font-medium rounded-md bg-white text-gray-900 shadow-sm"
                : "px-4 py-1.5 text-sm font-medium rounded-md text-gray-600 hover:text-gray-900 transition-colors"
            }
          >
            {tab.label}
          </button>
        ))}
      </div>

      {/* Vehicle grid */}
      {vehiclesQuery.isLoading ? (
        <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 xl:grid-cols-4 gap-4">
          {Array.from({ length: 8 }).map((_, i) => (
            <div key={i} className="bg-gray-100 rounded-xl h-56 animate-pulse" />
          ))}
        </div>
      ) : vehicles.length === 0 ? (
        <div className="text-center py-16 text-gray-400">
          <p className="text-lg">No vehicles found</p>
          <p className="text-sm mt-1">
            {statusFilter === "all"
              ? "Add your first vehicle to get started"
              : `No vehicles with status "${statusFilter}"`}
          </p>
        </div>
      ) : (
        <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 xl:grid-cols-4 gap-4">
          {vehicles.map((vehicle) => (
            <VehicleCard
              key={vehicle.id}
              vehicle={vehicle}
              onRetire={(id) => {
                if (confirm("Retire this vehicle? This action cannot be undone.")) {
                  retireMutation.mutate(id);
                }
              }}
            />
          ))}
        </div>
      )}

      {/* Pagination */}
      {meta && meta.totalPages > 1 && (
        <div className="flex items-center justify-center gap-2 mt-8">
          <button
            disabled={page === 1}
            onClick={() => setPage((p) => p - 1)}
            className="px-4 py-2 text-sm font-medium text-gray-700 bg-white border border-gray-300 rounded-lg hover:bg-gray-50 disabled:opacity-40 disabled:cursor-not-allowed transition-colors"
          >
            Previous
          </button>
          <span className="text-sm text-gray-600">
            Page {meta.page} of {meta.totalPages}
          </span>
          <button
            disabled={page === meta.totalPages}
            onClick={() => setPage((p) => p + 1)}
            className="px-4 py-2 text-sm font-medium text-gray-700 bg-white border border-gray-300 rounded-lg hover:bg-gray-50 disabled:opacity-40 disabled:cursor-not-allowed transition-colors"
          >
            Next
          </button>
        </div>
      )}
    </div>
  );
}
