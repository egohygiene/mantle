#!/usr/bin/env bats
# Copyright 2026 Ego Hygiene
# SPDX-License-Identifier: MIT

setup() {
	load 'helpers/environment'
	load 'helpers/assertions'
	bin_test_setup
	bats_require_minimum_version 1.5.0
	cd "$BIN_TEST_HOME"
}

teardown() {
	bin_test_teardown
}

@test "gettree handles help, version, summary and invalid input without tree" {
	run_bin gettree --help
	assert_success
	assert_output_contains 'Usage'
	run_bin gettree --version
	assert_valid_version
	run_bin gettree --summary
	assert_output_contains 'stdout'
	for bad in '' 0 01 -1 1.5 65 999999999999999999999 '1+2' --other; do
		run_bin gettree "$bad"
		[ "$status" -eq 2 ]
	done
	run_bin gettree 4 -- one two
	[ "$status" -eq 2 ]
}

@test "gettree defaults to four levels, includes hidden files and preserves the ignore filter" {
	cat >"$BIN_STUB_DIR/tree" <<'EOF'
#!/bin/bash
printf '<%s>\n' "$@"
EOF
	chmod +x "$BIN_STUB_DIR/tree"
	run_bin gettree
	assert_success
	[ "${lines[0]}" = '<-a>' ]
	[ "${lines[1]}" = '<--dirsfirst>' ]
	[ "${lines[2]}" = '<-L>' ]
	[ "${lines[3]}" = '<4>' ]
	[ "${lines[4]}" = '<-I>' ]
	[ "${lines[5]}" = '<.git|.dart_tool|.fvm|.history|.cache|.venv|.vscode|.idea|node_modules|build|dist|coverage|reports|out|tmp|__pycache__|.pytest_cache|.mypy_cache|.gradle|.terraform|.next|.turbo|.DS_Store|*.g.dart|*.freezed.dart|*.mocks.dart|*.pyc>' ]
	[ "${lines[6]}" = '<.>' ]
	run_bin gettree 64 -- '-café ☀'
	assert_success
	[ "${lines[3]}" = '<64>' ]
	[ "${lines[6]}" = '<./-café ☀>' ]
}

@test "gettree surfaces a missing tree and preserves tree failures" {
	run -127 env PATH="$BIN_STUB_DIR" /bin/bash "$MANTLE_ROOT/bin/gettree"
	[ "$status" -eq 127 ]
	assert_output_contains 'tree is required'
	printf '#!/bin/bash\nexit 43\n' >"$BIN_STUB_DIR/tree"
	chmod +x "$BIN_STUB_DIR/tree"
	run_bin gettree
	[ "$status" -eq 43 ]
}

@test "gettree prints a real fixture without generating a document" {
	command -v tree >/dev/null || skip 'tree unavailable'
	mkdir -p './-café dir/child' './-café dir/node_modules'
	touch './-café dir/.shown' './-café dir/child/deeper' './-café dir/test.g.dart'
	run_bin gettree 1 -- '-café dir'
	assert_success
	assert_output_contains '.shown'
	assert_output_contains 'child'
	assert_output_not_contains 'deeper'
	assert_output_not_contains 'node_modules'
	assert_output_not_contains 'test.g.dart'
	[ ! -e docs/PROJECT_STRUCTURE.md ]
}
