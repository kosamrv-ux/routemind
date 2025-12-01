defmodule RoutemindWeb.DriverController do
  @moduledoc "REST controller for driver management."

  use RoutemindWeb, :controller

  alias Routemind.Drivers

  action_fallback RoutemindWeb.FallbackController

  def index(conn, params) do
    fleet_id = conn.assigns.fleet_id
    {page, per_page} = parse_pagination(params)

    drivers = Drivers.list_drivers(fleet_id, page: page, per_page: per_page)

    render(conn, :index, drivers: drivers, page: page, per_page: per_page)
  end

  def show(conn, %{"id" => id}) do
    with {:ok, driver} <- Drivers.get_driver(conn.assigns.fleet_id, id) do
      render(conn, :show, driver: driver)
    end
  end

  def create(conn, %{"driver" => driver_params}) do
    with {:ok, driver} <- Drivers.create_driver(conn.assigns.fleet_id, driver_params) do
      conn
      |> put_status(:created)
      |> render(:show, driver: driver)
    end
  end

  def update(conn, %{"id" => id, "driver" => driver_params}) do
    with {:ok, driver} <- Drivers.get_driver(conn.assigns.fleet_id, id),
         {:ok, updated} <- Drivers.update_driver(driver, driver_params) do
      render(conn, :show, driver: updated)
    end
  end

  def shifts(conn, %{"driver_id" => id} = _params) do
    with {:ok, _driver} <- Drivers.get_driver(conn.assigns.fleet_id, id) do
      # Shifts query would go here with pagination
      json(conn, %{data: [], meta: %{total_count: 0}})
    end
  end

  def performance(conn, %{"driver_id" => id}) do
    with {:ok, _driver} <- Drivers.get_driver(conn.assigns.fleet_id, id) do
      metrics = Drivers.get_performance_metrics(id)
      json(conn, %{data: metrics})
    end
  end

  def start_shift(conn, %{"driver_id" => id, "vehicle_id" => vehicle_id}) do
    with {:ok, driver} <- Drivers.get_driver(conn.assigns.fleet_id, id),
         {:ok, {updated_driver, _shift_log}} <- Drivers.start_shift(driver, vehicle_id) do
      render(conn, :show, driver: updated_driver)
    else
      {:error, :already_on_shift} ->
        conn
        |> put_status(:conflict)
        |> json(%{errors: [%{code: "CONFLICT", message: "Driver is already on shift"}]})

      error -> error
    end
  end

  def end_shift(conn, %{"driver_id" => id}) do
    with {:ok, driver} <- Drivers.get_driver(conn.assigns.fleet_id, id),
         {:ok, updated_driver} <- Drivers.end_shift(driver) do
      render(conn, :show, driver: updated_driver)
    else
      {:error, :not_on_shift} ->
        conn
        |> put_status(:conflict)
        |> json(%{errors: [%{code: "CONFLICT", message: "Driver is not currently on shift"}]})

      error -> error
    end
  end

  defp parse_pagination(params) do
    page = max(String.to_integer(params["page"] || "1"), 1)
    per_page = min(String.to_integer(params["per_page"] || "25"), 100)
    {page, per_page}
  end
end
