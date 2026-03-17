defmodule Routemind.Auth.InputValidator do
  @moduledoc """
  Input validation and sanitization for Routemind API request parameters.

  Centralizes validation rules that span multiple contexts:
    - UUID format validation (route_id, fleet_id, vehicle_id, driver_id)
    - Geographic coordinate bounds checking
    - String length limits and character allowlists
    - Numeric range validation for pagination and distance fields

  Usage in controllers:
      with :ok <- InputValidator.validate_uuid(params["route_id"], "route_id"),
           :ok <- InputValidator.validate_coords(params["lat"], params["lon"]),
           ...
  """

  # UUID v4 regex — reject SQL injection attempts masquerading as IDs
  @uuid_regex ~r/\A[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\z/i

  # Conservative string limits for free-text fields
  @route_name_max 255
  @address_max 500
  @notes_max 2000

  # ── UUID validation ───────────────────────────────────────────────────────

  @doc "Validates that a value is a well-formed UUID v4."
  def validate_uuid(nil, field), do: {:error, validation_error(field, "is required")}
  def validate_uuid(value, field) when is_binary(value) do
    if Regex.match?(@uuid_regex, value) do
      :ok
    else
      {:error, validation_error(field, "must be a valid UUID")}
    end
  end
  def validate_uuid(_, field), do: {:error, validation_error(field, "must be a string")}

  @doc "Validates a list of UUIDs."
  def validate_uuid_list(list, field) when is_list(list) do
    if length(list) > 1000 do
      {:error, validation_error(field, "must contain at most 1000 items")}
    else
      Enum.reduce_while(list, :ok, fn item, _ ->
        case validate_uuid(item, field) do
          :ok -> {:cont, :ok}
          error -> {:halt, error}
        end
      end)
    end
  end
  def validate_uuid_list(_, field), do: {:error, validation_error(field, "must be an array")}

  # ── Geographic validation ─────────────────────────────────────────────────

  @doc "Validates that lat/lon are within valid geographic bounds."
  def validate_coords(lat, lon) do
    with :ok <- validate_latitude(lat),
         :ok <- validate_longitude(lon) do
      :ok
    end
  end

  def validate_latitude(lat) when is_float(lat) or is_integer(lat) do
    if lat >= -90.0 and lat <= 90.0 do
      :ok
    else
      {:error, validation_error("lat", "must be between -90 and 90")}
    end
  end
  def validate_latitude(_), do: {:error, validation_error("lat", "must be a number")}

  def validate_longitude(lon) when is_float(lon) or is_integer(lon) do
    if lon >= -180.0 and lon <= 180.0 do
      :ok
    else
      {:error, validation_error("lon", "must be between -180 and 180")}
    end
  end
  def validate_longitude(_), do: {:error, validation_error("lon", "must be a number")}

  # ── String validation ─────────────────────────────────────────────────────

  @doc "Validates a route or stop name (1–255 chars, no null bytes)."
  def validate_name(nil, field), do: {:error, validation_error(field, "is required")}
  def validate_name("", field), do: {:error, validation_error(field, "cannot be empty")}
  def validate_name(str, field) when is_binary(str) do
    cond do
      byte_size(str) > @route_name_max ->
        {:error, validation_error(field, "must be #{@route_name_max} characters or fewer")}
      String.contains?(str, "\0") ->
        {:error, validation_error(field, "contains invalid characters")}
      true ->
        :ok
    end
  end
  def validate_name(_, field), do: {:error, validation_error(field, "must be a string")}

  @doc "Validates an address string."
  def validate_address(addr, field) do
    cond do
      is_nil(addr) -> {:error, validation_error(field, "is required")}
      not is_binary(addr) -> {:error, validation_error(field, "must be a string")}
      byte_size(addr) > @address_max ->
        {:error, validation_error(field, "must be #{@address_max} characters or fewer")}
      String.contains?(addr, "\0") ->
        {:error, validation_error(field, "contains invalid characters")}
      true -> :ok
    end
  end

  @doc "Validates optional free-text notes."
  def validate_notes(nil), do: :ok
  def validate_notes(notes) when is_binary(notes) do
    if byte_size(notes) > @notes_max do
      {:error, validation_error("notes", "must be #{@notes_max} characters or fewer")}
    else
      :ok
    end
  end
  def validate_notes(_), do: {:error, validation_error("notes", "must be a string")}

  # ── Numeric range validation ───────────────────────────────────────────────

  @doc "Validates pagination parameters."
  def validate_pagination(page, per_page) do
    with :ok <- validate_positive_integer(page, "page"),
         :ok <- validate_per_page(per_page) do
      :ok
    end
  end

  defp validate_positive_integer(n, field) when is_integer(n) and n > 0, do: :ok
  defp validate_positive_integer(_, field), do: {:error, validation_error(field, "must be a positive integer")}

  defp validate_per_page(n) when is_integer(n) and n in 1..100, do: :ok
  defp validate_per_page(_), do: {:error, validation_error("per_page", "must be between 1 and 100")}

  @doc "Validates a date string in ISO 8601 format."
  def validate_date(nil, _field), do: {:ok, nil}
  def validate_date(str, field) when is_binary(str) do
    case Date.from_iso8601(str) do
      {:ok, date} -> {:ok, date}
      {:error, _} -> {:error, validation_error(field, "must be a valid ISO 8601 date (YYYY-MM-DD)")}
    end
  end
  def validate_date(_, field), do: {:error, validation_error(field, "must be a string")}

  # ── Error format ──────────────────────────────────────────────────────────

  defp validation_error(field, message) do
    %{field: field, message: message, code: "VALIDATION_ERROR"}
  end
end
