defmodule Routemind.Auth.AccountsTest do
  use Routemind.DataCase, async: true

  alias Routemind.Auth.{Accounts, User}

  # ── Fixtures ──────────────────────────────────────────────────────────────

  defp valid_attrs(overrides \\ %{}) do
    Map.merge(
      %{
        "email" => "dispatcher_#{System.unique_integer()}@fleet.com",
        "password" => "SecurePass123!",
        "first_name" => "Jane",
        "last_name" => "Doe",
        "role" => "dispatcher"
      },
      overrides
    )
  end

  # ── User.registration_changeset tests ─────────────────────────────────────

  describe "User.registration_changeset/2" do
    test "valid attributes produce a valid changeset" do
      cs = User.registration_changeset(%User{}, valid_attrs())
      assert cs.valid?
    end

    test "requires email" do
      cs = User.registration_changeset(%User{}, valid_attrs() |> Map.delete("email"))
      assert {:email, _} = hd(cs.errors)
    end

    test "rejects malformed email" do
      cs = User.registration_changeset(%User{}, valid_attrs(%{"email" => "not-an-email"}))
      refute cs.valid?
      assert cs.errors[:email]
    end

    test "requires password of at least 10 characters" do
      cs = User.registration_changeset(%User{}, valid_attrs(%{"password" => "short"}))
      refute cs.valid?
      assert cs.errors[:password]
    end

    test "rejects invalid role" do
      cs = User.registration_changeset(%User{}, valid_attrs(%{"role" => "superuser"}))
      refute cs.valid?
    end

    test "hashes password before insert" do
      cs = User.registration_changeset(%User{}, valid_attrs())
      assert cs.changes[:password_hash]
      refute cs.changes[:password_hash] == valid_attrs()["password"]
    end

    test "does not store plain-text password" do
      cs = User.registration_changeset(%User{}, valid_attrs())
      refute cs.changes[:password]
    end
  end

  # ── Accounts context tests ────────────────────────────────────────────────

  describe "register_user/1" do
    test "inserts a new user with hashed password" do
      attrs = valid_attrs()
      assert {:ok, user} = Accounts.register_user(attrs)
      assert user.email == attrs["email"]
      assert user.first_name == "Jane"
      assert user.role == :dispatcher
      assert is_nil(user.password)
      refute is_nil(user.password_hash)
    end

    test "returns error changeset for duplicate email" do
      attrs = valid_attrs()
      assert {:ok, _} = Accounts.register_user(attrs)
      assert {:error, cs} = Accounts.register_user(attrs)
      assert cs.errors[:email]
    end
  end

  describe "authenticate/2" do
    test "returns {:ok, user} for valid credentials" do
      attrs = valid_attrs()
      {:ok, user} = Accounts.register_user(attrs)

      assert {:ok, authed} = Accounts.authenticate(attrs["email"], attrs["password"])
      assert authed.id == user.id
    end

    test "returns {:error, :invalid_credentials} for wrong password" do
      attrs = valid_attrs()
      Accounts.register_user(attrs)

      assert {:error, :invalid_credentials} =
               Accounts.authenticate(attrs["email"], "wrongpassword!")
    end

    test "returns {:error, :invalid_credentials} for unknown email" do
      assert {:error, :invalid_credentials} =
               Accounts.authenticate("nobody@fleet.com", "password123!")
    end

    test "is case-insensitive for email lookup" do
      attrs = valid_attrs(%{"email" => "dispatch@fleet.com"})
      {:ok, _} = Accounts.register_user(attrs)

      assert {:ok, _} = Accounts.authenticate("DISPATCH@FLEET.COM", attrs["password"])
    end
  end

  describe "update_user/2" do
    test "updates first_name and last_name" do
      {:ok, user} = Accounts.register_user(valid_attrs())
      assert {:ok, updated} = Accounts.update_user(user, %{"first_name" => "John", "last_name" => "Smith"})
      assert updated.first_name == "John"
      assert updated.last_name == "Smith"
    end
  end

  describe "deactivate_user/1" do
    test "sets active to false" do
      {:ok, user} = Accounts.register_user(valid_attrs())
      assert {:ok, deactivated} = Accounts.deactivate_user(user)
      refute deactivated.active
    end

    test "deactivated user cannot authenticate" do
      attrs = valid_attrs()
      {:ok, user} = Accounts.register_user(attrs)
      Accounts.deactivate_user(user)

      assert {:error, :invalid_credentials} =
               Accounts.authenticate(attrs["email"], attrs["password"])
    end
  end
end
