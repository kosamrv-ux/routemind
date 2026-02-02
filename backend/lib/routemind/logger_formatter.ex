defmodule Routemind.LoggerFormatter do
  @moduledoc """
  Custom Logger formatter that emits structured JSON log lines.

  Each log entry includes:
    - timestamp   ISO8601 UTC
    - level       debug / info / warning / error
    - message     log message string
    - request_id  correlation ID from RequestId plug (when available)
    - fleet_id    current fleet context (when available)
    - module      calling module
    - line        source line number
    - node        Erlang node name

  Configuration in config/prod.exs:

      config :logger, :default_formatter,
        format: {Routemind.LoggerFormatter, :format},
        metadata: [:request_id, :fleet_id, :vehicle_id, :module, :line]

  Example output:
      {
        "ts": "2026-02-02T09:30:00.123Z",
        "level": "info",
        "msg": "GPS batch processed vehicles=4 events=32",
        "request_id": "req_4a8f3c1b2d9e",
        "fleet_id": "f47ac10b-58cc-4372-a567-0e02b2c3d479",
        "module": "Routemind.Gps",
        "line": 87,
        "node": "routemind@10.0.1.5"
      }
  """

  @doc "Format a log event as a JSON line with newline terminator."
  def format(level, message, timestamp, metadata) do
    entry = %{
      ts: format_timestamp(timestamp),
      level: to_string(level),
      msg: IO.chardata_to_string(message),
      request_id: Keyword.get(metadata, :request_id),
      fleet_id: Keyword.get(metadata, :fleet_id),
      vehicle_id: Keyword.get(metadata, :vehicle_id),
      module: format_module(Keyword.get(metadata, :module)),
      line: Keyword.get(metadata, :line),
      node: to_string(node())
    }
    |> reject_nils()

    Jason.encode!(entry) <> "\n"
  rescue
    _ ->
      # Fallback to plain text if JSON encoding fails
      "[#{level}] #{message}\n"
  end

  defp format_timestamp({date, {h, m, s, ms}}) do
    {{y, mo, d}, _} = {date, {h, m, s, ms}}
    :io_lib.format("~4..0B-~2..0B-~2..0BT~2..0B:~2..0B:~2..0B.~3..0BZ",
      [y, mo, d, h, m, s, ms])
    |> IO.chardata_to_string()
  end

  defp format_module(nil), do: nil
  defp format_module(mod) when is_atom(mod) do
    mod |> to_string() |> String.replace_prefix("Elixir.", "")
  end
  defp format_module(mod), do: to_string(mod)

  defp reject_nils(map) do
    Enum.reject(map, fn {_k, v} -> is_nil(v) end) |> Map.new()
  end
end
