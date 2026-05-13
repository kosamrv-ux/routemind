defmodule RoutemindWeb.Plugs.EncodingSanitizer do
  @moduledoc """
  Sanitizes string values in request params to valid UTF-8.

  Production issue (2026-05-09): a customer importing route data from a legacy
  Windows system sent CP1252-encoded address strings in JSON.  Phoenix/Jason
  returned 400 with a confusing `invalid byte sequence` error from the Erlang
  string module.  Address fields containing characters like em-dash (–), smart
  quotes (''), and accented letters (ñ, é) caused the entire import to fail.

  This plug intercepts params after parsing and replaces non-UTF-8 sequences
  with the Unicode replacement character (U+FFFD) rather than rejecting the
  request.  The offending bytes are logged for the audit trail.

  Only applied to routes and stops create/update endpoints — GPS coordinates
  and timestamps remain strictly validated.
  """

  import Plug.Conn
  require Logger

  def init(opts), do: opts

  def call(conn, _opts) do
    params = sanitize_params(conn.params)
    %{conn | params: params}
  end

  # ── Private ──────────────────────────────────────────────────────────────

  defp sanitize_params(params) when is_map(params) do
    Map.new(params, fn {k, v} -> {k, sanitize_value(v)} end)
  end

  defp sanitize_params(params) when is_list(params) do
    Enum.map(params, &sanitize_params/1)
  end

  defp sanitize_params(value), do: value

  defp sanitize_value(value) when is_binary(value) do
    case String.valid?(value) do
      true ->
        value

      false ->
        sanitized = force_utf8(value)
        Logger.warning("[EncodingSanitizer] replaced invalid UTF-8 bytes in string value. " <>
          "Original bytes: #{byte_size(value)}, sanitized: #{byte_size(sanitized)}")
        sanitized
    end
  end

  defp sanitize_value(value) when is_map(value), do: sanitize_params(value)
  defp sanitize_value(value) when is_list(value), do: Enum.map(value, &sanitize_value/1)
  defp sanitize_value(value), do: value

  @replacement "�"

  defp force_utf8(binary) do
    binary
    |> :unicode.characters_to_binary(:latin1, :utf8)
    |> case do
      {:ok, utf8} -> utf8
      # If latin1 conversion also fails, replace byte-by-byte
      _ -> byte_by_byte_replace(binary)
    end
  end

  defp byte_by_byte_replace(binary, acc \\ "")
  defp byte_by_byte_replace(<<>>, acc), do: acc
  defp byte_by_byte_replace(binary, acc) do
    case binary do
      <<chunk::utf8, rest::binary>> ->
        byte_by_byte_replace(rest, acc <> <<chunk::utf8>>)
      <<_bad_byte, rest::binary>> ->
        byte_by_byte_replace(rest, acc <> @replacement)
    end
  end
end
