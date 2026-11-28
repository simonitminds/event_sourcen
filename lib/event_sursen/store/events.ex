defmodule EventSursen.Store.Events do
  defmodule ItemAdded do
    @moduledoc """
    Event emitted when an item is added to a cart.

    ## Examples

        iex> %EventSursen.Store.Events.ItemAdded{sku: "book-1", qty: 2}
        %EventSursen.Store.Events.ItemAdded{sku: "book-1", qty: 2}

        iex> struct!(EventSursen.Store.Events.ItemAdded, %{})
        ** (ArgumentError) the following keys must also be given when building struct EventSursen.Store.Events.ItemAdded: [:sku, :qty]

    """

    @enforce_keys [:sku, :qty]
    defstruct [:sku, :qty]

    @type t :: %__MODULE__{
            sku: String.t(),
            qty: pos_integer()
          }
  end
end
