defmodule RoutemindWeb.HealthController do
  @moduledoc "Health check endpoint for load balancer and container orchestration."

  use RoutemindWeb, :controller

  alias Routemind.Repo

  def check(conn, _params) do
    checks = %{
      database: check_database(),
      redis: check_redis()
    }

    overall_status = if Enum.all?(checks, fn {_, v} -> v == :ok end), do: :ok, else: :degraded

    http_status = if overall_status == :ok, do: :ok, else: :service_unavailable

    conn
    |> put_status(http_status)
    |> json(%{
      status: overall_status,
      version: Application.spec(:routemind, :vsn) |> to_string(),
      checks: Map.new(checks, fn {k, v} -> {k, Atom.to_string(v)} end)
    })
  end

  defp check_database do
    case Repo.query("SELECT 1", [], timeout: 3_000) do
      {:ok, _} -> :ok
      {:error, _} -> :error
    end
  end

  defp check_redis do
    case Redix.command(:redix, ["PING"]) do
      {:ok, "PONG"} -> :ok
      _ -> :error
    end
  end
end
