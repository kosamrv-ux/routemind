defmodule Routemind.Optimization.OptimizerCircuitBreaker do
  @moduledoc """
  Circuit breaker for the Python optimizer service.

  Prevents cascading failures when the optimizer is slow or unavailable.
  Uses a simple GenServer-based state machine with three states:

    :closed   — normal operation, requests pass through
    :open     — optimizer is failing, requests rejected immediately
    :half_open — trial mode, one request allowed through to test recovery

  Thresholds:
    - Opens after 5 consecutive failures
    - Half-open probe after 30 seconds
    - Closes after 2 consecutive successes in half-open

  When open, OptimizeRouteWorker receives {:error, :circuit_open} and the
  Oban retry mechanism backs off naturally. The circuit state is in-process
  (per ECS task) — across multiple tasks, each has an independent circuit.
  This is acceptable: in a 3-task deployment, at worst one task's circuit
  is half-open while others are open.
  """

  use GenServer
  require Logger

  @failure_threshold 5
  @recovery_timeout_ms 30_000
  @success_threshold 2

  # State: %{state: :closed | :open | :half_open, failures: int, successes: int, opened_at: ts | nil}

  def start_link(_opts) do
    GenServer.start_link(__MODULE__, %{
      state: :closed,
      failures: 0,
      successes: 0,
      opened_at: nil
    }, name: __MODULE__)
  end

  @doc "Execute a function through the circuit breaker."
  def call(fun) do
    case GenServer.call(__MODULE__, :request) do
      :allow ->
        try do
          result = fun.()
          GenServer.cast(__MODULE__, :success)
          result
        rescue
          e ->
            GenServer.cast(__MODULE__, :failure)
            {:error, e}
        catch
          :exit, reason ->
            GenServer.cast(__MODULE__, :failure)
            {:error, {:exit, reason}}
        end

      :reject ->
        :telemetry.execute([:routemind, :circuit_breaker, :rejected], %{count: 1}, %{service: :optimizer})
        {:error, :circuit_open}
    end
  end

  @doc "Current circuit breaker status for health endpoint."
  def status do
    GenServer.call(__MODULE__, :status)
  end

  # ── GenServer callbacks ───────────────────────────────────────────────────

  @impl GenServer
  def init(state), do: {:ok, state}

  @impl GenServer
  def handle_call(:request, _from, %{state: :closed} = state) do
    {:reply, :allow, state}
  end

  def handle_call(:request, _from, %{state: :open, opened_at: opened_at} = state) do
    elapsed = System.monotonic_time(:millisecond) - opened_at

    if elapsed >= @recovery_timeout_ms do
      Logger.info("Circuit breaker: transitioning to half-open (optimizer recovery probe)")
      new_state = %{state | state: :half_open, successes: 0}
      {:reply, :allow, new_state}
    else
      {:reply, :reject, state}
    end
  end

  def handle_call(:request, _from, %{state: :half_open} = state) do
    # Only allow one request through in half-open
    {:reply, :allow, state}
  end

  def handle_call(:status, _from, state) do
    {:reply, state.state, state}
  end

  @impl GenServer
  def handle_cast(:success, %{state: :half_open, successes: s} = state) do
    new_s = s + 1
    if new_s >= @success_threshold do
      Logger.info("Circuit breaker: CLOSED (optimizer recovered)")
      :telemetry.execute([:routemind, :circuit_breaker, :closed], %{}, %{service: :optimizer})
      {:noreply, %{state | state: :closed, failures: 0, successes: 0, opened_at: nil}}
    else
      {:noreply, %{state | successes: new_s}}
    end
  end

  def handle_cast(:success, state) do
    {:noreply, %{state | failures: 0}}
  end

  def handle_cast(:failure, %{state: :half_open} = state) do
    Logger.warning("Circuit breaker: back to OPEN (half-open probe failed)")
    {:noreply, %{state | state: :open, opened_at: System.monotonic_time(:millisecond)}}
  end

  def handle_cast(:failure, %{state: :closed, failures: f} = state) do
    new_f = f + 1
    if new_f >= @failure_threshold do
      Logger.error("Circuit breaker: OPEN (optimizer failure threshold reached)",
        failures: new_f
      )
      :telemetry.execute([:routemind, :circuit_breaker, :opened], %{}, %{service: :optimizer})
      {:noreply, %{state | state: :open, failures: new_f, opened_at: System.monotonic_time(:millisecond)}}
    else
      {:noreply, %{state | failures: new_f}}
    end
  end

  def handle_cast(:failure, state), do: {:noreply, state}
end
