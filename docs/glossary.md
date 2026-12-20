# Event Sourcing Glossary

Shared vocabulary for `EventSursen`. Code, ADRs, and architecture docs should
use these terms consistently.

## 1. Messages & Metadata

- **Command:** An imperative request expressing intent to change state (e.g.,
  `WithdrawMoney`). Targets a single consistency boundary and **can be
  rejected** if domain invariants fail.
- **Domain Event:** An immutable fact stated in past tense (e.g.,
  `MoneyWithdrawn`). Represents a state change that already passed validation;
  **cannot be rejected** or mutated once persisted.
- **Recorded Event (Envelope):** The persisted wrapper around a Domain Event
  containing storage and tracing fields (`event_id`, `stream_type`,
  `stream_id`, `stream_version`, `global_position`, `event_type`, `data`,
  `metadata`, `inserted_at`).
- **Causation ID:** Metadata identifier pointing to the direct trigger of a
  message (for example, the Command ID that produced an event).
- **Correlation ID:** Metadata identifier shared across an entire causal chain
  of commands and events to trace an end-to-end workflow.

## 2. Streams & Persistence

- **Event Stream:** An ordered, append-only sequence of events belonging to a
  single write-side consistency boundary, addressed by
  `(stream_type, stream_id)`.
- **Stream Version:** A per-stream sequential integer (`0, 1, 2...`, where `0`
  means an empty/uncreated stream). Used to order events within a stream and
  enforce optimistic concurrency.
- **Global Position:** A store-wide monotonic sequence number across *all*
  streams. Used by projections and subscribers to consume the entire event log
  in order without being restricted to a single stream.
- **Optimistic Concurrency Control (OCC):** Guarding an event append with an
  `expected_version` check (backed by row-level checks on `streams` and a
  uniqueness constraint on `(stream_type, stream_id, stream_version)`) so
  concurrent conflicting decisions fail fast rather than overwriting each
  other.

## 3. Domain Core & Runtime

- **Aggregate:** The pure functional domain module and state struct enforcing
  business invariants. Contains no I/O or OTP process concerns, and is split
  into two pure operations:
  - **`decide(state, command)`:** Evaluates invariants against current state
    and returns uncommitted Domain Event(s) or a rejection error, without
    mutating state.
  - **`evolve(state, event)`:** Pure state-transition function taking
    `(state, domain_event)` and returning the updated `state`. Never fails.
- **Fold (Hydration):** Reconstructing an Aggregate's state by left-folding
  `evolve/2` over its Event Stream starting from initial state.
- **Aggregate Server:** The stateful OTP process (e.g., `GenServer`) that wraps
  a specific Event Stream at runtime, holding the folded Aggregate state in
  memory, serializing incoming commands, and coordinating with storage.
- **Snapshot:** An optional cached checkpoint of folded Aggregate state at a
  known `stream_version` to shorten future folds. Optimization only—never the
  source of truth.

## 4. Read Side & Coordination

- **Projection (Read Model):** A consumer that reads Recorded Events across the
  global log (`global_position`) and materializes query-optimized state (such
  as standard SQL tables). Multiple projections can independently consume the
  same events and can be rebuilt from `global_position = 1`.
- **Checkpoint:** The last `global_position` successfully processed by a
  Projection, persisted so the projection can resume incrementally after
  restarts.
- **Process Manager (Saga):** A coordinator that reacts to persisted events and
  dispatches new commands to one or more Aggregates to drive multi-step
  workflows.
- **Upcasting:** Transforming older persisted event payloads into the current
  Domain Event shape on read as schemas evolve over time.
