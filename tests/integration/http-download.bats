#!/usr/bin/env bats
# Copyright 2026 Ego Hygiene
# SPDX-License-Identifier: MIT

setup() {
	load '../test_helper/common'
	load '../test_helper/assertions'
	setup_isolated_home
}

teardown() {
	teardown_isolated_home
}

# @description Exercise one direct-download boundary using disposable local data.
# @arg $1 string Selected Python unittest method.
http_download_probe() {
	command -v curl >/dev/null 2>&1 || skip "curl is unavailable"
	run python3 "${MANTLE_ROOT}/tests/fixtures/http-download/probe.py" "$1"
	assert_success
}

@test "http-download help and discovery require no Python or curl" {
	local minimal="${TEST_HOME}/minimal"
	mkdir -p "${minimal}"
	local tool
	for tool in bash dirname basename cat; do
		ln -s "$(command -v "${tool}")" "${minimal}/${tool}"
	done
	run env -i HOME="${TEST_HOME}" PATH="${minimal}" "${MANTLE_ROOT}/bin/mantle" help http-download
	assert_success
	assert_output_contains "--impersonate"
	run env -i HOME="${TEST_HOME}" PATH="${minimal}" "${MANTLE_ROOT}/bin/mantle" http-download --version
	assert_success
	assert_output_contains "http-download 1.0.0"
	run env -i HOME="${TEST_HOME}" PATH="${minimal}" "${MANTLE_ROOT}/bin/mantle" http-download https://example.test/ --output unused
	assert_status 69
}

@test "http-download expands literal request context and preserves exact file bytes" {
	http_download_probe test_literal_context
}

@test "http-download retains same-origin context and drops it on cross-origin redirects" {
	http_download_probe test_redirect_scope
}

@test "http-download honors domain-scoped cookie exports without modifying them" {
	http_download_probe test_cookie_file
}

@test "http-download carries response cookies through same-origin redirects" {
	http_download_probe test_response_cookies
}

@test "http-download refuses existing destinations including publication races" {
	http_download_probe test_output_conflict
}

@test "http-download does not publish HTTP errors partial responses or truncated transfers" {
	http_download_probe test_failures
}

@test "http-download bounds redirects and refuses non-HTTP targets and HTTPS downgrades" {
	http_download_probe test_redirect_failures
}

@test "http-download rejects injected headers invalid limits and conflicting browser identities" {
	http_download_probe test_invalid_context
}

@test "http-download preview is redacted offline and does not read credential files" {
	http_download_probe test_dry_run
}

@test "http-download retries transient failures and refuses a missing impersonation backend" {
	http_download_probe test_retries_and_missing_backend
}

@test "http-download delegates browser identity to the selected impersonation profile" {
	http_download_probe test_impersonation_interface
}

@test "http-download interrupts its child and cleans unpublished partial output" {
	http_download_probe test_interrupt
}
