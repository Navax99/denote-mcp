# Safe Note Editing Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add safe, exact-match note editing with version checks and previews.

**Architecture:** Extend existing operation and MCP wrapper layers. Read versions
from complete file content, delimit editable body using Denote format metadata,
and apply validated changes in Emacs buffers without overwriting unsaved work.

**Tech Stack:** Emacs Lisp, ERT, Denote 4.3.1 for verification,
mcp-server-lib 0.4.0, system diff.

**Spec:** `docs/superpowers/specs/2026-11-24-note-editing-design.md`

## Global Constraints

- Support Org, Markdown YAML/TOML and text; no new package dependencies.
- Protect front matter; require expected version; exactly one literal match.
- Preserve unsaved work, undo, coding systems and existing write restrictions.
- Dry-run must not mutate disk or visiting buffers.
- No structural section editing or multi-fragment patches.

## Review Focus

- Stale disk or visiting buffer contents must never be overwritten.
- A target repeated only in front matter must not count as a body match.
- Multibyte content, CRLF and literal replacement characters remain intact.
- Failed save or unavailable diff must not leave a partial edit.
- Native JSON boolean dry-run must work as well as existing string conventions.

### Task 1: Versioned reads and safe body replacement

**Files:** Modify `denote-mcp-tools.el`; add `tests/denote-mcp-edit-tests.el`.

**Interfaces:** Extend `denote-mcp-tools-get-note(id)` with string `version`.
Add `denote-mcp-tools-edit-note(&key id old-text new-text expected-version dry-run)`
returning an alist with `id`, `version`, `diff`, and `applied`.

- [x] Write ERT tests for all four formats: replace and delete body text, preserve
  exact front matter, return fresh hash, and leave other text unchanged.
- [x] Add rejection cases: empty old text, missing new text, unknown id,
  stale hash, zero/multiple matches, malformed front matter, disabled writes,
  and unsaved visiting buffers. Assert disk and buffer remain unchanged.
- [x] Run tests and confirm failures name missing version/edit functionality.
- [x] Implement version derivation from the same complete content returned by
  the read. Keep existing `body` semantics. Determine protected prefix using
  Denote's supported format definitions; reject unsafe boundaries.
- [x] Implement preview diff and validated buffer edit, with final disk/buffer
  freshness checks and rollback on save failure. Do not load or execute note
  blocks. Reject unavailable diff before any mutation.
- [x] Test preview and no-op invariance, real buffer undo, Unicode, CRLF,
  literal backslashes, stale external modifications and injected save failure.
- [x] Run all ERT tests against the pinned dependencies and commit Task 1.

### Task 2: Expose editing over MCP and document it

**Files:** Modify `denote-mcp.el`, `README.org`, and
`tests/denote-mcp-edit-tests.el`; update CI test loading as needed.

**Interfaces:** Add wrapper
`denote-mcp--tool-edit-note(id old_text new_text expected_version &optional dry_run)`;
register `edit-note`/`denote-edit-note` as a write tool, enabled by default.
Declare dry-run schema to accept boolean or string so JSON booleans validate.

- [x] Write JSON-RPC tests: discovery, required arguments, reading a version,
  preview with native true/false, actual replace, and stale retry error.
- [x] Run and confirm failures from missing tool/wrapper.
- [x] Add wrapper, registry entry, parameter descriptions, and type schema;
  update get-note response description for `version`.
- [x] Document read/preview/apply workflow, system diff requirement, conflict
  errors, supported formats and body-only restriction in README.
- [x] Ensure the existing CI command loads all edit tests, then run complete
  ERT suite, byte compilation and `git diff --check`.
- [x] Request read-only code review, resolve findings and repeat verification.
- [x] Commit and report results. Do not merge into main; confirm publication
  scope before pushing this new feature if not explicitly authorized.

## Execution notes

- Stable mcp-server-lib 0.4.0 does not support `:param-schemas`; `dry_run`
  therefore uses its supported string schema, accepting booleans at runtime.
- 48 ERT tests pass, including the three final-review regression cases.
- Save cleanup errors occurring after an exact, verified disk commit are
  treated as successful edits, keeping buffer and disk synchronized. Failures
  before persistence roll back the buffer; divergent disk content is never
  silently marked as clean.
- No structural editing or unrelated tool changes were added. Work remains
  on the existing non-main branch without a worktree, as requested.
- Final verification: 48/48 tests pass against source and explicitly loaded
  byte-compiled files. A real isolated daemon/stdio check verifies versioned
  reads, nonmutating preview, exact persisted edits and returned version.
- Emacs 29, remote file handlers and unusual encodings were not independently
  tested. No filesystem transaction guarantee is made against writers that
  ignore Emacs locks. Pre-existing optional denote-journal compile warnings
  remain outside this feature.
