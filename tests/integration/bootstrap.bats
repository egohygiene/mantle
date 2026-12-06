#!/usr/bin/env bats
# Copyright 2026 Ego Hygiene
# SPDX-License-Identifier: MIT
# Offline transport/control tests. Verifier stubs do not qualify cryptography.

setup() {
	load '../test_helper/common'
	load '../test_helper/assertions'
	setup_isolated_home
	BOOTSTRAP="${MANTLE_ROOT}/bootstrap.sh"
	export BOOTSTRAP_FIXTURES="${TEST_HOME}/release"
	export BOOTSTRAP_EVENTS="${TEST_HOME}/events"
	export BOOTSTRAP_DOWNLOADS="${TEST_HOME}/downloads"
	export BOOTSTRAP_INSTALL_ARGS="${TEST_HOME}/install-args"
	export BOOTSTRAP_COSIGN_ARGS="${TEST_HOME}/cosign-args"
	export BOOTSTRAP_GH_ARGS="${TEST_HOME}/gh-args"
	export BOOTSTRAP_INSTALLED="${TEST_HOME}/installed"
	export BOOTSTRAP_REAL_CP BOOTSTRAP_REAL_CAT
	BOOTSTRAP_REAL_CP="$(command -v cp)"
	BOOTSTRAP_REAL_CAT="$(command -v cat)"
	BOOTSTRAP_BIN="${TEST_HOME}/bootstrap-bin"
	mkdir -p "${BOOTSTRAP_BIN}"
	cat >"${BOOTSTRAP_BIN}/curl" <<'STUB'
#!/bin/sh
while [ "$#" -gt 0 ]; do
	case "$1" in
	--output) destination="$2"; shift 2 ;;
	*) url="$1"; shift ;;
	esac
done
printf '%s\n' "$url" >>"$BOOTSTRAP_DOWNLOADS"
case "$url" in
*/releases/latest | */releases/tags/*) fixture=release.json ;;
*/git/ref/tags/*) fixture=tag-ref.json ;;
*/git/tags/*) fixture=tag-object.json ;;
*) fixture="${url##*/}" ;;
esac
if [ "${BOOTSTRAP_DOWNLOAD_FAIL:-}" = "$fixture" ]; then exit 22; fi
if [ "$destination" = "-" ]; then exec "$BOOTSTRAP_REAL_CAT" "$BOOTSTRAP_FIXTURES/$fixture"; fi
exec "$BOOTSTRAP_REAL_CP" "$BOOTSTRAP_FIXTURES/$fixture" "$destination"
STUB
	cat >"${BOOTSTRAP_BIN}/cosign" <<'STUB'
#!/bin/sh
printf '%s\n' cosign >>"$BOOTSTRAP_EVENTS"
printf '%s\0' "$@" >"$BOOTSTRAP_COSIGN_ARGS"
exit "${BOOTSTRAP_COSIGN_STATUS:-0}"
STUB
	cat >"${BOOTSTRAP_BIN}/gh" <<'STUB'
#!/bin/sh
if [ "${3:-}" = "--help" ]; then
	printf '%s\n' --bundle --cert-identity --cert-oidc-issuer --source-ref --source-digest --deny-self-hosted-runners
	exit 0
fi
[ "${GH_HOST:-}" = github.com ] || exit 94
printf '%s\n' gh >>"$BOOTSTRAP_EVENTS"
printf '%s\0' "$@" >"$BOOTSTRAP_GH_ARGS"
exit "${BOOTSTRAP_GH_STATUS:-0}"
STUB
	chmod 0755 "${BOOTSTRAP_BIN}/curl" "${BOOTSTRAP_BIN}/cosign" "${BOOTSTRAP_BIN}/gh"
	export PATH="${BOOTSTRAP_BIN}:${PATH}"
	_bootstrap_fixture valid
}

teardown() {
	teardown_isolated_home
}

_bootstrap_fixture() {
	python3 "${MANTLE_ROOT}/tests/fixtures/bootstrap/create-release.py" "${BOOTSTRAP_FIXTURES}" "$1"
	: >"${BOOTSTRAP_EVENTS}"
	: >"${BOOTSTRAP_DOWNLOADS}"
	rm -f "${BOOTSTRAP_INSTALLED}" "${BOOTSTRAP_INSTALL_ARGS}"
}

