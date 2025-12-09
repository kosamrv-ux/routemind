defmodule RoutemindWeb.AnalyticsJSON do
  @moduledoc "JSON serialization for analytics endpoints."

  def fleet_summary(%{stats: stats}), do: %{data: stats}

  def driver_rankings(%{rankings: rankings, period: period}) do
    %{
      data: Enum.map(rankings, fn r ->
        %{
          rank: r.rank,
          driver_id: r.driver_id,
          driver_name: r.driver_name,
          performance_score: r.performance_score,
          deliveries_completed: r.deliveries_completed,
          on_time_rate: r.on_time_rate,
          avg_stop_service_time_s: r.avg_stop_service_time_s
        }
      end),
      meta: %{period: period}
    }
  end

  def heatmap(%{geojson: geojson}), do: geojson
end
