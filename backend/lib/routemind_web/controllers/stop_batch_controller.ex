defmodule RoutemindWeb.StopBatchController do
  @moduledoc """
  Batch stop status update endpoint for the driver mobile app.

  Mobile drivers submit stop updates in batches to handle:
    - Intermittent connectivity (queued locally, sent when online)
    - Multiple consecutive deliveries made while offline
    - Single-request submission at end of day

  POST /api/v1/stops/batch
  Body: { "updates": [ {stop_id, status, completed_at, lat, lng, notes}, ... ] }

  Returns a summary of applied vs. rejected updates with error details.
  Each update is applied independently; partial success is allowed.
  """

  use RoutemindWeb, :controller
  action_fallback RoutemindWeb.FallbackController

  import Ecto.Query
  alias Routemind.Repo
  alias Routemind.Stop
  alias Routemind.Stops.ProofOfDelivery

  @valid_statuses ~w(arrived completed skipped)
  @max_batch_size 100

  def batch_update(conn, %{"updates" => updates}) when is_list(updates) do
    if length(updates) > @max_batch_size do
      conn
      |> put_status(:unprocessable_entity)
      |> json(%{
        errors: [%{code: "BATCH_TOO_LARGE", message: "Maximum #{@max_batch_size} updates per request"}]
      })
    else
      driver = conn.assigns.current_user
      results = Enum.map(updates, &apply_update(&1, driver))

      applied = Enum.count(results, &match?({:ok, _}, &1))
      rejected = Enum.count(results, &match?({:error, _}, &1))

      response_items =
        Enum.zip(updates, results)
        |> Enum.map(fn {update, result} ->
          case result do
            {:ok, stop} ->
              %{stop_id: update["stop_id"], status: :applied, new_status: stop.status}

            {:error, reason} ->
              %{stop_id: update["stop_id"], status: :rejected, reason: reason}
          end
        end)

      conn
      |> put_status(:ok)
      |> json(%{
        data: %{
          applied: applied,
          rejected: rejected,
          results: response_items
        }
      })
    end
  end

  def batch_update(conn, _params) do
    conn
    |> put_status(:unprocessable_entity)
    |> json(%{errors: [%{code: "INVALID_PARAMS", message: "Expected {\"updates\": [...]}"}]})
  end

  # ── Private helpers ───────────────────────────────────────────────────────

  defp apply_update(update, driver) do
    with {:ok, stop_id} <- validate_uuid(update["stop_id"]),
         {:ok, status} <- validate_status(update["status"]),
         {:ok, stop} <- fetch_stop_for_driver(stop_id, driver),
         {:ok, completed_at} <- parse_timestamp(update["completed_at"]) do
      Repo.transaction(fn ->
        changeset =
          stop
          |> Ecto.Changeset.change(
            status: String.to_existing_atom(status),
            completed_at: completed_at,
            notes: update["notes"]
          )

        case Repo.update(changeset) do
          {:ok, updated_stop} ->
            # Create POD if location data provided
            if update["lat"] && update["lng"] && status == "completed" do
              ProofOfDelivery.changeset(%ProofOfDelivery{}, %{
                stop_id: stop_id,
                driver_id: driver.driver_id,
                notes: update["notes"],
                geo_location: %Geo.Point{
                  coordinates: {update["lng"], update["lat"]},
                  srid: 4326
                }
              })
              |> Repo.insert(on_conflict: :nothing)
            end

            updated_stop

          {:error, cs} ->
            Repo.rollback({:changeset, cs})
        end
      end)
    end
  end

  defp validate_uuid(nil), do: {:error, "stop_id is required"}
  defp validate_uuid(id) when is_binary(id) do
    case Ecto.UUID.cast(id) do
      {:ok, uuid} -> {:ok, uuid}
      :error -> {:error, "invalid stop_id UUID"}
    end
  end

  defp validate_status(nil), do: {:error, "status is required"}
  defp validate_status(s) when s in @valid_statuses, do: {:ok, s}
  defp validate_status(s), do: {:error, "invalid status: #{s}. Allowed: #{Enum.join(@valid_statuses, ", ")}"}

  defp fetch_stop_for_driver(stop_id, driver) do
    # Fix (2026-06-05): the original query joined on route.driver_id only and
    # did not scope by org_id.  A driver could theoretically update stops from
    # another organization's route if they guessed the UUID.  Added org_id
    # constraint from the driver's own org to enforce tenant boundary.
    org_id = Map.get(driver, :org_id)

    base_query =
      from s in Stop,
        join: r in Routemind.Route, on: s.route_id == r.id,
        where:
          s.id == ^stop_id and
            r.driver_id == ^driver.driver_id and
            r.status in [:dispatched, :in_progress]

    # Apply org scope if available (all new users have org_id; legacy users may not)
    query =
      if org_id do
        where(base_query, [s, r], r.org_id == ^org_id)
      else
        base_query
      end

    stop = Repo.one(query)
    if stop, do: {:ok, stop}, else: {:error, "stop not found or not assigned to this driver"}
  end

  defp parse_timestamp(nil), do: {:ok, DateTime.utc_now() |> DateTime.truncate(:second)}
  defp parse_timestamp(ts) when is_binary(ts) do
    case DateTime.from_iso8601(ts) do
      {:ok, dt, _} -> {:ok, DateTime.truncate(dt, :second)}
      {:error, _} -> {:error, "invalid completed_at timestamp"}
    end
  end
end