@test "bootstrap help works without optional tools and missing prerequisites fail before downloading" {
	local minimal="${TEST_HOME}/minimal-bin"
	mkdir -p "${minimal}"
	ln -s "$(command -v cat)" "${minimal}/cat"
	run env PATH="${minimal}" /bin/sh "${BOOTSTRAP}" --help
	assert_success
	assert_output_contains 'No published release is implied'
	run env PATH="${minimal}" /bin/sh "${BOOTSTRAP}" --pin 0.1.2
	assert_failure
	assert_output_contains 'Python 3.9+ is required'
	ln -s "$(command -v python3)" "${minimal}/python3"
	ln -s "$(command -v bash)" "${minimal}/bash"
	run env PATH="${minimal}" /bin/sh "${BOOTSTRAP}" --pin 0.1.2
	assert_failure
	assert_output_contains 'cosign is required'
	[[ ! -s "${BOOTSTRAP_DOWNLOADS}" ]]
	assert_file_not_exists "${BOOTSTRAP_INSTALLED}"
}

@test "bootstrap rejects malformed repeated pins and temporary symlink installation before downloading" {
	local arguments=""
	for arguments in '--pin v0.1.2' '--pin 01.1.2' '--pin 0.1.2-rc.1' '--pin 0.1.2 --pin 0.1.2' '--method symlink'; do
		# Fixed test arguments contain no whitespace within individual values.
		# shellcheck disable=SC2086
		run /bin/sh "${BOOTSTRAP}" ${arguments}
		assert_failure
	done
	[[ ! -s "${BOOTSTRAP_DOWNLOADS}" ]]
	assert_file_not_exists "${BOOTSTRAP_INSTALLED}"
}

@test "latest bootstrap freezes the exact release and authenticates before invoking Bash installer" {
	run /bin/sh "${BOOTSTRAP}" --shell bash --no-shell-hook
	assert_success
	[[ "$(cat "${BOOTSTRAP_EVENTS}")" == $'cosign\ngh\ninstaller' ]]
	[[ "$(grep -c '/releases/latest$' "${BOOTSTRAP_DOWNLOADS}")" == 1 ]]
	grep -F '/releases/download/v0.1.2/binary-v0.1.2.tar.gz' "${BOOTSTRAP_DOWNLOADS}"
	run python3 - "${BOOTSTRAP_INSTALL_ARGS}" "${BOOTSTRAP_COSIGN_ARGS}" "${BOOTSTRAP_GH_ARGS}" <<'PY'
from pathlib import Path
import sys

def arguments(path):
    return Path(path).read_bytes().decode().split("\0")[:-1]

assert arguments(sys.argv[1]) == ["--pin", "0.1.2", "--method", "copy", "--shell", "bash", "--no-shell-hook"]
cosign, gh = arguments(sys.argv[2]), arguments(sys.argv[3])
identity = "https://github.com/egohygiene/mantle/.github/workflows/release.yml@refs/heads/main"
assert cosign[0] == "verify-blob"
assert cosign[cosign.index("--certificate-identity") + 1] == identity
assert cosign[cosign.index("--certificate-oidc-issuer") + 1] == "https://token.actions.githubusercontent.com"
assert gh[:2] == ["attestation", "verify"]
assert gh[gh.index("--repo") + 1] == "egohygiene/mantle"
assert gh[gh.index("--cert-identity") + 1] == identity
assert gh[gh.index("--source-ref") + 1] == "refs/heads/main"
assert gh[gh.index("--source-digest") + 1] == "a" * 40
assert "--bundle" in gh and "--deny-self-hosted-runners" in gh
PY
	assert_success
}

@test "pinned bootstrap forwards installer values literally and preserves its exit status" {
	export BOOTSTRAP_INSTALL_STATUS=37
	run /bin/sh "${BOOTSTRAP}" --pin 0.1.2 --source-revision aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa \
		--prefix "${TEST_HOME}/prefix with spaces;\$(literal)" --shell fish \
		--method copy --no-shell-hook --dry-run --environment-diff --update
	[[ "${status}" == 37 ]]
	[[ "$(grep -c '/releases/latest$' "${BOOTSTRAP_DOWNLOADS}")" == 0 ]]
	run python3 - "${BOOTSTRAP_INSTALL_ARGS}" "${TEST_HOME}/prefix with spaces;\$(literal)" <<'PY'
from pathlib import Path
import sys
actual = Path(sys.argv[1]).read_bytes().decode().split("\0")[:-1]
assert actual == ["--pin", "0.1.2", "--prefix", sys.argv[2], "--shell", "fish",
                  "--method", "copy", "--no-shell-hook", "--dry-run", "--environment-diff", "--update"]
PY
	assert_success
}

