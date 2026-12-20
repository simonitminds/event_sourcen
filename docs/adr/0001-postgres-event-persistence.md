# 0001. Postgres Event Persistence and Ordering

- **Status:** Accepted
- **Date:** 2026-12-20
- **Affects:** `storage`, `aggregate-server`, `projections`

## Context
`EventSursen` needs an immutable, append-only Postgres event store that guarantees two properties simultaneously: concurrent conflicting commands on the same entity must never persist invalid event sequences, and multiple independent read projections must be able to consume the global event log without missing out-of-order transaction commits. In addition, persisted identifiers must survive Elixir module refactors without breaking historical rows or exhausting BEAM atoms.

## Decision
We will persist events in Postgres using two tables (`streams` and `events`) with explicit string domain identifiers and strict global commit ordering:

- **`streams` table:** One permanent header row per stream with primary key `(stream_type, stream_id)`, `current_version` (integer), and timestamps.
- **`events` table:** Append-only table with `global_position` (`BIGSERIAL` PK), `event_id` (UUIDv7, `UNIQUE`), `stream_type` (`TEXT`), `stream_id` (`TEXT`), `stream_version` (`BIGINT` with `UNIQUE (stream_type, stream_id, stream_version)`), `event_type` (`TEXT`), `data` (`jsonb`), `metadata` (`jsonb`), and `inserted_at` (`utc_datetime_usec`).
- **Decoupled string naming:** `stream_type`, `stream_id`, and `event_type` are stored as lowercase domain strings—never runtime atoms or raw Elixir module names.
- **Atomic batch append & OCC:** Appending `1..N` events runs in a single Postgres transaction checking `expected_version` (`0` for new streams), atomically inserting/updating the `streams` row (`current_version = expected_version + N`) and inserting sequential `events` rows, returning a concurrency conflict error on mismatch.
- **Global ordering lock:** Every append transaction acquires a transaction-scoped Postgres advisory lock (`pg_advisory_xact_lock`) before assigning `global_position` and inserting, ensuring gap-free monotonic visibility for `WHERE global_position > checkpoint` queries.
- **Timeout failure mode:** Storage does not silently deduplicate retried writes; on an uncertain DB timeout or disconnect, stateful callers (`Aggregate Server`) must crash and re-fold authoritative state from Postgres on next access.

## Alternatives Considered
- **Streamless global log (no `stream_type` / `stream_id`):** Rejected because fine-grained per-entity optimistic concurrency and single-entity hydration require an indexed stream partition key.
- **Elixir module names or atoms as identifiers:** Rejected because dynamic atoms exhaust the BEAM atom table and persisted module names break immutable DB history during code refactors.
- **UUIDv7 as `global_position` cursor:** Rejected because client-stamped wall clocks can commit out of order, causing polling projections to skip late-committing events permanently.
- **`xid8` / `pg_current_snapshot()` gap-aware reads:** Rejected for v1 because it complicates projection SQL and allows any slow open DB transaction to stall all projections.
- **Idempotent storage retry on `event_id`:** Rejected because crashing and re-hydrating an `Aggregate Server` on uncertain I/O is simpler and avoids split-brain in-memory state.

## Consequences
- **Good:** Strong per-stream invariant protection across multiple BEAM nodes, trivial gap-free projection polling (with optional `stream_type` filtering), and safe Elixir refactoring.
- **Trade-offs / Risks:** The global advisory lock serializes the brief Postgres `INSERT` step across all streams (capping throughput to a few thousand append transactions/sec); if write volume ever outgrows this ceiling, a future ADR will supersede global locking with snapshot-aware (`xid8`) reads.
