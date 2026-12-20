# 0002. Event Codec and Pure Aggregate Fold

- **Status:** Accepted
- **Date:** 2026-12-20
- **Affects:** `storage`, `domain-core`, `aggregate-server`

## Context
Postgres stores event payloads as string-keyed `jsonb` maps alongside string
`event_type` and envelope metadata (`stream_version`, `global_position`,
`inserted_at`). `EventSursen` needs a safe codec into Elixir structs without
leaking atoms or breaking when fields are retired, plus a pure Aggregate fold
decoupled from storage envelopes and premature snapshots.

## Decision
Separate pure domain folding from storage decoding and envelope metadata:

- **Pure `Aggregate` behaviour:** Three pure callbacks with zero I/O or OTP
  concerns: `initial_state/0`,
  `decide(state, command) :: {:ok, [domain_event]} | {:error, reason}` (`0..N`
  events; `[]` is a no-op), and `evolve(state, domain_event) :: state`.
- **Envelope isolation:** `RecordedEvent` metadata stays in storage/runtime
  layers (`Aggregate Server`, Projections) and is never injected into Domain
  Events or passed to `evolve/2`. Domain timestamps live explicitly on payloads.
- **Thin macro Event Codec & Registry:** Event modules use a thin `__using__`
  macro binding a lowercase `event_type`, `defstruct`, and a `defoverridable`
  `from_map/1` mapping only whitelisted struct keys from string-keyed `jsonb`
  (ignoring retired keys with zero dynamic atoms). An explicit Registry maps
  `event_type` strings to event modules.
- **Hydration & strict failures:** Hydrating `(stream_type, stream_id)` folds
  decoded events ordered by `stream_version ASC` from `{initial_state(), 0}`.
  Unknown `event_type` strings or decode errors fail hard without skipping.
- **Post-commit evolution & no v1 snapshots:** New events from `decide/2` fold
  through `evolve/2` only after Postgres confirms the append. Snapshots are
  deferred out of v1 in favor of full-stream folds.

## Alternatives Considered
- **Raw `struct!/2` or dynamic `String.to_atom/1`:** Rejected; `struct!/2`
  fails on string keys, `to_atom/1` leaks atoms, and `to_existing_atom/1`
  crashes on replay when retired fields remain in old JSON rows.
- **Injecting `inserted_at` on hydration:** Rejected; causes live evolution and
  cold DB replay to observe different structs.
- **Shared fold behaviour with SQL Projections:** Rejected; leaks `Ecto` side
  effects and envelopes into pure domain logic.
- **Snapshots in v1:** Rejected; adds schema-invalidation pain prematurely.

## Consequences
- **Good:** Pure in-memory Aggregate unit tests, zero-boilerplate decoding for
  standard events with `from_map/1` overrides, and safe field retirement.
- **Trade-offs / Risks:** Unregistered event modules fail hydration explicitly,
  and long streams replay from version 1 until a future Snapshotting ADR.