@test "bootstrap resolves annotated tags and refuses an independently pinned source mismatch" {
	_bootstrap_fixture annotated-tag
	run /bin/sh "${BOOTSTRAP}" --pin 0.1.2
	assert_success
	grep -F '/git/tags/bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb' "${BOOTSTRAP_DOWNLOADS}"
	_bootstrap_fixture valid
	run /bin/sh "${BOOTSTRAP}" --pin 0.1.2 --source-revision bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb
	assert_failure
	assert_output_contains 'differs from --source-revision'
	[[ ! -s "${BOOTSTRAP_EVENTS}" ]]
	assert_file_not_exists "${BOOTSTRAP_INSTALLED}"
}

@test "bootstrap stops on download failure without executing archive code" {
	export BOOTSTRAP_DOWNLOAD_FAIL=binary-v0.1.2.tar.gz
	run /bin/sh "${BOOTSTRAP}" --pin 0.1.2
	assert_failure
	assert_output_contains 'download failed'
	[[ ! -s "${BOOTSTRAP_EVENTS}" ]]
	assert_file_not_exists "${BOOTSTRAP_INSTALLED}"
}

@test "bootstrap rejects unpublished or incomplete release metadata" {
	local fixture=""
	for fixture in draft prerelease wrong-tag missing-assets duplicate-assets; do
		_bootstrap_fixture "${fixture}"
		run /bin/sh "${BOOTSTRAP}" --pin 0.1.2
		assert_failure
		[[ ! -s "${BOOTSTRAP_EVENTS}" ]]
		assert_file_not_exists "${BOOTSTRAP_INSTALLED}"
	done
}

@test "bootstrap rejects checksum missing bundle and Relay evidence failures before authentication" {
	local fixture=""
	for fixture in outer-checksum inner-checksum missing-bundle empty-signature evidence-mismatch; do
		_bootstrap_fixture "${fixture}"
		run /bin/sh "${BOOTSTRAP}" --pin 0.1.2
		assert_failure
		[[ ! -s "${BOOTSTRAP_EVENTS}" ]]
		assert_file_not_exists "${BOOTSTRAP_INSTALLED}"
	done
}

@test "bootstrap signature failure prevents provenance verification and installer execution" {
	export BOOTSTRAP_COSIGN_STATUS=1
	run /bin/sh "${BOOTSTRAP}" --pin 0.1.2
	assert_failure
	assert_output_contains 'Sigstore signature verification failed'
	[[ "$(cat "${BOOTSTRAP_EVENTS}")" == cosign ]]
	assert_file_not_exists "${BOOTSTRAP_INSTALLED}"
}

@test "bootstrap provenance failure prevents installer execution" {
	export BOOTSTRAP_GH_STATUS=1
	run /bin/sh "${BOOTSTRAP}" --pin 0.1.2
	assert_failure
	assert_output_contains 'GitHub provenance verification failed'
	[[ "$(cat "${BOOTSTRAP_EVENTS}")" == $'cosign\ngh' ]]
	assert_file_not_exists "${BOOTSTRAP_INSTALLED}"
}

@test "bootstrap refuses hostile outer archive members before invoking verifiers" {
	local fixture=""
	for fixture in outer-traversal outer-absolute outer-duplicate outer-symlink outer-hardlink outer-fifo; do
		_bootstrap_fixture "${fixture}"
		run /bin/sh "${BOOTSTRAP}" --pin 0.1.2
		assert_failure
		assert_output_contains 'archive'
		[[ ! -s "${BOOTSTRAP_EVENTS}" ]]
		assert_file_not_exists "${BOOTSTRAP_INSTALLED}"
	done
	assert_file_not_exists "${TEST_HOME}/escaped"
}

@test "bootstrap refuses hostile verified source members before installer execution" {
	local fixture=""
	for fixture in source-traversal source-root source-duplicate source-symlink source-hardlink source-conflict; do
		_bootstrap_fixture "${fixture}"
		run /bin/sh "${BOOTSTRAP}" --pin 0.1.2
		assert_failure
		assert_output_contains 'archive'
		[[ "$(cat "${BOOTSTRAP_EVENTS}")" == $'cosign\ngh' ]]
		assert_file_not_exists "${BOOTSTRAP_INSTALLED}"
	done
	assert_file_not_exists "${TEST_HOME}/escaped"
}

