defmodule Nora.Repo do
  use Ecto.Repo,
    otp_app: :nora,
    adapter: Ecto.Adapters.SQLite3
end
