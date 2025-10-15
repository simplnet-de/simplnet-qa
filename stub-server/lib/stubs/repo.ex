defmodule Stubs.Repo do
  use Ecto.Repo,
    otp_app: :stubs,
    adapter: Ecto.Adapters.Postgres
end
