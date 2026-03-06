defmodule NoraWeb.ErrorJSONTest do
  use NoraWeb.ConnCase, async: true

  test "renders 404" do
    assert NoraWeb.ErrorJSON.render("404.json", %{}) == %{errors: %{detail: "Not Found"}}
  end

  test "renders 500" do
    assert NoraWeb.ErrorJSON.render("500.json", %{}) ==
             %{errors: %{detail: "Internal Server Error"}}
  end
end
