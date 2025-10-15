defmodule Stubs.Framework.TimingEngine do
  @moduledoc """
  Timing engine for realistic response delays using normal distribution.

  Provides configurable delays for stub responses to simulate real-world API behavior:
  - Normal distribution around mean with min/max bounds
  - Different scenarios (Express/Normal/Slow)
  - Per-stub and per-operation configuration

  ## Examples

      # Express scenario - fast responses
      iex> TimingEngine.calculate_delay(:availability, :check, :express)
      %{delay_ms: 234, scenario: :express, operation: :check}

      # Normal scenario - realistic timing
      iex> TimingEngine.calculate_delay(:wita, :abm_v, :normal)
      %{delay_ms: 543, scenario: :normal, operation: :abm_v}

  ## Configuration

  Configure in config/dev.exs:

      config :stubs, Stubs.Framework.TimingEngine,
        scenarios: %{
          express: %{
            availability: %{check: {min: 100, mean: 300, max: 500}},
            wita: %{abm_v: {min: 200, mean: 400, max: 600}}
          },
          normal: %{
            availability: %{check: {min: 500, mean: 1000, max: 1500}},
            wita: %{abm_v: {min: 200, mean: 500, max: 800}}
          }
        }
  """

  require Logger
  alias Statistics.Distributions.Normal

  @type stub_name :: :availability | :wita | :payment
  @type operation :: atom()
  @type scenario :: :express | :normal | :slow
  @type timing_params :: {min :: non_neg_integer(), mean :: non_neg_integer(), max :: non_neg_integer()}
  @type delay_result :: %{
          delay_ms: non_neg_integer(),
          scenario: scenario(),
          operation: operation(),
          stub: stub_name()
        }

  @doc """
  Calculate delay for a given stub operation.

  Returns a delay in milliseconds sampled from a normal distribution, clamped to min/max bounds.

  ## Parameters
  - `stub_name` - The stub identifier (:availability, :wita, :payment)
  - `operation` - The operation name (e.g., :check, :abm_v)
  - `scenario` - The timing scenario (defaults to :normal)

  ## Returns
  Map with delay_ms, scenario, operation, and stub information.

  ## Examples

      iex> TimingEngine.calculate_delay(:availability, :check)
      %{delay_ms: 876, scenario: :normal, operation: :check, stub: :availability}

      iex> TimingEngine.calculate_delay(:wita, :abm_v, :express)
      %{delay_ms: 345, scenario: :express, operation: :abm_v, stub: :wita}
  """
  @spec calculate_delay(stub_name(), operation(), scenario()) :: delay_result()
  def calculate_delay(stub_name, operation, scenario \\ :normal) do
    config = get_timing_config(stub_name, operation, scenario)
    delay_ms = sample_delay(config)

    result = %{
      delay_ms: delay_ms,
      scenario: scenario,
      operation: operation,
      stub: stub_name
    }

    Logger.debug("[TimingEngine] #{stub_name}.#{operation}: #{delay_ms}ms (scenario: #{scenario})")
    result
  end

  @doc """
  Apply the calculated delay by sleeping.

  ## Examples

      iex> delay = TimingEngine.calculate_delay(:availability, :check)
      iex> TimingEngine.apply_delay(delay)
      :ok
  """
  @spec apply_delay(delay_result()) :: :ok
  def apply_delay(%{delay_ms: delay_ms}) do
    Process.sleep(delay_ms)
    :ok
  end

  @doc """
  Calculate and immediately apply delay.

  Convenience function combining calculate_delay/3 and apply_delay/1.

  ## Examples

      iex> TimingEngine.delay(:availability, :check, :express)
      :ok
  """
  @spec delay(stub_name(), operation(), scenario()) :: :ok
  def delay(stub_name, operation, scenario \\ :normal) do
    stub_name
    |> calculate_delay(operation, scenario)
    |> apply_delay()
  end

  @doc """
  Get timing configuration for a specific stub operation.

  Returns {min, mean, max} tuple in milliseconds.
  """
  @spec get_timing_config(stub_name(), operation(), scenario()) :: timing_params()
  def get_timing_config(stub_name, operation, scenario) do
    scenarios = Application.get_env(:stubs, __MODULE__, %{})[:scenarios] || default_scenarios()

    scenarios
    |> get_in([scenario, stub_name, operation])
    |> case do
      nil ->
        Logger.warning(
          "[TimingEngine] No config for #{stub_name}.#{operation} in #{scenario} scenario, using defaults"
        )

        default_timing(stub_name, operation, scenario)

      config ->
        config
    end
  end

  @doc """
  Update timing configuration at runtime.

  ## Examples

      iex> TimingEngine.update_config(:availability, :check, :express, {100, 250, 400})
      :ok
  """
  @spec update_config(stub_name(), operation(), scenario(), timing_params()) :: :ok
  def update_config(stub_name, operation, scenario, {min, mean, max} = _timing)
      when is_integer(min) and is_integer(mean) and is_integer(max) and
             min <= mean and mean <= max do
    current_config = Application.get_env(:stubs, __MODULE__, %{})
    scenarios = current_config[:scenarios] || %{}

    updated_scenarios =
      put_in(
        scenarios,
        [scenario, stub_name, operation],
        {min, mean, max}
      )

    Application.put_env(:stubs, __MODULE__, Map.put(current_config, :scenarios, updated_scenarios))

    Logger.info(
      "[TimingEngine] Updated config for #{stub_name}.#{operation}/#{scenario}: #{inspect({min, mean, max})}"
    )

    :ok
  end

  # Private Functions

  defp sample_delay({min, mean, max}) do
    # Calculate standard deviation from range (95% of values within min-max)
    # Using 2 sigma rule: range ≈ 4 * sigma
    sigma = (max - min) / 4.0

    # Sample from normal distribution
    delay =
      mean
      |> Normal.new(sigma)
      |> Normal.rand()
      |> round()

    # Clamp to min/max bounds
    delay
    |> max(min)
    |> min(max)
  end

  defp default_scenarios do
    %{
      express: %{
        availability: %{
          check: {100, 300, 500}
        },
        wita: %{
          abm_v: {200, 400, 600},
          abm: {300_000, 600_000, 1_800_000},
          # 5-30min
          erlm: {86_400_000, 172_800_000, 259_200_000}
          # 1-3 days
        },
        payment: %{
          create_mandate: {100, 250, 400},
          get_mandate: {50, 150, 250},
          create_payment: {100, 250, 400},
          get_payment: {50, 150, 250}
        }
      },
      normal: %{
        availability: %{
          check: {500, 1000, 1500}
        },
        wita: %{
          abm_v: {200, 500, 800},
          abm: {300_000, 1_200_000, 1_800_000},
          # 5-30min
          erlm: {86_400_000, 432_000_000, 604_800_000}
          # 1-7 days
        },
        payment: %{
          create_mandate: {200, 500, 800},
          get_mandate: {100, 300, 500},
          create_payment: {200, 500, 800},
          get_payment: {100, 300, 500}
        }
      },
      slow: %{
        availability: %{
          check: {1500, 2500, 3000}
        },
        wita: %{
          abm_v: {500, 1000, 1500},
          abm: {1_800_000, 3_600_000, 7_200_000},
          # 30min-2h
          erlm: {604_800_000, 864_000_000, 1_209_600_000}
          # 7-14 days
        },
        payment: %{
          create_mandate: {500, 1000, 1500},
          get_mandate: {200, 500, 800},
          create_payment: {500, 1000, 1500},
          get_payment: {200, 500, 800}
        }
      }
    }
  end

  defp default_timing(stub_name, operation, scenario) do
    default_scenarios()
    |> get_in([scenario, stub_name, operation])
    |> case do
      nil -> {100, 500, 1000}
      config -> config
    end
  end
end
