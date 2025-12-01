defmodule Routemind.Drivers do
  @moduledoc """
  Context module for driver management and shift tracking.

  Handles driver CRUD, shift lifecycle, and performance metric queries.
  """

  import Ecto.Query, warn: false
  alias Routemind.Repo
  alias Routemind.Drivers.{Driver, ShiftLog}

  def list_drivers(fleet_id, opts \\ []) do
    status = Keyword.get(opts, :status)
    page = Keyword.get(opts, :page, 1)
    per_page = Keyword.get(opts, :per_page, 25)

    Driver
    |> where([d], d.fleet_id == ^fleet_id)
    |> filter_by_status(status)
    |> order_by([d], asc: d.last_name, asc: d.first_name)
    |> offset(^((page - 1) * per_page))
    |> limit(^per_page)
    |> Repo.all()
  end

  def get_driver(fleet_id, driver_id) do
    case Repo.get_by(Driver, id: driver_id, fleet_id: fleet_id) do
      nil -> {:error, :not_found}
      driver -> {:ok, driver}
    end
  end

  def create_driver(fleet_id, attrs) do
    %Driver{}
    |> Driver.create_changeset(Map.put(attrs, "fleet_id", fleet_id))
    |> Repo.insert()
  end

  def update_driver(driver, attrs) do
    driver
    |> Driver.update_changeset(attrs)
    |> Repo.update()
  end

  @doc "Starts a driver's shift. Validates the driver is not already on shift."
  def start_shift(driver, vehicle_id) do
    if driver.status == "on_shift" do
      {:error, :already_on_shift}
    else
      Repo.transaction(fn ->
        {:ok, updated_driver} =
          driver
          |> Driver.update_changeset(%{status: "on_shift"})
          |> Repo.update()

        shift_log =
          %ShiftLog{}
          |> Ecto.Changeset.cast(%{
            driver_id: driver.id,
            vehicle_id: vehicle_id,
            shift_start: DateTime.utc_now()
          }, [:driver_id, :vehicle_id, :shift_start])
          |> Repo.insert!()

        {updated_driver, shift_log}
      end)
    end
  end

  @doc "Ends a driver's current shift and computes basic metrics."
  def end_shift(driver) do
    if driver.status != "on_shift" do
      {:error, :not_on_shift}
    else
      active_shift = get_active_shift(driver.id)

      Repo.transaction(fn ->
        {:ok, updated_driver} =
          driver
          |> Driver.update_changeset(%{status: "off_shift"})
          |> Repo.update()

        if active_shift do
          now = DateTime.utc_now()
          drive_minutes = DateTime.diff(now, active_shift.shift_start, :second) |> div(60)

          active_shift
          |> Ecto.Changeset.cast(%{
            shift_end: now,
            drive_minutes: drive_minutes
          }, [:shift_end, :drive_minutes])
          |> Repo.update!()
        end

        updated_driver
      end)
    end
  end

  @doc "Returns 30-day performance metrics for a driver."
  def get_performance_metrics(driver_id) do
    thirty_days_ago = DateTime.add(DateTime.utc_now(), -30 * 24 * 3600, :second)

    from(sl in ShiftLog,
      where: sl.driver_id == ^driver_id,
      where: sl.shift_start >= ^thirty_days_ago,
      where: not is_nil(sl.shift_end),
      select: %{
        shift_count: count(sl.id),
        total_stops: sum(sl.stops_completed),
        avg_on_time_rate: avg(sl.on_time_rate),
        total_drive_minutes: sum(sl.drive_minutes),
        total_distance_km: sum(sl.distance_km)
      }
    )
    |> Repo.one()
  end

  defp filter_by_status(query, nil), do: query
  defp filter_by_status(query, status) when is_binary(status) do
    where(query, [d], d.status == ^status)
  end

  defp get_active_shift(driver_id) do
    from(sl in ShiftLog,
      where: sl.driver_id == ^driver_id,
      where: is_nil(sl.shift_end),
      order_by: [desc: sl.shift_start],
      limit: 1
    )
    |> Repo.one()
  end
end

defmodule Routemind.Drivers.ShiftLog do
  @moduledoc "Ecto schema for the `shift_logs` table."

  use Ecto.Schema

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  schema "shift_logs" do
    field :shift_start, :utc_datetime_usec
    field :shift_end, :utc_datetime_usec
    field :break_minutes, :integer, default: 0
    field :drive_minutes, :integer
    field :distance_km, :decimal
    field :stops_completed, :integer, default: 0
    field :on_time_rate, :decimal
    field :notes, :string

    belongs_to :driver, Routemind.Drivers.Driver
    belongs_to :vehicle, Routemind.Vehicles.Vehicle
    belongs_to :route, Routemind.Routes.Route

    field :inserted_at, :utc_datetime_usec
  end
end
