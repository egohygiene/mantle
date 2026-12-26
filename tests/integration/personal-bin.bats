#!/usr/bin/env bats
# Copyright 2026 Ego Hygiene
# SPDX-License-Identifier: MIT

setup() {
	load '../test_helper/common'
	load '../test_helper/assertions'
	setup_isolated_home
	export PERSON_HOME="$TEST_HOME/a home Ω"
	mkdir -p "$PERSON_HOME/.local/bin" "$PERSON_HOME/bin" "$PERSON_HOME/.opencode/bin"
	printf '#!/bin/sh\ntouch "$HOME/started"\n' >"$PERSON_HOME/bin/sshd"
	chmod +x "$PERSON_HOME/bin/sshd"
}

teardown() {
	teardown_isolated_home
}

personal_path() {
	local shell_name="$1" enabled="$2" profile="$3" entry="$MANTLE_ROOT/.shellrc"
	local -a arguments
	case "$shell_name" in
	bash) arguments=(--noprofile --norc) ;;
	zsh) arguments=(-f) ;;
	fish)
		entry="$MANTLE_ROOT/runtime/shells/fish/runtime.fish"
		arguments=(--no-config)
		;;
	esac
	run env -i HOME="$PERSON_HOME" PATH="$PATH" MANTLE_ROOT="$MANTLE_ROOT" TERM=dumb \
		MANTLE_ENABLE_PERSONAL_BIN="$enabled" MANTLE_PROFILE="$profile" ENTRY="$entry" \
		MANTLE_CREATE_XDG_DIRECTORIES=0 XDG_RUNTIME_DIR="$XDG_RUNTIME_DIR" \
		"$shell_name" "${arguments[@]}" -c 'source "$ENTRY" && source "$ENTRY" && printenv PATH'
	assert_success
	[ ! -e "$PERSON_HOME/started" ]
}

check_personal_path() {
	local shell_name="$1"
	command -v "$shell_name" >/dev/null || skip "$shell_name unavailable"
	personal_path "$shell_name" 0 workstation
	assert_output_not_contains "$PERSON_HOME/bin"
	assert_output_not_contains "$PERSON_HOME/.opencode/bin"
	personal_path "$shell_name" 1 core
	assert_output_not_contains "$PERSON_HOME/bin"
	personal_path "$shell_name" 1 workstation
	assert_output_contains "$MANTLE_ROOT/bin:$PERSON_HOME/.local/bin:$PERSON_HOME/bin:$PERSON_HOME/.opencode/bin:"
	[ "$(printf '%s\n' "$output" | tr ':' '\n' | grep -Fxc "$PERSON_HOME/bin")" -eq 1 ]
	[ "$(printf '%s\n' "$output" | tr ':' '\n' | grep -Fxc "$PERSON_HOME/.opencode/bin")" -eq 1 ]
	rmdir "$PERSON_HOME/.opencode/bin"
	personal_path "$shell_name" 1 workstation
	assert_output_not_contains "$PERSON_HOME/.opencode/bin"
	[ ! -d "$PERSON_HOME/.opencode/bin" ]
}

@test "Bash adds existing personal bins once and only for opted-in tooling" {
	check_personal_path bash
}

@test "Zsh adds existing personal bins once and only for opted-in tooling" {
	check_personal_path zsh
}

@test "Fish adds existing personal bins once and only for opted-in tooling" {
	check_personal_path fish
}
