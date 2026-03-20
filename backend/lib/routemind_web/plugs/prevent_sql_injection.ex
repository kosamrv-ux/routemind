defmodule RoutemindWeb.Plugs.PreventSQLInjection do
  @moduledoc """
  Detection plug for SQL injection patterns in request parameters.

  This is a defence-in-depth measure. Ecto parameterized queries already
  prevent SQL injection; this plug detects and logs probing attempts so
  they can be blocked at the WAF or rate-limited.

  Approach:
    - Scans query string and body params for known SQLi patterns
    - On detection: logs security event, emits telemetry, returns 400
    - Does NOT attempt to sanitize — reject entirely

  Pattern coverage:
    - Classic UNION SELECT, WAITFOR/SLEEP, EXEC, xp_cmdshell
    - Comment sequences: --, /*, #
    - Boolean blind: OR 1=1, AND 1=1, OR 1=2
    - Stacked queries: ; DROP, ; INSERT
    - Out-of-band: LOAD_FILE, INTO OUTFILE

  False positives: GPS addresses and route notes can legitimately contain
  hyphens. The patterns target multi-token SQLi sequences to reduce FP rate.
  Tune the regex if legitimate traffic triggers this plug.
  """

  import Plug.Conn
  require Logger

  # Compiled at module load for performance
  @sqli_patterns [
    ~r/(\bunion\b.+\bselect\b)/i,
    ~r/(\bselect\b.+\bfrom\b.+\bwhere\b)/i,
    ~r/(\bwaitfor\b.+\bdelay\b|\bsleep\s*\()/i,
    ~r/\bexec\s*(\(|xp_)/i,
    ~r/;\s*(drop|truncate|insert|update|delete)\s+\b/i,
    ~r/(--)|(\/\*)|(\*\/)|(#\s)/,
    ~r/\bor\s+['"]?\d+['"]?\s*=\s*['"]?\d+['"]?/i,
    ~r/\band\s+['"]?\d+['"]?\s*=\s*['"]?\d+['"]?/i,
    ~r/\bload_file\s*\(/i,
    ~r/\binto\s+(outfile|dumpfile)\b/i,
    ~r/\bconvert\s*\(.*\busing\b/i,
    ~r/\bchar\s*\(\s*\d+/i
  ]

  def init(opts), do: opts

  def call(conn, _opts) do
    if detect_sqli?(conn) do
      ip = conn.remote_ip |> :inet.ntoa() |> to_string()

      Logger.warning("SQL injection pattern detected",
        ip: ip,
        method: conn.method,
        path: conn.request_path,
        query_string: conn.query_string
      )

      :telemetry.execute(
        [:routemind, :security, :sqli_detected],
        %{count: 1},
        %{ip: ip, path: conn.request_path}
      )

      # Log security event (async, non-blocking)
      Routemind.Auth.AuditLogger.log(
        :suspicious_activity_detected,
        nil,
        ip_address: ip,
        metadata: %{
          type: "sqli_probe",
          path: conn.request_path,
          method: conn.method
        }
      )

      conn
      |> send_resp(400, Jason.encode!(%{
        errors: [%{
          code: "INVALID_REQUEST",
          message: "Request contains invalid characters"
        }]
      }))
      |> halt()
    else
      conn
    end
  end

  defp detect_sqli?(conn) do
    strings_to_check = [
      conn.query_string,
      inspect_body_params(conn.body_params)
    ]

    Enum.any?(strings_to_check, fn str ->
      str && Enum.any?(@sqli_patterns, &Regex.match?(&1, str))
    end)
  end

  defp inspect_body_params(params) when is_map(params) do
    params
    |> Map.values()
    |> Enum.filter(&is_binary/1)
    |> Enum.join(" ")
  end
  defp inspect_body_params(_), do: ""
end
