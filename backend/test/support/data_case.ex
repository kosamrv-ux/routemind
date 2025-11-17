defmodule Routemind.DataCase do
  @moduledoc """
  This module defines the test case to be used by tests that operate on
  data (contexts, schemas) without going through the HTTP layer.
  """

  use ExUnit.CaseTemplate

  using do
    quote do
      alias Routemind.Repo
      import Ecto
      import Ecto.Changeset
      import Ecto.Query
      import Routemind.DataCase
      import Routemind.Factory
    end
  end

  setup tags do
    setup_sandbox(tags)
    :ok
  end

  def setup_sandbox(tags) do
    pid = Ecto.Adapters.SQL.Sandbox.start_owner!(Routemind.Repo, shared: not tags[:async])
    on_exit(fn -> Ecto.Adapters.SQL.Sandbox.stop_owner(pid) end)
  end

  @doc """
  A helper that transforms changeset errors into a map of messages.

    assert errors_on(changeset) == %{field: ["message"]}
  """
  def errors_on(changeset) do
    Ecto.Changeset.traverse_errors(changeset, fn {message, opts} ->
      Regex.replace(~r"%{(\w+)}", message, fn _, key ->
        opts |> Keyword.get(String.to_existing_atom(key), key) |> to_string()
      end)
    end)
  end
end
