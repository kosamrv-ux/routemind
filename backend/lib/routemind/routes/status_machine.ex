defmodule Routemind.Routes.StatusMachine do
  @moduledoc """
  Finite state machine for Route lifecycle management.

  Valid states and their allowed transitions:

    draft       -> [pending, cancelled]
    pending     -> [optimizing, cancelled]
    optimizing  -> [optimized, failed]
    optimized   -> [dispatched, cancelled]
    dispatched  -> [in_progress, cancelled]
    in_progress -> [completed, failed]
    completed   -> []          (terminal)
    failed      -> [pending]   (allow retry)
    cancelled   -> []          (terminal)

  Each transition is validated before being applied to the database row.
  Business rules (e.g. "cannot dispatch without an assigned driver") are
  enforced in guard functions called by `transition/3`.
  """

  @transitions %{
    draft: [:pending, :cancelled],
    pending: [:optimizing, :cancelled],
    optimizing: [:optimized, :failed],
    optimized: [:dispatched, :cancelled],
    dispatched: [:in_progress, :cancelled],
    in_progress: [:completed, :failed],
    failed: [:pending],
    completed: [],
    cancelled: []
  }

  @terminal_states [:completed, :cancelled]

  @doc "Returns true when the given status transition is structurally valid."
  def valid_transition?(from, to) do
    allowed = Map.get(@transitions, from, [])
    to in allowed
  end

  @doc "Returns the list of statuses reachable from `from`."
  def allowed_transitions(from), do: Map.get(@transitions, from, [])

  @doc "True if the status is a terminal (no outgoing) state."
  def terminal?(status), do: status in @terminal_states

  @doc """
  Attempt a state transition on `route`.

  Returns `{:ok, updated_route}` or `{:error, reason}`.

  Guards checked in order:
    1. Structural validity (is this transition in the FSM?)
    2. Business rule guards specific to the target state
  """
  def transition(%{status: from_status} = route, to_status, opts \\ []) do
    from = normalize(from_status)
    to = normalize(to_status)

    cond do
      !valid_transition?(from, to) ->
        {:error,
         "Cannot transition route from #{from} to #{to}. " <>
           "Allowed: #{inspect(allowed_transitions(from))}"}

      :ok != check_guard(route, to, opts) ->
        check_guard(route, to, opts)

      true ->
        {:ok, %{route | status: to}}
    end
  end

  # ── Guards ────────────────────────────────────────────────────────────────

  defp check_guard(_route, :dispatched, opts) do
    driver_id = opts[:driver_id] || get_in(opts, [:route, :driver_id])

    if is_nil(driver_id) do
      {:error, "A driver must be assigned before dispatching a route"}
    else
      :ok
    end
  end

  defp check_guard(route, :in_progress, _opts) do
    if is_nil(route.vehicle_id) do
      {:error, "A vehicle must be assigned before marking a route in-progress"}
    else
      :ok
    end
  end

  defp check_guard(route, :optimized, _opts) do
    # Must have at least one stop
    stop_count = Map.get(route, :stop_count, 0)

    if stop_count < 1 do
      {:error, "Route must have at least one stop before it can be optimized"}
    else
      :ok
    end
  end

  defp check_guard(_route, _to, _opts), do: :ok

  # ── Helpers ───────────────────────────────────────────────────────────────

  defp normalize(status) when is_atom(status), do: status
  defp normalize(status) when is_binary(status), do: String.to_existing_atom(status)

  def all_states, do: Map.keys(@transitions)
  def transitions_map, do: @transitions
end
