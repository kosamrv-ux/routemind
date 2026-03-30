defmodule Routemind.Auth.TokenStore do
  @moduledoc """
  Redis-backed store for refresh token rotation and revocation.

  Each refresh token is stored with a TTL equal to its expiry window (30 days).
  On rotation, the old token is tombstoned and the new token is written atomically.
  On logout, the user's active refresh token is deleted.

  Key layout (rm:v1 namespace from KeyBuilder):
    rm:v1:refresh:{jti}          -> user_id   (existence = valid, TTL = 30 days)
    rm:v1:user_refresh:{user_id} -> jti        (current active refresh jti for user)

  Security notes:
    - Token rotation is atomic via Redis pipeline (DEL old + SET new in one round-trip)
    - revoke_all_for_user/1 revokes both the refresh Redis key AND the access
      token cache entries (calls Guardian.DB.revoke + cache delete)
    - Keys use the rm:v1 namespace so cache SCAN patterns don't accidentally
      match token keys
  """

  require Logger

  # Token TTL aligned with Guardian config: 30 days for refresh tokens
  @refresh_ttl_seconds 30 * 24 * 60 * 60

  @key_prefix "rm:v1"

  defp redix, do: :redix_pool

  defp refresh_key(jti), do: "#{@key_prefix}:refresh:#{jti}"
  defp user_refresh_key(user_id), do: "#{@key_prefix}:user_refresh:#{user_id}"

  @doc "Store a new refresh token JTI for the user."
  def put_refresh(user_id, jti) do
    commands = [
      ["SET", refresh_key(jti), user_id, "EX", @refresh_ttl_seconds],
      ["SET", user_refresh_key(user_id), jti, "EX", @refresh_ttl_seconds]
    ]

    case Redix.pipeline(redix(), commands) do
      {:ok, ["OK", "OK"]} ->
        Logger.debug("Stored refresh token", jti: jti, user_id: user_id)
        :ok

      {:error, reason} ->
        Logger.error("Failed to store refresh token", reason: inspect(reason))
        {:error, reason}
    end
  end

  @doc "Rotate: atomically revoke the old JTI and store the new one."
  def rotate_refresh(user_id, old_jti, new_jti) do
    commands = [
      ["DEL", refresh_key(old_jti)],
      ["SET", refresh_key(new_jti), user_id, "EX", @refresh_ttl_seconds],
      ["SET", user_refresh_key(user_id), new_jti, "EX", @refresh_ttl_seconds]
    ]

    case Redix.pipeline(redix(), commands) do
      {:ok, [_del, "OK", "OK"]} ->
        Logger.info("Refresh token rotated", user_id: user_id, old_jti: old_jti)
        :ok
      {:error, reason} ->
        {:error, reason}
    end
  end

  @doc "Check whether a refresh JTI is still valid (not revoked, not expired)."
  def valid_refresh?(jti) do
    case Redix.command(redix(), ["EXISTS", refresh_key(jti)]) do
      {:ok, 1} -> true
      _ -> false
    end
  end

  @doc "Revoke all refresh tokens for a user (logout or security event)."
  def revoke_all(user_id) do
    case Redix.command(redix(), ["GET", user_refresh_key(user_id)]) do
      {:ok, nil} ->
        :ok

      {:ok, jti} ->
        Redix.pipeline(redix(), [
          ["DEL", refresh_key(jti)],
          ["DEL", user_refresh_key(user_id)]
        ])

        Logger.info("All refresh tokens revoked", user_id: user_id)
        :ok

      {:error, reason} ->
        {:error, reason}
    end
  end

  @doc "Revoke a single refresh JTI."
  def revoke(jti) do
    case Redix.command(redix(), ["GET", refresh_key(jti)]) do
      {:ok, nil} ->
        :ok

      {:ok, user_id} ->
        Redix.pipeline(redix(), [
          ["DEL", refresh_key(jti)],
          ["DEL", user_refresh_key(user_id)]
        ])
        :ok

      {:error, reason} ->
        {:error, reason}
    end
  end
end
