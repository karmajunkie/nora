defmodule NoraWeb.DashboardLive do
  @moduledoc """
  Main authenticated dashboard for household members.

  Shows conversation history and provides a text input to chat
  with the assistant via the web. Messages are processed through
  the Orchestrator and persisted with channel `:web`.
  """

  use NoraWeb, :live_view

  alias Nora.Config
  alias Nora.Conversations
  alias Nora.Orchestrator.Orchestrator

  on_mount {NoraWeb.UserAuth, :ensure_authenticated}

  @impl true
  def mount(_params, _session, socket) do
    user = socket.assigns.current_scope.user

    conversations =
      Conversations.list_conversations_for_user(user.id)

    socket =
      socket
      |> assign(:assistant_name, Config.assistant_name())
      |> assign(:orchestrator, Orchestrator)
      |> assign(:sending, false)
      |> stream(:conversations, conversations)

    {:ok, socket}
  end

  @impl true
  def handle_event("send_message", %{"message" => message}, socket) when message != "" do
    user = socket.assigns.current_scope.user
    orchestrator = socket.assigns.orchestrator

    # Process through orchestrator
    {:ok, response} = Orchestrator.process_message(orchestrator, user.id, message, :web)

    # Persist both inbound and outbound
    {:ok, inbound} =
      Conversations.create_conversation(%{
        user_id: user.id,
        channel: :web,
        direction: :inbound,
        content: message,
        intent: serialize_intent(response.intent)
      })

    {:ok, outbound} =
      Conversations.create_conversation(%{
        user_id: user.id,
        channel: :web,
        direction: :outbound,
        content: response.text
      })

    socket =
      socket
      |> stream_insert(:conversations, inbound)
      |> stream_insert(:conversations, outbound)

    {:noreply, socket}
  end

  def handle_event("send_message", _params, socket) do
    {:noreply, socket}
  end

  @impl true
  def handle_info({:set_orchestrator, name}, socket) do
    {:noreply, assign(socket, :orchestrator, name)}
  end

  defp serialize_intent(nil), do: nil

  defp serialize_intent(intent) do
    %{
      domain: intent.domain,
      action: intent.action,
      entities: intent.entities,
      confidence: intent.confidence
    }
  end

  @nav_items [
    %{id: "nav-today", label: "Today", icon: "hero-calendar-days", href: "#"},
    %{id: "nav-meals", label: "Meals", icon: "hero-cake", href: "#"},
    %{id: "nav-family", label: "Family", icon: "hero-user-group", href: "#"},
    %{id: "nav-approvals", label: "Approvals", icon: "hero-check-circle", href: "#"},
    %{id: "nav-history", label: "History", icon: "hero-clock", href: "#"},
    %{id: "nav-preferences", label: "Preferences", icon: "hero-cog-6-tooth", href: "#"}
  ]

  @impl true
  def render(assigns) do
    assigns = assign(assigns, :nav_items, @nav_items)

    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="flex flex-col h-[calc(100vh-8rem)]">
        <%!-- Header with assistant name --%>
        <div class="flex items-center justify-between mb-4">
          <h1 class="text-2xl font-bold">{@assistant_name}</h1>
        </div>

        <%!-- Navigation shell --%>
        <nav class="flex gap-1 mb-4 overflow-x-auto pb-2">
          <.link
            :for={item <- @nav_items}
            id={item.id}
            href={item.href}
            class="btn btn-ghost btn-sm whitespace-nowrap"
          >
            <.icon name={item.icon} class="size-4" />
            <span class="hidden sm:inline">{item.label}</span>
          </.link>
        </nav>

        <%!-- Conversation area --%>
        <div
          id="conversations"
          phx-update="stream"
          class="flex-1 overflow-y-auto space-y-3 p-4 bg-base-200 rounded-box mb-4"
        >
          <div
            id="conversations-empty"
            class="hidden only:block text-center text-base-content/50 py-8"
          >
            No conversations yet. Send a message to get started!
          </div>
          <div
            :for={{dom_id, conversation} <- @streams.conversations}
            id={dom_id}
            class={[
              "chat",
              if(conversation.direction == :inbound, do: "chat-end", else: "chat-start")
            ]}
          >
            <div class={[
              "chat-bubble",
              if(conversation.direction == :inbound,
                do: "chat-bubble-primary",
                else: "chat-bubble-neutral"
              )
            ]}>
              {conversation.content}
            </div>
          </div>
        </div>

        <%!-- Message input form --%>
        <.form
          for={%{}}
          id="message-form"
          phx-submit="send_message"
          class="flex gap-2"
        >
          <input
            type="text"
            name="message"
            id="message-input"
            placeholder={"Message #{@assistant_name}..."}
            class="input input-bordered flex-1"
            autocomplete="off"
          />
          <button type="submit" class="btn btn-primary">
            <.icon name="hero-paper-airplane" class="size-5" />
            <span class="hidden sm:inline">Send</span>
          </button>
        </.form>
      </div>
    </Layouts.app>
    """
  end
end
