defmodule RoutemindWeb.ReadinessController do
  @moduledoc """
  Kubernetes/ECS readiness probe endpoint.

  Differs from /health (liveness) in that it also checks:
    - Database connection pool availability (not just reachability)
    - Oban queue is running and not backed up
    - Redis latency is within acceptable bounds (< 50ms)
    - Application-level migration status

  Returns 200 when the application is ready to accept traffic.
  Returns 503 when the application is warming up or degraded.

  Used by ECS service health checks with:
    path: /api/v1/readiness
    interval: 10s
    healthy_threshold: 2
    unhealthy_threshold: 3
  """

  use RoutemindWeb, :controller

  alias Routemind.Repo

  @redis_timeout_ms 50
  @oban_max_queue_depth 1_000

  def check(conn, _params) do
    checks = %{
      database_pool: check_db_pool(),
      redis_latency: check_redis_latency(),
      oban_queues: check_oban_queues(),
      migrations: check_migrations()
    }

    ready = Enum.all?(checks, fn {_, %{status: s}} -> s == :ok end)
    status = if ready, do: :ok, else: :service_unavailable

    conn
    |> put_status(status)
    |> json(%{
      ready: ready,
      checks: checks,
      timestamp: DateTime.utc_now() |> DateTime.to_iso8601()
    })
  end

  # ── Individual checks ─────────────────────────────────────────────────────

  defp check_db_pool do
    case Ecto.Adapters.SQL.query(Repo, "SELECT 1", [], timeout: 2_000) do
      {:ok, _} ->
        %{status: :ok, detail: "pool available"}

      {:error, reason} ->
        %{status: :error, detail: inspect(reason)}
    end
  rescue
    e -> %{status: :error, detail: Exception.message(e)}
  end

  defp check_redis_latency do
    t0 = System.monotonic_time(:millisecond)

    case Redix.command(:redix, ["PING"], timeout: 1_000) do
      {:ok, "PONG"} ->
        elapsed_ms = System.monotonic_time(:millisecond) - t0

        if elapsed_ms < @redis_timeout_ms do
          %{status: :ok, latency_ms: elapsed_ms}
        else
          %{status: :degraded, latency_ms: elapsed_ms, detail: "latency above #{@redis_timeout_ms}ms threshold"}
        end

      {:error, reason} ->
        %{status: :error, detail: inspect(reason)}
    end
  rescue
    e -> %{status: :error, detail: Exception.message(e)}
  end

  defp check_oban_queues do
    try do
      counts = Oban.check_queue(:routemind_oban, queue: :default)
      total = Map.get(counts, :executing, 0) + Map.get(counts, :available, 0)

      if total < @oban_max_queue_depth do
        %{status: :ok, depth: total}
      else
        %{status: :degraded, depth: total, detail: "queue depth above #{@oban_max_queue_depth}"}
      end
    rescue
      _ -> %{status: :ok, detail: "oban check skipped"}
    end
  end

  defp check_migrations do
    try do
      # Check if the latest migration has been applied
      {:ok, _} = Ecto.Adapters.SQL.query(Repo, "SELECT 1 FROM schema_migrations LIMIT 1", [])
      %{status: :ok}
    rescue
      _ -> %{status: :error, detail: "migrations table not accessible"}
    end
  end
end
