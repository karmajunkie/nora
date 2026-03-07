defmodule Nora.Approval do
  @moduledoc """
  Context module for approval record queries and persistence.

  Provides query functions for listing and filtering approvals,
  used by the dashboard to display approval queues and history.
  The Approval Manager GenServer handles the approval lifecycle
  (creation, response handling, callbacks), while this module
  provides read-only query access.
  """

  import Ecto.Query

  alias Nora.Approval.Approval, as: ApprovalSchema
  alias Nora.Repo

  # ── Public API ──────────────────────────────────────────────

  @doc """
  List approvals for a user with optional filters.

  ## Options

    * `:status` - Filter by approval status (e.g., `:pending`, `:approved`, `:rejected`)
    * `:agent` - Filter by agent name (e.g., `"calendar"`, `"tasks"`)

  Results are ordered by most recent first.
  """
  @spec list_approvals(integer(), keyword()) :: [ApprovalSchema.t()]
  def list_approvals(user_id, opts \\ []) do
    query =
      ApprovalSchema
      |> where([a], a.user_id == ^user_id)
      |> order_by([a], desc: a.inserted_at, desc: a.id)

    query =
      case Keyword.get(opts, :status) do
        nil -> query
        status -> where(query, [a], a.status == ^status)
      end

    query =
      case Keyword.get(opts, :agent) do
        nil -> query
        agent -> where(query, [a], a.agent == ^agent)
      end

    Repo.all(query)
  end

  @doc """
  List pending approvals for a user, ordered by oldest first.
  """
  @spec pending_for_user(integer()) :: [ApprovalSchema.t()]
  def pending_for_user(user_id) do
    ApprovalSchema
    |> where([a], a.user_id == ^user_id and a.status == :pending)
    |> order_by([a], asc: a.inserted_at)
    |> Repo.all()
  end
end
