defmodule Nora.Email.Triage do
  @moduledoc """
  Email triage pipeline for classifying emails into tiers.

  The pipeline processes each email through multiple classification stages:

  1. **VIP check** — VIP senders get their configured tier override (default: Tier 1)
  2. **Sender cache check** — Previously classified senders use the cached tier
  3. **Gmail category pre-filter** — Promotions, Social, and Updates labels → Tier 3
  4. **LLM classification** — Unknown senders are classified by the triage LLM model

  After classification:
  - Tier 1 emails trigger an immediate SMS alert to the user
  - Tier 2 emails are flagged for inclusion in the morning briefing
  - The sender cache is updated with every classification
  """

  alias Nora.Accounts.User
  alias Nora.Channels.SMS
  alias Nora.Config
  alias Nora.Email
  alias Nora.Email.Message
  alias Nora.Email.SenderCache
  alias Nora.Email.VIP

  require Logger

  @gmail_low_priority_labels ~w(CATEGORY_PROMOTIONS CATEGORY_SOCIAL CATEGORY_UPDATES)

  @doc """
  Classify an email message through the triage pipeline.

  Takes a user and an unclassified message, determines the tier, updates
  the message in the database, caches the sender, and triggers any
  tier-specific actions (e.g., SMS for Tier 1).

  Returns `{:ok, updated_message}` or `{:error, reason}`.
  """
  @spec classify(User.t(), Message.t()) :: {:ok, Message.t()} | {:error, term()}
  def classify(%User{} = user, %Message{} = message) do
    sender = message.from

    with {:ok, tier} <- determine_tier(user.id, sender, message),
         {:ok, updated} <- finalize(message, tier) do
      SenderCache.put(user.id, sender, tier)
      handle_tier_action(user, updated)
      {:ok, updated}
    end
  end

  # ── Pipeline stages ─────────────────────────────────────────

  defp determine_tier(user_id, sender, message) do
    case check_vip(user_id, sender) do
      {:ok, _tier} = result -> result
      :not_vip -> check_cache_then_classify(user_id, sender, message)
    end
  end

  defp check_vip(user_id, sender) do
    case VIP.get_sender(user_id, sender) do
      %{tier_override: nil} -> {:ok, :"1"}
      %{tier_override: tier} -> {:ok, tier}
      nil -> :not_vip
    end
  end

  defp check_cache_then_classify(user_id, sender, message) do
    case SenderCache.get(user_id, sender) do
      {:ok, tier} -> {:ok, tier}
      :miss -> check_gmail_labels_then_llm(message)
    end
  end

  defp check_gmail_labels_then_llm(message) do
    label_ids = message.label_ids || []

    if Enum.any?(label_ids, &(&1 in @gmail_low_priority_labels)) do
      {:ok, :"3"}
    else
      classify_via_llm(message)
    end
  end

  defp classify_via_llm(message) do
    prompt = build_triage_prompt(message)

    case Config.llm_triage_provider().chat(prompt, model: Config.llm_triage_model()) do
      {:ok, response} ->
        {:ok, parse_tier(response)}

      {:error, _reason} = error ->
        error
    end
  end

  # ── Prompt building ──────────────────────────────────────────

  defp build_triage_prompt(message) do
    """
    You are an email triage assistant. Classify this email into one of these tiers:
    1 = Urgent/important — needs immediate attention
    2 = Relevant — should be included in daily briefing
    3 = Low priority — newsletters, promotions, routine updates
    ignored = Spam or completely irrelevant

    Respond with ONLY the tier number (1, 2, 3) or the word "ignored".

    From: #{message.from}
    Subject: #{message.subject || "(no subject)"}
    Preview: #{message.snippet || "(no preview)"}

    classify this email:
    """
  end

  defp parse_tier(response) do
    response
    |> String.trim()
    |> case do
      "1" -> :"1"
      "2" -> :"2"
      "3" -> :"3"
      "ignored" -> :ignored
      _ -> :"3"
    end
  end

  # ── Finalize & tier actions ─────────────────────────────────

  defp finalize(message, tier) do
    now = DateTime.utc_now(:second)
    Email.update_message(message, %{tier: tier, processed_at: now})
  end

  defp handle_tier_action(user, %Message{tier: :"1"} = message) do
    body = format_sms_alert(message)
    SMS.send_message(user.phone_number, body, [])
    broadcast_triaged(user, message)
  end

  defp handle_tier_action(user, %Message{tier: :"2"} = message) do
    broadcast_triaged(user, message)
  end

  defp handle_tier_action(_user, _message), do: :ok

  defp broadcast_triaged(user, message) do
    Phoenix.PubSub.broadcast(Nora.PubSub, "email:triaged", {:email_triaged, user, message})
  end

  defp format_sms_alert(message) do
    name = Config.assistant_name()
    subject = message.subject || "(no subject)"
    "#{name}: Urgent email from #{message.from} — #{subject}"
  end
end
