defmodule Nora.LifeAdmin.NudgeWorker do
  @moduledoc """
  Oban worker that evaluates LifeAdmin items and sends nudge reminders
  via SMS at appropriate intervals.

  Runs hourly. Items approaching their deadline receive more frequent
  and urgent nudges (escalation).

  Escalation tiers:
  - More than 7 days out: no nudge (too early)
  - 3–7 days out: nudge once per day
  - 1–3 days out: nudge every 6 hours
  - Less than 1 day out: nudge every hour (urgent)
  """

  use Oban.Worker,
    queue: :life_admin,
    max_attempts: 3

  alias Nora.Channels.SMS
  alias Nora.Config
  alias Nora.LifeAdmin

  require Logger

  @impl Oban.Worker
  @doc "Evaluate all active LifeAdmin items and send appropriate nudges."
  @spec perform(Oban.Job.t()) :: :ok
  def perform(%Oban.Job{}) do
    LifeAdmin.expire_overdue_items()

    items = LifeAdmin.items_needing_nudge()
    now = DateTime.utc_now(:second)

    Enum.each(items, fn item ->
      if should_nudge?(item, now) do
        send_nudge(item, now)
      end
    end)

    :ok
  end

  # ── Private ────────────────────────────────────────────

  @doc false
  @spec should_nudge?(LifeAdmin.Item.t(), DateTime.t()) :: boolean()
  def should_nudge?(item, now) do
    hours_until = hours_until_deadline(item.deadline, now)

    cond do
      hours_until > 168 -> false
      hours_until > 72 -> hours_since_last_nudge(item, now) >= 24
      hours_until > 24 -> hours_since_last_nudge(item, now) >= 6
      hours_until > 0 -> hours_since_last_nudge(item, now) >= 1
      true -> false
    end
  end

  defp hours_until_deadline(deadline, now) do
    DateTime.diff(deadline, now, :hour)
  end

  defp hours_since_last_nudge(item, now) do
    last_nudge = parse_last_nudge(item.escalation_rules)

    case last_nudge do
      nil -> :infinity
      dt -> DateTime.diff(now, dt, :hour)
    end
  end

  defp parse_last_nudge(nil), do: nil

  defp parse_last_nudge(rules_json) do
    case Jason.decode(rules_json) do
      {:ok, %{"last_nudge_at" => ts}} when is_binary(ts) ->
        case DateTime.from_iso8601(ts) do
          {:ok, dt, _} -> dt
          _ -> nil
        end

      _ ->
        nil
    end
  end

  defp send_nudge(item, now) do
    user = item.assigned_user
    hours_until = hours_until_deadline(item.deadline, now)
    urgency = urgency_label(hours_until)
    name = Config.assistant_name()

    body =
      "#{name}: #{urgency}#{item.description}" <>
        deadline_text(item.deadline)

    case SMS.send_message(user.phone_number, body, []) do
      {:ok, _} ->
        update_last_nudge(item, now)

      {:error, reason} ->
        Logger.warning("Failed to send LifeAdmin nudge for item #{item.id}: #{inspect(reason)}")
    end
  end

  defp urgency_label(hours) when hours <= 24, do: "[URGENT] "
  defp urgency_label(hours) when hours <= 72, do: "[Reminder] "
  defp urgency_label(_hours), do: ""

  defp deadline_text(nil), do: ""

  defp deadline_text(deadline) do
    date_str = Calendar.strftime(deadline, "%b %d")
    " (due #{date_str})"
  end

  defp update_last_nudge(item, now) do
    existing =
      case item.escalation_rules do
        nil -> %{}
        json -> Jason.decode!(json)
      end

    updated = Map.put(existing, "last_nudge_at", DateTime.to_iso8601(now))

    LifeAdmin.update_item(item, %{escalation_rules: Jason.encode!(updated)})
  end
end
