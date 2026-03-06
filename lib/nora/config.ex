defmodule Nora.Config do
  @moduledoc """
  Centralized configuration access for the Nora application.

  All configurable values should be accessed through this module
  rather than calling `Application.get_env/3` directly in business logic.
  """

  @doc "The assistant's display name."
  @spec assistant_name() :: String.t()
  def assistant_name, do: Application.get_env(:nora, :assistant_name, "Nora")

  @doc "The assistant's personality configuration."
  @spec personality() :: map()
  def personality, do: Application.get_env(:nora, :personality, %{})

  @doc "The configured LLM provider module."
  @spec llm_provider() :: module()
  def llm_provider, do: Application.get_env(:nora, :llm_provider)

  @doc "Approval timeout in seconds (default: 8 hours)."
  @spec approval_timeout() :: integer()
  def approval_timeout, do: Application.get_env(:nora, :approval_timeout, 28_800)

  @doc "Email polling interval in minutes."
  @spec email_poll_interval() :: integer()
  def email_poll_interval, do: Application.get_env(:nora, :email_poll_interval, 5)
end
