defmodule Routemind.Drivers.HosTracker do
  @moduledoc """
  Hours-of-Service (HOS) compliance tracking for commercial vehicle drivers.

  Implements a simplified FMCSA Property-Carrying Driver rules subset:

    - 11-Hour Driving Limit:  max 11 hours driving after 10 consecutive hours off
    - 14-Hour Window:         no driving beyond the 14th consecutive hour after on-duty
    - 30-Minute Break:        driving must stop for 30+ min after 8 hours driving
    - 60/70-Hour Limit:       60 or 70 hours on-duty in 7 or 8 consecutive days

  These are enforced as soft warnings in Routemind (we surface violations
  to the dispatcher but do not block dispatch — compliance is the operator's
  legal responsibility).
  """

  import Ecto.Query
  alias Routemind.Repo
  alias Routemind.Driver

  @max_driving_hours 11
  @max_window_hours 14
  @break_required_after_hours 8
  @break_minimum_minutes 30
  @cycle_hours_7day 60
  @cycle_hours_8day 70

  defmodule HosStatus do
    @moduledoc "Struct representing the current HOS status of a driver."
    defstruct [
      :driver_id,
      :hours_driven_today,
      :hours_on_duty_today,
      :hours_in_cycle,
      :last_break_at,
      :shift_started_at,
      :violations,
      :computed_at
    ]
  end

  @doc "Compute the current HOS status for a driver."
  def status(driver_id) do
    driver = Repo.get!(Driver, driver_id)
    shifts = recent_shifts(driver_id, days: 8)
    current_shift = Enum.find(shifts, &is_nil(&1.ended_at))
    today_shifts = Enum.filter(shifts, &same_day?(&1.started_at))

    hours_driven = sum_driving_hours(today_shifts)
    hours_on_duty = sum_on_duty_hours(today_shifts)
    hours_cycle = sum_cycle_hours(shifts)

    violations = check_violations(hours_driven, hours_on_duty, hours_cycle, current_shift)

    %HosStatus{
      driver_id: driver_id,
      hours_driven_today: Float.round(hours_driven, 2),
      hours_on_duty_today: Float.round(hours_on_duty, 2),
      hours_in_cycle: Float.round(hours_cycle, 2),
      last_break_at: last_break_timestamp(today_shifts),
      shift_started_at: current_shift && current_shift.started_at,
      violations: violations,
      computed_at: DateTime.utc_now()
    }
  end

  @doc "Check if a driver can legally start a new route right now."
  def can_start_route?(driver_id) do
    hos = status(driver_id)
    blocking = Enum.filter(hos.violations, &(&1.severity == :hard))

    if Enum.empty?(blocking) do
      {:ok, hos}
    else
      {:error, blocking}
    end
  end

  @doc "Return drivers approaching HOS limits within `threshold_hours`."
  def approaching_limit(fleet_id, threshold_hours \\ 2.0) do
    driver_ids =
      Repo.all(
        from d in Driver,
          where: d.fleet_id == ^fleet_id and d.status == :on_duty,
          select: d.id
      )

    driver_ids
    |> Enum.map(&status/1)
    |> Enum.filter(fn s ->
      remaining = @max_driving_hours - s.hours_driven_today
      remaining <= threshold_hours or not Enum.empty?(s.violations)
    end)
  end

  # ── Private helpers ───────────────────────────────────────────────────────

  defp recent_shifts(driver_id, days: n) do
    since = DateTime.add(DateTime.utc_now(), -n * 86_400, :second)

    Repo.all(
      from s in Routemind.DriverShift,
        where: s.driver_id == ^driver_id and s.started_at >= ^since,
        order_by: [desc: s.started_at]
    )
  end

  defp sum_driving_hours(shifts) do
    Enum.reduce(shifts, 0.0, fn s, acc ->
      acc + hours_between(s.started_at, s.ended_at || DateTime.utc_now())
    end)
  end

  defp sum_on_duty_hours(shifts), do: sum_driving_hours(shifts)

  defp sum_cycle_hours(shifts) do
    since_7days = DateTime.add(DateTime.utc_now(), -7 * 86_400, :second)
    cycle_shifts = Enum.filter(shifts, &DateTime.compare(&1.started_at, since_7days) != :lt)
    sum_driving_hours(cycle_shifts)
  end

  defp hours_between(start, finish) do
    DateTime.diff(finish, start, :second) / 3600.0
  end

  defp same_day?(dt) do
    Date.compare(DateTime.to_date(dt), Date.utc_today()) == :eq
  end

  defp last_break_timestamp(shifts) do
    shifts
    |> Enum.flat_map(fn s ->
      if s.break_started_at, do: [s.break_ended_at || s.break_started_at], else: []
    end)
    |> Enum.max_by(&DateTime.to_unix/1, fn -> nil end)
  end

  defp check_violations(hours_driven, hours_on_duty, hours_cycle, current_shift) do
    violations = []

    violations =
      if hours_driven >= @max_driving_hours do
        [%{code: "HOS_11_HOUR", message: "Driver has reached the 11-hour driving limit", severity: :hard} | violations]
      else
        violations
      end

    violations =
      if hours_on_duty >= @max_window_hours do
        [%{code: "HOS_14_HOUR_WINDOW", message: "Driver is beyond the 14-hour on-duty window", severity: :hard} | violations]
      else
        violations
      end

    violations =
      if hours_cycle >= @cycle_hours_7day do
        [%{code: "HOS_60_HOUR_CYCLE", message: "Driver has exceeded 60-hour / 7-day cycle", severity: :hard} | violations]
      else
        violations
      end

    violations =
      if hours_driven >= @break_required_after_hours do
        [%{code: "HOS_BREAK_REQUIRED", message: "30-minute break required after 8 hours of driving", severity: :soft} | violations]
      else
        violations
      end

    violations
  end
end
