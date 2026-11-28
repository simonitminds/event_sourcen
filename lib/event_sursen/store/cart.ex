defmodule EventSursen.Store.Cart do
  alias EventSursen.Store.Events.{ItemAdded}

  defstruct [
    :total,
    :items
  ]

  def evolve() do
    %__MODULE__{
      total: 0,
      items: []
    }
  end

  def evolve(%ItemAdded{}) do
  end
end
