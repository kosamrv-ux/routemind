defmodule RoutemindWeb.Plugs.RequestId do
  @moduledoc """
  Plug that assigns a unique request ID (correlation ID) to every HTTP request.

  The ID is:
    1. Read from the X-Request-ID header if provided by an upstream proxy
    2. Generated as a KSUID-style prefixed UUID otherwise

  The request ID is:
    - Stored in conn.assigns.request_id
    - Added to the Logger metadata so all log lines include it
    - Echoed back in the X-Request-ID response header

  Usage in router:

      pipeline :api do
        plug :accepts, ["json"]
        plug RoutemindWeb.Plugs.RequestId
        plug :fetch_session
      end
  """

  import Plug.Conn
  require Logger

  def init(opts), do: opts

  def call(conn, _opts) do
    request_id =
      case get_req_header(conn, "x-request-id") do
        [id | _] when byte_size(id) > 0 and byte_size(id) <= 200 -> id
        _ -> generate_request_id()
      end

    Logger.metadata(request_id: request_id)

    conn
    |> assign(:request_id, request_id)
    |> put_resp_header("x-request-id", request_id)
  end

  defp generate_request_id do
    "req_" <> Base.encode16(:crypto.strong_rand_bytes(12), case: :lower)
  end
end
