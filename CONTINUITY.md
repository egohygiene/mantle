---
schema_version: aether.repository-continuity/v1
repository:
  id: egohygiene/mantle
  visibility: public
  default_branch: main
  continuity_path: CONTINUITY.md
document:
  status: active
  updated_at: '2026-12-09T18:46:46.400482+00:00'
  max_bytes: 16384
  max_lines: 240
  stale_reason: null
  superseded_by: null
scope:
  purpose: Prepare a manual-only Mantle caller for the pinned shared native EgoLint trial.
  includes:
  - Thin immutable workflow caller, documented source lineage, report consent and rollback.
  - Actual source-qualified local canaries and current Mantle validation with explicit optional skips.
  excludes:
  - Shell/runtime, executable-role, policy, baseline, installation, release or existing automation changes.
  - Hosted Actions, artifacts, engine execution, dashboard publication or new artwork approval.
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
  - .github/workflows/egolint-native.yml
  - docs/lint-trial.md
  - README.md
  - https://github.com/egohygiene/relay/pull/214
  - https://github.com/egohygiene/egolint/pull/143
work:
  objective: Prepare a manual-only Mantle caller for the pinned shared native EgoLint trial.
  success_conditions:
  - Expose only manual typed inputs and delegate execution and policy to their existing owners.
  - Pin the reviewable Relay and EgoLint sources; keep retention explicitly off by default.
  - Preserve findings, source roles, existing checks and shell startup while establishing a reviewable
    consumer path.
  active_issue: null
  next:
    kind: action
    id: review-mantle-native-lint-trial
    description: Review producer142, Relay214 and caller143 before this Mantle caller; then choose a real
      manual run and review reported findings against maintained source roles.
    readiness: ready
    references:
    - https://github.com/egohygiene/relay/issues/49
    - https://github.com/egohygiene/egolint/pull/142
    - https://github.com/egohygiene/relay/pull/214
    - https://github.com/egohygiene/egolint/pull/143
    depends_on: []
state:
  base:
    revision: 4888ff58c563e295718cde5f002afb9aa999e3fa
    ref: refs/heads/main
    verified_at: '2026-12-09T18:46:46.400482+00:00'
  candidate:
    branch: codex/egolint-native-trial-dec9
    revision: null
    pull_request: null
    handoff_state: ready-for-review
  live:
    status: verified
    observed_at: '2026-12-09T18:46:46.400482+00:00'
    default_branch_revision: 4888ff58c563e295718cde5f002afb9aa999e3fa
    issue_state: not-applicable
    pull_request_state: not-applicable
    notes: Rechecked current main4888 and no open Mantle PR. User-authorized consumer source slice; no
      Mantle candidate PR exists at this observation. Cross-repository sources142/214/143 are public drafts,
      not a released distribution.
  parallel_changes:
  - provider: github
    id: egohygiene/egolint#142
    url: https://github.com/egohygiene/egolint/pull/142
  - provider: github
    id: egohygiene/relay#214
    url: https://github.com/egohygiene/relay/pull/214
  - provider: github
    id: egohygiene/egolint#143
    url: https://github.com/egohygiene/egolint/pull/143
