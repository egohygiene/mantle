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

# @description Exercise one real filesystem boundary in an isolated generated cache.
# @arg $1 string Closed fixture name.
cache_probe() {
	run python3 "${MANTLE_ROOT}/tests/fixtures/cache-migrate/probe.py" "$1"
	assert_success
}

@test "cache preparation help is public and non-mutating" {
	run "${MANTLE_ROOT}/bin/mantle" help cache-migrate
	assert_success
	assert_output_contains "preserve its original"
}

@test "cache preparation copies exact bytes and permissions then quarantines on rollback" {
	cache_probe lifecycle
}

@test "cache preparation refuses a stale source before destination creation" {
	cache_probe stale
}

@test "cache preparation preserves an existing conflicting destination" {
	cache_probe conflict
}

@test "cache preparation refuses source symlinks and hardlinks" {
	cache_probe symlink
	cache_probe hardlink
}

@test "cache preparation refuses a FIFO before reading it" {
	cache_probe fifo
}

@test "cache rollback preserves newly added destination data" {
	cache_probe changed-copy
}

@test "cache preparation refuses changed effective tool facts" {
	cache_probe config-change
}

@test "cache preparation retains an interrupted copy and refuses a silent rerun" {
	cache_probe interrupted
}

@test "cache preparation rejects edited plans and existing journals" {
	cache_probe plan-tampering
	cache_probe journal-conflict
}
