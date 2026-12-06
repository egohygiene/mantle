# Mantle release and recovery guide

Mantle defines portable source distributions. This source candidate prepares a
manual release path; no published Mantle release or current signature is claimed.
A future approved release must be pinned by its exact semantic version,
checksummed, signed with GitHub Actions OIDC through Sigstore, and accompanied
by GitHub build provenance. A standalone POSIX shell bootstrap now prepares
an explicit convenience route from reviewed bootstrap code to the exact verified
release bundle; the existing Bash installer remains the lifecycle owner.

`v1.0.0` is the proposed first stable release. Source checkouts retain
`0.1.0-dev`; packaging derives the archive version from the exact selected tag.
The [v1 readiness guide](v1-readiness.md) records the successful Linux and
Apple Silicon macOS candidate checks, their exact revision and remaining
current-main qualification, signature, attestation and publication gates.

## Supported environments

| Environment | Support level | Activation path | Notes |
| --- | --- | --- | --- |
| Bash 3.2+ | Supported | Installer-managed block in the user startup file or `source ".shellrc"` | The installer remains compatible with macOS's stock Bash. |
| Zsh | Supported | Installer-managed block in explicitly supplied `"$ZDOTDIR/.zshrc"`, otherwise `"$HOME/.zshrc"`, or `source ".shellrc"` | An explicitly supplied empty/relative `ZDOTDIR` is rejected; no global Zsh options are changed. |
| Fish | Supported | Installer-managed `"$XDG_CONFIG_HOME/fish/conf.d/mantle.fish"` | Fish uses its native runtime and never sources Bash files. |
| Linux and WSL | Supported | `platforms/linux/runtime.sh` | A Linux test job is declared; exact-candidate execution evidence is required. |
| macOS | Supported | `platforms/darwin/runtime.sh` | A native macOS test job is declared; exact-candidate execution evidence is required. |
| MSYS2 and Git Bash | Experimental | `platforms/windows/runtime.sh` | Native PowerShell is intentionally out of scope. |
| Devcontainers and CI | Supported non-interactively | `--no-shell-hook` | No startup file needs to be changed. |

Activation is additive: Mantle writes only its marked block or its own Fish
fragment. It never replaces a system shell, calls `chsh`, changes shell
preferences, runs with elevated privilege, or contacts the network while a
shell starts.

## Portable release bootstrap

The standalone [`bootstrap.sh`](../bootstrap.sh) prepares the convenient
POSIX shell entrypoint for Linux/WSL and macOS. Native Windows Python, including
Python reached through MSYS2/Git Bash, is rejected with an actionable error; use
Linux Python inside WSL. Native PowerShell remains a separate future surface.
**No Mantle release is currently published.** These download commands become
usable only after a separately approved authentic release is published.