@test "bootstrap compares the authenticated source receipt with the independently resolved tag" {
	_bootstrap_fixture receipt-mismatch
	run /bin/sh "${BOOTSTRAP}" --pin 0.1.2
	assert_failure
	assert_output_contains 'receipt differs'
	[[ "$(cat "${BOOTSTRAP_EVENTS}")" == $'cosign\ngh' ]]
	assert_file_not_exists "${BOOTSTRAP_INSTALLED}"
}

@test "bootstrap isolates trusted Python imports from working directory and PYTHONPATH" {
	local hostile="${TEST_HOME}/hostile-python"
	local module=""
	mkdir -p "${hostile}"
	for module in gzip tarfile subprocess; do
		printf 'raise RuntimeError("unverified local module executed")\n' >"${hostile}/${module}.py"
	done
	cd "${hostile}"
	run env PYTHONPATH="${hostile}" /bin/sh "${BOOTSTRAP}" --pin 0.1.2
	assert_success
	assert_file_exists "${BOOTSTRAP_INSTALLED}"
}

@test "bootstrap enforces the download byte limit while the client writes" {
	local limited="${TEST_HOME}/limited-bootstrap.sh"
	run python3 - "${BOOTSTRAP}" "${limited}" "${BOOTSTRAP_FIXTURES}/release.json" <<'PY'
from pathlib import Path
import json
import sys
# Scale the real kernel-enforced boundary for a small deterministic fixture.
Path(sys.argv[2]).write_text(Path(sys.argv[1]).read_text().replace("MAX_BYTES = 256 * 1024 * 1024", "MAX_BYTES = 1024"))
path = Path(sys.argv[3])
release = json.loads(path.read_text())
release["synthetic_padding"] = "x" * 4096
path.write_text(json.dumps(release))
PY
	assert_success
	run /bin/sh "${limited}" --pin 0.1.2
	assert_failure
	assert_output_contains 'download failed'
	[[ ! -s "${BOOTSTRAP_EVENTS}" ]]
	assert_file_not_exists "${BOOTSTRAP_INSTALLED}"
}

@test "bootstrap download-only retains verified evidence and refuses an existing destination" {
	local retained="${TEST_HOME}/retained"
	run /bin/sh "${BOOTSTRAP}" --pin 0.1.2 --download-only "${retained}"
	assert_success
	assert_file_exists "${retained}/binary-v0.1.2.tar.gz"
	assert_file_exists "${retained}/mantle-0.1.2.tar.gz"
	assert_file_exists "${retained}/mantle-0.1.2.tar.gz.sigstore.json"
	assert_file_exists "${retained}/attestation.sigstore.json"
	assert_file_exists "${retained}/release-evidence.json"
	assert_file_exists "${retained}/release-asset.sha256"
	assert_file_exists "${retained}/SHA256SUMS"
	[[ "$(cat "${BOOTSTRAP_EVENTS}")" == $'cosign\ngh' ]]
	assert_file_not_exists "${BOOTSTRAP_INSTALLED}"
	printf '%s\n' 'existing destination bytes' >"${retained}/sentinel"
	run /bin/sh "${BOOTSTRAP}" --pin 0.1.2 --download-only "${retained}"
	assert_failure
	[[ "$(cat "${retained}/sentinel")" == 'existing destination bytes' ]]
	assert_file_not_exists "${BOOTSTRAP_INSTALLED}"
}

@test "bootstrap rejects native Windows Python with an actionable WSL error" {
	export BOOTSTRAP_REAL_PYTHON
	BOOTSTRAP_REAL_PYTHON="$(command -v python3)"
	cat >"${BOOTSTRAP_BIN}/python3" <<'STUB'
#!/bin/sh
# Simulate Python's platform value without claiming a native Windows execution.
shift 2
exec "$BOOTSTRAP_REAL_PYTHON" -I -c 'import sys; sys.platform = "win32"; exec(compile(sys.stdin.read(), "bootstrap-platform-fixture", "exec"))' "$@"
STUB
	chmod 0755 "${BOOTSTRAP_BIN}/python3"
	run /bin/sh "${BOOTSTRAP}" --pin 0.1.2
	[[ "${status}" == 69 ]]
	assert_output_contains 'Linux Python inside WSL'
	assert_output_not_contains 'Traceback'
	[[ ! -s "${BOOTSTRAP_DOWNLOADS}" ]]
	assert_file_not_exists "${BOOTSTRAP_INSTALLED}"
}
