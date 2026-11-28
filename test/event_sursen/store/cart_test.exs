defmodule EventSursen.Store.CartTest do
  use ExUnit.Case, async: true

  alias EventSursen.Store.Cart
  alias EventSursen.Store.Events.ItemAdded

  doctest ItemAdded

  describe "ItemAdded" do
    test "creates an event with sku and qty" do
      event = %ItemAdded{sku: "book-1", qty: 2}

      assert event.sku == "book-1"
      assert event.qty == 2
    end

    test "enforces required keys" do
      assert_raise ArgumentError, fn ->
        struct!(ItemAdded, %{})
      end
    end
  end

  describe "evolve" do
    test "returns an empty cart as initial state" do
      assert Cart.evolve() == %Cart{total: 0, items: []}
    end

    @tag :pending
    test "adds an item to the cart on ItemAdded" do
      flunk("TODO: evolve initial cart with %ItemAdded{sku: \"book-1\", qty: 2}")
    end

    @tag :pending
    test "folds multiple events into cart state" do
      flunk("TODO: evolve cart across multiple ItemAdded events")
    end
  end
end
