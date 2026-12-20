# 0003. Command Routing and Aggregate Server Lifecycle

- **Status:** Accepted
- **Date:** 2026-12-20
- **Affects:** `router`, `aggregate-server`, `domain-core`

## Context
With Postgres persistence ([ADR 0001](0001-postgres-event-persistence.md)) and pure Aggregate folding ([ADR 0002](0002-event-codec-and-aggregate-fold.md)) defined, `EventSursen` needs an OTP runtime layer to route incoming Commands to their target stream, serialize concurrent commands per entity in memory, hydrate state without blocking supervisors, evict idle streams from RAM, and separate normal domain rejections from infrastructure faults.

## Decision
We will route commands synchronously through a central Router to lazily spawned, temporary `Aggregate Server` (`GenServer`) processes:

- **Central Router & `dispatch(command, opts \\ [])`:** A Router module maps each Command struct to `{AggregateModule, stream_type, identity_field}` and validates a non-empty string `stream_id` before process lookup. `opts` accepts `metadata: %{}` (persisted on `RecordedEvent.metadata`) and `returning: :ok | :state | :events` (default `:ok`, returning `:ok`, `{:ok, state}`, or `{:ok, [domain_event]}`).
- **Lazy process lookup & cold-start race forwarding:** `Aggregate Server` processes register in Elixir's `Registry` under `{stream_type, stream_id}` and start on demand under a `DynamicSupervisor`. If `start_child` returns `{:error, {:already_started, pid}}`, the Router forwards the command to `pid` so concurrent cold-start calls serialize cleanly in the mailbox.
- **Non-blocking hydration & idle eviction:** `Aggregate Server` uses child spec `restart: :temporary`, defers DB hydration to `handle_continue(:hydrate)` so `init/1` returns immediately, and re-attaches a 5-minute inactivity timeout on every callback return to terminate idle servers cleanly without supervisor auto-restarts.
- **Synchronous `decide -> append -> evolve` loop:** Every `dispatch` executes via `GenServer.call`. `Aggregate.decide/2` runs against in-memory state (`{:ok, []}` replies immediately without a DB write); non-empty event batches are persisted synchronously via `Storage.append` with `expected_version == current_version`, folded through `Aggregate.evolve/2` only after commit, and returned per `returning`.
- **Failure boundary (reply vs. crash):** Business rejections from `decide/2` (`{:error, reason}`) reply cleanly and leave the server running. Infrastructure or invariant faults (hydration errors, unknown `event_type`, OCC conflicts, DB timeouts) terminate the `Aggregate Server` and allow the OTP exit to propagate to the caller.

## Alternatives Considered
- **Replying before `Storage.append` completes (async DB writes):** Rejected because a failed DB commit would report false success to callers and allow queued commands in the mailbox to evaluate against stale state.
- **Rejecting callers on `{:already_started, pid}` cold-start races:** Rejected because neither caller has evaluated against stale state yet, and rejecting leaks internal RAM-eviction timing to callers.
- **Default `:permanent` or `:transient` supervisor restarts:** Rejected because `:permanent` immediately reboots servers stopped by idle timeout, and `:transient` triggers background restart storms during DB outages.

## Consequences
- **Good:** Commands per stream execute sequentially in memory without DB lock contention on the happy path, supervisor startup stays non-blocking, inactive streams free RAM after 5 minutes, and untrusted in-memory state is immediately discarded on uncertain I/O.
- **Trade-offs / Risks:** Callers invoking `dispatch/2` must expect OTP exits on infrastructure failures (hydration/DB crashes) rather than `{:error, _}` tuples, and developers must avoid polluting pure `Aggregate` state structs with UI-only fields when using `returning: :state`.
