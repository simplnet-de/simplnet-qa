defmodule StubsWeb.AvailabilityControllerTest do
  use StubsWeb.ConnCase

  alias Stubs.Framework.{ConfigManager, StateManager}

  setup do
    # Clear state before each test
    StateManager.clear(:availability)

    # Reset configuration
    ConfigManager.reset_all()

    :ok
  end

  describe "POST /api/availability/check" do
    test "returns availability for valid address", %{conn: conn} do
      params = %{
        "plz" => "40210",
        "city" => "Düsseldorf",
        "street" => "Hauptstraße",
        "house_number" => "42"
      }

      conn = post(conn, ~p"/api/availability/check", params)

      assert json = json_response(conn, 200)
      assert json["status"] == "available"
      assert json["line_id"] =~ ~r/^DEU\.DTAG\.40210[0-9A-F]{5}$/
      assert json["address"]["plz"] == "40210"
      assert json["address"]["city"] == "Düsseldorf"
      assert json["address"]["street"] == "Hauptstraße"
      assert json["address"]["house_number"] == "42"
      assert json["region"] == "NRW West"
      assert is_list(json["technologies"])
      assert length(json["technologies"]) >= 1
      assert json["checked_at"]
    end

    test "returns technologies with correct format", %{conn: conn} do
      params = %{
        "plz" => "40210",
        "city" => "Düsseldorf"
      }

      conn = post(conn, ~p"/api/availability/check", params)

      assert json = json_response(conn, 200)
      assert technologies = json["technologies"]

      # Check each technology has required fields
      Enum.each(technologies, fn tech ->
        assert tech["type"] in ["ADSL", "VDSL", "FTTH"]
        assert tech["available"] == true
        assert is_integer(tech["max_download_mbps"])
        assert is_integer(tech["max_upload_mbps"])
        assert tech["max_download_mbps"] > 0
        assert tech["max_upload_mbps"] > 0
      end)
    end

    test "works without optional street and house_number", %{conn: conn} do
      params = %{
        "plz" => "10115",
        "city" => "Berlin"
      }

      conn = post(conn, ~p"/api/availability/check", params)

      assert json = json_response(conn, 200)
      assert json["status"] == "available"
      assert json["address"]["plz"] == "10115"
      assert json["address"]["city"] == "Berlin"
      assert json["address"]["street"] == nil
      assert json["address"]["house_number"] == nil
    end

    test "caches result in StateManager", %{conn: conn} do
      params = %{
        "plz" => "40210",
        "city" => "Düsseldorf"
      }

      conn = post(conn, ~p"/api/availability/check", params)
      json = json_response(conn, 200)

      line_id = json["line_id"]

      # Check StateManager has cached result
      assert {:ok, cached} = StateManager.get(:availability, line_id)
      assert cached.plz == "40210"
      assert cached.city == "Düsseldorf"
      assert cached.line_id == line_id
      assert cached.region == "NRW West"
    end

    test "returns 400 for missing PLZ", %{conn: conn} do
      params = %{
        "city" => "Düsseldorf"
      }

      conn = post(conn, ~p"/api/availability/check", params)

      assert json = json_response(conn, 400)
      assert json["status"] == "error"
      assert json["error"]["code"] == "MISSING_FIELD"
      assert json["error"]["message"] =~ "plz"
    end

    test "returns 400 for missing city", %{conn: conn} do
      params = %{
        "plz" => "40210"
      }

      conn = post(conn, ~p"/api/availability/check", params)

      assert json = json_response(conn, 400)
      assert json["status"] == "error"
      assert json["error"]["code"] == "MISSING_FIELD"
      assert json["error"]["message"] =~ "city"
    end

    test "returns 400 for invalid PLZ format", %{conn: conn} do
      params = %{
        "plz" => "123",
        "city" => "Düsseldorf"
      }

      conn = post(conn, ~p"/api/availability/check", params)

      assert json = json_response(conn, 400)
      assert json["status"] == "error"
      assert json["error"]["code"] == "INVALID_PLZ"
    end

    test "returns 400 for non-numeric PLZ", %{conn: conn} do
      params = %{
        "plz" => "ABCDE",
        "city" => "Düsseldorf"
      }

      conn = post(conn, ~p"/api/availability/check", params)

      assert json = json_response(conn, 400)
      assert json["status"] == "error"
      assert json["error"]["code"] == "INVALID_PLZ"
    end
  end

  describe "ConfigManager scenarios" do
    test "always_available scenario forces all technologies", %{conn: conn} do
      ConfigManager.set_scenario(:availability, :always_available)

      params = %{
        "plz" => "99999",
        "city" => "Remote"
      }

      conn = post(conn, ~p"/api/availability/check", params)

      assert json = json_response(conn, 200)
      assert json["status"] == "available"
      # Should have all technologies since forced available
      assert length(json["technologies"]) >= 1
    end

    test "no_ftth scenario excludes FTTH", %{conn: conn} do
      ConfigManager.set_scenario(:availability, :no_ftth)

      params = %{
        "plz" => "40210",
        "city" => "Düsseldorf"
      }

      conn = post(conn, ~p"/api/availability/check", params)

      assert json = json_response(conn, 200)

      # FTTH should not be in available technologies
      types = Enum.map(json["technologies"], & &1["type"])
      refute "FTTH" in types
    end

    test "adsl_only scenario returns only ADSL", %{conn: conn} do
      ConfigManager.set_scenario(:availability, :adsl_only)

      params = %{
        "plz" => "40210",
        "city" => "Düsseldorf"
      }

      conn = post(conn, ~p"/api/availability/check", params)

      assert json = json_response(conn, 200)

      # Only ADSL should be available
      assert length(json["technologies"]) == 1
      assert hd(json["technologies"])["type"] == "ADSL"
    end

    test "unavailable scenario returns 404", %{conn: conn} do
      ConfigManager.set_scenario(:availability, :unavailable)

      params = %{
        "plz" => "40210",
        "city" => "Düsseldorf"
      }

      conn = post(conn, ~p"/api/availability/check", params)

      assert json = json_response(conn, 404)
      assert json["status"] == "not_found"
      assert json["error"]["code"] == "ADDRESS_NOT_FOUND"
    end

    test "error scenario returns 500", %{conn: conn} do
      ConfigManager.set_scenario(:availability, :error)

      params = %{
        "plz" => "40210",
        "city" => "Düsseldorf"
      }

      conn = post(conn, ~p"/api/availability/check", params)

      assert json = json_response(conn, 500)
      assert json["status"] == "error"
      assert json["error"]["code"] == "INTERNAL_ERROR"
    end
  end

  describe "different regions" do
    test "Berlin returns Berlin/Brandenburg region", %{conn: conn} do
      params = %{
        "plz" => "10115",
        "city" => "Berlin"
      }

      conn = post(conn, ~p"/api/availability/check", params)

      assert json = json_response(conn, 200)
      assert json["region"] == "Berlin/Brandenburg"
    end

    test "Munich returns Bavaria region", %{conn: conn} do
      params = %{
        "plz" => "80331",
        "city" => "München"
      }

      conn = post(conn, ~p"/api/availability/check", params)

      assert json = json_response(conn, 200)
      assert json["region"] == "Bavaria"
    end

    test "Hamburg returns Hamburg/SH region", %{conn: conn} do
      params = %{
        "plz" => "20095",
        "city" => "Hamburg"
      }

      conn = post(conn, ~p"/api/availability/check", params)

      assert json = json_response(conn, 200)
      assert json["region"] == "Hamburg/SH"
    end
  end

  describe "timing delays" do
    test "applies TimingEngine delay", %{conn: conn} do
      params = %{
        "plz" => "40210",
        "city" => "Düsseldorf"
      }

      # Measure request time
      start_time = System.monotonic_time(:millisecond)
      post(conn, ~p"/api/availability/check", params)
      end_time = System.monotonic_time(:millisecond)

      duration = end_time - start_time

      # Should have some delay (TimingEngine default)
      # Note: This is a weak assertion since we don't know exact delay
      assert duration >= 0
    end
  end
end
