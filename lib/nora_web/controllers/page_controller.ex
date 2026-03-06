defmodule NoraWeb.PageController do
  use NoraWeb, :controller

  def home(conn, _params) do
    render(conn, :home)
  end
end
