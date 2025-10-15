defmodule StubsWeb.HealthController do
  use StubsWeb, :controller

  @moduledoc """
  Health check endpoint for monitoring and load balancers.

  Provides:
  - Basic liveness check (/api/health)
  - Detailed readiness check (/api/health/ready)
  """

  @doc """
  Basic health check - returns 200 OK if server is running.

  ## Response
  ```json
  {
    "status": "ok",
    "timestamp": "2025-10-15T15:45:00Z"
  }
  ```
  """
  def index(conn, _params) do
    json(conn, %{
      status: "ok",
      timestamp: DateTime.utc_now()
    })
  end

  @doc """
  Detailed readiness check - includes component health.

  Checks:
  - Database connectivity
  - Oban status
  - Framework components (ConfigManager, StateManager)

  ## Response
  ```json
  {
    "status": "ready",
    "components": {
      "database": "ok",
      "oban": "ok",
      "config_manager": "ok",
      "state_manager": "ok"
    },
    "timestamp": "2025-10-15T15:45:00Z"
  }
  ```
  """
  def ready(conn, _params) do
    components = %{
      database: check_database(),
      oban: check_oban(),
      config_manager: check_config_manager(),
      state_manager: check_state_manager()
    }

    all_healthy = Enum.all?(components, fn {_k, v} -> v == "ok" end)

    status = if all_healthy, do: "ready", else: "degraded"
    http_status = if all_healthy, do: 200, else: 503

    conn
    |> put_status(http_status)
    |> json(%{
      status: status,
      components: components,
      timestamp: DateTime.utc_now()
    })
  end

  # Private health check functions

  defp check_database do
    try do
      Stubs.Repo.query!("SELECT 1")
      "ok"
    rescue
      _ -> "error"
    end
  end

  defp check_oban do
    try do
      case Oban.check_queue(queue: :webhooks) do
        {:ok, _} -> "ok"
        _ -> "error"
      end
    rescue
      _ -> "error"
    end
  end

  defp check_config_manager do
    try do
      case Process.whereis(Stubs.Framework.ConfigManager) do
        nil -> "error"
        _pid -> "ok"
      end
    rescue
      _ -> "error"
    end
  end

  defp check_state_manager do
    try do
      case Process.whereis(Stubs.Framework.StateManager) do
        nil -> "error"
        _pid -> "ok"
      end
    rescue
      _ -> "error"
    end
  end
end
