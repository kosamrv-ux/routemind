defmodule Routemind.Repo do
  use Ecto.Repo,
    otp_app: :routemind,
    adapter: Ecto.Adapters.Postgres
end

defmodule Routemind.PostgresTypes do
  Postgrex.Types.define(
    Routemind.PostgresTypes,
    [Geo.PostGIS.Extension | Postgrex.DefaultTypes.types()],
    json: Jason
  )
end
