# 0003. Command Routing and Aggregate Server Lifecycle

- **Status:** Accepted
- **Date:** 2026-12-20
- **Affects:** `router`, `aggregate-server`, `domain-core`

## Context
With persistence ([ADR 0001][0001]) and pure folding ([ADR 0002][0002]) set,
`EventSursen` needs an OTP runtime layer to route Commands to streams, serialize
concurrent commands per entity, hydrate without blocking supervisors, evict idle
streams from RAM, and separate domain rejections from infrastructure crashes.

## Decision
Route commands synchronously via a central Router to lazily spawned, temporary
`Aggregate Server` (`GenServer`) processes:

- **Central Router & `dispatch(command, opts \\ [])`:** Maps each Command struct
  to `{AggregateModule, stream_type, identity_field}`, validating a non-empty
  string `stream_id` up front. `opts` supports `metadata: %{}` and
  `returning: :ok | :state | :events` (default `:ok`).
- **Lazy lookup & cold-start forwarding:** Processes register in `Registry`
  under `{stream_type, stream_id}` under a `DynamicSupervisor`. On
  `{:error, {:already_started, pid}}`, the Router forwards to `pid` so
  concurrent cold-start commands queue sequentially in the mailbox.
- **Non-blocking hydration & idle eviction:** Uses `restart: :temporary`,
  hydrates in `handle_continue(:hydrate)` so `init/1` never blocks, and
  re-attaches a 5-minute idle timeout on every callback return tuple.
- **Synchronous `decide -> append -> evolve` loop:** Runs via `GenServer.call`.
  `{:ok, []}` replies immediately without DB I/O; non-empty batches persist via
  `Storage.append` (`expected_version == current_version`), fold `evolve/2`
  after commit, and reply per `returning`.
- **Failure boundary:** `decide/2` rejections (`{:error, reason}`) reply cleanly
  and keep the server alive. Hydration, unknown `event_type`, OCC, or DB timeout
  faults terminate the server and propagate the OTP exit to the caller.

## Alternatives Considered
- **Replying before `Storage.append` (async writes):** Rejected; reports false
  success on DB failure and lets queued commands evaluate against stale state.
- **Rejecting on `{:already_started, pid}`:** Rejected; neither call has read
  stale state yet, and rejecting leaks internal RAM-eviction timing.
- **`:permanent` or `:transient` restarts:** Rejected; `:permanent` reboots idle
  shutdowns and `:transient` causes restart storms during DB outages.

## Consequences
- **Good:** Per-stream in-memory serialization, non-blocking supervisor startup,
  5-minute RAM eviction, and automatic discard of untrusted RAM state on faults.
- **Trade-offs / Risks:** Callers receive OTP exits on infrastructure crashes,
  and developers must not add UI-only fields to `Aggregate` structs for
  `returning: :state`.

[0001]: 0001-postgres-event-persistence.md
[0002]: 0002-event-codec-and-aggregate-fold.md
