defmodule Routemind.Metrics do
  @moduledoc """
  Prometheus-compatible metrics instrumentation for Routemind.

  Metrics are implemented using Telemetry.Metrics and exposed via
  PromEx (or alternatively via Phoenix Telemetry dashboard).

  Counters and histograms defined here are attached to Telemetry events
  emitted throughout the codebase.

  Metric naming follows Prometheus conventions: snake_case with unit suffix.

  ## Instrumented events

  ### GPS pipeline
    routemind_gps_events_total          — counter, labels: [fleet_id]
    routemind_gps_batch_duration_ms     — histogram

  ### Route lifecycle
    routemind_routes_dispatched_total   — counter, labels: [fleet_id]
    routemind_routes_completed_total    — counter, labels: [fleet_id]
    routemind_routes_failed_total       — counter, labels: [fleet_id, reason]
    routemind_route_duration_minutes    — histogram

  ### ETA accuracy
    routemind_eta_error_minutes         — histogram (positive = late, negative = early)

  ### API
    routemind_http_request_duration_ms  — histogram, labels: [method, path, status]
    routemind_http_requests_total       — counter, labels: [method, path, status]

  ### Oban jobs
    routemind_oban_job_duration_ms      — histogram, labels: [worker, queue]
    routemind_oban_job_failures_total   — counter, labels: [worker]
  """

  use PromEx.Plugin

  @impl PromEx.Plugin
  def event_metrics(_opts) do
    [
      # GPS pipeline
      Telemetry.Metrics.counter(
        "routemind.gps.events.total",
        event_name: [:routemind, :gps, :ingest],
        measurement: :count,
        tags: [:fleet_id],
        description: "Total GPS events ingested"
      ),
      Telemetry.Metrics.distribution(
        "routemind.gps.batch.duration_milliseconds",
        event_name: [:routemind, :gps, :batch, :stop],
        measurement: :duration,
        unit: {:native, :millisecond},
        reporter_options: [buckets: [5, 10, 25, 50, 100, 250, 500]],
        description: "GPS batch processing duration in ms"
      ),

      # Route lifecycle
      Telemetry.Metrics.counter(
        "routemind.routes.dispatched.total",
        event_name: [:routemind, :route, :dispatched],
        tags: [:fleet_id],
        description: "Routes dispatched to drivers"
      ),
      Telemetry.Metrics.counter(
        "routemind.routes.completed.total",
        event_name: [:routemind, :route, :completed],
        tags: [:fleet_id],
        description: "Routes completed successfully"
      ),
      Telemetry.Metrics.counter(
        "routemind.routes.failed.total",
        event_name: [:routemind, :route, :failed],
        tags: [:fleet_id, :reason],
        description: "Routes that entered failed state"
      ),
      Telemetry.Metrics.distribution(
        "routemind.route.duration_minutes",
        event_name: [:routemind, :route, :completed],
        measurement: :duration_minutes,
        reporter_options: [buckets: [15, 30, 60, 90, 120, 180, 240, 480]],
        description: "Completed route duration in minutes"
      ),

      # ETA accuracy
      Telemetry.Metrics.distribution(
        "routemind.eta.error_minutes",
        event_name: [:routemind, :eta, :evaluated],
        measurement: :error_minutes,
        reporter_options: [buckets: [-30, -15, -5, 0, 5, 15, 30, 60]],
        description: "ETA error in minutes (positive = late delivery)"
      ),

      # HTTP requests
      Telemetry.Metrics.counter(
        "routemind.http.requests.total",
        event_name: [:phoenix, :endpoint, :stop],
        measurement: :duration,
        tags: [:method, :status],
        description: "Total HTTP requests handled"
      ),
      Telemetry.Metrics.distribution(
        "routemind.http.request.duration_milliseconds",
        event_name: [:phoenix, :endpoint, :stop],
        measurement: :duration,
        unit: {:native, :millisecond},
        tags: [:method, :status],
        reporter_options: [buckets: [5, 10, 25, 50, 100, 250, 500, 1000, 2500]],
        description: "HTTP request duration in ms"
      ),

      # Oban jobs
      Telemetry.Metrics.distribution(
        "routemind.oban.job.duration_milliseconds",
        event_name: [:oban, :job, :stop],
        measurement: :duration,
        unit: {:native, :millisecond},
        tags: [:worker, :queue],
        reporter_options: [buckets: [10, 50, 100, 500, 1000, 5000, 30_000]],
        description: "Oban job execution duration in ms"
      ),
      Telemetry.Metrics.counter(
        "routemind.oban.job.failures.total",
        event_name: [:oban, :job, :exception],
        tags: [:worker],
        description: "Oban job failure count by worker"
      )
    ]
  end
end
