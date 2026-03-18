defmodule Routemind.Workers.AuditLogWriter do
  @moduledoc """
  Oban worker that persists audit log entries to PostgreSQL.

  Uses an Oban worker rather than a synchronous Repo.insert! to avoid
  adding database latency to the request that triggered the audit event.

  Failures are retried up to 3 times. Discarded jobs are kept by the
  Pruner for 7 days for forensic investigation. The Logger output from
  AuditLogger.log/3 serves as the backup record if all DB writes fail.
  """

  use Oban.Worker, queue: :default, max_attempts: 3

  alias Routemind.Repo
  alias Routemind.Auth.AuditLog
  require Logger

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"audit_attrs" => attrs}}) do
    changeset = AuditLog.changeset(%AuditLog{}, atomize_keys(attrs))

    case Repo.insert(changeset) do
      {:ok, _} -> :ok
      {:error, changeset} ->
        Logger.error("AuditLogWriter: DB insert failed",
          errors: inspect(changeset.errors),
          event: attrs["event"]
        )
        {:error, "changeset invalid: #{inspect(changeset.errors)}"}
    end
  end

  defp atomize_keys(map) when is_map(map) do
    Map.new(map, fn {k, v} -> {String.to_existing_atom(k), v} end)
  rescue
    ArgumentError -> map
  end
end
