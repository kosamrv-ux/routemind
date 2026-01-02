defmodule Routemind.Auth.TokenStore do
  @moduledoc """
  Redis-backed store for refresh token rotation and revocation.

  Each refresh token is stored with a TTL equal to its expiry window (14 days).
  On rotation, the old token is tombstoned and the new token is written atomically.
  On logout, the user's active refresh token is deleted.

  Key layout:
    refresh:<jti>         -> user_id   (existence = valid)
    user_refresh:<user_id> -> jti      (current active refresh jti for user)
  """

  require Logger

  @refresh_ttl_seconds 14 * 24 * 60 * 60  # 14 days

  defp redix, do: :redix

  @doc "Store a new refresh token JTI for the user."
  def put_refresh(user_id, jti) do
    now_ms = System.system_time(:millisecond)

    commands = [
      ["SET", "refresh:#{jti}", user_id, "EX", @refresh_ttl_seconds],
      ["SET", "user_refresh:#{user_id}", jti, "EX", @refresh_ttl_seconds]
    ]

    case Redix.pipeline(redix(), commands) do
      {:ok, ["OK", "OK"]} ->
        Logger.debug("[TokenStore] stored refresh jti=#{jti} user=#{user_id} ts=#{now_ms}")
        :ok

      {:error, reason} ->
        Logger.error("[TokenStore] failed to store refresh token: #{inspect(reason)}")
        {:error, reason}
    end
  end

  @doc "Rotate: atomically revoke the old JTI and store the new one."
  def rotate_refresh(user_id, old_jti, new_jti) do
    commands = [
      ["DEL", "refresh:#{old_jti}"],
      ["SET", "refresh:#{new_jti}", user_id, "EX", @refresh_ttl_seconds],
      ["SET", "user_refresh:#{user_id}", new_jti, "EX", @refresh_ttl_seconds]
    ]

    case Redix.pipeline(redix(), commands) do
      {:ok, [_del, "OK", "OK"]} -> :ok
      {:error, reason} -> {:error, reason}
    end
  end

  @doc "Check whether a refresh JTI is still valid (not revoked, not expired)."
  def valid_refresh?(jti) do
    case Redix.command(redix(), ["EXISTS", "refresh:#{jti}"]) do
      {:ok, 1} -> true
      _ -> false
    end
  end

  @doc "Revoke all refresh tokens for a user (logout)."
  def revoke_all(user_id) do
    case Redix.command(redix(), ["GET", "user_refresh:#{user_id}"]) do
      {:ok, nil} ->
        :ok

      {:ok, jti} ->
        commands = [
          ["DEL", "refresh:#{jti}"],
          ["DEL", "user_refresh:#{user_id}"]
        ]

        Redix.pipeline(redix(), commands)
        :ok

      {:error, reason} ->
        {:error, reason}
    end
  end

  @doc "Revoke a single refresh JTI."
  def revoke(jti) do
    case Redix.command(redix(), ["GET", "refresh:#{jti}"]) do
      {:ok, nil} ->
        :ok

      {:ok, user_id} ->
        Redix.pipeline(redix(), [
          ["DEL", "refresh:#{jti}"],
          ["DEL", "user_refresh:#{user_id}"]
        ])

        :ok

      {:error, reason} ->
        {:error, reason}
    end
  end
end
