defmodule EventSursenTest do
  use ExUnit.Case
  doctest EventSursen

  test "greets the world" do
    assert EventSursen.hello() == :world
  end

  describe "event sourcing (TDD)" do
    @tag :pending
    test "appends events to a stream and reads them back in order" do
      flunk("TODO: append events to a stream and assert they are read back in order")
    end

    @tag :pending
    test "returns an empty list when reading an unknown stream" do
      flunk("TODO: read from a stream with no events")
    end

    @tag :pending
    test "rebuilds state by folding a stream's events with evolve" do
      flunk("TODO: load events from a stream and evolve Cart state")
    end

    @tag :pending
    test "rejects stale writes with optimistic concurrency" do
      flunk("TODO: append with a stale expected version and assert an error")
    end
  end
end
