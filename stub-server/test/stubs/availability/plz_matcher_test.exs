defmodule Stubs.Availability.PlzMatcherTest do
  use ExUnit.Case, async: true

  alias Stubs.Availability.PlzMatcher

  describe "check_availability/2" do
    test "returns availability for NRW West PLZ" do
      result = PlzMatcher.check_availability("40210", "Düsseldorf")

      assert result.plz == "40210"
      assert result.city == "Düsseldorf"
      assert result.region == "NRW West"
      assert length(result.technologies) == 3

      # Check technology types exist
      types = Enum.map(result.technologies, & &1.type)
      assert :adsl in types
      assert :vdsl in types
      assert :ftth in types
    end

    test "returns availability for Berlin/Brandenburg PLZ" do
      result = PlzMatcher.check_availability("10115", "Berlin")

      assert result.region == "Berlin/Brandenburg"
      assert length(result.technologies) == 3
    end

    test "returns availability for Bavaria PLZ" do
      result = PlzMatcher.check_availability("80331", "München")

      assert result.region == "Bavaria"
      assert length(result.technologies) == 3
    end

    test "returns availability for Hamburg/SH PLZ" do
      result = PlzMatcher.check_availability("20095", "Hamburg")

      assert result.region == "Hamburg/SH"
      assert length(result.technologies) == 3
    end

    test "returns availability for unknown PLZ range" do
      result = PlzMatcher.check_availability("99999", "Unknown")

      assert result.region == "Other"
      assert length(result.technologies) == 3
    end

    test "technologies include correct speed information" do
      result = PlzMatcher.check_availability("40210", "Düsseldorf")

      adsl = Enum.find(result.technologies, &(&1.type == :adsl))
      vdsl = Enum.find(result.technologies, &(&1.type == :vdsl))
      ftth = Enum.find(result.technologies, &(&1.type == :ftth))

      assert adsl.max_download == 16
      assert adsl.max_upload == 1

      assert vdsl.max_download == 100
      assert vdsl.max_upload == 40

      assert ftth.max_download == 1000
      assert ftth.max_upload == 500
    end

    test "technologies include availability flag" do
      result = PlzMatcher.check_availability("40210", "Düsseldorf")

      Enum.each(result.technologies, fn tech ->
        assert is_boolean(tech.available)
      end)
    end

    test "technologies include probability" do
      result = PlzMatcher.check_availability("40210", "Düsseldorf")

      Enum.each(result.technologies, fn tech ->
        assert is_float(tech.probability)
        assert tech.probability >= 0.0
        assert tech.probability <= 1.0
      end)
    end
  end

  describe "generate_line_id/1" do
    test "generates line_id with correct format" do
      line_id = PlzMatcher.generate_line_id("40210")

      assert String.starts_with?(line_id, "DEU.DTAG.40210")
      assert String.length(line_id) == 18
    end

    test "generates unique line_ids for same PLZ" do
      line_id1 = PlzMatcher.generate_line_id("40210")
      line_id2 = PlzMatcher.generate_line_id("40210")

      assert line_id1 != line_id2
    end

    test "includes 5-character random suffix" do
      line_id = PlzMatcher.generate_line_id("40210")

      # DEU.DTAG.40210XXXXX = 18 chars total
      # Suffix is last 5 chars after PLZ
      suffix = String.slice(line_id, 13, 5)
      assert String.length(suffix) == 5
      assert String.match?(suffix, ~r/^[0-9A-F]{5}$/)
    end
  end

  describe "region determination" do
    test "maps NRW West PLZ range correctly" do
      # Test lower bound
      result = PlzMatcher.check_availability("40000", "City")
      assert result.region == "NRW West"

      # Test middle
      result = PlzMatcher.check_availability("45000", "City")
      assert result.region == "NRW West"

      # Test upper bound (exclusive)
      result = PlzMatcher.check_availability("49999", "City")
      assert result.region == "NRW West"
    end

    test "maps NRW East PLZ range correctly" do
      result = PlzMatcher.check_availability("50000", "City")
      assert result.region == "NRW East"

      result = PlzMatcher.check_availability("59999", "City")
      assert result.region == "NRW East"
    end

    test "maps Hessen PLZ range correctly" do
      result = PlzMatcher.check_availability("60000", "Frankfurt")
      assert result.region == "Hessen"
    end

    test "maps Baden-Württemberg PLZ range correctly" do
      result = PlzMatcher.check_availability("70000", "Stuttgart")
      assert result.region == "Baden-Württemberg"
    end

    test "maps Franconia PLZ range correctly" do
      result = PlzMatcher.check_availability("90000", "Nürnberg")
      assert result.region == "Franconia"
    end
  end

  describe "region-specific availability rates" do
    test "Berlin has higher FTTH probability than Bavaria" do
      berlin_result = PlzMatcher.check_availability("10115", "Berlin")
      bavaria_result = PlzMatcher.check_availability("80331", "München")

      berlin_ftth = Enum.find(berlin_result.technologies, &(&1.type == :ftth))
      bavaria_ftth = Enum.find(bavaria_result.technologies, &(&1.type == :ftth))

      assert berlin_ftth.probability > bavaria_ftth.probability
    end

    test "Hamburg has high VDSL and FTTH availability" do
      result = PlzMatcher.check_availability("20095", "Hamburg")

      vdsl = Enum.find(result.technologies, &(&1.type == :vdsl))
      ftth = Enum.find(result.technologies, &(&1.type == :ftth))

      assert vdsl.probability >= 0.85
      assert ftth.probability >= 0.60
    end

    test "Other regions have lower availability rates" do
      result = PlzMatcher.check_availability("99999", "Unknown")

      adsl = Enum.find(result.technologies, &(&1.type == :adsl))
      vdsl = Enum.find(result.technologies, &(&1.type == :vdsl))
      ftth = Enum.find(result.technologies, &(&1.type == :ftth))

      assert adsl.probability <= 0.90
      assert vdsl.probability <= 0.70
      assert ftth.probability <= 0.40
    end
  end
end
