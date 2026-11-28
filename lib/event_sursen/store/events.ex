defmodule EventSursen.Store.Events do
  defmodule ItemAdded do
    @enforce_keys [:sku, :qty]
    defstruct [:sku, :qty]

    @type t :: %__MODULE__{
            sku: String.t(),
            qty: pos_integer()
          }
  end
end
