# 0001. Postgres Event Persistence and Ordering

- **Status:** Accepted
- **Date:** 2026-12-20
- **Affects:** `storage`, `aggregate-server`, `projections`

## Context
`EventSursen` needs an append-only Postgres event store where concurrent
commands on one entity never persist invalid sequences, and multiple read
projections can poll the global log without skipping out-of-order commits.
Persisted identifiers must survive Elixir module refactors without exhausting
BEAM atoms.

## Decision
Persist events in Postgres via `streams` and `events` tables with string domain
identifiers and strict global commit ordering:

- **`streams` table:** Permanent header row per stream with primary key
  `(stream_type, stream_id)`, `current_version`, and timestamps.
- **`events` table:** Append-only table with `global_position` (`BIGSERIAL` PK),
  `event_id` (UUIDv7, `UNIQUE`), `stream_type` (`TEXT`), `stream_id` (`TEXT`),
  `stream_version` (`BIGINT`, unique on
  `(stream_type, stream_id, stream_version)`), `event_type` (`TEXT`), `data`
  (`jsonb`), `metadata` (`jsonb`), and `inserted_at` (`utc_datetime_usec`).
- **Decoupled strings:** `stream_type`, `stream_id`, and `event_type` use
  lowercase domain strings—never runtime atoms or Elixir module names.
- **Atomic batch append & OCC:** Appending `1..N` events runs in one transaction
  checking `expected_version` (`0` for new streams), inserting/updating
  `streams` (`current_version = expected_version + N`) and inserting sequential
  `events` rows, returning a conflict error on mismatch.
- **Global ordering lock:** Appends acquire `pg_advisory_xact_lock` before
  assigning `global_position` and inserting, ensuring gap-free visibility for
  `WHERE global_position > checkpoint` queries.
- **Timeout failure mode:** No silent retry deduplication; on an uncertain DB
  timeout, stateful callers (`Aggregate Server`) crash and re-fold from DB.

## Alternatives Considered
- **Streamless log:** Rejected; per-entity OCC and hydration need a stream key.
- **Atoms or module names:** Rejected; atoms leak VM memory and module names
  break historical rows on refactor.
- **UUIDv7 as `global_position`:** Rejected; client clocks commit out of order
  and cause projections to skip late commits.
- **`xid8` snapshot-aware reads:** Rejected for v1; complicates projection SQL
  and lets any slow open DB transaction stall projections.
- **Idempotent storage retries:** Rejected; crashing and re-hydrating OTP
  processes on uncertain I/O is simpler and prevents split-brain state.

## Consequences
- **Good:** Multi-node per-stream invariant safety, simple gap-free projection
  polling (with `stream_type` filtering), and safe Elixir refactoring.
- **Trade-offs / Risks:** The advisory lock serializes brief DB `INSERT`s
  (a few thousand appends/sec); higher scale will supersede this with `xid8`.
