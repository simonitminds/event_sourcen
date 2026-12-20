# Architecture

See [ADR 0003][0003] for command routing and `Aggregate Server` decisions.

## OTP Process Lifecycle

- **Supervision Tree Components:**
  - `EventSursen.Repo` — Postgres persistence pool ([ADR 0001][0001]).
  - `Registry` (`:unique` keys) — maps `{stream_type, stream_id}` to active
    `Aggregate Server` PIDs.
  - `DynamicSupervisor` — spawns `Aggregate Server` children lazily on demand.
- **Command Dispatch Contract:**
  ```elixir
  @type dispatch_opt ::
          {:metadata, map()} | {:returning, :ok | :state | :events}
  @spec dispatch(struct(), [dispatch_opt()]) ::
          :ok | {:ok, term()} | {:ok, [struct()]} | {:error, term()}
  ```
- **`Aggregate Server` Lifecycle:**
  1. **Lookup / Spawn:** Router resolves
     `{AggregateModule, stream_type, identity_field}` from the Command struct,
     extracts a non-empty string `stream_id`, and looks up or starts the
     `Aggregate Server` under `DynamicSupervisor` (treating
     `{:error, {:already_started, pid}}` as `{:ok, pid}`).
  2. **Init & Hydrate:** `use GenServer, restart: :temporary`. `init/1` returns
     `{:ok, initial_server_state, {:continue, :hydrate}}` immediately.
     `handle_continue(:hydrate, state)` loads and folds events from Postgres
     ([ADR 0002][0002]) and arms the 5-minute (`300_000` ms) idle timeout.
  3. **Command Execution:** `handle_call` runs `Aggregate.decide/2`.
     - `{:ok, []}` -> replies immediately (`:ok`, `{:ok, state}`, or
       `{:ok, []}`) without touching Postgres; re-arms the 5-minute timeout.
     - `{:ok, events}` -> calls `Storage.append` synchronously with
       `expected_version == current_version` and `metadata`, folds
       `Aggregate.evolve/2` over `events`, increments `current_version`,
       replies per `:returning`, and re-arms the 5-minute timeout.
  4. **Idle Eviction:** On `:timeout` in `handle_info(:timeout, state)`,
     terminates normally (`{:stop, :normal, state}`). Because `restart` is
     `:temporary`, `DynamicSupervisor` does not restart it.
- **OTP Exploration Trail ("Start Here"):**
  1. Check `h Registry` (specifically `:via` tuple naming:
     `{:via, Registry, {RegistryName, key}}`).
  2. Check `h DynamicSupervisor.start_child/2` and verify how
     `{:error, {:already_started, pid}}` behaves when two processes race to
     start the same `:via`-named child.
  3. Check `h GenServer` sections on **Timeouts** (why every `handle_continue`
     and `handle_call` tuple must include the timeout ms) and
     `restart: :temporary` in child specifications.

## Write-to-Read Handoff

TBD (deferred to Projections ADR).

## Failure Matrix

- **Unregistered Command struct (Router):**
  `Aggregate Server` not reached; no supervisor action. Caller sees a fast
  exception / failure (wiring bug).
- **Empty or `nil` `stream_id` (Router):**
  `Aggregate Server` not reached; no supervisor action. Caller receives
  `{:error, :invalid_stream_id}`.
- **Cold-start spawn tie `:already_started` (Router):**
  Winner hydrates while loser's call queues in mailbox; no supervisor action.
  Caller receives normal synchronous result.
- **Domain rejection `decide/2 -> {:error, reason}` (`Aggregate Server`):**
  Server stays alive with state/version unchanged and re-arms idle timer.
  Caller receives `{:error, reason}`.
- **Hydration failure — DB down / unknown event / bad JSON (`:hydrate`):**
  Server terminates abnormally; supervisor does **not** restart (`:temporary`).
  Caller receives OTP process exit from `GenServer.call`.
- **OCC conflict on `Storage.append` (`handle_call`):**
  Server terminates abnormally (discards stale RAM state); supervisor does
  **not** restart (`:temporary`). Caller receives OTP process exit.
- **Uncertain DB timeout / disconnect on `Storage.append` (`handle_call`):**
  Server terminates abnormally (discards untrusted RAM state); supervisor does
  **not** restart (`:temporary`). Caller receives OTP process exit.
- **5 minutes of inactivity `:timeout` (`handle_info`):**
  Server stops cleanly (`{:stop, :normal, state}`); supervisor does **not**
  restart (`:temporary`). Wakes lazily on next command.

[0001]: adr/0001-postgres-event-persistence.md
[0002]: adr/0002-event-codec-and-aggregate-fold.md
[0003]: adr/0003-command-routing-and-aggregate-server.md
