defmodule Nora.Email.ActionItems do
  @moduledoc """
  Extracts actionable items from email messages using the LLM.

  Only processes Tier 1 and Tier 2 emails for cost optimization.
  Extracted items are stored on the message and can be proposed
  as tasks via the Tasks Agent.
  """

  alias Nora.Accounts.User
  alias Nora.Config
  alias Nora.Email
  alias Nora.Email.Message
  alias Nora.Tasks.Agent, as: TasksAgent

  require Logger

  @extractable_tiers [:"1", :"2"]

  @doc """
  Extract action items from an email message.

  Uses the standard LLM to identify actionable items from Tier 1 and Tier 2
  emails. Tier 3 and ignored emails are skipped for cost optimization.

  Returns `{:ok, items}` where items is a list of action item maps,
  or `{:error, reason}` on LLM failure.
  """
  @spec extract(User.t(), Message.t()) :: {:ok, [map()]} | {:error, term()}
  def extract(%User{} = _user, %Message{tier: tier}) when tier not in @extractable_tiers do
    {:ok, []}
  end

  def extract(%User{} = _user, %Message{} = message) do
    prompt = build_extraction_prompt(message)

    case Config.llm_provider().chat(prompt, []) do
      {:ok, response} ->
        items = parse_action_items(response)
        store_action_items(message, items)
        {:ok, items}

      {:error, _reason} = error ->
        error
    end
  end

  @doc """
  Propose extracted action items as tasks via the Tasks Agent.

  Each action item with a title is proposed as a task through the
  approval flow. Bills are marked with shared privacy tier.
  """
  @spec propose_tasks(User.t(), [map()]) :: :ok
  def propose_tasks(_user, []), do: :ok

  def propose_tasks(%User{} = user, items) do
    items
    |> Enum.filter(fn item -> item["title"] end)
    |> Enum.each(fn item -> propose_single_task(user, item) end)
  end

  defp propose_single_task(user, item) do
    task_attrs = %{
      "title" => item["title"],
      "due_date" => item["due_date"],
      "description" => "Extracted from email"
    }

    case TasksAgent.propose_create_task(user.id, task_attrs) do
      {:ok, _approval} -> :ok
      {:error, reason} -> Logger.warning("Failed to propose task: #{inspect(reason)}")
    end
  end

  # ── Private ────────────────────────────────────────────────

  defp build_extraction_prompt(message) do
    """
    You are an email action item extractor. Analyze this email and extract any actionable items.

    Return a JSON array of action items. Each item should have:
    - "title": a concise description of the action
    - "due_date": ISO 8601 date if mentioned (or null)
    - "is_bill": true if this is a bill or payment due

    If there are no action items, return an empty array: []

    From: #{message.from}
    Subject: #{message.subject || "(no subject)"}
    Content: #{message.snippet || "(no content)"}

    Extract action items as JSON:
    """
  end

  defp parse_action_items(response) do
    response
    |> String.trim()
    |> Jason.decode()
    |> case do
      {:ok, items} when is_list(items) -> items
      _ -> []
    end
  end

  defp store_action_items(message, items) do
    has_bill = Enum.any?(items, fn item -> item["is_bill"] == true end)

    action_data = %{
      "items" => items,
      "is_bill" => has_bill
    }

    case Email.update_message(message, %{action_items: action_data}) do
      {:ok, _updated} -> :ok
      {:error, reason} -> Logger.warning("Failed to store action items: #{inspect(reason)}")
    end
  end
end