Install Python 3.9+, Bash 3.2+, curl or wget, Cosign 3.0.6+, and GitHub CLI
2.68.1+ independently before using the bootstrap. The GitHub CLI must support
`attestation verify` with certificate identity, source digest/ref, local bundle
and hosted-runner checks. Missing tools produce an actionable failure; the
bootstrap never installs its verifiers or requests privilege. Local-bundle
verification with this GitHub CLI does not require `gh auth login` or a token;
the official [v2.68.1 auth regression test](https://github.com/cli/cli/blob/fc19ff321a4b7f4198f788f08da20249c7950fbd/pkg/cmd/attestation/verify/verify_test.go#L333)
checks that `--bundle` bypasses login preflight. HTTPS access is still required.

After publication, the latest-release convenience route is:

```sh
curl --proto '=https' --tlsv1.2 --fail --silent --show-error --location \
  "https://raw.githubusercontent.com/egohygiene/mantle/main/bootstrap.sh" |
  sh -s -- --shell bash
```

This explicitly trusts the bootstrap code served from mutable `main`.
Artifact verification cannot authenticate a bootstrap that the user already
chose to execute. For a reviewable, version-pinned download-first route:

```sh
export MANTLE_VERSION="1.0.0"
curl --proto '=https' --tlsv1.2 --fail --silent --show-error --location \
  --output "mantle-bootstrap.sh" \
  "https://raw.githubusercontent.com/egohygiene/mantle/v${MANTLE_VERSION}/bootstrap.sh"
# Review mantle-bootstrap.sh before executing it.
sh "./mantle-bootstrap.sh" --pin "${MANTLE_VERSION}" --shell bash
```

For an independently reviewed source pin, fetch the bootstrap by its full source
commit instead of its tag and additionally pass `--source-revision FULL_COMMIT`.
`--pin` accepts only one exact stable version without `v`; omitting it resolves
GitHub's latest stable release once. The bootstrap freezes that exact tag,
resolves and peels its tag object to a full commit, then downloads only fixed
URLs for that release. It validates the outer checksum and complete Relay
inventory, safely extracts only data from the outer bundle, and requires both
Cosign's exact release-workflow identity and GitHub provenance for that tag's
source digest, `refs/heads/main`, and GitHub-hosted runners. The source archive
is extracted only after both verifiers succeed. Its version and inert receipt
must also match the selected tag and source.

Download, JSON, checksum, signature, provenance and extraction failures stop
before installer execution. Extraction rejects links, special files, traversal,
duplicate normalized members and file/directory conflicts, with a 256 MiB
compressed/expanded limit and 20,000-member limit. No checksum or status JSON is
treated as cryptographic proof. GitHub CLI's local-bundle mode binds repository
names; it cannot detect a deleted and reused repository name.

Installer arguments such as `--shell`, `--prefix`, `--dry-run`,
`--environment-diff`, `--no-shell-hook` and `--update` are forwarded literally
alongside the exact pin. `--dry-run` still downloads and authenticates the release
before the installer previews its changes. Bootstrap installation explicitly selects
`--method copy`, including updates of an existing development symlink install;
use a checkout for development symlinks because temporary
downloads are removed on exit. The installer continues to own prefixes, hooks,
updates and recovery. Run status/doctor/enable/disable/uninstall through the
installed `install.sh`. No shell preference or existing application state is
migrated.

Bootstrap downloads and external evidence are temporary by default.
`--download-only DIRECTORY` authenticates the release and retains the complete
bundle and evidence in a new directory without invoking the installer. Use that
route below when an audit record is required. The installed receipt remains
inert context and does not itself assert verification.

## Verify and install a pinned release

Choose the exact release version without the leading `v` tag prefix. The example
uses the proposed first `1.0.0`; downloads apply only after that exact release is
actually published and independently verified.

```sh
export MANTLE_VERSION="1.0.0"
# First download and review the version-pinned bootstrap as described above.
sh "./mantle-bootstrap.sh" --pin "${MANTLE_VERSION}" \
  --download-only "./mantle-release-${MANTLE_VERSION}"
cd "./mantle-release-${MANTLE_VERSION}"
sha256sum --check "release-asset.sha256"
sha256sum --check "SHA256SUMS"
```

`--download-only` performs all authentication and safe-member checks, preserves
the verified outer/inner archives and external evidence in a new directory, and
does not run the installer. Existing destinations are refused. To require an
independently reviewed commit, additionally supply `--source-revision FULL_COMMIT`.
This avoids extracting an unauthenticated outer tar with a general-purpose tool.

On macOS, replace the checksum commands with:

```sh
shasum -a 256 -c "release-asset.sha256"
shasum -a 256 -c "SHA256SUMS"
```

The following explicit verifier commands let an auditor repeat the checks
against the retained bytes before manually installing the already checked source.

## Verify the signature and provenance

The release workflow signs the archive with a keyless Sigstore certificate
bound to this repository's manually dispatched `release.yml` on `main`; the
archive, attestation and Relay evidence separately bind its exact source revision.
Choose the reviewed source commit independently and compare the immutable tag,
Relay evidence and attestation against it; an embedded receipt is not a trusted
source for that expected commit. After installing Cosign, verify the archive with:

```sh
cosign verify-blob \
  --bundle "mantle-${MANTLE_VERSION}.tar.gz.sigstore.json" \
  --certificate-identity "https://github.com/egohygiene/mantle/.github/workflows/release.yml@refs/heads/main" \
  --certificate-oidc-issuer "https://token.actions.githubusercontent.com" \
  "mantle-${MANTLE_VERSION}.tar.gz"
```

GitHub also stores a signed build provenance attestation for each release
archive. Require GitHub CLI 2.68.1+ and verify against the independently reviewed
full source commit, using the local bundle:

```sh
export MANTLE_SOURCE_REVISION="FULL_REVIEWED_SOURCE_COMMIT"
gh attestation verify "mantle-${MANTLE_VERSION}.tar.gz" \
  --bundle "attestation.sigstore.json" --repo "egohygiene/mantle" \
  --cert-identity "https://github.com/egohygiene/mantle/.github/workflows/release.yml@refs/heads/main" \
  --cert-oidc-issuer "https://token.actions.githubusercontent.com" \
  --source-ref "refs/heads/main" --source-digest "${MANTLE_SOURCE_REVISION}" \
  --deny-self-hosted-runners
```

Checksum verification detects download corruption; the Sigstore bundle and
GitHub attestation establish the release workflow identity and source
provenance. Perform all three checks before extracting and installing the inner
source archive, then retain the verified receipts for deployment to Realm.

```sh
tar -xzf "mantle-${MANTLE_VERSION}.tar.gz"
"./mantle-${MANTLE_VERSION}/install.sh" --pin "${MANTLE_VERSION}" --shell bash
```

The `--pin` check makes the installer fail if the release archive's embedded
`VERSION` does not exactly match the requested version. The default prefix is
`"$XDG_DATA_HOME/mantle"`, or `"$HOME/.local/share/mantle"` when
`XDG_DATA_HOME` is unset. Choose an explicit user-owned prefix when needed:

```sh
"./mantle-${MANTLE_VERSION}/install.sh" \
  --pin "${MANTLE_VERSION}" \
  --prefix "$HOME/.local/share/mantle" \
  --shell all
```

## Lifecycle commands

A default copy installation contains its own lifecycle entrypoint, so diagnostics
and recovery remain available after the extracted release directory is removed.
`--method symlink` is a development mode and intentionally keeps the source
directory as a runtime dependency.

Set `MANTLE_PREFIX` to the exact destination used for installation. The default
expression below applies only if the original XDG settings are unchanged; for a
custom or older destination, replace the assignment with that actual path.

```sh
export MANTLE_PREFIX="${XDG_DATA_HOME:-$HOME/.local/share}/mantle"
"${MANTLE_PREFIX}/install.sh" --status --prefix "${MANTLE_PREFIX}"
"${MANTLE_PREFIX}/install.sh" --doctor --prefix "${MANTLE_PREFIX}"
"${MANTLE_PREFIX}/install.sh" --disable --prefix "${MANTLE_PREFIX}" --shell all
"${MANTLE_PREFIX}/install.sh" --enable --prefix "${MANTLE_PREFIX}" --shell bash
"${MANTLE_PREFIX}/install.sh" --uninstall --prefix "${MANTLE_PREFIX}" --shell all
```

- `--doctor` checks the installed payload, the recorded version, CLI dispatch,
  and isolated Bash/Zsh/Fish bootstrap where those shells are available.
- `--disable` removes only Mantle-managed activation hooks and leaves the
  installed prefix intact.
- `--enable` restores selected managed hooks without reinstalling the payload.
- `--uninstall` removes only an installer-owned prefix and Mantle-managed hooks.
  Existing Bash and Zsh startup files are preserved; their first pre-install
  copy is retained as a sibling `".mantle.bak"` file for manual review.

If a Fish activation path already contains an unmanaged file or symlink,
install/enable refuses to replace it. Disable/uninstall preserves that path,
prints a warning and continues.

The v1 candidate also refuses symlink/nonregular Bash and Zsh startup paths before
mutation, preserves existing modes and rejects malformed managed markers. Disable
and uninstall leave unowned startup bytes untouched. For intentional symlink-based
startup setups, use manual activation or `--no-shell-hook` rather than replacing
the link. Supply the intended absolute `ZDOTDIR` explicitly for every installer
lifecycle operation; the installer does not migrate `.zshenv` or infer a new Zsh
bootstrap. [Zsh documents the lookup rules](https://zsh.sourceforge.io/Doc/Release/Files.html).

Preflight rejects known invalid hooks before payload publication; it is not a
transaction across every startup file. Later write failures or filesystem races
can leave an installed payload with partial hooks. Review that state before
retrying rather than assuming all hooks rolled back.

Interrupted payload updates and failed restoration must retain the recovery backup
and report its path. Inspect and preserve that backup before manual recovery;
cleanup must not discard the only recoverable copy. The readiness guide records
these candidate regressions; requalify them on the final release source.

## Pinned updates and rollback

Download and verify the next release exactly as in the installation section,
then run its installer against the existing prefix. Updates require `--pin`,
only operate on installer-owned destinations, preserve the existing copy or
symlink method by default, and attempt to restore the previous prefix if
installation publication fails. Failed restoration retains the recovery backup
for manual recovery. Updates leave shell hooks unchanged.

```sh
export MANTLE_VERSION="1.0.1"
"./mantle-${MANTLE_VERSION}/install.sh" \
  --update \
  --pin "${MANTLE_VERSION}" \
  --prefix "${MANTLE_PREFIX}"
"${MANTLE_PREFIX}/install.sh" --doctor --prefix "${MANTLE_PREFIX}"
```

To roll back, download, verify, and run `--update --pin` from the earlier
release archive instead. No default-branch checkout or mutable release lookup
is required.

## Devcontainers and non-interactive environments

Avoid persistent shell hooks in CI and containers. Install the exact release
into a container-local prefix and source it only in processes that need it.

```sh
"./mantle-${MANTLE_VERSION}/install.sh" \
  --pin "${MANTLE_VERSION}" \
  --prefix "/opt/mantle" \
  --no-shell-hook
export MANTLE_PROFILE="container"
source "/opt/mantle/.shellrc"
mantle doctor --quiet
```

The runtime distinguishes interactive and non-interactive shells. Aliases and
history policies load only in interactive sessions; non-interactive commands
receive the required runtime baseline. `container` and `ci` do not acquire the
interactive capability just because a terminal is attached; choose `interactive`
or `workstation` explicitly for a richer development terminal.

`MANTLE_CREATE_XDG_DIRECTORIES=0` skips the base directories managed by XDG
initialization. It does not make activation read-only: enabled history and other
modules can create their own state directories. A real, user-owned private
runtime directory remains a security exception: startup must
validate it and ensure mode `0700`, refusing a final-component symlink before chmod.
See the [XDG specification](https://specifications.freedesktop.org/basedir/latest/).
Automatic Bash/Zsh Codex-root selection likewise requires an owned/private
directory and refuses final-component symlinks; explicit `CODEX_HOME` is left
untouched, and a missing automatic root is not created under the ordinary-directory
opt-out. Fish shares core XDG/runtime safeguards and selected language/cache
bindings; it does not mirror the full Bash/Zsh tool or AI-state policy.

Existing legacy state is not automatically moved or merged. Guarded bindings now
preserve existing legacy paths even when XDG targets also exist, unless the tool
root is explicit. This intentionally changes the previous both-roots selection;
select the intended XDG root explicitly and reconcile state outside startup. GUI applications and services need their own launch-environment review.
The [readiness plan](v1-readiness.md#xdg-reconciliation-before-a-later-mac-refresh)
records Minikube parent semantics, Python 3.13 history support and partial .NET
single-file extraction support; no real Mac migration is performed by this guide.

## Semantic version policy

The sole release authority is the reviewed immutable `vMAJOR.MINOR.PATCH` Git
tag declared in [.egohygiene/release.json](../.egohygiene/release.json). The
source `VERSION` remains `0.1.0-dev` for development compatibility; packaging
embeds the selected tag's version into the archive as derived output. Installer
`--pin` continues to compare that embedded `VERSION`, never the optional receipt.
Current-v1 Relay publication accepts stable versions only; this change does not
claim prerelease or build-metadata publication support.

Before 1.0, incompatible supported shell, CLI, configuration, installer ownership,
activation-hook, pin or rollback behavior requires a reviewed minor bump and an
explicit **Breaking changes** changelog entry. Compatible additions use a minor
bump; compatible corrections use a patch bump. At 1.0 and later, incompatible
supported interfaces require a major bump. Dropping Bash 3.2 or a supported
platform is a compatibility change. Deprecations identify their replacement and
planned removal horizon; later removal is reviewed rather than hidden in a patch.
Conventional Commits recommend bumps; they never select a version or publish.

The first stable changelog promotion is prepared under `1.0.0`; its dated
heading records reviewed source preparation, not proof of publication. Keep one
`Unreleased` section for subsequent changes. For each later version, preparation
prints a reviewable promotion patch with an explicit version/date. Review and
commit that patch before verification; do not invent earlier releases from
development commits.

## Local preparation and manual publication

The four Task handoffs are declared in `Taskfile.yml`:

- `release:plan`: inspect an exact `VERSION=v1.0.0` proposal without mutation.
- `release:prepare`: supply `VERSION=v1.0.0` and `RELEASE_DATE=YYYY-MM-DD`; print a changelog patch for review, without applying it.
- `release:verify`: supply the prepared version and `ARCHIVE`; check committed local source and exercise the isolated install lifecycle.
- `release:publish`: hand off to the literal manual GitHub workflow and its required input prompts. It does not publish, create tags or upload assets locally.

The corresponding on-demand Python helper can be inspected or invoked directly.
Local preparation does not authenticate the current remote default branch or
create a signature. None of these tools runs during shell initialization.

The release workflow accepts only an explicit maintainer approval, stable tag,
and full reviewed current-`main` source revision. It requires a successful manual
Test Suite qualification run for that same `main` revision, with successful
Linux, native macOS and static jobs. `test.yml` now permits that separate manual
qualification. Successful push/PR candidate runs are recorded in
[v1 readiness](v1-readiness.md); they do not replace the required manual run on
current `main`. An ordinary push, tag or pull request never invokes release
publication.

The producer checks the clean source/changelog, packages without overwriting a
local archive, exercises installation, creates and verifies the actual Cosign
signature, obtains GitHub build attestation, and writes complete source checksums
and a source-file SPDX inventory. External shell/media tools are not bundled or
certified by that inventory. Failure stops the bundle upload and Relay handoff;
bounded producer outcomes are retained independently of unrestricted logs.

The publisher calls **published Relay v1.5.0**, immutable commit
`1eada5142f7fc7da7862f335589e3b8f5884ffaf`, with its `binary` profile. That
version has no `release-name` input. Its release asset is an outer
`binary-vMAJOR.MINOR.PATCH.tar.gz` containing the original
`mantle-MAJOR.MINOR.PATCH.tar.gz`, signature/attestation bundles,
`provenance.json`, `sbom.spdx.json`, `signature.json`, `qualification.json` and
complete `SHA256SUMS`. `release-asset.sha256` and `release-evidence.json` bind
the outer artifact. Generic Relay profile validation checks inventory and bytes;
it does not cryptographically verify status JSON. Actual producer signing and
verification remain separate mandatory workflow steps. Local unsigned fixtures
record signature/attestation unavailable and prove bundle mechanics only.

Relay verifies current-main identity, the promoted changelog and tag availability,
and creates or resumes only an identical immutable release. A repeated build may
produce a different keyless signature and therefore fail an identical-byte resume;
retain the exact reviewed bundle for recovery instead of replacing assets.
No tag or release asset is ever force-updated or uploaded with overwrite flags.
Correct defects by retaining the historical release, reverting and preparing a
reviewed successor; consumer rollback uses an independently verified prior archive
and its unchanged `--update --pin` interface. Homebrew and other registries remain
optional external adapters.

The current-v1 Aether schema source is `8a2a3d08f3aa9da3847bd5277843506ab855192e`;
Hygiene's profile source is `28f9d6c7519d820644572634ba4476614f418d83`, still
`proposed`. Neither has a published release. This migration does not promote
those authorities or adopt the successor Hygiene #65 policy. Full acceptance
retains accepted compatible EgoLint #29 producer evidence, supported-platform
qualification, actual signing/attestation and separate publication approval.

## Installation receipts and Realm consumption

Release archives contain one generated `RELEASE-METADATA.json` naming the exact
tag, source revision, inner archive and release/evidence filenames. A copy install
retains that optional inert receipt; `install.sh --status` reports its location and
states that the installer did not authenticate it. Development or legacy installs
need no receipt, and doctor/startup never depends on it or parses it as shell.
Updating from a source without a receipt clears the old receipt; transaction
rollback restores the earlier installation and receipt together.

An archive cannot contain its own final checksum without self-reference.
Authenticate the archive externally using its Cosign bundle, attestation and
Relay checksum/evidence; an embedded receipt is context, not proof. Preserve the
verified external evidence alongside the installation's deployment record.
Realm must consume the exact reviewed release bundle, verify the inner source
archive before installation and retain source revision, checksum, signature and
attestation results. Mutable branches and unverified archives remain unsupported.
