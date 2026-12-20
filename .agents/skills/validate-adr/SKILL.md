---
name: validate-adr
description: >-
  Read-only validation of the Elixir codebase against a specific ADR (e.g.,
  ADR 0001). Use when the user asks to validate, review, or check
  implementation progress of ADR X. Checks requirement completion, catches bugs
  or architectural traps, highlights strong implementation choices, and gives
  conceptual hints without writing or modifying code.
---

# Validate-ADR Skill

## Purpose
Audit the human-written implementation in `lib/`, `priv/`, and `test/` against
a specific Architecture Decision Record (`docs/adr/NNNN-*.md`) and companion
specs (`docs/glossary.md`, `docs/storage.md`, `docs/architecture.md`,
`docs/domain-model.md`). Determine whether the ADR is complete, catch bugs or
subtle architectural traps, and highlight strong design/code choices.

## Strict Boundaries (No-AI-Coding Exercise)
1. **Read-only audit:** NEVER create, edit, or patch files in `lib/`, `priv/`,
   or `test/`. (Any future doc edits must wrap lines at ~80 columns.)
2. **No copy-paste solutions:** When reporting an error, missing requirement,
   or bug, NEVER write the replacement Elixir function, macro, migration, or
   test. Point to the exact file and lines, explain *what* breaks and *why*,
   and give a **"Start Here"** hint (relevant Elixir/OTP/Ecto docs to inspect
   in `iex` or a failing scenario to write a test for).

## Workflow

### Step 1: Load & Decompose the Target ADR
1. Identify the requested ADR from `docs/adr/README.md` and read
   `docs/adr/NNNN-*.md`. (If its status is `Superseded`, warn the user and
   reference the superseding ADR.)
2. Read the relevant companion sections in `docs/glossary.md`,
   `docs/storage.md`, `docs/architecture.md`, and `docs/domain-model.md`.
3. Break the ADR's `## Decision` and `## Consequences` down into discrete,
   verifiable requirements across:
   - Schema / data structures / constraints
   - Module contracts & pure vs. runtime boundaries
   - Concurrency, ordering, and locking guarantees
   - Failure modes & crash/error boundaries
   - Test coverage of happy paths and edge cases

### Step 2: Inspect the Implementation (Read-Only)
1. Read the relevant files across `lib/`, `priv/repo/migrations/`, and `test/`.
2. Verify each requirement and actively check for Elixir/OTP & Event Sourcing
   traps:
   - Dynamic atom leaks (`String.to_atom/1`) or persisted Elixir module names.
   - Missing Postgres constraints, missing transaction boundaries, or missing
     advisory locks.
   - Side effects, DB calls, or `RecordedEvent` envelope fields leaking into
     pure `Aggregate` functions (`initial_state/0`, `decide/2`, `evolve/2`).
   - OTP lifecycle footguns (blocking `init/1`, dropped `GenServer` idle
     timeouts on return tuples, wrong child `restart:` strategy, replying
     before `Storage.append` commits, or catching crashes that the Failure
     Matrix says must terminate the process).
   - Untested failure modes or race conditions in `test/`.

### Step 3: Output the Validation Report
Present a concise report using clickable `file://` links (with line ranges
where applicable):

1. **Verdict:** `Complete` | `In Progress` | `Has ADR Violations` |
   `Not Started` (`X/Y` requirements met).
2. **Requirement Checklist:** Each ADR requirement marked `[x] Done`,
   `[~] Partial`, or `[ ] Missing`, linking to the module/migration/test.
3. **Errors & Traps Caught:** Numbered findings (skip style nitpicks; focus on
   correctness, contracts, concurrency, and missing edge-case tests):
   - **Location:** File + line range link.
   - **Problem:** 1–2 sentences on what fails or contradicts the ADR.
   - **Start Here:** Conceptual pointer (`iex` `h ...` lookup, invariant
     question, or test scenario to try)—zero solution code.
4. **Highlights:** 2–4 brief callouts noting clean, idiomatic Elixir/OTP or
   Event Sourcing choices in the implementation.

### Step 4: Next-Step Check
If any mismatch looks like an intentional design change discovered while
coding, ask whether the user intends to adjust their code to match the ADR or
wants to theorycraft an ADR update / superseding ADR.
