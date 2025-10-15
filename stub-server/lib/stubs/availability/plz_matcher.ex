defmodule Stubs.Availability.PlzMatcher do
  @moduledoc """
  Postal code (PLZ) matcher for technology availability simulation.

  Maps German postal codes to available technologies (ADSL, VDSL, FTTH) with
  realistic availability rates and speed tiers.

  ## Technology Availability Rates (Real-world inspired)
  - **ADSL**: 90-95% availability, up to 16 Mbps
  - **VDSL**: 70-85% availability, up to 100 Mbps
  - **FTTH**: 40-60% availability, up to 1000 Mbps

  ## PLZ Regions (Simplified for MVP)
  - 40000-49999: NRW West (high VDSL, medium FTTH)
  - 50000-59999: NRW East (high VDSL, medium FTTH)
  - 10000-19999: Berlin/Brandenburg (very high FTTH)
  - 80000-89999: Bavaria (medium VDSL, low FTTH)
  - 20000-29999: Hamburg/SH (high VDSL, high FTTH)
  """

  alias Stubs.Framework.ConfigManager

  @type plz :: String.t()
  @type technology :: :adsl | :vdsl | :ftth
  @type speed_mbps :: pos_integer()

  @type technology_info :: %{
          type: technology(),
          available: boolean(),
          max_download: speed_mbps(),
          max_upload: speed_mbps(),
          probability: float()
        }

  @type availability_result :: %{
          plz: plz(),
          city: String.t(),
          technologies: [technology_info()],
          region: String.t()
        }

  @doc """
  Check technology availability for a given PLZ.

  Returns available technologies with speed information.

  ## Parameters
  - `plz` - 5-digit German postal code
  - `city` - City name (for logging/tracking)

  ## Returns
  Availability result with list of available technologies.

  ## Examples

      iex> PlzMatcher.check_availability("40210", "Düsseldorf")
      %{
        plz: "40210",
        city: "Düsseldorf",
        region: "NRW West",
        technologies: [
          %{type: :adsl, available: true, max_download: 16, max_upload: 1, probability: 0.95},
          %{type: :vdsl, available: true, max_download: 100, max_upload: 40, probability: 0.85},
          %{type: :ftth, available: true, max_download: 1000, max_upload: 500, probability: 0.60}
        ]
      }
  """
  @spec check_availability(plz(), String.t()) :: availability_result()
  def check_availability(plz, city) do
    region = determine_region(plz)
    technologies = get_technologies_for_region(region)

    %{
      plz: plz,
      city: city,
      region: region,
      technologies: evaluate_availability(technologies)
    }
  end

  @doc """
  Generate a LineID for successful availability checks.

  LineID format: DEU.DTAG.{plz}{random_suffix}

  ## Examples

      iex> PlzMatcher.generate_line_id("40210")
      "DEU.DTAG.40210AB7F3"
  """
  @spec generate_line_id(plz()) :: String.t()
  def generate_line_id(plz) do
    suffix =
      :crypto.strong_rand_bytes(4)
      |> Base.encode16()
      |> binary_part(0, 5)

    "DEU.DTAG.#{plz}#{suffix}"
  end

  # Private Functions

  defp determine_region(plz) do
    plz_int = String.to_integer(plz)

    cond do
      plz_int >= 40_000 and plz_int < 50_000 -> "NRW West"
      plz_int >= 50_000 and plz_int < 60_000 -> "NRW East"
      plz_int >= 10_000 and plz_int < 20_000 -> "Berlin/Brandenburg"
      plz_int >= 80_000 and plz_int < 90_000 -> "Bavaria"
      plz_int >= 20_000 and plz_int < 30_000 -> "Hamburg/SH"
      plz_int >= 60_000 and plz_int < 70_000 -> "Hessen"
      plz_int >= 70_000 and plz_int < 80_000 -> "Baden-Württemberg"
      plz_int >= 90_000 and plz_int < 100_000 -> "Franconia"
      true -> "Other"
    end
  end

  defp get_technologies_for_region("NRW West") do
    [
      %{type: :adsl, probability: 0.95, max_download: 16, max_upload: 1},
      %{type: :vdsl, probability: 0.85, max_download: 100, max_upload: 40},
      %{type: :ftth, probability: 0.55, max_download: 1000, max_upload: 500}
    ]
  end

  defp get_technologies_for_region("NRW East") do
    [
      %{type: :adsl, probability: 0.92, max_download: 16, max_upload: 1},
      %{type: :vdsl, probability: 0.80, max_download: 100, max_upload: 40},
      %{type: :ftth, probability: 0.50, max_download: 1000, max_upload: 500}
    ]
  end

  defp get_technologies_for_region("Berlin/Brandenburg") do
    [
      %{type: :adsl, probability: 0.90, max_download: 16, max_upload: 1},
      %{type: :vdsl, probability: 0.88, max_download: 100, max_upload: 40},
      %{type: :ftth, probability: 0.70, max_download: 1000, max_upload: 500}
    ]
  end

  defp get_technologies_for_region("Bavaria") do
    [
      %{type: :adsl, probability: 0.93, max_download: 16, max_upload: 1},
      %{type: :vdsl, probability: 0.75, max_download: 100, max_upload: 40},
      %{type: :ftth, probability: 0.45, max_download: 1000, max_upload: 500}
    ]
  end

  defp get_technologies_for_region("Hamburg/SH") do
    [
      %{type: :adsl, probability: 0.94, max_download: 16, max_upload: 1},
      %{type: :vdsl, probability: 0.87, max_download: 100, max_upload: 40},
      %{type: :ftth, probability: 0.65, max_download: 1000, max_upload: 500}
    ]
  end

  defp get_technologies_for_region("Hessen") do
    [
      %{type: :adsl, probability: 0.92, max_download: 16, max_upload: 1},
      %{type: :vdsl, probability: 0.82, max_download: 100, max_upload: 40},
      %{type: :ftth, probability: 0.52, max_download: 1000, max_upload: 500}
    ]
  end

  defp get_technologies_for_region("Baden-Württemberg") do
    [
      %{type: :adsl, probability: 0.93, max_download: 16, max_upload: 1},
      %{type: :vdsl, probability: 0.83, max_download: 100, max_upload: 40},
      %{type: :ftth, probability: 0.48, max_download: 1000, max_upload: 500}
    ]
  end

  defp get_technologies_for_region("Franconia") do
    [
      %{type: :adsl, probability: 0.91, max_download: 16, max_upload: 1},
      %{type: :vdsl, probability: 0.78, max_download: 100, max_upload: 40},
      %{type: :ftth, probability: 0.42, max_download: 1000, max_upload: 500}
    ]
  end

  defp get_technologies_for_region(_other) do
    [
      %{type: :adsl, probability: 0.85, max_download: 16, max_upload: 1},
      %{type: :vdsl, probability: 0.65, max_download: 100, max_upload: 40},
      %{type: :ftth, probability: 0.35, max_download: 1000, max_upload: 500}
    ]
  end

  defp evaluate_availability(technologies) do
    Enum.map(technologies, fn tech ->
      # Get configured probability or use default
      configured_prob =
        case tech.type do
          :vdsl -> ConfigManager.get_probability(:availability, :vdsl_available)
          :ftth -> ConfigManager.get_probability(:availability, :ftth_available)
          :adsl -> tech.probability
        end

      # Determine availability based on probability
      available = :rand.uniform() <= configured_prob

      %{
        type: tech.type,
        available: available,
        max_download: tech.max_download,
        max_upload: tech.max_upload,
        probability: configured_prob
      }
    end)
  end
end
