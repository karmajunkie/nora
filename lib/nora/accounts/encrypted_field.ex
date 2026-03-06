defmodule Nora.Accounts.EncryptedField do
  @moduledoc """
  Custom Ecto type that encrypts data at rest using AES-256-GCM.

  Values are encrypted before storage and decrypted on load.
  The encryption key is derived from the application's `:oauth_encryption_key` config.
  """

  use Ecto.Type

  @aad "NoraOAuthToken"

  # ── Ecto.Type callbacks ─────────────────────────────────────

  @impl true
  def type, do: :binary

  @impl true
  def cast(value) when is_binary(value), do: {:ok, value}
  def cast(nil), do: {:ok, nil}
  def cast(_), do: :error

  @impl true
  def dump(nil), do: {:ok, nil}

  def dump(value) when is_binary(value) do
    {:ok, encrypt(value)}
  end

  def dump(_), do: :error

  @impl true
  def load(nil), do: {:ok, nil}

  def load(ciphertext) when is_binary(ciphertext) do
    case decrypt(ciphertext) do
      {:ok, plaintext} -> {:ok, plaintext}
      :error -> :error
    end
  end

  def load(_), do: :error

  @impl true
  def equal?(a, b), do: a == b

  # ── Private ─────────────────────────────────────────────────

  defp encrypt(plaintext) do
    key = encryption_key()
    iv = :crypto.strong_rand_bytes(12)
    {ciphertext, tag} = :crypto.crypto_one_time_aead(:aes_256_gcm, key, iv, plaintext, @aad, true)
    iv <> tag <> ciphertext
  end

  defp decrypt(<<iv::binary-12, tag::binary-16, ciphertext::binary>>) do
    key = encryption_key()

    case :crypto.crypto_one_time_aead(:aes_256_gcm, key, iv, ciphertext, @aad, tag, false) do
      plaintext when is_binary(plaintext) -> {:ok, plaintext}
      :error -> :error
    end
  end

  defp decrypt(_), do: :error

  defp encryption_key do
    key = Application.get_env(:nora, :oauth_encryption_key)

    unless key && byte_size(key) == 32 do
      raise """
      Missing or invalid :oauth_encryption_key config.
      Generate one with: :crypto.strong_rand_bytes(32) |> Base.encode64()
      Then configure: config :nora, :oauth_encryption_key, Base.decode64!("...")
      """
    end

    key
  end
end
