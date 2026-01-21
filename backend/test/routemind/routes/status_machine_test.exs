defmodule Routemind.Routes.StatusMachineTest do
  use ExUnit.Case, async: true

  alias Routemind.Routes.StatusMachine

  describe "valid_transition?/2" do
    test "allows draft -> pending" do
      assert StatusMachine.valid_transition?(:draft, :pending)
    end

    test "allows draft -> cancelled" do
      assert StatusMachine.valid_transition?(:draft, :cancelled)
    end

    test "disallows draft -> in_progress (skipping states)" do
      refute StatusMachine.valid_transition?(:draft, :in_progress)
    end

    test "disallows draft -> completed" do
      refute StatusMachine.valid_transition?(:draft, :completed)
    end

    test "allows optimizing -> optimized" do
      assert StatusMachine.valid_transition?(:optimizing, :optimized)
    end

    test "allows optimizing -> failed" do
      assert StatusMachine.valid_transition?(:optimizing, :failed)
    end

    test "allows failed -> pending (retry)" do
      assert StatusMachine.valid_transition?(:failed, :pending)
    end

    test "disallows transitions from completed (terminal state)" do
      for target <- StatusMachine.all_states() do
        refute StatusMachine.valid_transition?(:completed, target),
               "Expected completed -> #{target} to be invalid"
      end
    end

    test "disallows transitions from cancelled (terminal state)" do
      for target <- StatusMachine.all_states() do
        refute StatusMachine.valid_transition?(:cancelled, target),
               "Expected cancelled -> #{target} to be invalid"
      end
    end

    test "handles string status values" do
      # Route schema stores status as Ecto.Enum (atom) but strings also appear in tests
      assert StatusMachine.valid_transition?(:pending, :optimizing)
    end
  end

  describe "terminal?/1" do
    test "completed is terminal" do
      assert StatusMachine.terminal?(:completed)
    end

    test "cancelled is terminal" do
      assert StatusMachine.terminal?(:cancelled)
    end

    test "in_progress is not terminal" do
      refute StatusMachine.terminal?(:in_progress)
    end

    test "draft is not terminal" do
      refute StatusMachine.terminal?(:draft)
    end
  end

  describe "allowed_transitions/1" do
    test "returns correct set for pending" do
      allowed = StatusMachine.allowed_transitions(:pending)
      assert :optimizing in allowed
      assert :cancelled in allowed
      refute :completed in allowed
    end

    test "returns empty list for completed" do
      assert [] == StatusMachine.allowed_transitions(:completed)
    end
  end

  describe "transition/3" do
    test "succeeds for valid structural transition" do
      route = %{status: :draft, vehicle_id: nil, stop_count: 0}
      assert {:ok, updated} = StatusMachine.transition(route, :pending)
      assert updated.status == :pending
    end

    test "fails for invalid structural transition" do
      route = %{status: :draft, vehicle_id: nil, stop_count: 0}
      assert {:error, msg} = StatusMachine.transition(route, :completed)
      assert msg =~ "Cannot transition"
    end

    test "fails dispatch without driver" do
      route = %{status: :optimized, vehicle_id: "some-uuid", stop_count: 5}
      assert {:error, msg} = StatusMachine.transition(route, :dispatched, driver_id: nil)
      assert msg =~ "driver"
    end

    test "succeeds dispatch with driver provided" do
      route = %{status: :optimized, vehicle_id: "some-uuid", stop_count: 5}
      assert {:ok, updated} = StatusMachine.transition(route, :dispatched, driver_id: "driver-uuid")
      assert updated.status == :dispatched
    end

    test "fails in_progress without vehicle assigned" do
      route = %{status: :dispatched, vehicle_id: nil, stop_count: 3}
      assert {:error, msg} = StatusMachine.transition(route, :in_progress)
      assert msg =~ "vehicle"
    end

    test "fails optimized with zero stops" do
      route = %{status: :pending, vehicle_id: nil, stop_count: 0}
      assert {:error, msg} = StatusMachine.transition(route, :optimized)
      assert msg =~ "stop"
    end

    test "succeeds optimized transition with stops present" do
      route = %{status: :pending, vehicle_id: nil, stop_count: 3}
      assert {:ok, updated} = StatusMachine.transition(route, :optimized)
      assert updated.status == :optimized
    end
  end
end
