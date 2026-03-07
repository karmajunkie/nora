defmodule NoraWeb.SetupWizardLiveTest do
  use NoraWeb.ConnCase

  import Phoenix.LiveViewTest

  alias Nora.Settings

  describe "setup wizard access" do
    test "shows wizard when no users exist", %{conn: conn} do
      {:ok, _view, html} = live(conn, ~p"/setup")
      assert html =~ "Setup Wizard"
      assert html =~ "Assistant Name"
    end

    test "redirects to login when setup is already complete", %{conn: conn} do
      Nora.AccountsFixtures.user_fixture()
      result = live(conn, ~p"/setup")
      assert {:error, {:live_redirect, %{to: "/users/log-in"}}} = result
    end
  end

  describe "step 1 - assistant config" do
    test "renders step 1 with assistant name field", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/setup")
      assert has_element?(view, "#setup-wizard-form")
      assert has_element?(view, "#setup_assistant_name")
    end

    test "validates step 1 and moves to step 2", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/setup")

      view
      |> form("#setup-wizard-form", %{
        "setup" => %{
          "assistant_name" => "MyAssistant",
          "personality_tone" => "warm",
          "personality_humor" => "light"
        }
      })
      |> render_submit()

      assert has_element?(view, "#step-2-heading")
    end
  end

  describe "step 2 - household members" do
    setup %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/setup")
      go_to_step(view, 2)
      %{view: view}
    end

    test "renders household member form fields", %{view: view} do
      assert has_element?(view, "#step-2-heading")
      assert has_element?(view, "#setup_members_0_email")
    end

    test "shows error when submitting empty members", %{view: view} do
      view
      |> form("#setup-wizard-form", %{"setup" => %{}})
      |> render_submit()

      html = render(view)
      assert html =~ "at least one household member"
    end
  end

  describe "step 3 - API keys" do
    setup %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/setup")
      go_to_step(view, 3)
      %{view: view}
    end

    test "renders API key fields", %{view: view} do
      assert has_element?(view, "#step-3-heading")
      assert has_element?(view, "#setup_llm_provider")
    end
  end

  describe "step 4 - integrations" do
    setup %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/setup")
      go_to_step(view, 4)
      %{view: view}
    end

    test "renders integration fields (optional)", %{view: view} do
      assert has_element?(view, "#step-4-heading")
    end
  end

  describe "step 5 - family members" do
    setup %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/setup")
      go_to_step(view, 5)
      %{view: view}
    end

    test "renders family member fields", %{view: view} do
      assert has_element?(view, "#step-5-heading")
    end
  end

  describe "step 6 - VIP senders" do
    setup %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/setup")
      go_to_step(view, 6)
      %{view: view}
    end

    test "renders VIP sender fields", %{view: view} do
      assert has_element?(view, "#step-6-heading")
    end
  end

  describe "step 7 - briefing & location" do
    setup %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/setup")
      go_to_step(view, 7)
      %{view: view}
    end

    test "renders briefing time and location fields", %{view: view} do
      assert has_element?(view, "#step-7-heading")
    end
  end

  describe "completing the wizard" do
    test "creates user accounts and stores config on final submit", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/setup")

      # Step 1: Assistant config
      view
      |> form("#setup-wizard-form", %{
        "setup" => %{
          "assistant_name" => "TestBot",
          "personality_tone" => "warm",
          "personality_humor" => "light"
        }
      })
      |> render_submit()

      # Step 2: Household member
      view
      |> form("#setup-wizard-form", %{
        "setup" => %{
          "members" => %{
            "0" => %{
              "email" => "admin@example.com",
              "password" => "password123456",
              "phone_number" => "+15551234567",
              "timezone" => "America/New_York"
            }
          }
        }
      })
      |> render_submit()

      # Step 3: API keys
      view
      |> form("#setup-wizard-form", %{
        "setup" => %{
          "llm_provider" => "anthropic",
          "llm_api_key" => "sk-test-key-123456"
        }
      })
      |> render_submit()

      # Step 4: Integrations (skip, all optional)
      view
      |> form("#setup-wizard-form", %{"setup" => %{}})
      |> render_submit()

      # Step 5: Family members (skip)
      view
      |> form("#setup-wizard-form", %{"setup" => %{}})
      |> render_submit()

      # Step 6: VIP senders (skip)
      view
      |> form("#setup-wizard-form", %{"setup" => %{}})
      |> render_submit()

      # Step 7: Briefing & location — final submit
      view
      |> form("#setup-wizard-form", %{
        "setup" => %{
          "location_name" => "New York, NY",
          "location_lat" => "40.7128",
          "location_lon" => "-74.006"
        }
      })
      |> render_submit()

      # Should redirect to login page after setup
      assert_redirect(view, ~p"/users/log-in")

      # Verify user was created
      assert Settings.setup_completed?()

      # Verify config was stored
      assert Settings.get("assistant_name") == "TestBot"
    end
  end

  # Helper to navigate to a specific step by submitting previous steps with minimal data
  defp go_to_step(view, target_step) when target_step > 1 do
    # Step 1
    view
    |> form("#setup-wizard-form", %{
      "setup" => %{
        "assistant_name" => "Nora",
        "personality_tone" => "warm",
        "personality_humor" => "light"
      }
    })
    |> render_submit()

    if target_step > 2 do
      # Step 2
      view
      |> form("#setup-wizard-form", %{
        "setup" => %{
          "members" => %{
            "0" => %{
              "email" => "test@example.com",
              "password" => "password123456",
              "phone_number" => "+15551234567",
              "timezone" => "America/New_York"
            }
          }
        }
      })
      |> render_submit()
    end

    if target_step > 3 do
      # Step 3: API keys
      view
      |> form("#setup-wizard-form", %{
        "setup" => %{
          "llm_provider" => "mock",
          "llm_api_key" => ""
        }
      })
      |> render_submit()
    end

    if target_step > 4 do
      # Step 4: Integrations (skip)
      view
      |> form("#setup-wizard-form", %{"setup" => %{}})
      |> render_submit()
    end

    if target_step > 5 do
      # Step 5: Family (skip)
      view
      |> form("#setup-wizard-form", %{"setup" => %{}})
      |> render_submit()
    end

    if target_step > 6 do
      # Step 6: VIP senders (skip)
      view
      |> form("#setup-wizard-form", %{"setup" => %{}})
      |> render_submit()
    end
  end
end
