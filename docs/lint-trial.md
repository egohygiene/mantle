# Native EgoLint trial

After this caller is reviewed and merged onto the default branch, select
**Actions → EgoLint shared native trial → Run workflow**. Start with `fast`, `observe`, an empty
config path and report retention off. The workflow is manual-only, grants `contents: read`, and
does not change shell startup, install Mantle or replace existing validation.

The caller pins Relay `dd260941181a72a9c16944b9e922067398e81bbd`, which separately pins EgoLint
`f26e5a17e0114792d342db2817b004b4d61d15e9`. These are reviewable alpha source inputs, not claimed
signed releases. Native checks need no Docker or published engine image. Read the
[shared execution guide](https://github.com/egohygiene/relay/blob/dd260941181a72a9c16944b9e922067398e81bbd/docs/egolint-native.md)
for the supported mode, profile, input, exit-code and retention contract.

Observe preserves findings while completed findings are nonblocking; configuration and execution
errors still fail. Manual runs on dispatch. Ratchet requires a separately reviewed consumer
baseline/checksum and explicit evaluation date. Enforce fails on applicable blocking findings. The
workflow never changes modes, creates suppressions, generates fixes or edits source by itself.

Canonical JSON/SARIF retention is an explicit choice and lasts three days for repository readers.
Raw engine reports, logs and the source tree are not uploaded. Keep retention off while evaluating
the diagnostics. For local execution, use the
[source-pinned CLI quickstart](https://github.com/egohygiene/egolint/blob/1ee7166f37523e9eec2f27608ffed85192f9ee39/docs/quickstart.md).

## Actual local evidence and next review

The [local Action receipt](https://github.com/egohygiene/relay/blob/dd260941181a72a9c16944b9e922067398e81bbd/docs/evidence/egolint-native-trial-2026-12-09.json)
records real Cargo and native CLI execution against Mantle source
`4888ff58c563e295718cde5f002afb9aa999e3fa`. It retained 222 reported findings in both observe
(exit 0) and enforce (exit 1), with identical findings and unchanged tracked source/mode/index bytes.
Prepared Cargo caches were reused. This does not establish a hosted workflow run, clean Mantle
baseline, full-engine scan or native Mac qualification.

Review each finding against Mantle's source/executable roles and
[layer inventory](../config/architecture/layers.tsv). Runtime libraries and test helpers can be
source-only interfaces. Use EgoLint's
[governed role review](https://github.com/egohygiene/egolint/blob/f26e5a17e0114792d342db2817b004b4d61d15e9/docs/shell-entrypoint-roles.md)
before changing permissions or accepting exclusions. The trial changes no executable bits or
baseline policy to manufacture a pass.

The current canonical native reports include source commit/tree/dirty metadata. A reviewed
revision-bound Health adapter under [Relay #150](https://github.com/egohygiene/relay/issues/150)
is still needed before those reports feed Intelligence dashboards. Existing typed architecture
graphs remain under [Relay #148](https://github.com/egohygiene/relay/issues/148); observe exit 0 is
not a healthy dashboard score or live publication.

## Source and rollback

The caller is mirrored byte-for-byte from the first-party MIT-licensed
[EgoLint consumer example](https://github.com/egohygiene/egolint/blob/1ee7166f37523e9eec2f27608ffed85192f9ee39/integrations/github/relay.example.yml).
Its copyright and SPDX notices are retained. Relay owns execution; EgoLint owns validation; Mantle
owns when it invokes the trial and how it reviews findings. Removing this one manual workflow
disables the trial without changing existing validation or shell files. No workflow was dispatched
and no repository setting, release, installation or publication was activated for this source change.
