---
schema_version: aether.repository-continuity/v1
repository:
  id: egohygiene/mantle
  visibility: public
  default_branch: main
  continuity_path: CONTINUITY.md
document:
  status: active
  updated_at: '2026-12-12T20:34:00.003017+00:00'
  max_bytes: 16384
  max_lines: 240
  stale_reason: null
  superseded_by: null
scope:
  purpose: Extend the existing cb command with explicit reads, inspection and optional Termux/Windows/terminal
    backends.
  includes:
  - Existing standalone CLI compatibility, one operation-aware backend resolver and controlled clipboard
    boundaries.
  - User guide, catalog/provenance, actual local suite and extracted source-package qualification.
  excludes:
  - Shell startup, user clipboard access, private prototype import or home migration.
  - Hosted/native-device qualification, policy changes, releases, signing or publication.
  precedence:
  - user-and-runtime-instructions
  - scoped-repository-instructions
  - live-repository-and-work-tracker-state
  - canonical-repository-sources
  - continuity-checkpoint
  canonical_sources:
  - AGENTS.md
  - CONTRIBUTING.md
  - ARCHITECTURE.md
  - PROVENANCE.md
  - bin/cb
  - docs/clipboard.md
  - config/commands.json
  - tests/bin/coverage-map.tsv
  - docs/evidence/clipboard-source-qualification-2026-12-12.json
  - https://github.com/egohygiene/mantle/issues/65
  - https://github.com/egohygiene/.github/issues/96
work:
  objective: Extend the existing cb command with explicit reads, inspection and optional Termux/Windows/terminal
    backends.
  success_conditions:
  - Preserve copy inputs and meaningful statuses while making reads and inspection explicit.
  - Keep optional bridge paths literal and terminal copies opt-in, byte-bounded and refused on redirected
    stdout.
  - Qualify source and extracted archive without accessing a real clipboard; retain native host gates.
  active_issue:
    provider: github
    id: egohygiene/mantle#65
    url: https://github.com/egohygiene/mantle/issues/65
  next:
    kind: issue
    id: egohygiene/realm#40
    description: Prepare the repeatable native cheat acceptance draft and put remaining image/native gates
      in the shared closeout queue.
    readiness: ready
    references:
    - https://github.com/egohygiene/realm/issues/40
    - https://github.com/egohygiene/.github/issues/96
    depends_on: []
state:
  base:
    revision: 9b2eb5d6206ed45a45f4642bf7c33ae96133e278
    ref: refs/heads/main
    verified_at: '2026-12-12T20:34:00.003017+00:00'
  candidate:
    branch: codex/65-clipboard-capabilities-dec12
    revision: null
    pull_request: null
    handoff_state: ready-for-review
  live:
    status: verified
    observed_at: '2026-12-12T20:34:00.003017+00:00'
    default_branch_revision: 9b2eb5d6206ed45a45f4642bf7c33ae96133e278
    issue_state: open
    pull_request_state: not-applicable
    notes: Fresh provider main/PR reads confirm base9b2 and no open Mantle PR. Issue65 is open. This source
      candidate is not merged or released. Prior caller64 and its producer dependencies are already integrated.
  parallel_changes: []
review:
  status: partial
  reviewed_at: '2026-12-12T20:34:00.003017+00:00'
  reviewed_by: Codex
  evidence:
  - command: ./tests/run.sh --local all
    outcome: passed
    notes: 10 groups pass; 1064 TAP records:1021 passes,43 explicit skips; Fish/ShellCheck/shdoc static
      gates skipped in this runner PATH.
    observed_at: '2026-12-12T20:34:00.003017+00:00'
  - command: ./bin/mantle profiles validate; ./bin/mantle catalog validate
    outcome: passed
    notes: 6 profiles and90 command records pass.
    observed_at: '2026-12-12T20:34:00.003017+00:00'
  - command: ShellCheck0.8.0 --severity=style on changed shell files; Ruff0.16.2 on the Python fixture;
      git diff --check
    outcome: passed
    notes: Passed. The separate changed-file ShellCheck result does not remove the full-runner skip or
      qualify the entire source with that tool.
    observed_at: '2026-12-12T20:34:00.003017+00:00'
  - command: scripts/package-release.py --version 1.0.0; extracted ./tests/run.sh --local tests/bin/cb.bats
    outcome: passed
    notes: Actual clean functional125852a source archive has575 members; all32 extracted cases pass; archive
      SHA is in the qualification receipt. This is an unsigned local package, not a release.
    observed_at: '2026-12-12T20:34:00.003017+00:00'
  environment_limitations:
  - Linux x86_64 source and controlled-provider qualification; no native macOS, Windows, Android/PRoot
    or live clipboard roundtrip.
  - OSC 52 captures establish bounded emitted bytes, not actual terminal/tmux acceptance.
  - Full local runner skipped 43 optional cases and three unavailable static tools. Targeted ShellCheck0.8.0
    ran separately on changed shell files.
  - No hosted Actions, act, release signing, publication, private-machine migration or policy promotion.
  - Archive binds the functional checkpoint. Later handoff/evidence-only commits do not change its runtime
    inputs.
