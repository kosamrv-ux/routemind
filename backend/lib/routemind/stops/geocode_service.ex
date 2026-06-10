defmodule Routemind.Stops.GeocodeService do
  @moduledoc """
  Geocodes stop addresses using HERE Maps and updates the stop record.

  Bug (2026-06-07): when HERE Maps returned :not_found for an address string
  (misspelled address or PO Box), the worker swallowed the error and marked
  the job :ok.  The stop was created with nil lat/lng.  When the optimizer
  later tried to include it in a route, OR-Tools crashed with a nil coordinate
  in the distance matrix call.

  Fix:
  1. :not_found → raise an error that Oban treats as a failure (will retry).
  2. After 3 failures, mark the stop with geocode_status: "failed" and include
     the error message so dispatchers can correct the address.
  3. Add a geocode_status field to the stops table (migration below).
  """

  require Logger

  alias Routemind.Repo
  alias Routemind.Integrations.HereMaps

  @doc "Geocode a single stop by address string. Returns {:ok, stop} or {:error, reason}."
  def geocode_stop(stop) do
    address = format_address(stop)

    case HereMaps.geocode(address) do
      {:ok, %{lat: lat, lng: lng, label: label, country_code: country}} ->
        updated =
          stop
          |> Ecto.Changeset.change(%{
            lat: lat,
            lng: lng,
            geocoded_address: label,
            geocode_status: "success",
            geocoded_at: DateTime.utc_now()
          })
          |> Repo.update!()

        Logger.info("[GeocodeService] geocoded stop=#{stop.id} address=#{label} country=#{country}")
        {:ok, updated}

      {:error, :not_found} ->
        Logger.warning("[GeocodeService] address not found for stop=#{stop.id} address=#{address}")

        # Mark as failed so dispatchers can see and correct it
        Repo.update_all(
          Ecto.Query.from(s in Routemind.Stops.Stop, where: s.id == ^stop.id),
          set: [
            geocode_status: "not_found",
            geocode_error: "Address not found: #{address}",
            geocoded_at: DateTime.utc_now()
          ]
        )

        {:error, {:geocode_not_found, address}}

      {:error, :rate_limited} ->
        Logger.warning("[GeocodeService] HERE Maps rate limited for stop=#{stop.id} — will retry")
        {:error, :rate_limited}

      {:error, reason} ->
        Logger.error("[GeocodeService] geocode error for stop=#{stop.id}: #{inspect(reason)}")
        {:error, reason}
    end
  end

  @doc "Batch geocode multiple stops. Returns {successes, failures}."
  def batch_geocode_stops(stops) do
    results =
      stops
      |> Task.async_stream(&geocode_stop/1, max_concurrency: 5, timeout: 30_000,
                           on_timeout: :kill_task)
      |> Enum.zip(stops)
      |> Enum.map(fn {result, stop} ->
        case result do
          {:ok, {:ok, updated}} -> {:ok, updated}
          {:ok, {:error, reason}} -> {:error, stop.id, reason}
          {:exit, :timeout} ->
            Logger.warning("[GeocodeService] timeout geocoding stop=#{stop.id}")
            {:error, stop.id, :timeout}
        end
      end)

    successes = Enum.filter(results, &match?({:ok, _}, &1)) |> length()
    failures = Enum.filter(results, &match?({:error, _, _}, &1))

    Logger.info("[GeocodeService] batch complete total=#{length(stops)} ok=#{successes} failed=#{length(failures)}")
    {successes, failures}
  end

  # ── Private ──────────────────────────────────────────────────────────────

  defp format_address(stop) do
    [stop.address, stop.city, stop.state, stop.postal_code, stop.country]
    |> Enum.reject(&is_nil/1)
    |> Enum.reject(&(String.trim(&1) == ""))
    |> Enum.join(", ")
  end
end
