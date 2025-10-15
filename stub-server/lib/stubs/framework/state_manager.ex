defmodule Stubs.Framework.StateManager do
  @moduledoc """
  Generic state storage for stub workflows and entities.

  Provides ETS-backed state storage for:
  - WITA orders and their workflow state
  - GoCardless mandates and payments
  - Availability check cache
  - Custom stub state

  State is stored in memory (ETS) for fast access during development.
  For production, consider Ash Resources with PostgreSQL backend.

  ## Examples

      # Store WITA order state
      StateManager.put(:wita, "ORDER-123", %{
        state: :abm_pending,
        line_id: "DEU.DTAG.12345",
        created_at: DateTime.utc_now()
      })

      # Retrieve state
      StateManager.get(:wita, "ORDER-123")
      #=> {:ok, %{state: :abm_pending, ...}}

      # Update state
      StateManager.update(:wita, "ORDER-123", fn state ->
        %{state | state: :erlm_pending}
      end)

      # List all entities for a stub
      StateManager.list(:wita)
      #=> [{"ORDER-123", %{...}}, {"ORDER-456", %{...}}]
  """

  use GenServer
  require Logger

  @type stub_name :: atom()
  @type entity_id :: String.t()
  @type state :: map()

  # Client API

  @doc """
  Start the StateManager GenServer.
  """
  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  @doc """
  Store state for an entity.

  ## Parameters
  - `stub_name` - The stub identifier (:wita, :payment, :availability)
  - `entity_id` - Unique identifier for the entity
  - `state` - State data (any Elixir term)

  ## Returns
  `:ok`
  """
  @spec put(stub_name(), entity_id(), state()) :: :ok
  def put(stub_name, entity_id, state) when is_map(state) do
    # Add metadata
    enriched_state =
      state
      |> Map.put_new(:created_at, DateTime.utc_now())
      |> Map.put(:updated_at, DateTime.utc_now())

    :ets.insert(:stub_state, {{stub_name, entity_id}, enriched_state})
    Logger.debug("[StateManager] Stored state for #{stub_name}/#{entity_id}")
    :ok
  end

  @doc """
  Retrieve state for an entity.

  ## Returns
  `{:ok, state}` or `{:error, :not_found}`
  """
  @spec get(stub_name(), entity_id()) :: {:ok, state()} | {:error, :not_found}
  def get(stub_name, entity_id) do
    case :ets.lookup(:stub_state, {stub_name, entity_id}) do
      [{_key, state}] -> {:ok, state}
      [] -> {:error, :not_found}
    end
  end

  @doc """
  Update state for an entity using an update function.

  ## Parameters
  - `stub_name` - The stub identifier
  - `entity_id` - Entity identifier
  - `update_fun` - Function that receives current state and returns new state

  ## Returns
  `{:ok, new_state}` or `{:error, :not_found}`

  ## Examples

      StateManager.update(:wita, "ORDER-123", fn state ->
        %{state | status: :completed, completed_at: DateTime.utc_now()}
      end)
  """
  @spec update(stub_name(), entity_id(), (state() -> state())) ::
          {:ok, state()} | {:error, :not_found}
  def update(stub_name, entity_id, update_fun) when is_function(update_fun, 1) do
    case get(stub_name, entity_id) do
      {:ok, current_state} ->
        new_state =
          current_state
          |> update_fun.()
          |> Map.put(:updated_at, DateTime.utc_now())

        put(stub_name, entity_id, new_state)
        {:ok, new_state}

      error ->
        error
    end
  end

  @doc """
  Delete state for an entity.

  ## Returns
  `:ok`
  """
  @spec delete(stub_name(), entity_id()) :: :ok
  def delete(stub_name, entity_id) do
    :ets.delete(:stub_state, {stub_name, entity_id})
    Logger.debug("[StateManager] Deleted state for #{stub_name}/#{entity_id}")
    :ok
  end

  @doc """
  List all entities and their state for a stub.

  ## Returns
  List of `{entity_id, state}` tuples.
  """
  @spec list(stub_name()) :: [{entity_id(), state()}]
  def list(stub_name) do
    :ets.select(:stub_state, [
      {{{stub_name, :"$1"}, :"$2"}, [], [{{:"$1", :"$2"}}]}
    ])
  end

  @doc """
  Count entities for a stub.

  ## Returns
  Integer count.
  """
  @spec count(stub_name()) :: non_neg_integer()
  def count(stub_name) do
    :ets.select_count(:stub_state, [
      {{{stub_name, :_}, :_}, [], [true]}
    ])
  end

  @doc """
  Filter entities by a predicate function.

  ## Examples

      # Find all pending WITA orders
      StateManager.filter(:wita, fn {_id, state} ->
        state.status == :pending
      end)
  """
  @spec filter(stub_name(), ({entity_id(), state()} -> boolean())) :: [{entity_id(), state()}]
  def filter(stub_name, predicate) when is_function(predicate, 1) do
    stub_name
    |> list()
    |> Enum.filter(predicate)
  end

  @doc """
  Check if an entity exists.

  ## Returns
  `true` or `false`
  """
  @spec exists?(stub_name(), entity_id()) :: boolean()
  def exists?(stub_name, entity_id) do
    case get(stub_name, entity_id) do
      {:ok, _} -> true
      {:error, :not_found} -> false
    end
  end

  @doc """
  Clear all state for a stub (useful for testing).

  ## Returns
  `:ok`
  """
  @spec clear(stub_name()) :: :ok
  def clear(stub_name) do
    :ets.match_delete(:stub_state, {{stub_name, :_}, :_})
    Logger.info("[StateManager] Cleared all state for #{stub_name}")
    :ok
  end

  @doc """
  Clear all state (all stubs).

  ## Returns
  `:ok`
  """
  @spec clear_all() :: :ok
  def clear_all do
    :ets.delete_all_objects(:stub_state)
    Logger.info("[StateManager] Cleared all state")
    :ok
  end

  @doc """
  Get statistics for a stub.

  Returns count and age information.
  """
  @spec stats(stub_name()) :: map()
  def stats(stub_name) do
    entities = list(stub_name)
    count = length(entities)

    ages =
      entities
      |> Enum.map(fn {_id, state} ->
        DateTime.diff(DateTime.utc_now(), state.created_at, :second)
      end)

    %{
      count: count,
      oldest_seconds: if(count > 0, do: Enum.max(ages), else: 0),
      newest_seconds: if(count > 0, do: Enum.min(ages), else: 0),
      average_age_seconds: if(count > 0, do: div(Enum.sum(ages), count), else: 0)
    }
  end

  # Server Callbacks

  @impl true
  def init(_opts) do
    # Create ETS table for state storage
    :ets.new(:stub_state, [
      :named_table,
      :set,
      :public,
      read_concurrency: true,
      write_concurrency: true
    ])

    Logger.info("[StateManager] Started with ETS-backed storage")
    {:ok, %{}}
  end
end
