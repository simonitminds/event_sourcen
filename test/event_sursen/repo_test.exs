defmodule EventSursen.RepoTest do
  use ExUnit.Case, async: true

  test "reaches the database" do
    assert {:ok, %{rows: [[1]]}} = EventSursen.Repo.query("SELECT 1")
  end
end
