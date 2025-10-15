defmodule Stubs.Framework.ConfigManager do
  @moduledoc """
  Runtime configuration manager for stub scenarios and probabilities.

  Allows dynamic configuration of:
  - Active scenario (express/normal/slow)
  - Success/failure probabilities
  - Feature flags
  - Per-stub configuration overrides

  Configuration can be changed via Admin UI or API calls without restarting the server.

  ## Examples

      # Get current scenario
      iex> ConfigManager.get_scenario(:availability)
      :normal

      # Switch to express scenario
      iex> ConfigManager.set_scenario(:availability, :express)
      :ok

      # Get success probability
      iex> ConfigManager.get_probability(:wita, :abm_success)
      0.95

      # Update probability
      iex> ConfigManager.set_probability(:wita, :abm_success, 0.80)
      :ok

  ## Configuration Storage

  Configuration is stored in ETS for fast access and persistence across requests.
  Configuration survives process restarts but not server restarts.
  """

  use GenServer
  require Logger

  @type stub_name :: :availability | :wita | :payment
  @type scenario :: :express | :normal | :slow
  @type probability_key :: atom()
  @type config_value :: any()

  # Client API

  @doc """
  Start the ConfigManager GenServer.
  """
  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  @doc """
  Get the current scenario for a stub.

  Returns the active scenario (:express, :normal, or :slow).
  Defaults to :normal if not configured.
  """
  @spec get_scenario(stub_name()) :: scenario()
  def get_scenario(stub_name) do
    case :ets.lookup(:stub_config, {:scenario, stub_name}) do
      [{_key, scenario}] -> scenario
      [] -> :normal
    end
  end

  @doc """
  Set the scenario for a stub.

  Changes take effect immediately for all new requests.
  """
  @spec set_scenario(stub_name(), scenario()) :: :ok
  def set_scenario(stub_name, scenario)
      when scenario in [:express, :normal, :slow] do
    GenServer.call(__MODULE__, {:set_scenario, stub_name, scenario})
  end

  @doc """
  Get a probability value for a specific stub operation.

  Returns a float between 0.0 and 1.0.
  """
  @spec get_probability(stub_name(), probability_key()) :: float()
  def get_probability(stub_name, probability_key) do
    case :ets.lookup(:stub_config, {:probability, stub_name, probability_key}) do
      [{_key, value}] -> value
      [] -> default_probability(stub_name, probability_key)
    end
  end

  @doc """
  Set a probability value for a specific stub operation.

  Value must be between 0.0 and 1.0.
  """
  @spec set_probability(stub_name(), probability_key(), float()) :: :ok | {:error, :invalid_probability}
  def set_probability(stub_name, probability_key, value)
      when is_float(value) and value >= 0.0 and value <= 1.0 do
    GenServer.call(__MODULE__, {:set_probability, stub_name, probability_key, value})
  end

  def set_probability(_stub_name, _probability_key, _value) do
    {:error, :invalid_probability}
  end

  @doc """
  Get a generic configuration value.

  Useful for custom configuration options.
  """
  @spec get_config(stub_name(), atom()) :: config_value() | nil
  def get_config(stub_name, key) do
    case :ets.lookup(:stub_config, {:config, stub_name, key}) do
      [{_key, value}] -> value
      [] -> nil
    end
  end

  @doc """
  Set a generic configuration value.
  """
  @spec set_config(stub_name(), atom(), config_value()) :: :ok
  def set_config(stub_name, key, value) do
    GenServer.call(__MODULE__, {:set_config, stub_name, key, value})
  end

  @doc """
  Get all configuration for a stub.

  Returns a map with all configuration keys and values.
  """
  @spec get_all_config(stub_name()) :: map()
  def get_all_config(stub_name) do
    :ets.tab2list(:stub_config)
    |> Enum.filter(fn
      {{_type, ^stub_name}, _value} -> true
      {{_type, ^stub_name, _key}, _value} -> true
      _ -> false
    end)
    |> Enum.into(%{})
  end

  @doc """
  Reset all configuration to defaults.
  """
  @spec reset_all() :: :ok
  def reset_all do
    GenServer.call(__MODULE__, :reset_all)
  end

  @doc """
  Reset configuration for a specific stub.
  """
  @spec reset_stub(stub_name()) :: :ok
  def reset_stub(stub_name) do
    GenServer.call(__MODULE__, {:reset_stub, stub_name})
  end

  # Server Callbacks

  @impl true
  def init(_opts) do
    # Create ETS table for configuration storage
    :ets.new(:stub_config, [:named_table, :set, :public, read_concurrency: true])

    # Load default configuration
    load_defaults()

    Logger.info("[ConfigManager] Started with default configuration")
    {:ok, %{}}
  end

  @impl true
  def handle_call({:set_scenario, stub_name, scenario}, _from, state) do
    :ets.insert(:stub_config, {{:scenario, stub_name}, scenario})

    Logger.info("[ConfigManager] Set scenario for #{stub_name}: #{scenario}")
    {:reply, :ok, state}
  end

  @impl true
  def handle_call({:set_probability, stub_name, probability_key, value}, _from, state) do
    :ets.insert(:stub_config, {{:probability, stub_name, probability_key}, value})

    Logger.info("[ConfigManager] Set probability #{stub_name}.#{probability_key}: #{value}")
    {:reply, :ok, state}
  end

  @impl true
  def handle_call({:set_config, stub_name, key, value}, _from, state) do
    :ets.insert(:stub_config, {{:config, stub_name, key}, value})

    Logger.info("[ConfigManager] Set config #{stub_name}.#{key}: #{inspect(value)}")
    {:reply, :ok, state}
  end

  @impl true
  def handle_call(:reset_all, _from, state) do
    :ets.delete_all_objects(:stub_config)
    load_defaults()

    Logger.info("[ConfigManager] Reset all configuration to defaults")
    {:reply, :ok, state}
  end

  @impl true
  def handle_call({:reset_stub, stub_name}, _from, state) do
    # Delete all entries for this stub
    :ets.match_delete(:stub_config, {{:scenario, stub_name}, :_})
    :ets.match_delete(:stub_config, {{:probability, stub_name, :_}, :_})
    :ets.match_delete(:stub_config, {{:config, stub_name, :_}, :_})

    # Reload defaults for this stub
    load_stub_defaults(stub_name)

    Logger.info("[ConfigManager] Reset configuration for #{stub_name}")
    {:reply, :ok, state}
  end

  # Private Functions

  defp load_defaults do
    load_stub_defaults(:availability)
    load_stub_defaults(:wita)
    load_stub_defaults(:payment)
  end

  defp load_stub_defaults(:availability) do
    :ets.insert(:stub_config, {{:scenario, :availability}, :normal})
    :ets.insert(:stub_config, {{:probability, :availability, :success}, 0.95})
    :ets.insert(:stub_config, {{:probability, :availability, :vdsl_available}, 0.85})
    :ets.insert(:stub_config, {{:probability, :availability, :ftth_available}, 0.60})
    :ets.insert(:stub_config, {{:config, :availability, :cache_ttl_seconds}, 300})
  end

  defp load_stub_defaults(:wita) do
    :ets.insert(:stub_config, {{:scenario, :wita}, :normal})
    :ets.insert(:stub_config, {{:probability, :wita, :abm_v_success}, 0.98})
    :ets.insert(:stub_config, {{:probability, :wita, :abm_success}, 0.95})
    :ets.insert(:stub_config, {{:probability, :wita, :erlm_success}, 0.92})
    :ets.insert(:stub_config, {{:probability, :wita, :abbm_rejection}, 0.03})
    :ets.insert(:stub_config, {{:config, :wita, :webhook_retries}, 5})
  end

  defp load_stub_defaults(:payment) do
    :ets.insert(:stub_config, {{:scenario, :payment}, :normal})
    :ets.insert(:stub_config, {{:probability, :payment, :mandate_success}, 0.95})
    :ets.insert(:stub_config, {{:probability, :payment, :payment_success}, 0.92})
    :ets.insert(:stub_config, {{:probability, :payment, :mandate_failure}, 0.05})
    :ets.insert(:stub_config, {{:probability, :payment, :payment_failure}, 0.08})
    :ets.insert(:stub_config, {{:config, :payment, :business_day_mode}, true})
  end

  defp default_probability(:availability, :success), do: 0.95
  defp default_probability(:availability, :vdsl_available), do: 0.85
  defp default_probability(:availability, :ftth_available), do: 0.60
  defp default_probability(:wita, :abm_v_success), do: 0.98
  defp default_probability(:wita, :abm_success), do: 0.95
  defp default_probability(:wita, :erlm_success), do: 0.92
  defp default_probability(:wita, :abbm_rejection), do: 0.03
  defp default_probability(:payment, :mandate_success), do: 0.95
  defp default_probability(:payment, :payment_success), do: 0.92
  defp default_probability(:payment, :mandate_failure), do: 0.05
  defp default_probability(:payment, :payment_failure), do: 0.08
  defp default_probability(_stub, _key), do: 0.95
end
