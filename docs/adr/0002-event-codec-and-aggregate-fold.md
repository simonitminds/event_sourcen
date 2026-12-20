# 0002. Event Codec and Pure Aggregate Fold

- **Status:** Accepted
- **Date:** 2026-12-20
- **Affects:** `storage`, `domain-core`, `aggregate-server`

## Context
Postgres persists event payloads as string-keyed `jsonb` maps alongside a string `event_type` and envelope metadata (`stream_version`, `global_position`, `inserted_at`). `EventSursen` needs a safe boundary to decode persisted rows into typed Elixir structs without leaking dynamic atoms or breaking when old fields are retired, and a pure functional contract for folding events into Aggregate state without coupling domain logic to storage envelopes or premature snapshots.

## Decision
We will separate pure domain folding from storage decoding and envelope metadata:

- **Pure `Aggregate` behaviour:** Aggregate modules implement three pure callbacks with zero I/O or OTP concerns: `initial_state/0`, `decide(state, command) :: {:ok, [domain_event]} | {:error, reason}` (`0..N` events, where `[]` is a valid no-op), and `evolve(state, domain_event) :: state` (never fails).
- **Strict envelope isolation:** `RecordedEvent` metadata (`stream_version`, `global_position`, `inserted_at`, `metadata`) stays in the storage/runtime layer (`Aggregate Server` and Projections) and is never auto-injected into Domain Event structs or passed to `evolve/2`. Domain-meaningful timestamps must be explicit fields on the Command and Domain Event.
- **Thin macro Event Codec & Registry:** Domain Event modules use a thin `__using__` macro that binds a static lowercase `event_type` string, defines the struct, and generates a `defoverridable` `from_map/1` that maps only whitelisted struct keys from string-keyed `jsonb` maps (ignoring retired keys without dynamic atom creation). An explicit Registry maps `event_type` strings to event modules.
- **Hydration & strict decode failure:** Hydrating `(stream_type, stream_id)` left-folds decoded Domain Events ordered by `stream_version ASC` from `{initial_state(), 0}`. Unregistered `event_type` strings or decode failures halt hydration with an explicit error rather than skipping events.
- **Post-commit evolution & deferred snapshots:** New events from `decide/2` are folded through `evolve/2` only after Postgres confirms the append. Snapshots are deferred out of v1 in favor of full-stream folds.

## Alternatives Considered
- **Raw `Kernel.struct!/2` or dynamic `String.to_atom/1` on `jsonb`:** Rejected because `struct!/2` fails on string keys, `String.to_atom/1` leaks BEAM atoms, and `String.to_existing_atom/1` crashes during replay when retired fields remain in historical JSON rows.
- **Injecting `inserted_at` into Domain Events on hydration:** Rejected because live post-command evolution and cold DB hydration would observe subtly different structs, and most aggregates do not depend on wall-clock storage timestamps.
- **Shared fold behaviour across Aggregates and SQL Projections:** Rejected because forcing pure in-memory structs and side-effecting `Ecto` projections into one abstraction leaks DB concerns into the domain core.
- **Snapshots in v1:** Rejected as premature complexity that introduces state-schema cache invalidation before stream lengths warrant optimization.

## Consequences
- **Good:** Aggregates are trivially testable in pure memory (`initial_state |> evolve |> decide`), most events require zero boilerplate decoding code while supporting custom `from_map/1` overrides for complex migrations, and retired JSON fields do not break replay.
- **Trade-offs / Risks:** Every Domain Event module must be registered in the Event Registry (forgetting to register causes a hard hydration failure, caught early in tests), and very long streams will replay all events from version 1 until a future Snapshotting ADR is introduced.
