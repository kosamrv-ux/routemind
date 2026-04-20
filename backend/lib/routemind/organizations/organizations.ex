defmodule Routemind.Organizations do
  @moduledoc """
  Context for organization/workspace management.
  All tenant-scoped queries route through here to ensure org_id is always applied.
  """

  import Ecto.Query
  alias Routemind.Repo
  alias Routemind.Organizations.Organization

  @doc "Create a new organization. Generates slug from name if not provided."
  def create_organization(attrs) do
    attrs = maybe_generate_slug(attrs)

    %Organization{}
    |> Organization.changeset(attrs)
    |> Repo.insert()
  end

  @doc "Fetch org by id. Returns {:ok, org} or {:error, :not_found}."
  def get_organization(id) do
    case Repo.get(Organization, id) do
      nil -> {:error, :not_found}
      org -> {:ok, org}
    end
  end

  def get_organization!(id), do: Repo.get!(Organization, id)

  def get_by_slug(slug) do
    case Repo.get_by(Organization, slug: slug) do
      nil -> {:error, :not_found}
      org -> {:ok, org}
    end
  end

  def update_organization(%Organization{} = org, attrs) do
    org
    |> Organization.changeset(attrs)
    |> Repo.update()
  end

  @doc """
  List all organizations with optional filters.
  Admin use only — not exposed through user-facing API.
  """
  def list_organizations(opts \\ []) do
    plan = Keyword.get(opts, :plan)
    limit = Keyword.get(opts, :limit, 100)

    Organization
    |> maybe_filter_plan(plan)
    |> order_by([o], o.inserted_at)
    |> limit(^limit)
    |> Repo.all()
  end

  @doc "Return member count for an org."
  def member_count(%Organization{id: org_id}) do
    from(u in Routemind.Auth.User,
      where: u.org_id == ^org_id and not is_nil(u.confirmed_at),
      select: count(u.id)
    )
    |> Repo.one()
  end

  # ── Private ──────────────────────────────────────────────────────────────

  defp maybe_filter_plan(query, nil), do: query
  defp maybe_filter_plan(query, plan), do: where(query, [o], o.plan == ^plan)

  defp maybe_generate_slug(%{"slug" => s} = attrs) when is_binary(s) and s != "", do: attrs
  defp maybe_generate_slug(%{slug: s} = attrs) when is_binary(s) and s != "", do: attrs

  defp maybe_generate_slug(%{"name" => name} = attrs) do
    Map.put(attrs, "slug", slugify(name))
  end

  defp maybe_generate_slug(%{name: name} = attrs) do
    Map.put(attrs, :slug, slugify(name))
  end

  defp maybe_generate_slug(attrs), do: attrs

  defp slugify(name) do
    name
    |> String.downcase()
    |> String.replace(~r/[^a-z0-9\s\-]/, "")
    |> String.replace(~r/\s+/, "-")
    |> String.slice(0, 64)
  end
end
