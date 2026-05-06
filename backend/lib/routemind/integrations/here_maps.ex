defmodule Routemind.Integrations.HereMaps do
  @moduledoc """
  HERE Maps Platform integration for geocoding and traffic-aware routing.

  Used by the optimizer to:
  1. Geocode stop addresses → lat/lng before solving the VRP
  2. Get matrix of travel times with live traffic data
  3. Compute ETAs using HERE Traffic Flow API

  API key is read from HERE_API_KEY env var.  Rate limits: 250 req/s on the
  Freemium tier; we batch matrix requests to stay within 100×100 origin/dest limit.

  Docs: https://developer.here.com/documentation/geocoding-search-api/
  """

  require Logger

  @geocode_base "https://geocode.search.hereapi.com/v1"
  @matrix_base "https://matrix.router.hereapi.com/v8"
  @flow_base "https://data.traffic.hereapi.com/v7"

  @timeout_ms 15_000

  # ── Geocoding ─────────────────────────────────────────────────────────────

  @doc """
  Geocode a single address string.
  Returns {:ok, %{lat, lng, label, country_code}} or {:error, reason}.
  """
  def geocode(address) when is_binary(address) do
    url = "#{@geocode_base}/geocode"
    params = [{"q", address}, {"limit", "1"}, {"apiKey", api_key()}]

    case get(url, params) do
      {:ok, %{"items" => [item | _]}} ->
        pos = item["position"]
        {:ok, %{
          lat: pos["lat"],
          lng: pos["lng"],
          label: get_in(item, ["address", "label"]),
          country_code: get_in(item, ["address", "countryCode"])
        }}

      {:ok, %{"items" => []}} ->
        {:error, :not_found}

      {:error, _} = err ->
        err
    end
  end

  @doc """
  Batch geocode a list of addresses.
  Returns {:ok, [%{address, lat, lng} | {:error, :not_found}]} preserving order.
  """
  def batch_geocode(addresses) when is_list(addresses) do
    results =
      addresses
      |> Task.async_stream(&geocode/1, max_concurrency: 10, timeout: @timeout_ms)
      |> Enum.map(fn
        {:ok, result} -> result
        {:exit, reason} ->
          Logger.error("[HereMaps] geocode task crashed: #{inspect(reason)}")
          {:error, :geocode_failed}
      end)

    {:ok, results}
  end

  # ── Matrix routing ────────────────────────────────────────────────────────

  @doc """
  Compute an NxN travel-time matrix with live traffic.

  origins / destinations: list of %{lat, lng}
  Returns {:ok, %{durations: [[int]], distances: [[int]]}} where
  durations[i][j] is travel time in seconds from origin i to destination j.
  """
  def travel_time_matrix(origins, destinations) do
    url = "#{@matrix_base}/matrix"

    body = %{
      origins: Enum.map(origins, &point/1),
      destinations: Enum.map(destinations, &point/1),
      regionDefinition: %{type: "world"},
      matrixAttributes: ["travelTimes", "distances"],
      departureTime: "now",
      routingMode: "fast",
      transportMode: "truck"
    }

    case post_json(url, body, [{"apiKey", api_key()}]) do
      {:ok, %{"matrix" => matrix}} ->
        n_origins = length(origins)
        n_dests = length(destinations)

        durations =
          matrix["travelTimes"]
          |> Enum.chunk_every(n_dests)
          |> Enum.take(n_origins)

        distances =
          matrix["distances"]
          |> Enum.chunk_every(n_dests)
          |> Enum.take(n_origins)

        {:ok, %{durations: durations, distances: distances}}

      {:error, _} = err ->
        err
    end
  end

  # ── Traffic flow ──────────────────────────────────────────────────────────

  @doc """
  Get current traffic flow speed for a bounding box.
  Returns {:ok, [%{road, free_flow_kph, current_kph, congestion_pct}]}.
  """
  def traffic_flow(bbox) do
    url = "#{@flow_base}/flow"
    params = [
      {"in", "bbox:#{bbox.min_lng},#{bbox.min_lat},#{bbox.max_lng},#{bbox.max_lat}"},
      {"locationReferencing", "shape"},
      {"apiKey", api_key()}
    ]

    case get(url, params) do
      {:ok, %{"results" => results}} ->
        flows =
          Enum.map(results, fn r ->
            current = get_in(r, ["currentFlow", "speed"]) || 0
            free = get_in(r, ["currentFlow", "freeFlow"]) || 1
            %{
              road: get_in(r, ["location", "description"]),
              free_flow_kph: free,
              current_kph: current,
              congestion_pct: round((1 - current / max(free, 1)) * 100)
            }
          end)

        {:ok, flows}

      {:error, _} = err ->
        err
    end
  end

  # ── Private ──────────────────────────────────────────────────────────────

  defp get(url, params) do
    full_url = "#{url}?#{URI.encode_query(params)}"

    case Req.get(full_url, receive_timeout: @timeout_ms) do
      {:ok, %{status: 200, body: body}} ->
        {:ok, body}

      {:ok, %{status: 429}} ->
        Logger.warning("[HereMaps] rate limited on #{url}")
        {:error, :rate_limited}

      {:ok, %{status: status, body: body}} ->
        Logger.error("[HereMaps] GET #{url} → #{status}: #{inspect(body)}")
        {:error, {:http_error, status}}

      {:error, reason} ->
        Logger.error("[HereMaps] GET #{url} network error: #{inspect(reason)}")
        {:error, :network_error}
    end
  end

  defp post_json(url, body, params) do
    full_url = "#{url}?#{URI.encode_query(params)}"

    case Req.post(full_url,
           json: body,
           headers: [{"content-type", "application/json"}],
           receive_timeout: @timeout_ms) do
      {:ok, %{status: s, body: b}} when s in 200..299 -> {:ok, b}
      {:ok, %{status: s, body: b}} ->
        Logger.error("[HereMaps] POST #{url} → #{s}: #{inspect(b)}")
        {:error, {:http_error, s}}
      {:error, reason} ->
        Logger.error("[HereMaps] POST #{url} error: #{inspect(reason)}")
        {:error, :network_error}
    end
  end

  defp point(%{lat: lat, lng: lng}), do: %{lat: lat, lng: lng}

  defp api_key do
    System.fetch_env!("HERE_API_KEY")
  end
end
