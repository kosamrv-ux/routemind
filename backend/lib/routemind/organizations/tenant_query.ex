defmodule Routemind.Organizations.TenantQuery do
  @moduledoc """
  Helpers for scoping Ecto queries to the current organization.

  Usage:
      import Routemind.Organizations.TenantQuery

      Fleet
      |> for_org(org_id)
      |> where([f], f.active == true)
      |> Repo.all()
  """

  import Ecto.Query

  @doc "Scope any schema query to a specific org_id."
  def for_org(query, org_id) when is_binary(org_id) do
    where(query, [r], r.org_id == ^org_id)
  end

  @doc "Scope query to org from a map/struct with :id field."
  def for_org(query, %{id: org_id}), do: for_org(query, org_id)

  @doc """
  Assert the loaded record belongs to the given org.
  Returns {:ok, record} or {:error, :not_found} (we don't leak 403 vs 404 externally).
  """
  def assert_org(%{org_id: org_id} = record, org_id), do: {:ok, record}
  def assert_org(_, _), do: {:error, :not_found}

  @doc "Wrap a Repo.get/2 with org ownership check."
  def get_for_org(schema, id, org_id, repo \\ Routemind.Repo) do
    case repo.get(schema, id) do
      nil -> {:error, :not_found}
      record -> assert_org(record, org_id)
    end
  end
end
