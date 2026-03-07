defmodule Nora.Email.SenderCacheTest do
  use ExUnit.Case

  alias Nora.Email.SenderCache

  # SenderCache is started by the application supervisor,
  # so it's already running during tests.

  setup do
    SenderCache.clear()
    :ok
  end

  describe "get/2" do
    test "returns :miss for uncached sender" do
      assert SenderCache.get(1, "unknown@example.com") == :miss
    end

    test "returns {:ok, tier} for cached sender" do
      SenderCache.put(1, "known@example.com", :"1")
      assert SenderCache.get(1, "known@example.com") == {:ok, :"1"}
    end
  end

  describe "put/3" do
    test "stores and retrieves a classification" do
      assert :ok = SenderCache.put(1, "sender@example.com", :"2")
      assert {:ok, :"2"} = SenderCache.get(1, "sender@example.com")
    end

    test "overwrites existing classification" do
      SenderCache.put(1, "sender@example.com", :"3")
      SenderCache.put(1, "sender@example.com", :"1")
      assert {:ok, :"1"} = SenderCache.get(1, "sender@example.com")
    end

    test "isolates by user_id" do
      SenderCache.put(1, "sender@example.com", :"1")
      SenderCache.put(2, "sender@example.com", :"3")
      assert {:ok, :"1"} = SenderCache.get(1, "sender@example.com")
      assert {:ok, :"3"} = SenderCache.get(2, "sender@example.com")
    end
  end

  describe "delete/2" do
    test "removes a cached classification" do
      SenderCache.put(1, "sender@example.com", :"1")
      assert :ok = SenderCache.delete(1, "sender@example.com")
      assert SenderCache.get(1, "sender@example.com") == :miss
    end
  end

  describe "clear/0" do
    test "removes all cached classifications" do
      SenderCache.put(1, "a@example.com", :"1")
      SenderCache.put(2, "b@example.com", :"2")
      assert :ok = SenderCache.clear()
      assert SenderCache.get(1, "a@example.com") == :miss
      assert SenderCache.get(2, "b@example.com") == :miss
    end
  end
end
