defmodule RoutemindWeb.AuditLogController do
  @moduledoc """
  Enterprise audit log viewer.

  Exposes the audit_logs table to admin users with filtering, pagination,
  and CSV export.  All access to this endpoint is itself audit-logged.
  """

  use RoutemindWeb, :controller

  import Ecto.Query
  alias Routemind.Repo
  alias Routemind.Auth.AuditLog
  alias RoutemindWeb.Plugs.RequireRole

  action_fallback RoutemindWeb.FallbackController

  @default_page_size 50
  @max_page_size 500

  @doc "GET /api/v1/audit-logs — paginated audit log for current org"
  def index(conn, params) do
    with :ok <- RequireRole.check(conn, :admin) do
      org = conn.assigns.current_org
      {entries, meta} = list_audit_logs(org.id, params)

      json(conn, %{
        data: Enum.map(entries, &format_entry/1),
        meta: meta
      })
    end
  end

  @doc "GET /api/v1/audit-logs/export — CSV export (max 10 000 rows)"
  def export(conn, params) do
    with :ok <- RequireRole.check(conn, :admin) do
      org = conn.assigns.current_org
      {entries, _meta} = list_audit_logs(org.id, Map.put(params, "per_page", "10000"))

      csv =
        [csv_header() | Enum.map(entries, &to_csv_row/1)]
        |> Enum.join("\n")

      conn
      |> put_resp_content_type("text/csv")
      |> put_resp_header("content-disposition",
          "attachment; filename=\"audit-log-#{Date.utc_today()}.csv\"")
      |> send_resp(200, csv)
    end
  end

  # ── Private ──────────────────────────────────────────────────────────────

  defp list_audit_logs(org_id, params) do
    page = parse_int(params["page"], 1)
    per_page = min(parse_int(params["per_page"], @default_page_size), @max_page_size)
    offset = (page - 1) * per_page

    base =
      AuditLog
      |> where([a], a.org_id == ^org_id)
      |> maybe_filter_action(params["action"])
      |> maybe_filter_user(params["user_id"])
      |> maybe_filter_after(params["after"])
      |> maybe_filter_before(params["before"])
      |> order_by([a], desc: a.inserted_at)

    total = Repo.aggregate(base, :count, :id)

    entries =
      base
      |> limit(^per_page)
      |> offset(^offset)
      |> Repo.all()

    meta = %{
      page: page,
      per_page: per_page,
      total: total,
      total_pages: ceil(total / per_page)
    }

    {entries, meta}
  end

  defp maybe_filter_action(q, nil), do: q
  defp maybe_filter_action(q, ""), do: q
  defp maybe_filter_action(q, action), do: where(q, [a], a.action == ^action)

  defp maybe_filter_user(q, nil), do: q
  defp maybe_filter_user(q, ""), do: q
  defp maybe_filter_user(q, uid), do: where(q, [a], a.user_id == ^uid)

  defp maybe_filter_after(q, nil), do: q
  defp maybe_filter_after(q, ts) do
    case DateTime.from_iso8601(ts) do
      {:ok, dt, _} -> where(q, [a], a.inserted_at >= ^dt)
      _ -> q
    end
  end

  defp maybe_filter_before(q, nil), do: q
  defp maybe_filter_before(q, ts) do
    case DateTime.from_iso8601(ts) do
      {:ok, dt, _} -> where(q, [a], a.inserted_at <= ^dt)
      _ -> q
    end
  end

  defp format_entry(entry) do
    %{
      id: entry.id,
      action: entry.action,
      actor_id: entry.user_id,
      actor_email: entry.user_email,
      resource_type: entry.resource_type,
      resource_id: entry.resource_id,
      ip_address: entry.ip_address,
      metadata: entry.metadata,
      timestamp: DateTime.to_iso8601(entry.inserted_at)
    }
  end

  defp csv_header do
    "timestamp,action,actor_email,resource_type,resource_id,ip_address"
  end

  defp to_csv_row(entry) do
    [
      DateTime.to_iso8601(entry.inserted_at),
      entry.action,
      entry.user_email || "",
      entry.resource_type || "",
      entry.resource_id || "",
      entry.ip_address || ""
    ]
    |> Enum.map(&csv_escape/1)
    |> Enum.join(",")
  end

  defp csv_escape(val) do
    str = to_string(val)
    if String.contains?(str, [",", "\"", "\n"]) do
      "\"#{String.replace(str, "\"", "\"\"")}\""
    else
      str
    end
  end

  defp parse_int(nil, default), do: default
  defp parse_int(s, default) do
    case Integer.parse(s) do
      {n, ""} when n > 0 -> n
      _ -> default
    end
  end
end
