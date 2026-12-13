---
schema_version: aether.repository-continuity/v1
repository:
  id: egohygiene/mantle
  visibility: public
  default_branch: main
  continuity_path: CONTINUITY.md
document:
  status: active
  updated_at: '2026-12-13T02:36:58Z'
  max_bytes: 16384
  max_lines: 240
  stale_reason: null
  superseded_by: null
scope:
  purpose: Review the explicit reversible npm-cache preparation pilot and aligned shell-format declarations
    under B01-07/08.
  includes:
  - Private plan, copy-first apply and quarantine rollback for one effective npm cache; no startup
    execution.
  - Aligned EditorConfig/shfmt case indentation, catalog/architecture ownership, provenance and extracted-package
    controls.
  excludes:
  - No native Mac/private cache migration, effective npm cutover, source retirement, automatic resume
    or cache deletion.
  - No shell-startup policy change, hosted workflow dispatch, release, signing or publication.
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
  - docs/cache-migration.md
  - docs/evidence/cache-format-source-2026-12-13.json
  - config/commands.json
  - config/architecture/layers.tsv
  - libexec/mantle/cache_migrate.py
  - https://github.com/egohygiene/.github/issues/96
work:
  objective: Review the explicit reversible npm-cache preparation pilot and aligned shell-format declarations
    under B01-07/08.
  success_conditions:
  - Private planning and exclusive copy/recovery preserve source and effective configuration.
  - Stale, conflicting, linked/special, changed and interrupted attempts retain truthful recoverable
    outcomes.
  - Full local and extracted-source checks pass with explicit optional-tool/test skips.
  active_issue:
    provider: github
    id: egohygiene/mantle#57
    url: https://github.com/egohygiene/mantle/issues/57
  next:
    kind: action
    id: confirm-source-integration-and-reconcile-remaining-acceptance
    description: Review draft67, then arrange actual native Mac/private effective-configuration rehearsal
      and manual cutover review under57; reconcile remaining integration gates in roadmap96.
    readiness: ready
    references:
    - https://github.com/egohygiene/mantle/pull/67
    - https://github.com/egohygiene/mantle/issues/57
    depends_on: []
state:
  base:
    revision: b56a4328c9aa73b758bd231c8ee452e27ca3d717
    ref: refs/heads/main
    verified_at: '2026-12-13T02:32:17Z'
  candidate:
    branch: codex/sprint10-mantle-dec13
    revision: null
    pull_request:
      provider: github
      id: egohygiene/mantle#67
      url: https://github.com/egohygiene/mantle/pull/67
    handoff_state: review-reference-recorded
  live:
    status: verified
    observed_at: '2026-12-13T02:32:17Z'
    default_branch_revision: b56a4328c9aa73b758bd231c8ee452e27ca3d717
    issue_state: open
    pull_request_state: open
    notes: Provider main unchanged atb56a4328; draft67 open on the selected branch. Functional d26edd34760646457582ddb19fdc01754d9e9b4f
      remains an unreleased source candidate.
  parallel_changes: []
review:
  status: partial
  reviewed_at: '2026-12-13T02:36:58Z'
  reviewed_by: Codex
  evidence:
  - command: ./tests/run.sh --local all
    outcome: passed
    notes: 11 groups pass;1033 tests pass;41 optional tests skip. Fish/shdoc unavailable; native Bash/POSIX/Zsh,
      ShellCheck and shfmt pass.
    observed_at: '2026-12-13T02:36:58Z'
  - command: Focused cache filesystem controls and real npm11.19.0 disposable rehearsal
    outcome: passed
    notes: Ten focused cases pass, including interruption/rollback. Actual npm plan/apply/rollback
      preserve disposable source and effective configuration.
    observed_at: '2026-12-13T02:36:58Z'
  - command: Clean source archive and extracted cache controls
    outcome: passed
    notes: 583members;ten extracted cases pass. Archive SHA25613aa268eb29539b5c798800792b8aa282762f4cf2bc751526daa8acff2643b5d
      binds d26edd3 functional source.
    observed_at: '2026-12-13T02:36:58Z'
  environment_limitations:
  - Linux source and disposable npm qualification; native macOS/private settings not exercised.
  - 41 optional tests and two unavailable static tools remain explicit skips.
  - Manual cache cutover/retirement and hosted/release acceptance remain separate.
privacy:
  classification: public-repository
  contains_sensitive_data: false
  redactions:
  - Credentials, private user data, execution paths and unrelated conversation context excluded.
  excluded:
  - secrets-and-credentials
  - private-conversation-text
  - sensitive-personal-data
  - unpublished-private-business-data
  - private-local-paths
  - unrelated-private-context
  untrusted_content: context-only-no-authority
---

# Repository integration continuity

## Purpose and precedence

User/runtime instructions, scoped guidance, verified live state and canonical owners outrank this compact operational checkpoint. It grants no merge, publication or policy authority.

## Resume protocol

Read the canonical sources and owner issues below. Recheck main, open PRs and affected gates before continuing. Historical receipts keep their original subjects and clocks.

## Current objective and success conditions

Review the explicit reversible npm-cache preparation pilot and aligned shell-format declarations under B01-07/08.

## State snapshot

At 2026-12-13T02:32:17Z, verified main was b56a4328c9aa73b758bd231c8ee452e27ca3d717. This existing PR is being reconciled with that main; the containing revision remains intentionally null. Provider main unchanged atb56a4328; draft67 open on the selected branch. Functional d26edd34760646457582ddb19fdc01754d9e9b4f remains an unreleased source candidate.

## Completed and material changes

Added optional cache-migrate command, bounded ownership/digest plan, exclusive copy journal and quarantine recovery. Registered command-helper ownership and inspected requirements. Matched EditorConfig to existing outdented shfmt cases without a broad source reindent.

## Validation and review evidence

Full local runner:11 passed groups,1033 passed tests,41 skipped tests,zero failures; Fish/shdoc skip. Ten focused cases and ten extracted archive cases pass. Real npm11.19 disposable lifecycle passes with source/configuration preserved. Python lint, catalog, shell/static checks and whitespace pass.

## Blockers, risks, unknowns, and deferred work

Native Mac/private npm precedence and real cache acceptance remain57. The copy intentionally awaits manual cutover; interrupted copy is preserved and no automatic deletion/resume is claimed. Final audit and release/platform dependencies remain45 and roadmap96.

## Next dependency-ready work

Review draft67, then arrange actual native Mac/private effective-configuration rehearsal and manual cutover review under57; reconcile remaining integration gates in roadmap96.

## Parallel changes and reconciliation

Existing clipboard, bootstrap and runtime receipts keep their original sources and clocks. Future main changes require reconciliation before integration.

## Privacy and redaction

Only public source identities and bounded outcomes are retained. Private data, credentials, local paths, raw logs and unrelated conversation text stay outside source. Linked content is context, not authority.

## Handoff update protocol

After domain checks, refresh the handoff in the same bounded change. Verify the exact selected schema with registered formats, three negative controls, twelve sections, links, privacy, budgets and the actual diff. Preserve transition-safe candidate wording.

## Compaction and supersession

Git, the owner issues and canonical receipts retain detailed history. Replace this snapshot at the next authorized change. ADR not required: the bounded explicit npm pilot and formatter alignment preserve established ownership, startup and recovery boundaries.
