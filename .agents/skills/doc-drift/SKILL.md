---
name: doc-drift
description: >-
  Read-only audit of the Elixir codebase against docs/ and ADRs. Finds
  inconsistencies, undocumented decisions, or stale docs, and asks the user how
  to resolve each one without modifying any code.
---

# Doc-Drift Audit Skill

## Purpose
Compare the actual implementation in `lib/`, `test/`, and `priv/` against the
design specifications and ADRs in `docs/`. Surface any drift so the human can
decide whether the **docs** or the **code** is the source of truth.

## Strict Rule
NEVER modify any file outside `docs/` and `./.agents/skills/`. Even if the user
decides the code is wrong, do NOT fix the code—log it as an action item for the
user to implement. Wrap all edited Markdown files at <= 80 columns.

## Workflow

### Step 1: Gather Context (Read-Only)
1. Read all Markdown files in `docs/` (including `docs/adr/*.md`,
   `docs/glossary.md`, `docs/domain-model.md`, `docs/storage.md`, and
   `docs/architecture.md`).
2. Read the current codebase (`lib/`, `priv/repo/migrations/`, and relevant
   `test/` files).

### Step 2: Check for Specific Drift Categories
Evaluate the code against the docs across these four lenses:
1. **ADR Violations:** Code contradicts an `Accepted` ADR.
2. **Domain / Schema Drift:** Struct fields, command/event names, invariants,
   or DB constraints in code don't match `docs/domain-model.md` or
   `docs/storage.md`.
3. **Undocumented Decisions:** Significant architectural choices exist in code
   that have no ADR or doc coverage.
4. **Stale / Unimplemented Docs:** Docs describe components, fields, or
   guarantees that don't exist in code yet (distinguish "planned/not built yet"
   from "actively contradicted").

### Step 3: Present the Drift Report
Output a concise, numbered list of findings. For each finding, include:
- **ID & Type:** e.g., `[1] ADR Violation`
- **Doc says:** File path + 1-line summary of the documented rule.
- **Code does:** File path + line/module reference + 1-line summary of actual
  behavior.
- **Impact:** Why this mismatch matters (1 sentence).

Skip nitpicks (formatting, minor variable naming). Only report meaningful
structural, behavioral, or contract mismatches.

### Step 4: Interactive Resolution (Wait for User)
After the report, ask me to decide on each item by number using one of four
choices:
- **A (Update Doc):** Code is right—update the doc or supersede the ADR to
  match the code.
- **B (Fix Code):** Doc is right—I will fix the code myself (add nothing to
  code).
- **C (New ADR):** Undocumented decision is intentional—grill me briefly if
  needed, then draft a new ADR.
- **D (Ignore / Planned):** Not a problem right now; leave both as-is.

### Step 5: Apply Approved Doc Updates Only
Once I respond with my choices:
- Execute ONLY the `docs/` edits for items marked **A** or **C** (wrapping all
  lines at <= 80 columns, keeping ADRs under ~60 lines, and updating
  `docs/adr/README.md` if ADRs changed).
- For items marked **B**, print a short checklist of the code changes I
  committed to making myself—without writing any implementation code (use
  "Start Here" doc/test pointers only).
