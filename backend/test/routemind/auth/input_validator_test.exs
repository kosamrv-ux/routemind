defmodule Routemind.Auth.InputValidatorTest do
  use ExUnit.Case, async: true

  alias Routemind.Auth.InputValidator

  describe "validate_uuid/2" do
    test "accepts a valid UUID v4" do
      assert :ok = InputValidator.validate_uuid("a1b2c3d4-0000-4000-8000-000000000001", "route_id")
    end

    test "rejects nil" do
      assert {:error, %{field: "route_id", code: "VALIDATION_ERROR"}} =
        InputValidator.validate_uuid(nil, "route_id")
    end

    test "rejects non-UUID string" do
      assert {:error, _} = InputValidator.validate_uuid("not-a-uuid", "route_id")
    end

    test "rejects SQL injection attempt" do
      assert {:error, _} = InputValidator.validate_uuid("' OR 1=1 --", "id")
    end

    test "rejects UUID v1 (not v4)" do
      # UUID v1 has version digit '1', not '4'
      assert {:error, _} = InputValidator.validate_uuid("a1b2c3d4-0000-1000-8000-000000000001", "id")
    end

    test "rejects integer" do
      assert {:error, _} = InputValidator.validate_uuid(12345, "id")
    end
  end

  describe "validate_coords/2" do
    test "accepts valid lat/lon" do
      assert :ok = InputValidator.validate_coords(40.7128, -74.006)
    end

    test "accepts boundary values" do
      assert :ok = InputValidator.validate_coords(90.0, 180.0)
      assert :ok = InputValidator.validate_coords(-90.0, -180.0)
      assert :ok = InputValidator.validate_coords(0.0, 0.0)
    end

    test "rejects lat out of range" do
      assert {:error, %{field: "lat"}} = InputValidator.validate_coords(91.0, 0.0)
      assert {:error, %{field: "lat"}} = InputValidator.validate_coords(-91.0, 0.0)
    end

    test "rejects lon out of range" do
      assert {:error, %{field: "lon"}} = InputValidator.validate_coords(0.0, 181.0)
      assert {:error, %{field: "lon"}} = InputValidator.validate_coords(0.0, -181.0)
    end

    test "rejects non-numeric values" do
      assert {:error, _} = InputValidator.validate_coords("40.7", "-74.0")
      assert {:error, _} = InputValidator.validate_coords(nil, nil)
    end
  end

  describe "validate_name/2" do
    test "accepts a valid name" do
      assert :ok = InputValidator.validate_name("NYC Monday Route", "name")
    end

    test "rejects nil" do
      assert {:error, %{field: "name"}} = InputValidator.validate_name(nil, "name")
    end

    test "rejects empty string" do
      assert {:error, %{field: "name"}} = InputValidator.validate_name("", "name")
    end

    test "rejects name exceeding 255 chars" do
      long_name = String.duplicate("x", 256)
      assert {:error, %{field: "name"}} = InputValidator.validate_name(long_name, "name")
    end

    test "rejects name with null byte" do
      assert {:error, _} = InputValidator.validate_name("route\0name", "name")
    end

    test "accepts exactly 255 chars" do
      assert :ok = InputValidator.validate_name(String.duplicate("a", 255), "name")
    end
  end

  describe "validate_date/2" do
    test "accepts valid ISO 8601 date" do
      assert {:ok, ~D[2026-03-15]} = InputValidator.validate_date("2026-03-15", "planned_date")
    end

    test "accepts nil (optional field)" do
      assert {:ok, nil} = InputValidator.validate_date(nil, "date")
    end

    test "rejects invalid date format" do
      assert {:error, _} = InputValidator.validate_date("15/03/2026", "date")
      assert {:error, _} = InputValidator.validate_date("not-a-date", "date")
      assert {:error, _} = InputValidator.validate_date("2026-13-01", "date")
    end
  end

  describe "validate_pagination/2" do
    test "accepts valid pagination" do
      assert :ok = InputValidator.validate_pagination(1, 25)
      assert :ok = InputValidator.validate_pagination(10, 100)
    end

    test "rejects page = 0" do
      assert {:error, _} = InputValidator.validate_pagination(0, 25)
    end

    test "rejects per_page > 100" do
      assert {:error, _} = InputValidator.validate_pagination(1, 101)
    end

    test "rejects per_page = 0" do
      assert {:error, _} = InputValidator.validate_pagination(1, 0)
    end
  end
end
