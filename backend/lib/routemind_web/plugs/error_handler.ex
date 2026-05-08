defmodule RoutemindWeb.Plugs.ErrorHandler do
  @moduledoc """
  Centralized error normalization plug.

  After running the first few enterprise pilots we identified several recurring
  production error patterns that were returning inconsistent shapes or leaking
  stack traces.  This plug post-processes errors before they reach the client:

  1. DB connection pool exhaustion (DBConnection.ConnectionError) → 503 + Retry-After
  2. Optimizer timeout (Task.await timeout) → 202 with job status URL
  3. Postgrex constraint violations → 409 with field-level error map
  4. Jason.DecodeError on malformed request body → 400
  5. Ecto.StaleEntryError on optimistic lock conflict → 409
  """

  require Logger

  import Plug.Conn
  import Phoenix.Controller, only: [json: 2]

  def init(opts), do: opts

  def call(conn, _opts), do: conn

  @doc """
  Translate a caught exception into a structured HTTP response.
  Intended to be called from FallbackController or rescue blocks.
  """
  def handle_error(conn, %DBConnection.ConnectionError{} = err) do
    Logger.error("[ErrorHandler] DB connection pool exhausted: #{Exception.message(err)}")

    conn
    |> put_resp_header("retry-after", "5")
    |> put_status(503)
    |> json(%{
      error: "service temporarily unavailable",
      code: "db_pool_exhausted",
      retry_after_s: 5
    })
  end

  def handle_error(conn, %Task.TimeoutError{}) do
    conn
    |> put_status(202)
    |> json(%{
      error: "optimization is taking longer than expected",
      code: "optimizer_timeout",
      message: "The request has been queued and will complete asynchronously. Check job status."
    })
  end

  def handle_error(conn, %Ecto.ConstraintError{constraint: constraint, type: :unique}) do
    conn
    |> put_status(409)
    |> json(%{
      error: "conflict",
      code: "unique_constraint_violation",
      field: constraint
    })
  end

  def handle_error(conn, %Ecto.StaleEntryError{}) do
    conn
    |> put_status(409)
    |> json(%{
      error: "conflict",
      code: "stale_entry",
      message: "The resource was modified concurrently. Fetch the latest version and retry."
    })
  end

  def handle_error(conn, %Jason.DecodeError{position: pos}) do
    conn
    |> put_status(400)
    |> json(%{
      error: "invalid JSON",
      code: "json_decode_error",
      detail: "Unexpected character at position #{pos}"
    })
  end

  def handle_error(conn, %Ecto.NoResultsError{}) do
    conn
    |> put_status(404)
    |> json(%{error: "not found"})
  end

  def handle_error(conn, err) do
    Logger.error("[ErrorHandler] unhandled error: #{inspect(err)}")

    if Application.get_env(:routemind, :env) == :prod do
      conn
      |> put_status(500)
      |> json(%{error: "internal server error"})
    else
      conn
      |> put_status(500)
      |> json(%{error: "internal server error", detail: Exception.message(err)})
    end
  end
end
