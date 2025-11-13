defmodule RoutemindWeb.FallbackController do
  @moduledoc """
  Handles {:error, reason} tuples returned from controller actions.

  Phoenix's `action_fallback` macro routes unhandled {:error, _} returns
  to this controller so error handling is not duplicated across controllers.
  """

  use RoutemindWeb, :controller

  def call(conn, {:error, :not_found}) do
    conn
    |> put_status(:not_found)
    |> json(%{errors: [%{code: "NOT_FOUND", message: "Resource not found"}]})
  end

  def call(conn, {:error, :unauthorized}) do
    conn
    |> put_status(:unauthorized)
    |> json(%{errors: [%{code: "UNAUTHORIZED", message: "Authentication required"}]})
  end

  def call(conn, {:error, :forbidden}) do
    conn
    |> put_status(:forbidden)
    |> json(%{errors: [%{code: "FORBIDDEN", message: "Insufficient permissions"}]})
  end

  def call(conn, {:error, :vehicle_on_active_route}) do
    conn
    |> put_status(:conflict)
    |> json(%{errors: [%{code: "CONFLICT", message: "Vehicle is currently assigned to an active route"}]})
  end

  def call(conn, {:error, :missing_parameter}) do
    conn
    |> put_status(:bad_request)
    |> json(%{errors: [%{code: "BAD_REQUEST", message: "Required parameter is missing"}]})
  end

  def call(conn, {:error, {:invalid_datetime, value}}) do
    conn
    |> put_status(:bad_request)
    |> json(%{errors: [%{
      code: "BAD_REQUEST",
      message: "Invalid datetime format: #{value}. Expected ISO8601."
    }]})
  end

  def call(conn, {:error, {:invalid_float, value}}) do
    conn
    |> put_status(:bad_request)
    |> json(%{errors: [%{code: "BAD_REQUEST", message: "Invalid numeric value: #{value}"}]})
  end

  def call(conn, {:error, %Ecto.Changeset{} = changeset}) do
    errors = translate_changeset_errors(changeset)

    conn
    |> put_status(:unprocessable_entity)
    |> json(%{errors: errors})
  end

  def call(conn, {:error, reason}) do
    require Logger
    Logger.error("Unhandled controller error", reason: inspect(reason))

    conn
    |> put_status(:internal_server_error)
    |> json(%{errors: [%{code: "INTERNAL_ERROR", message: "An unexpected error occurred"}]})
  end

  defp translate_changeset_errors(%Ecto.Changeset{} = changeset) do
    Ecto.Changeset.traverse_errors(changeset, fn {msg, opts} ->
      Enum.reduce(opts, msg, fn {key, value}, acc ->
        String.replace(acc, "%{#{key}}", to_string(value))
      end)
    end)
    |> Enum.flat_map(fn {field, messages} ->
      Enum.map(messages, fn message ->
        %{code: "VALIDATION_ERROR", field: to_string(field), message: message}
      end)
    end)
  end
end
