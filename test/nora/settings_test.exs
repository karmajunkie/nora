defmodule Nora.SettingsTest do
  use Nora.DataCase

  alias Nora.Settings

  describe "get/1 and put/2" do
    test "returns nil for nonexistent key" do
      assert Settings.get("nonexistent") == nil
    end

    test "stores and retrieves a value" do
      {:ok, _} = Settings.put("test_key", "test_value")
      assert Settings.get("test_key") == "test_value"
    end

    test "updates an existing value" do
      {:ok, _} = Settings.put("test_key", "original")
      {:ok, _} = Settings.put("test_key", "updated")
      assert Settings.get("test_key") == "updated"
    end

    test "stores nil values" do
      {:ok, _} = Settings.put("nil_key", nil)
      assert Settings.get("nil_key") == nil
    end
  end

  describe "get/2 with default" do
    test "returns default when key doesn't exist" do
      assert Settings.get("missing", "default") == "default"
    end

    test "returns stored value when key exists" do
      {:ok, _} = Settings.put("exists", "value")
      assert Settings.get("exists", "default") == "value"
    end
  end

  describe "put_many/1" do
    test "stores multiple values at once" do
      Settings.put_many(%{
        "key1" => "value1",
        "key2" => "value2",
        "key3" => "value3"
      })

      assert Settings.get("key1") == "value1"
      assert Settings.get("key2") == "value2"
      assert Settings.get("key3") == "value3"
    end
  end

  describe "all/0" do
    test "returns empty map when no configs exist" do
      assert Settings.all() == %{}
    end

    test "returns all config entries as a map" do
      Settings.put_many(%{"a" => "1", "b" => "2"})
      result = Settings.all()
      assert result["a"] == "1"
      assert result["b"] == "2"
    end
  end

  describe "delete/1" do
    test "removes a config entry" do
      {:ok, _} = Settings.put("delete_me", "value")
      assert Settings.get("delete_me") == "value"

      :ok = Settings.delete("delete_me")
      assert Settings.get("delete_me") == nil
    end

    test "is a no-op for nonexistent keys" do
      assert :ok = Settings.delete("nonexistent")
    end
  end

  describe "setup_completed?/0" do
    test "returns false when no users exist" do
      refute Settings.setup_completed?()
    end

    test "returns true when users exist" do
      Nora.AccountsFixtures.user_fixture()
      assert Settings.setup_completed?()
    end
  end

  describe "load_into_app_env/0" do
    test "loads assistant_name into application env" do
      Settings.put("assistant_name", "TestBot")
      Settings.load_into_app_env()
      assert Application.get_env(:nora, :assistant_name) == "TestBot"
    after
      Application.put_env(:nora, :assistant_name, "Nora")
    end

    test "loads location into application env" do
      Settings.put("location_lat", "40.7128")
      Settings.put("location_lon", "-74.0060")
      Settings.load_into_app_env()
      assert Application.get_env(:nora, :location) == %{lat: 40.7128, lon: -74.0060}
    after
      Application.put_env(:nora, :location, %{lat: 0.0, lon: 0.0})
    end
  end
end