review:
  status: partial
  reviewed_at: '2026-12-09T18:46:46.400482+00:00'
  reviewed_by: Codex
  evidence:
  - command: ./bin/mantle profiles validate; ./bin/mantle catalog validate
    outcome: passed
    notes: 6 profiles and90 command records validate.
    observed_at: '2026-12-09T18:46:46.400482+00:00'
  - command: ./tests/run.sh --local all with Bats1.12.0 at713504bc0224a19b3d7c7958c18dc07f64f54b44
    outcome: passed
    notes: Runner10groups pass, zero failures.1042 TAP records contain999 passes and43 explicit skips;
      static checks separately skip Fish, ShellCheck and shdoc. No skipped platform/tool is qualified.
    observed_at: '2026-12-09T18:46:46.400482+00:00'
  - command: ./tests/run.sh --local tests/contract/documentation.bats; actionlint1.7.7; immutable caller-byte
      and receiver contract checks
    outcome: passed
    notes: Three documentation controls pass after the guide/README change. Caller matches exact EgoLint1ee7166
      example and Relaydd26094 inputs; actionlint disables shellcheck/pyflakes integrations.
    observed_at: '2026-12-09T18:46:46.400482+00:00'
  - command: Actual local EgoLint Action entrypoint with real Cargo on exact Mantle4888 source
    outcome: passed
    notes: 'Producerf26e5a1: observe0 and enforce1 retain identical222 findings; tracked bytes/modes/index
      remain unchanged. Prepared Cargo caches reused; receipt stays at the exact reviewed Relay source.'
    observed_at: '2026-12-09T18:46:46.400482+00:00'
  - command: Pinned shared continuity schema/formats/three negatives, headings/links/privacy/budgets and
      git diff --check
    outcome: passed
    notes: Structural handoff validation only. No selected native Mantle continuity policy or official
      released conformer result is inferred.
    observed_at: '2026-12-09T18:46:46.400482+00:00'
  environment_limitations:
  - No hosted workflow_call, artifact upload, act, full-engine run, native Mac/Windows or signing/publication
    was performed.
  - 43 Bats cases and3 static-tool checks are explicitly skipped; their corresponding optional tools/platforms
    remain unqualified.
  - 222 reported lint findings remain under role/applicability review. No suppressions, baseline changes
    or chmod were applied.
  - Relay214 retains independently reproduced broader full-suite debt; Mantle source preparation does
    not waive its acceptance.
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

# Mantle native lint trial

## Purpose and precedence

User/runtime instructions, scoped rules, live evidence and canonical sources outrank this checkpoint. Mantle owns invocation and role review, Relay owns shared execution and EgoLint owns lint semantics.

## Resume protocol

Read the manual caller, guide and exact upstream source references. Recheck main and all dependent drafts. The prior Identity browser-pack change is already part of the base; preserve its source/output receipts and approvals.

## Current objective and success conditions

Prepare a manual-only Mantle caller for the pinned shared native EgoLint trial.

## State snapshot

Main was `4888ff58c563e295718cde5f002afb9aa999e3fa` at `2026-12-09T18:46:46.400482+00:00`, with no open Mantle PR. This containing source candidate has null self revision/PR and does not claim a run or deployment.

## Completed and material changes

Add one manual-only typed workflow using immutable Relaydd26094 and EgoLintf26e5a1. Add native trial guidance, exact first-party MIT source lineage and a README link. Keep reports opt-in and native fast/observe as defaults. No runtime, baseline, file mode, installed tool or release source is changed.

## Validation and review evidence

Profiles/catalog pass. The full local runner passes10groups with1042 TAP records:999 passes/43skips, plus3 static-tool skips. Focused documentation controls and actionlint pass. Actual local Action/Cargo canaries at exact base4888 preserve source/index and the same222 findings across observe/enforce. Caller bytes and input types match immutable upstream sources.

## Blockers, risks, unknowns, and deferred work

Hosted scheduling/uploads, engine, released adoption and native Mac proof remain open. Review diagnostic applicability against the maintained layer inventory and upstream shell-role process before changing permissions or exclusions. Observe0 is not a clean repository or Health score. Relay baseline validation debt remains explicit.

## Next dependency-ready work

Review producer142, Relay214 and caller143 before this Mantle caller; then choose a real manual run and review reported findings against maintained source roles.

## Parallel changes and reconciliation

EgoLint142 supplies adoption context; Relay214 supplies the shared workflow; EgoLint143 supplies the packaged caller. This repository owns only its separate caller and guide. Health150 and declared-dependency148 remain the later dashboard integration owners.

## Privacy and redaction

Keep raw reports private until retention is explicitly selected and diagnostics reviewed. Store only public identities, hashes, counts and bounded outcomes here. No credentials, private paths or conversation context enter source.

## Handoff update protocol

Refresh after domain validation and fresh provider evidence. Verify the pinned shared schema with real formats and negative controls, twelve sections, links and budgets. Preserve optional skips and exact older receipt attribution; do not invent native-policy conformance.

## Compaction and supersession

Git and the linked source receipts retain history; replace this operational snapshot on the next authorized change. ADR not required: the change selects an existing read-only trial without changing architecture, executable roles, owner policy or publication authority.
