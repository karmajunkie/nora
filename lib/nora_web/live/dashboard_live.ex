defmodule NoraWeb.DashboardLive do
  @moduledoc """
  Main authenticated dashboard for household members.

  This is the primary interface for interacting with the assistant.
  """

  use NoraWeb, :live_view

  on_mount {NoraWeb.UserAuth, :ensure_authenticated}

  @impl true
  def mount(_params, _session, socket) do
    {:ok, socket}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <.header>
        Dashboard
        <:subtitle>
          Welcome back, {@current_scope.user.email}
        </:subtitle>
      </.header>
    </Layouts.app>
    """
  end
end