privacy:
  classification: public-repository
  contains_sensitive_data: false
  redactions:
  - Private execution paths, raw logs and unrelated task context omitted.
  excluded:
  - secrets-and-credentials
  - private-conversation-text
  - sensitive-personal-data
  - unpublished-private-business-data
  - private-local-paths
  - unrelated-private-context
  untrusted_content: context-only-no-authority
---

# Mantle clipboard handoff

## Purpose and precedence

User/runtime instructions, scoped guidance, verified live evidence and canonical sources outrank this checkpoint. Mantle owns clipboard behavior; Realm owns optional host/environment provisioning.

## Resume protocol

Read the clipboard guide and issue65, inspect main and this branch, and verify current source/PR state. The prior manual EgoLint caller is merged; its original canary receipts retain their source dates.

## Current objective and success conditions

Extend the existing cb command with explicit reads, inspection and optional Termux/Windows/terminal backends.

## State snapshot

Base/main was 9b2eb5d6206ed45a45f4642bf7c33ae96133e278 at 2026-12-12T20:34:00.003017+00:00; no open Mantle PR was observed. Functional checkpoint 125852a7a9587fd1f030e0d0759c5fe714e6f3b4 is locally committed. The containing handoff commit and future PR reference are intentionally null.

## Completed and material changes

bin/cb owns one operation-aware resolver, explicit --read/--doctor, native/host Termux commands, win32yank and opt-in bounded OSC52. Existing copy/file/stdin and status behavior remains. docs/clipboard.md owns the interface and platform limits; catalog/coverage/provenance are updated. No runtime activation, private prototype, artwork, baseline or release workflow changes.

## Validation and review evidence

The full local runner passes10groups with1021passes/43skips. Profiles/catalog validate6/90. Targeted ShellCheck0.8.0 and Python Ruff pass. The actual source archive at functional125852a passes all32 clipboard cases after extraction. The receipt records exact file/tool/archive identities. An initial formatting-only failure was repaired with the runner's explicit shfmt language flags before the passing full rerun.

## Blockers, risks, unknowns, and deferred work

Native macOS/Windows/Android/PRoot and actual emulator/tmux/clipboard roundtrips remain open under issue65 and shared96. Full runner skips three static tools and43 optional cases; no skipped capability is qualified. Existing release26, platform58 and private XDG/cutover56-60 gates remain with their owners. No hosted run, full EgoLint migration, signing or publication occurred.

## Next dependency-ready work

Prepare the Realm40 native cheat acceptance draft; keep remaining host/image gates and optional-work snags in shared96 for the final piece-by-piece reconciliation.

## Parallel changes and reconciliation

No overlapping Mantle PR was observed. Realm74 remains an independent workspace draft. Reconcile any later root handoff semantically; preserve source-bound prior native and release evidence instead of transferring it to this candidate.

## Privacy and redaction

All providers are controlled substitutes and terminal escapes are captured in a private PTY. Only public identities, hashes, counts and bounded results are retained. No clipboard contents, private inventory, credentials or machine paths enter source evidence.

## Handoff update protocol

Refresh after domain checks and fresh provider evidence, then validate the selected shared schema with real formats/negative controls, exact twelve headings, local links and budgets. No native Mantle continuity-policy or released-conformer claim is inferred.

## Compaction and supersession

Git, issue65 and the qualification receipt retain detail. Replace this operational snapshot on the next authorized change. ADR not required: this extends the existing standalone clipboard boundary while preserving startup, owner architecture and publication authority.
