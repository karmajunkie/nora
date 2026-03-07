defmodule NoraWeb.SetupWizardLive do
  @moduledoc """
  First-run setup wizard for new Nora installations.

  A multi-step LiveView form that collects all configuration needed to get
  the assistant running: assistant name, household members, API keys,
  integrations, family members, VIP senders, and briefing/location settings.

  Only accessible when no users exist in the database.
  """

  use NoraWeb, :live_view

  alias Nora.Accounts
  alias Nora.Email.VIP
  alias Nora.Family
  alias Nora.Settings

  @steps 7

  @impl true
  def mount(_params, _session, socket) do
    if Settings.setup_completed?() do
      {:ok, push_navigate(socket, to: ~p"/users/log-in")}
    else
      {:ok,
       socket
       |> assign(:page_title, "Setup Wizard")
       |> assign(:current_step, 1)
       |> assign(:total_steps, @steps)
       |> assign(:wizard_data, %{})
       |> assign(:errors, %{})
       |> assign_step_form(1, %{})}
    end
  end

  @impl true
  def handle_event("validate", %{"setup" => params}, socket) do
    {:noreply, assign_step_form(socket, socket.assigns.current_step, params)}
  end

  @impl true
  def handle_event("submit_step", %{"setup" => params}, socket) do
    step = socket.assigns.current_step

    case validate_step(step, params, socket) do
      {:ok, validated_data} ->
        wizard_data = Map.merge(socket.assigns.wizard_data, validated_data)
        handle_validated_step(socket, step, wizard_data)

      {:error, errors} ->
        {:noreply,
         socket
         |> assign(:errors, errors)
         |> assign_step_form(step, params)}
    end
  end

  @impl true
  def handle_event("back", _params, socket) do
    step = max(1, socket.assigns.current_step - 1)

    {:noreply,
     socket
     |> assign(:current_step, step)
     |> assign(:errors, %{})
     |> assign_step_form(step, %{})}
  end

  defp handle_validated_step(socket, @steps, wizard_data) do
    case complete_setup(wizard_data) do
      {:ok, _user} ->
        {:noreply,
         socket
         |> put_flash(:info, "Setup complete! Please log in to get started.")
         |> push_navigate(to: ~p"/users/log-in")}

      {:error, reason} ->
        {:noreply, put_flash(socket, :error, "Setup failed: #{reason}")}
    end
  end

  defp handle_validated_step(socket, step, wizard_data) do
    next_step = step + 1

    {:noreply,
     socket
     |> assign(:current_step, next_step)
     |> assign(:wizard_data, wizard_data)
     |> assign(:errors, %{})
     |> assign_step_form(next_step, %{})}
  end

  # ── Validation ──────────────────────────────────────────────

  defp validate_step(1, params, _socket) do
    name = String.trim(params["assistant_name"] || "Nora")

    if name == "" do
      {:error, %{assistant_name: "can't be blank"}}
    else
      {:ok,
       %{
         assistant_name: name,
         personality_tone: params["personality_tone"] || "warm",
         personality_humor: params["personality_humor"] || "light"
       }}
    end
  end

  defp validate_step(2, params, _socket) do
    members = extract_sorted_params(params["members"], "email")

    if members == [] do
      {:error, %{members: "at least one household member is required"}}
    else
      validate_members(members)
    end
  end

  defp validate_step(3, params, _socket) do
    {:ok,
     %{
       llm_provider: params["llm_provider"] || "mock",
       llm_api_key: params["llm_api_key"] || "",
       twilio_sid: params["twilio_sid"] || "",
       twilio_token: params["twilio_token"] || "",
       twilio_from: params["twilio_from"] || "",
       weather_api_key: params["weather_api_key"] || ""
     }}
  end

  defp validate_step(4, params, _socket) do
    {:ok,
     %{
       todoist_token: params["todoist_token"] || "",
       asana_token: params["asana_token"] || ""
     }}
  end

  defp validate_step(5, params, _socket) do
    {:ok, %{family_members: extract_sorted_params(params["family_members"], "name")}}
  end

  defp validate_step(6, params, _socket) do
    {:ok, %{vip_senders: extract_sorted_params(params["vip_senders"], "email_address")}}
  end

  defp validate_step(7, params, _socket) do
    {:ok,
     %{
       location_name: params["location_name"] || "",
       location_lat: params["location_lat"] || "",
       location_lon: params["location_lon"] || ""
     }}
  end

  defp extract_sorted_params(nil, _key), do: []

  defp extract_sorted_params(params, required_key) do
    params
    |> Enum.sort_by(fn {k, _v} -> String.to_integer(k) end)
    |> Enum.map(fn {_k, v} -> v end)
    |> Enum.reject(fn m -> blank?(m[required_key]) end)
  end

  defp validate_members(members) do
    errors =
      members
      |> Enum.with_index()
      |> Enum.reduce(%{}, fn {m, idx}, acc ->
        case validate_member_params(m) do
          empty when empty == %{} -> acc
          member_errors -> Map.put(acc, "member_#{idx}", member_errors)
        end
      end)

    if errors == %{}, do: {:ok, %{members: members}}, else: {:error, errors}
  end

  defp validate_member_params(member) do
    %{}
    |> validate_field(member, "email", &validate_email/1)
    |> validate_field(member, "password", &validate_password/1)
    |> validate_field(member, "phone_number", &validate_phone/1)
  end

  defp validate_field(errors, member, field, validator) do
    case validator.(member[field]) do
      :ok -> errors
      {:error, msg} -> Map.put(errors, String.to_atom(field), msg)
    end
  end

  defp validate_email(nil), do: {:error, "can't be blank"}
  defp validate_email(""), do: {:error, "can't be blank"}

  defp validate_email(email) do
    if String.match?(email, ~r/^[^@,;\s]+@[^@,;\s]+$/),
      do: :ok,
      else: {:error, "must have the @ sign and no spaces"}
  end

  defp validate_password(nil), do: {:error, "can't be blank"}
  defp validate_password(""), do: {:error, "can't be blank"}

  defp validate_password(password) do
    if String.length(password) >= 12, do: :ok, else: {:error, "should be at least 12 characters"}
  end

  defp validate_phone(nil), do: {:error, "can't be blank"}
  defp validate_phone(""), do: {:error, "can't be blank"}

  defp validate_phone(phone) do
    if String.match?(phone, ~r/^\+[1-9]\d{1,14}$/),
      do: :ok,
      else: {:error, "must be in E.164 format (e.g., +15551234567)"}
  end

  # ── Setup Completion ────────────────────────────────────────

  defp complete_setup(data) do
    Nora.Repo.transaction(fn ->
      store_system_config(data)
      first_user = create_user_accounts(data)
      create_vip_senders(data, first_user)
      create_family_members(data, first_user)
      Settings.load_into_app_env()
      first_user || Nora.Repo.rollback(:no_members)
    end)
  end

  @config_keys ~w(
    llm_provider llm_api_key twilio_sid twilio_token twilio_from
    weather_api_key todoist_token asana_token location_name location_lat location_lon
  )a

  defp store_system_config(data) do
    optional_configs =
      Map.new(@config_keys, fn key -> {Atom.to_string(key), data[key] || ""} end)

    required_configs = %{
      "assistant_name" => data.assistant_name,
      "personality_tone" => data.personality_tone,
      "personality_humor" => data.personality_humor
    }

    required_configs
    |> Map.merge(optional_configs)
    |> Settings.put_many()
  end

  defp create_user_accounts(data) do
    data
    |> Map.get(:members, [])
    |> Enum.reduce(nil, fn member_data, first ->
      user = register_and_confirm_user(member_data)
      first || user
    end)
  end

  defp register_and_confirm_user(member_data) do
    {:ok, user} =
      Accounts.register_user(%{
        email: member_data["email"],
        password: member_data["password"],
        phone_number: member_data["phone_number"],
        timezone: member_data["timezone"] || "America/New_York"
      })

    user =
      user
      |> Accounts.User.confirm_changeset()
      |> Nora.Repo.update!()

    Accounts.generate_api_token(user)
    user
  end

  defp create_vip_senders(data, user) when not is_nil(user) do
    data
    |> Map.get(:vip_senders, [])
    |> Enum.each(fn vip ->
      VIP.add_sender(user.id, %{
        email_address: vip["email_address"],
        name: vip["name"] || ""
      })
    end)
  end

  defp create_vip_senders(_data, nil), do: :ok

  defp create_family_members(data, user) when not is_nil(user) do
    data
    |> Map.get(:family_members, [])
    |> Enum.each(fn fm ->
      Family.create_member(%{
        user_id: user.id,
        name: fm["name"],
        relationship: fm["relationship"] || "child",
        school: fm["school"] || "",
        dietary_constraints: parse_dietary_constraints(fm["dietary_constraints"])
      })
    end)
  end

  defp create_family_members(_data, nil), do: :ok

  defp parse_dietary_constraints(nil), do: []
  defp parse_dietary_constraints(""), do: []

  defp parse_dietary_constraints(constraints) when is_binary(constraints) do
    constraints
    |> String.split(",")
    |> Enum.map(&String.trim/1)
    |> Enum.reject(&(&1 == ""))
  end

  defp parse_dietary_constraints(constraints) when is_list(constraints), do: constraints

  # ── Form helpers ────────────────────────────────────────────

  defp assign_step_form(socket, _step, params) do
    assign(socket, :form, to_form(params, as: :setup))
  end

  defp blank?(nil), do: true
  defp blank?(""), do: true
  defp blank?(str) when is_binary(str), do: String.trim(str) == ""
  defp blank?(_), do: false

  # ── Template ────────────────────────────────────────────────

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={assigns[:current_scope]}>
      <div class="max-w-3xl mx-auto">
        <.header>
          Setup Wizard
          <:subtitle>
            Step {@current_step} of {@total_steps}
          </:subtitle>
        </.header>

        <div class="mt-4 mb-8">
          <div class="flex gap-1">
            <div
              :for={step <- 1..@total_steps}
              class={[
                "h-2 flex-1 rounded-full transition-all duration-300",
                if(step <= @current_step, do: "bg-primary", else: "bg-base-300")
              ]}
            />
          </div>
        </div>

        <.form
          for={@form}
          id="setup-wizard-form"
          phx-change="validate"
          phx-submit="submit_step"
          class="space-y-6"
        >
          {render_step(assigns)}

          <div class="flex justify-between mt-8">
            <.button
              :if={@current_step > 1}
              type="button"
              phx-click="back"
              class="btn-ghost"
            >
              <.icon name="hero-arrow-left" class="w-4 h-4 mr-1" /> Back
            </.button>
            <div :if={@current_step == 1} />

            <.button type="submit" id="setup-next-btn">
              <%= if @current_step == @total_steps do %>
                Complete Setup <.icon name="hero-check" class="w-4 h-4 ml-1" />
              <% else %>
                Next <.icon name="hero-arrow-right" class="w-4 h-4 ml-1" />
              <% end %>
            </.button>
          </div>
        </.form>
      </div>
    </Layouts.app>
    """
  end

  defp render_step(%{current_step: 1} = assigns) do
    ~H"""
    <div>
      <h2 id="step-1-heading" class="text-xl font-semibold mb-4">Assistant Name & Personality</h2>
      <p class="text-sm text-base-content/70 mb-6">
        Choose a name and personality for your assistant.
      </p>

      <div class="space-y-4">
        <.input
          field={@form[:assistant_name]}
          type="text"
          label="Assistant Name"
          value={@form[:assistant_name].value || "Nora"}
          placeholder="Nora"
        />

        <.input
          field={@form[:personality_tone]}
          type="select"
          label="Personality Tone"
          options={[
            {"Warm & Friendly", "warm"},
            {"Professional", "professional"},
            {"Casual", "casual"},
            {"Direct", "direct"}
          ]}
          value={@form[:personality_tone].value || "warm"}
        />

        <.input
          field={@form[:personality_humor]}
          type="select"
          label="Humor Level"
          options={[
            {"Light", "light"},
            {"None", "none"},
            {"Moderate", "moderate"},
            {"Plenty", "plenty"}
          ]}
          value={@form[:personality_humor].value || "light"}
        />
      </div>
    </div>
    """
  end

  defp render_step(%{current_step: 2} = assigns) do
    ~H"""
    <div>
      <h2 id="step-2-heading" class="text-xl font-semibold mb-4">Household Members</h2>
      <p class="text-sm text-base-content/70 mb-6">
        Add the people who will use the assistant. Each member gets their own account.
      </p>

      <%= for i <- 0..0 do %>
        <div class="card bg-base-200 p-4 mb-4">
          <h3 class="font-medium mb-3">Member {i + 1}</h3>
          <div class="space-y-3">
            <.input
              field={@form[:"members_#{i}_email"]}
              name={"setup[members][#{i}][email]"}
              type="email"
              label="Email"
              placeholder="user@example.com"
              value={get_member_value(@form, i, "email")}
            />

            <.input
              field={@form[:"members_#{i}_password"]}
              name={"setup[members][#{i}][password]"}
              type="password"
              label="Password"
              placeholder="At least 12 characters"
              value={get_member_value(@form, i, "password")}
            />

            <.input
              field={@form[:"members_#{i}_phone_number"]}
              name={"setup[members][#{i}][phone_number]"}
              type="tel"
              label="Phone Number"
              placeholder="+15551234567"
              value={get_member_value(@form, i, "phone_number")}
            />

            <.input
              field={@form[:"members_#{i}_timezone"]}
              name={"setup[members][#{i}][timezone]"}
              type="select"
              label="Timezone"
              options={timezone_options()}
              value={get_member_value(@form, i, "timezone") || "America/New_York"}
            />
          </div>

          <%= if error = @errors["member_#{i}"] do %>
            <div class="mt-2 text-sm text-error">
              <%= for {field, msg} <- error do %>
                <p>{field}: {msg}</p>
              <% end %>
            </div>
          <% end %>
        </div>
      <% end %>

      <%= if error = @errors[:members] do %>
        <p class="text-sm text-error">{error}</p>
      <% end %>
    </div>
    """
  end

  defp render_step(%{current_step: 3} = assigns) do
    ~H"""
    <div>
      <h2 id="step-3-heading" class="text-xl font-semibold mb-4">API Keys</h2>
      <p class="text-sm text-base-content/70 mb-6">
        Configure your LLM provider and other API keys. These are stored securely in the database.
      </p>

      <div class="space-y-4">
        <.input
          field={@form[:llm_provider]}
          type="select"
          label="LLM Provider"
          options={[
            {"Anthropic (Claude)", "anthropic"},
            {"OpenAI (GPT)", "openai"},
            {"Ollama (Local)", "ollama"},
            {"Mock (Testing)", "mock"}
          ]}
          value={@form[:llm_provider].value || "anthropic"}
        />

        <.input
          field={@form[:llm_api_key]}
          type="password"
          label="LLM API Key"
          placeholder="sk-..."
        />

        <div class="divider">Twilio (SMS)</div>

        <.input
          field={@form[:twilio_sid]}
          type="text"
          label="Twilio Account SID"
          placeholder="AC..."
        />

        <.input
          field={@form[:twilio_token]}
          type="password"
          label="Twilio Auth Token"
        />

        <.input
          field={@form[:twilio_from]}
          type="tel"
          label="Twilio Phone Number"
          placeholder="+15551234567"
        />

        <div class="divider">Weather</div>

        <.input
          field={@form[:weather_api_key]}
          type="password"
          label="OpenWeatherMap API Key"
        />
      </div>
    </div>
    """
  end

  defp render_step(%{current_step: 4} = assigns) do
    ~H"""
    <div>
      <h2 id="step-4-heading" class="text-xl font-semibold mb-4">Integrations</h2>
      <p class="text-sm text-base-content/70 mb-6">
        Optional integrations for task management. You can skip this step and configure later.
      </p>

      <div class="space-y-4">
        <.input
          field={@form[:todoist_token]}
          type="password"
          label="Todoist API Token"
          placeholder="Optional"
        />

        <.input
          field={@form[:asana_token]}
          type="password"
          label="Asana Access Token"
          placeholder="Optional"
        />
      </div>
    </div>
    """
  end

  defp render_step(%{current_step: 5} = assigns) do
    ~H"""
    <div>
      <h2 id="step-5-heading" class="text-xl font-semibold mb-4">Family Members</h2>
      <p class="text-sm text-base-content/70 mb-6">
        Add kids and dependents. These are people who don't have their own accounts
        but whose schedules you want to track. You can skip this and add them later.
      </p>

      <%= for i <- 0..1 do %>
        <div class="card bg-base-200 p-4 mb-4">
          <h3 class="font-medium mb-3">Family Member {i + 1}</h3>
          <div class="space-y-3">
            <.input
              field={@form[:"family_members_#{i}_name"]}
              name={"setup[family_members][#{i}][name]"}
              type="text"
              label="Name"
              placeholder="Name"
            />

            <.input
              field={@form[:"family_members_#{i}_relationship"]}
              name={"setup[family_members][#{i}][relationship]"}
              type="select"
              label="Relationship"
              options={[
                {"Child", "child"},
                {"Spouse/Partner", "spouse"},
                {"Parent", "parent"},
                {"Sibling", "sibling"},
                {"Other", "other"}
              ]}
            />

            <.input
              field={@form[:"family_members_#{i}_school"]}
              name={"setup[family_members][#{i}][school]"}
              type="text"
              label="School"
              placeholder="Optional"
            />

            <.input
              field={@form[:"family_members_#{i}_dietary_constraints"]}
              name={"setup[family_members][#{i}][dietary_constraints]"}
              type="text"
              label="Dietary Constraints"
              placeholder="e.g., nut allergy, vegetarian (comma-separated)"
            />
          </div>
        </div>
      <% end %>
    </div>
    """
  end

  defp render_step(%{current_step: 6} = assigns) do
    ~H"""
    <div>
      <h2 id="step-6-heading" class="text-xl font-semibold mb-4">VIP Email Senders</h2>
      <p class="text-sm text-base-content/70 mb-6">
        VIP senders get priority email classification (boss, school, spouse, close family, key clients).
        You can skip this and configure later.
      </p>

      <%= for i <- 0..2 do %>
        <div class="card bg-base-200 p-4 mb-4">
          <div class="space-y-3">
            <.input
              field={@form[:"vip_senders_#{i}_email_address"]}
              name={"setup[vip_senders][#{i}][email_address]"}
              type="email"
              label="Email Address"
              placeholder="boss@company.com"
            />

            <.input
              field={@form[:"vip_senders_#{i}_name"]}
              name={"setup[vip_senders][#{i}][name]"}
              type="text"
              label="Name"
              placeholder="My Boss"
            />
          </div>
        </div>
      <% end %>
    </div>
    """
  end

  defp render_step(%{current_step: 7} = assigns) do
    ~H"""
    <div>
      <h2 id="step-7-heading" class="text-xl font-semibold mb-4">Briefing & Location</h2>
      <p class="text-sm text-base-content/70 mb-6">
        Set your location for weather forecasts and your preferred morning briefing time.
      </p>

      <div class="space-y-4">
        <.input
          field={@form[:location_name]}
          type="text"
          label="Location Name"
          placeholder="New York, NY"
        />

        <div class="grid grid-cols-2 gap-4">
          <.input
            field={@form[:location_lat]}
            type="text"
            label="Latitude"
            placeholder="40.7128"
          />

          <.input
            field={@form[:location_lon]}
            type="text"
            label="Longitude"
            placeholder="-74.0060"
          />
        </div>
      </div>
    </div>
    """
  end

  defp get_member_value(form, index, field) do
    case form.params do
      %{"members" => members} ->
        members
        |> Map.get(to_string(index), %{})
        |> Map.get(field)

      _ ->
        nil
    end
  end

  defp timezone_options do
    [
      {"Eastern (ET)", "America/New_York"},
      {"Central (CT)", "America/Chicago"},
      {"Mountain (MT)", "America/Denver"},
      {"Pacific (PT)", "America/Los_Angeles"},
      {"Alaska (AKT)", "America/Anchorage"},
      {"Hawaii (HT)", "Pacific/Honolulu"},
      {"UTC", "Etc/UTC"}
    ]
  end
end
