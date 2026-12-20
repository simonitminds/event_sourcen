defmodule EventSursen.Repo do
  use Ecto.Repo,
    otp_app: :event_sursen,
    adapter: Ecto.Adapters.Postgres
end
