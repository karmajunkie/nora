defmodule Nora.Mailer do
  @moduledoc """
  Mailer module for sending emails via Swoosh.
  """

  use Swoosh.Mailer, otp_app: :nora
end
