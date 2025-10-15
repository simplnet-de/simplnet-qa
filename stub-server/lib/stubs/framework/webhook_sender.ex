defmodule Stubs.Framework.WebhookSender do
  @moduledoc """
  Oban worker for async webhook delivery with exponential backoff.

  Handles reliable webhook delivery for stub events:
  - WITA order status changes (ABM, ERLM, ABBM)
  - GoCardless mandate/payment events
  - Custom webhook events

  Features:
  - Exponential backoff with configurable max retries
  - Request/response logging
  - Success/failure tracking
  - Webhook signature (HMAC-SHA256)

  ## Usage

      # Enqueue a webhook
      WebhookSender.send_webhook(%{
        url: "https://api.simplnet.de/webhooks/wita",
        payload: %{event: "order.activated", order_id: "ORDER-123"},
        event_type: "wita.erlm",
        max_attempts: 5
      })

  ## Configuration

  Configure in config/dev.exs:

      config :stubs, Stubs.Framework.WebhookSender,
        default_max_attempts: 5,
        signature_secret: "webhook_secret_key"
  """

  use Oban.Worker,
    queue: :webhooks,
    max_attempts: 5,
    priority: 1

  require Logger
  alias Stubs.Repo

  @type webhook_args :: %{
          url: String.t(),
          payload: map(),
          event_type: String.t(),
          max_attempts: pos_integer(),
          headers: map()
        }

  @doc """
  Enqueue a webhook for async delivery.

  ## Parameters
  - `url` - Webhook endpoint URL
  - `payload` - Event payload (will be JSON-encoded)
  - `event_type` - Type of event (e.g., "wita.abm", "payment.succeeded")
  - `max_attempts` - Maximum delivery attempts (defaults to 5)
  - `headers` - Additional HTTP headers (optional)

  ## Returns
  `{:ok, job}` or `{:error, changeset}`

  ## Examples

      WebhookSender.send_webhook(%{
        url: "https://api.simplnet.de/webhooks/wita",
        payload: %{
          event: "order.activated",
          order_id: "ORDER-123",
          line_id: "DEU.DTAG.12345"
        },
        event_type: "wita.erlm"
      })
  """
  @spec send_webhook(webhook_args()) :: {:ok, Oban.Job.t()} | {:error, Oban.Job.changeset()}
  def send_webhook(%{url: url, payload: payload, event_type: event_type} = args) do
    %{
      url: url,
      payload: payload,
      event_type: event_type,
      headers: Map.get(args, :headers, %{}),
      max_attempts: Map.get(args, :max_attempts, 5)
    }
    |> new()
    |> Oban.insert()
  end

  @doc """
  Oban worker perform callback.

  Executes the webhook HTTP request with signature and retries.
  """
  @impl Oban.Worker
  def perform(%Oban.Job{args: args, attempt: attempt}) do
    %{
      "url" => url,
      "payload" => payload,
      "event_type" => event_type,
      "headers" => headers
    } = args

    Logger.info("[WebhookSender] Sending #{event_type} webhook to #{url} (attempt #{attempt})")

    with :ok <- validate_url(url),
         {:ok, signature} <- generate_signature(payload),
         {:ok, response} <- send_http_request(url, payload, headers, signature) do
      log_success(url, event_type, response, attempt)
      :ok
    else
      {:error, reason} = error ->
        log_failure(url, event_type, reason, attempt)
        error
    end
  end

  # Private Functions

  defp validate_url(url) do
    uri = URI.parse(url)

    if uri.scheme in ["http", "https"] and uri.host do
      :ok
    else
      {:error, :invalid_url}
    end
  end

  defp generate_signature(payload) do
    secret = get_signature_secret()
    json_payload = Jason.encode!(payload)

    signature =
      :crypto.mac(:hmac, :sha256, secret, json_payload)
      |> Base.encode16(case: :lower)

    {:ok, signature}
  rescue
    e -> {:error, {:signature_generation_failed, e}}
  end

  defp send_http_request(url, payload, custom_headers, signature) do
    headers = [
      {"content-type", "application/json"},
      {"x-stub-signature", signature},
      {"x-stub-event", payload["event"] || "unknown"},
      {"user-agent", "SimplNet-Stub-Server/1.0"}
      | Map.to_list(custom_headers)
    ]

    body = Jason.encode!(payload)

    case Req.post(url, headers: headers, body: body) do
      {:ok, %{status: status} = response} when status in 200..299 ->
        {:ok, response}

      {:ok, %{status: status} = response} ->
        {:error, {:http_error, status, response.body}}

      {:error, reason} ->
        {:error, {:request_failed, reason}}
    end
  end

  defp log_success(url, event_type, response, attempt) do
    Logger.info(
      "[WebhookSender] ✅ Successfully sent #{event_type} to #{url} (attempt #{attempt}, status #{response.status})"
    )
  end

  defp log_failure(url, event_type, reason, attempt) do
    Logger.warning(
      "[WebhookSender] ❌ Failed to send #{event_type} to #{url} (attempt #{attempt}): #{inspect(reason)}"
    )
  end

  defp get_signature_secret do
    Application.get_env(:stubs, __MODULE__, [])
    |> Keyword.get(:signature_secret, "default_webhook_secret_change_in_production")
  end

  @doc """
  Get webhook delivery status for an event.

  Returns job status and attempt information.
  """
  @spec get_webhook_status(String.t()) :: {:ok, map()} | {:error, :not_found}
  def get_webhook_status(job_id) do
    case Repo.get(Oban.Job, job_id) do
      nil ->
        {:error, :not_found}

      job ->
        {:ok,
         %{
           id: job.id,
           state: job.state,
           attempt: job.attempt,
           max_attempts: job.max_attempts,
           scheduled_at: job.scheduled_at,
           attempted_at: job.attempted_at,
           completed_at: job.completed_at,
           discarded_at: job.discarded_at,
           errors: job.errors
         }}
    end
  end

  @doc """
  Cancel a pending webhook delivery.
  """
  @spec cancel_webhook(String.t()) :: {:ok, Oban.Job.t()} | {:error, term()}
  def cancel_webhook(job_id) do
    case Repo.get(Oban.Job, job_id) do
      nil -> {:error, :not_found}
      job -> Oban.cancel_job(job)
    end
  end

  @doc """
  Retry a failed webhook immediately.
  """
  @spec retry_webhook(String.t()) :: {:ok, Oban.Job.t()} | {:error, term()}
  def retry_webhook(job_id) do
    case Repo.get(Oban.Job, job_id) do
      nil ->
        {:error, :not_found}

      job ->
        job
        |> Oban.Job.changeset(%{
          state: "available",
          scheduled_at: DateTime.utc_now(),
          max_attempts: job.max_attempts + 1
        })
        |> Repo.update()
    end
  end
end
