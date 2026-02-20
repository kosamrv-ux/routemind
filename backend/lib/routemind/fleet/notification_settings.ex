defmodule Routemind.Fleet.NotificationSettings do
  @moduledoc """
  Fleet-level notification preference configuration.

  Controls which events generate alerts and how they are delivered:
    - WebSocket push (always enabled for active dispatcher sessions)
    - Email digest (configurable frequency)
    - Webhook POST (configurable per event type)
    - SMS (optional third-party integration)

  Settings are stored as a JSONB column on the Fleet record and updated
  via the fleet settings API endpoint.

  Default settings (applied to new fleets):

    geofence_alerts:     [:websocket, :webhook]
    hos_violations:      [:websocket, :email]
    route_failures:      [:websocket, :email, :webhook]
    eta_delays:          [:websocket]           (> 15 min delay)
    maintenance_due:     [:email]
    daily_summary:       [:email]

  Schema of the settings map:

    %{
      channels: %{
        geofence_alerts: ["websocket", "webhook"],
        hos_violations: ["websocket", "email"],
        route_failures: ["websocket", "email", "webhook"],
        eta_delay_threshold_min: 15,
        eta_delays: ["websocket"],
        maintenance_due: ["email"],
        daily_summary: ["email"]
      },
      email: %{
        recipients: ["ops@example.com"],
        digest_frequency: "daily",   # hourly | daily | weekly
        quiet_hours_start: 22,       # UTC hour (0-23)
        quiet_hours_end: 7
      },
      webhook: %{
        enabled: true,
        retry_on_failure: true
      },
      sms: %{
        enabled: false,
        phone_numbers: []
      }
    }
  """

  @default_settings %{
    "channels" => %{
      "geofence_alerts" => ["websocket", "webhook"],
      "hos_violations" => ["websocket", "email"],
      "route_failures" => ["websocket", "email", "webhook"],
      "eta_delay_threshold_min" => 15,
      "eta_delays" => ["websocket"],
      "maintenance_due" => ["email"],
      "daily_summary" => ["email"]
    },
    "email" => %{
      "recipients" => [],
      "digest_frequency" => "daily",
      "quiet_hours_start" => 22,
      "quiet_hours_end" => 7
    },
    "webhook" => %{
      "enabled" => true,
      "retry_on_failure" => true
    },
    "sms" => %{
      "enabled" => false,
      "phone_numbers" => []
    }
  }

  @doc "Returns the default notification settings for a new fleet."
  def defaults, do: @default_settings

  @doc "Merge partial settings update into existing settings."
  def merge(existing, updates) when is_map(existing) and is_map(updates) do
    deep_merge(@default_settings, existing)
    |> deep_merge(updates)
  end

  @doc "Return the configured channels for a specific event type."
  def channels_for(settings, event_type) when is_binary(event_type) do
    settings
    |> get_in(["channels", event_type])
    |> List.wrap()
  end

  @doc "Check if a given channel is enabled for an event type."
  def channel_enabled?(settings, event_type, channel) when is_binary(channel) do
    channel in channels_for(settings, event_type)
  end

  @doc "Validate settings map structure and values."
  def validate(settings) do
    errors =
      []
      |> validate_email_recipients(settings)
      |> validate_quiet_hours(settings)
      |> validate_channels(settings)

    if Enum.empty?(errors) do
      {:ok, settings}
    else
      {:error, errors}
    end
  end

  defp validate_email_recipients(errors, settings) do
    recipients = get_in(settings, ["email", "recipients"]) || []

    invalid =
      Enum.reject(recipients, fn email ->
        is_binary(email) and String.contains?(email, "@")
      end)

    if Enum.any?(invalid) do
      [%{field: "email.recipients", message: "invalid email addresses: #{Enum.join(invalid, ", ")}"} | errors]
    else
      errors
    end
  end

  defp validate_quiet_hours(errors, settings) do
    start_h = get_in(settings, ["email", "quiet_hours_start"])
    end_h = get_in(settings, ["email", "quiet_hours_end"])

    if (start_h && (start_h < 0 or start_h > 23)) or (end_h && (end_h < 0 or end_h > 23)) do
      [%{field: "email.quiet_hours", message: "hours must be 0–23"} | errors]
    else
      errors
    end
  end

  defp validate_channels(errors, settings) do
    valid_channels = ~w(websocket email webhook sms)
    channels_map = get_in(settings, ["channels"]) || %{}

    channel_errors =
      Enum.flat_map(channels_map, fn {event, channels} when is_list(channels) ->
        invalid = Enum.reject(channels, &(&1 in valid_channels))
        if Enum.any?(invalid) do
          [%{field: "channels.#{event}", message: "invalid channels: #{Enum.join(invalid, ", ")}"}]
        else
          []
        end
        _ -> []
      end)

    errors ++ channel_errors
  end

  defp deep_merge(base, overrides) do
    Map.merge(base, overrides, fn _key, v1, v2 ->
      if is_map(v1) and is_map(v2) do
        deep_merge(v1, v2)
      else
        v2
      end
    end)
  end
end
