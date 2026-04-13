defmodule Routemind.CacheTest do
  use ExUnit.Case, async: false

  alias Routemind.Cache
  alias Routemind.Cache.KeyBuilder

  @moduletag :cache

  # Use a test-specific prefix to avoid polluting dev Redis
  @test_fleet_id "test-fleet-#{:os.system_time(:millisecond)}"

  setup do
    # Clean up test keys after each test
    on_exit(fn ->
      Cache.invalidate_fleet(@test_fleet_id)
    end)

    :ok
  end

  describe "get/1 and put/2" do
    test "returns miss for non-existent key" do
      key = KeyBuilder.route_list(@test_fleet_id, "draft", 1)
      assert {:miss, nil} = Cache.get(key)
    end

    test "stores and retrieves a value" do
      key = KeyBuilder.fleet_summary(@test_fleet_id)
      value = %{"active_routes" => 5, "vehicles_in_service" => 3}

      assert :ok = Cache.put(key, value, 60)
      assert {:ok, ^value} = Cache.get(key)
    end

    test "returns miss after TTL expires" do
      key = KeyBuilder.vehicle_position(@test_fleet_id, "vehicle-123")
      value = %{"lat" => 40.7128, "lon" => -74.006}

      assert :ok = Cache.put(key, value, 1)  # 1 second TTL
      assert {:ok, ^value} = Cache.get(key)

      Process.sleep(1_100)  # Wait for TTL to expire

      assert {:miss, nil} = Cache.get(key)
    end
  end

  describe "fetch/3" do
    test "calls fun on cache miss and caches result" do
      key = KeyBuilder.analytics_daily(@test_fleet_id, Date.utc_today())
      computed = %{"on_time_rate" => 94.5, "total_stops" => 120}

      call_count = :counters.new(1, [])

      result = Cache.fetch(key, 60, fn ->
        :counters.add(call_count, 1, 1)
        computed
      end)

      assert {:ok, ^computed} = result
      assert :counters.get(call_count, 1) == 1

      # Second call should hit cache
      result2 = Cache.fetch(key, 60, fn ->
        :counters.add(call_count, 1, 1)
        computed
      end)

      assert {:ok, ^computed} = result2
      assert :counters.get(call_count, 1) == 1  # fun NOT called again
    end
  end

  describe "delete/1 and delete_pattern/1" do
    test "deletes a specific key" do
      key = KeyBuilder.route_with_stops(@test_fleet_id, "route-abc")
      Cache.put(key, %{"id" => "route-abc"}, 60)

      assert {:ok, _} = Cache.get(key)
      assert :ok = Cache.delete(key)
      assert {:miss, nil} = Cache.get(key)
    end

    test "delete_pattern removes all matching keys" do
      keys = [
        KeyBuilder.route_list(@test_fleet_id, "dispatched", 1),
        KeyBuilder.route_list(@test_fleet_id, "in_progress", 1),
        KeyBuilder.fleet_summary(@test_fleet_id)
      ]

      Enum.each(keys, fn k -> Cache.put(k, %{"x" => 1}, 60) end)

      # Verify all set
      Enum.each(keys, fn k -> assert {:ok, _} = Cache.get(k) end)

      # Delete all fleet keys
      Cache.invalidate_fleet(@test_fleet_id)

      # All gone
      Enum.each(keys, fn k -> assert {:miss, nil} = Cache.get(k) end)
    end
  end

  describe "KeyBuilder" do
    test "fleet_prefix is consistent" do
      prefix = KeyBuilder.fleet_prefix("fleet-123")
      assert String.starts_with?(prefix, "rm:v1:fleet-123")
    end

    test "all keys start with rm:v1 prefix" do
      fleet_id = "fleet-test"
      keys = [
        KeyBuilder.fleet_summary(fleet_id),
        KeyBuilder.route_list(fleet_id, "active", 1),
        KeyBuilder.vehicle_positions_all(fleet_id),
        KeyBuilder.driver_scorecard(fleet_id, "driver-1", "2026-03"),
        KeyBuilder.analytics_daily(fleet_id, ~D[2026-03-01])
      ]

      Enum.each(keys, fn key ->
        assert String.starts_with?(key, "rm:v1:"), "Key #{key} missing rm:v1 prefix"
      end)
    end

    test "rate limit keys don't collide with fleet keys" do
      fleet_key = KeyBuilder.fleet_summary("fleet-1")
      rl_key    = KeyBuilder.rate_limit_ip("192.168.1.1", "auth")
      assert fleet_key != rl_key
      refute String.starts_with?(fleet_key, "rm:v1:rl:")
      assert String.starts_with?(rl_key, "rm:v1:rl:")
    end
  end
end
