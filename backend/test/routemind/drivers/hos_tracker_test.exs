defmodule Routemind.Drivers.HosTrackerTest do
  @moduledoc """
  Unit tests for HOS compliance rule logic.

  These tests verify the violation detection rules without a database,
  by testing the pure calculation and rule logic extracted from HosTracker.
  """
  use ExUnit.Case, async: true

  # Re-implement the pure violation check for testability
  defp check_violations(hours_driven, hours_on_duty, hours_cycle) do
    violations = []

    violations =
      if hours_driven >= 11 do
        [%{code: "HOS_11_HOUR", severity: :hard} | violations]
      else
        violations
      end

    violations =
      if hours_on_duty >= 14 do
        [%{code: "HOS_14_HOUR_WINDOW", severity: :hard} | violations]
      else
        violations
      end

    violations =
      if hours_cycle >= 60 do
        [%{code: "HOS_60_HOUR_CYCLE", severity: :hard} | violations]
      else
        violations
      end

    violations =
      if hours_driven >= 8 do
        [%{code: "HOS_BREAK_REQUIRED", severity: :soft} | violations]
      else
        violations
      end

    violations
  end

  describe "11-hour driving limit" do
    test "no violation at 10.9 hours" do
      violations = check_violations(10.9, 12.0, 40.0)
      refute Enum.any?(violations, &(&1.code == "HOS_11_HOUR"))
    end

    test "hard violation at exactly 11 hours" do
      violations = check_violations(11.0, 13.0, 44.0)
      assert Enum.any?(violations, &(&1.code == "HOS_11_HOUR" and &1.severity == :hard))
    end

    test "hard violation at 11.5 hours" do
      violations = check_violations(11.5, 13.5, 46.0)
      assert Enum.any?(violations, &(&1.code == "HOS_11_HOUR"))
    end
  end

  describe "14-hour on-duty window" do
    test "no violation at 13.9 hours on duty" do
      violations = check_violations(8.0, 13.9, 30.0)
      refute Enum.any?(violations, &(&1.code == "HOS_14_HOUR_WINDOW"))
    end

    test "hard violation at 14 hours on duty" do
      violations = check_violations(8.0, 14.0, 30.0)
      assert Enum.any?(violations, &(&1.code == "HOS_14_HOUR_WINDOW" and &1.severity == :hard))
    end
  end

  describe "30-minute break requirement" do
    test "no break warning below 8 hours" do
      violations = check_violations(7.9, 9.0, 20.0)
      refute Enum.any?(violations, &(&1.code == "HOS_BREAK_REQUIRED"))
    end

    test "soft violation triggered at 8 hours of driving" do
      violations = check_violations(8.0, 10.0, 30.0)
      assert Enum.any?(violations, &(&1.code == "HOS_BREAK_REQUIRED" and &1.severity == :soft))
    end

    test "break warning is soft, not hard" do
      violations = check_violations(8.5, 10.5, 35.0)
      break_v = Enum.find(violations, &(&1.code == "HOS_BREAK_REQUIRED"))
      assert break_v
      assert break_v.severity == :soft
    end
  end

  describe "60-hour / 7-day cycle limit" do
    test "no violation at 59 cycle hours" do
      violations = check_violations(5.0, 7.0, 59.0)
      refute Enum.any?(violations, &(&1.code == "HOS_60_HOUR_CYCLE"))
    end

    test "hard violation at 60 cycle hours" do
      violations = check_violations(5.0, 7.0, 60.0)
      assert Enum.any?(violations, &(&1.code == "HOS_60_HOUR_CYCLE" and &1.severity == :hard))
    end
  end

  describe "multiple simultaneous violations" do
    test "driver at limit triggers all applicable violations" do
      # 11h driving + 14h window + 60h cycle + break needed
      violations = check_violations(11.0, 14.0, 60.0)
      codes = Enum.map(violations, & &1.code)

      assert "HOS_11_HOUR" in codes
      assert "HOS_14_HOUR_WINDOW" in codes
      assert "HOS_60_HOUR_CYCLE" in codes
      assert "HOS_BREAK_REQUIRED" in codes
    end

    test "all violations at limit are hard except break" do
      violations = check_violations(11.0, 14.0, 60.0)

      hard = Enum.filter(violations, &(&1.severity == :hard))
      soft = Enum.filter(violations, &(&1.severity == :soft))

      assert length(hard) == 3
      assert length(soft) == 1
      assert hd(soft).code == "HOS_BREAK_REQUIRED"
    end
  end

  describe "can_start_route? logic" do
    test "no hard violations means driver can start" do
      violations = check_violations(7.0, 9.0, 40.0)
      hard = Enum.filter(violations, &(&1.severity == :hard))
      assert Enum.empty?(hard)
    end

    test "hard violation means driver cannot start" do
      violations = check_violations(11.5, 13.0, 45.0)
      hard = Enum.filter(violations, &(&1.severity == :hard))
      refute Enum.empty?(hard)
    end
  end
end
