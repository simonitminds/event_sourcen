# Storage

See [ADR 0001][0001] for the core schema and ordering decisions.

## Schema Summary

- **`streams`:** `(stream_type, stream_id)` composite primary key,
  `current_version` (`bigint` / `integer`), timestamps. Permanent registry of
  known streams (not just in-memory active processes).
- **`events`:** Append-only log with:
  - `global_position` (`bigserial` primary key)
  - `event_id` (UUIDv7, `UNIQUE`)
  - `stream_type` (`text`, lowercase domain string)
  - `stream_id` (`text`)
  - `stream_version` (`bigint`, unique on
    `(stream_type, stream_id, stream_version)`)
  - `event_type` (`text`, lowercase domain string)
  - `data` (`jsonb`)
  - `metadata` (`jsonb`)
  - `inserted_at` (`utc_datetime_usec`)

## Ordering Guarantees

- **Per-stream ordering:** Strictly sequential (`1, 2, 3...`) via
  `stream_version` scoped to `(stream_type, stream_id)`.
- **Global ordering:** Strictly monotonic commit visibility via
  `global_position`. Every append transaction acquires a transaction-scoped
  Postgres advisory lock (`pg_advisory_xact_lock`) before assigning
  `global_position` and inserting rows, preventing out-of-order commit
  visibility so projections can safely poll
  `WHERE global_position > checkpoint ORDER BY global_position ASC` (optionally
  filtered by `stream_type`).

## Optimistic Concurrency

- Callers must supply `expected_version` (`0` when creating a new stream, or
  the last folded `stream_version` for an existing stream).
- Appending a batch of `N` events executes atomically in a single Postgres
  transaction:
  1. Inserts (`expected_version == 0` -> `current_version = N`) or
     compare-and-swaps (`WHERE current_version = expected_version` ->
     `current_version = expected_version + N`) the matching row in `streams`,
     taking a row-level lock on that stream only.
  2. Inserts events with versions `expected_version + 1` through
     `expected_version + N` into `events`, backed by
     `UNIQUE (stream_type, stream_id, stream_version)`.
  3. On version mismatch, rolls back and returns a concurrency conflict error.
- **Uncertain write timeouts:** Storage enforces `UNIQUE (event_id)` without
  silent retry deduplication. Stateful callers (`Aggregate Server`) must crash
  on uncertain DB timeouts and re-fold from Postgres on restart.

## Serialization & Evolution

See [ADR 0002][0002].

- Payloads (`data`) and tracing context (`metadata`) are persisted as Postgres
  `jsonb` (decoded by `Postgrex` as string-keyed maps).
- `stream_type` and `event_type` use decoupled lowercase domain strings rather
  than runtime atoms or Elixir module names.
- **Event Codec Contract:** Each Domain Event module exposes:
  ```elixir
  @callback event_type() :: String.t()
  @callback from_map(raw_json :: map()) :: {:ok, struct()} | {:error, term()}
  ```
- **Explicit Event Registry:** Maps persisted `event_type` strings back to
  their Domain Event module. Unknown `event_type` strings or decode errors must
  fail hydration explicitly rather than silently skipping events.
- **Macro Exploration Trail ("Start Here"):**
  1. Explore `h Kernel.defmacro` and `h Kernel.SpecialForms.quote` in `iex`
     (pay special attention to `:bind_quoted` when passing options into
     `__using__/1`).
  2. In `iex`, inspect what `__struct__/0` and `Map.from_struct/1` return on
     any struct module—consider how iterating over known struct keys avoids
     calling `String.to_atom/1` on untrusted JSON keys.
  3. Explore `h Kernel.defoverridable` so modules get a generated `from_map/1`
     by default, while events needing custom type parsing (`Decimal`,
     `DateTime`) or field-rename upcasting can override `from_map/1`.
  4. Test three edge cases early: retired extra keys in old JSON (ignored
     safely), missing new keys in old JSON (struct default preserved), and
     unknown `event_type` strings (hard error).

## Snapshotting

Deferred out of v1 per [ADR 0002][0002]. Hydration folds the full stream
(`ORDER BY stream_version ASC`) from `Aggregate.initial_state/0`.

[0001]: adr/0001-postgres-event-persistence.md
[0002]: adr/0002-event-codec-and-aggregate-fold.md
