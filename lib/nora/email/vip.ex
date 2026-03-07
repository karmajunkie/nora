defmodule Nora.Email.VIP do
  @moduledoc """
  CRUD operations for VIP email senders.

  VIP senders receive automatic tier classification without LLM analysis.
  This module manages the per-user VIP list.
  """

  import Ecto.Query

  alias Nora.Email.VipSender
  alias Nora.Repo

  @doc "Add a VIP sender for a user."
  @spec add_sender(integer(), map()) :: {:ok, VipSender.t()} | {:error, Ecto.Changeset.t()}
  def add_sender(user_id, attrs) do
    %VipSender{}
    |> VipSender.changeset(Map.put(attrs, :user_id, user_id))
    |> Repo.insert()
  end

  @doc "List all VIP senders for a user."
  @spec list_senders(integer()) :: [VipSender.t()]
  def list_senders(user_id) do
    VipSender
    |> where([v], v.user_id == ^user_id)
    |> order_by([v], asc: v.email_address)
    |> Repo.all()
  end

  @doc "Get a VIP sender by user_id and email address."
  @spec get_sender(integer(), String.t()) :: VipSender.t() | nil
  def get_sender(user_id, email_address) do
    VipSender
    |> where([v], v.user_id == ^user_id and v.email_address == ^email_address)
    |> Repo.one()
  end

  @doc "Remove a VIP sender by user_id and email address."
  @spec remove_sender(integer(), String.t()) :: {:ok, VipSender.t()} | {:error, :not_found}
  def remove_sender(user_id, email_address) do
    case get_sender(user_id, email_address) do
      nil -> {:error, :not_found}
      sender -> Repo.delete(sender)
    end
  end

  @doc "Check if an email address is a VIP sender for a user."
  @spec vip?(integer(), String.t()) :: boolean()
  def vip?(user_id, email_address) do
    VipSender
    |> where([v], v.user_id == ^user_id and v.email_address == ^email_address)
    |> Repo.exists?()
  end
end
