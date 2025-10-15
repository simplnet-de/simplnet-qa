defmodule StubsWeb.AvailabilityController do
  use StubsWeb, :controller

  alias Stubs.Availability.PlzMatcher
  alias Stubs.Framework.{ConfigManager, StateManager, TimingEngine}

  require Logger

  @moduledoc """
  TAL (Telekom Access Line) Availability Check API stub.

  Simulates Deutsche Telekom's availability check API for technology
  qualification (ADSL, VDSL, FTTH).

  ## Endpoint
  POST /api/availability/check

  ## Request
  ```json
  {
    "plz": "40210",
    "city": "Düsseldorf",
    "street": "Hauptstraße",
    "house_number": "42"
  }
  ```

  ## Response (Success)
  ```json
  {
    "status": "available",
    "line_id": "DEU.DTAG.40210AB7F3",
    "address": {
      "plz": "40210",
      "city": "Düsseldorf",
      "street": "Hauptstraße",
      "house_number": "42"
    },
    "technologies": [
      {
        "type": "FTTH",
        "available": true,
        "max_download_mbps": 1000,
        "max_upload_mbps": 500
      },
      {
        "type": "VDSL",
        "available": true,
        "max_download_mbps": 100,
        "max_upload_mbps": 40
      }
    ],
    "region": "NRW West",
    "checked_at": "2025-10-15T15:30:00Z"
  }
  ```

  ## Configuration Scenarios
  - `always_available` - All technologies available
  - `no_ftth` - Only ADSL/VDSL available
  - `adsl_only` - Only basic ADSL
  - `unavailable` - No technologies available
  - `slow_response` - Add 5 second delay
  - `error` - Return 500 error

  ## State Management
  Results are cached in StateManager with key `{:availability, line_id}`
  for repeat queries.
  """

  @doc """
  Check technology availability for an address.

  POST /api/availability/check

  ## Parameters (JSON body)
  - `plz` - Required. 5-digit German postal code
  - `city` - Required. City name
  - `street` - Optional. Street name
  - `house_number` - Optional. House number

  ## Responses
  - 200 OK - Availability check successful
  - 400 Bad Request - Invalid parameters
  - 404 Not Found - Address not found
  - 500 Internal Server Error - System error
  - 503 Service Unavailable - ConfigManager scenario
  """
  def check(conn, params) do
    # Apply timing delay
    delay = TimingEngine.calculate_delay(:availability_check)
    Process.sleep(delay)

    # Check for configured scenarios
    case ConfigManager.get_scenario(:availability) do
      :error ->
        error_response(conn, 500, "INTERNAL_ERROR", "Internal system error")

      :unavailable ->
        not_found_response(conn, params)

      :slow_response ->
        Process.sleep(5000)
        perform_availability_check(conn, params)

      _default ->
        perform_availability_check(conn, params)
    end
  end

  # Private Functions

  defp perform_availability_check(conn, params) do
    with {:ok, validated} <- validate_params(params),
         {:ok, result} <- check_availability(validated) do
      # Cache result in StateManager
      cache_result(result)

      # Log successful check
      Logger.info(
        "[AvailabilityController] Check successful: PLZ=#{result.plz}, " <>
          "LineID=#{result.line_id}, Technologies=#{length(result.technologies)}"
      )

      json(conn, result)
    else
      {:error, :invalid_plz} ->
        error_response(conn, 400, "INVALID_PLZ", "PLZ must be 5 digits")

      {:error, :missing_required_field, field} ->
        error_response(conn, 400, "MISSING_FIELD", "Required field missing: #{field}")

      {:error, :not_found} ->
        not_found_response(conn, params)
    end
  end

  defp validate_params(params) do
    with {:ok, plz} <- validate_plz(params["plz"]),
         {:ok, city} <- validate_city(params["city"]) do
      {:ok,
       %{
         plz: plz,
         city: city,
         street: params["street"],
         house_number: params["house_number"]
       }}
    end
  end

  defp validate_plz(nil), do: {:error, :missing_required_field, "plz"}

  defp validate_plz(plz) when is_binary(plz) do
    if String.match?(plz, ~r/^\d{5}$/) do
      {:ok, plz}
    else
      {:error, :invalid_plz}
    end
  end

  defp validate_plz(_), do: {:error, :invalid_plz}

  defp validate_city(nil), do: {:error, :missing_required_field, "city"}
  defp validate_city(city) when is_binary(city) and byte_size(city) > 0, do: {:ok, city}
  defp validate_city(_), do: {:error, :missing_required_field, "city"}

  defp check_availability(validated) do
    # Check ConfigManager scenario overrides
    scenario = ConfigManager.get_scenario(:availability)

    # Get availability from PlzMatcher
    result = PlzMatcher.check_availability(validated.plz, validated.city)

    # Apply scenario modifications
    result = apply_scenario(result, scenario)

    # Check if any technology is available
    has_available = Enum.any?(result.technologies, & &1.available)

    if has_available do
      # Generate LineID for successful check
      line_id = PlzMatcher.generate_line_id(validated.plz)

      response = %{
        status: "available",
        line_id: line_id,
        address: %{
          plz: validated.plz,
          city: validated.city,
          street: validated.street,
          house_number: validated.house_number
        },
        technologies: format_technologies(result.technologies),
        region: result.region,
        checked_at: DateTime.utc_now()
      }

      {:ok, response}
    else
      {:error, :not_found}
    end
  end

  defp apply_scenario(result, :always_available) do
    # Force all technologies to be available
    technologies =
      Enum.map(result.technologies, fn tech ->
        %{tech | available: true}
      end)

    %{result | technologies: technologies}
  end

  defp apply_scenario(result, :no_ftth) do
    # Disable FTTH
    technologies =
      Enum.map(result.technologies, fn tech ->
        if tech.type == :ftth do
          %{tech | available: false}
        else
          tech
        end
      end)

    %{result | technologies: technologies}
  end

  defp apply_scenario(result, :adsl_only) do
    # Only ADSL available
    technologies =
      Enum.map(result.technologies, fn tech ->
        if tech.type == :adsl do
          %{tech | available: true}
        else
          %{tech | available: false}
        end
      end)

    %{result | technologies: technologies}
  end

  defp apply_scenario(result, _default), do: result

  defp format_technologies(technologies) do
    technologies
    |> Enum.filter(& &1.available)
    |> Enum.map(fn tech ->
      %{
        type: tech.type |> Atom.to_string() |> String.upcase(),
        available: tech.available,
        max_download_mbps: tech.max_download,
        max_upload_mbps: tech.max_upload
      }
    end)
  end

  defp cache_result(result) do
    StateManager.put(:availability, result.line_id, %{
      plz: result.address.plz,
      city: result.address.city,
      line_id: result.line_id,
      region: result.region,
      technology_count: length(result.technologies),
      checked_at: result.checked_at
    })
  end

  defp not_found_response(conn, params) do
    conn
    |> put_status(404)
    |> json(%{
      status: "not_found",
      error: %{
        code: "ADDRESS_NOT_FOUND",
        message: "No technology available for this address",
        details: %{
          plz: params["plz"],
          city: params["city"]
        }
      },
      checked_at: DateTime.utc_now()
    })
  end

  defp error_response(conn, status, code, message) do
    conn
    |> put_status(status)
    |> json(%{
      status: "error",
      error: %{
        code: code,
        message: message
      },
      timestamp: DateTime.utc_now()
    })
  end
end
