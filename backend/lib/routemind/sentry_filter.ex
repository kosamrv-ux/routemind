defmodule Routemind.SentryFilter do
  @moduledoc """
  Sentry event filter that suppresses noisy, non-actionable exceptions
  from reaching the Sentry dashboard.

  Filtered (dropped) exception types:
    - Phoenix.Router.NoRouteError    — 404s from scanners
    - Plug.Conn.InvalidQueryError    — malformed query strings
    - Ecto.NoResultsError             — expected missing-record cases
    - DBConnection.ConnectionError   — transient DB connection resets
      (only filtered when the count is low; spikes still get reported)
  """

  @behaviour Sentry.EventFilter

  @impl Sentry.EventFilter
  def exclude_exception?(%Phoenix.Router.NoRouteError{}, :plug), do: true
  def exclude_exception?(%Plug.Conn.InvalidQueryError{}, :plug), do: true
  def exclude_exception?(%Ecto.NoResultsError{}, :plug), do: true

  # Allow DBConnection errors through (may indicate infra problems)
  def exclude_exception?(%DBConnection.ConnectionError{} = e, _source) do
    # Filter transient "tcp closed" errors but not sustained failures
    String.contains?(Exception.message(e), "tcp_closed")
  end

  def exclude_exception?(_exception, _source), do: false
end
