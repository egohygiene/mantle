#!/usr/bin/env bash
# Copyright 2026 Ego Hygiene
# SPDX-License-Identifier: MIT
# shellcheck shell=bash

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
	printf 'helpers/clipboard.bash must be sourced by Bats\n' >&2
	exit 1
fi

# @description Hide every host clipboard provider behind an isolated PATH.
clipboard_test_setup() {
	CB_TEST_UTILS="${BIN_TEST_HOME}/utilities"
	mkdir -p "$CB_TEST_UTILS"
	local utility resolved
	for utility in bash base64 cat dd grep tr uname; do
		resolved=$(command -v "$utility") || continue
		ln -s "$resolved" "${CB_TEST_UTILS}/${utility}"
	done
	stub_uname Linux
	printf 'synthetic clipboard\n\n' >"${BIN_STUB_DIR}/read.fixture"
}

# @description Run cb with controlled providers and literal settings.
# @arg $@ string Environment assignments, --, then command arguments.
cb_run() {
	local -a run_options=() settings=()
	if [[ "$1" == -127 ]]; then
		run_options+=(-127)
		shift
	fi
	while [[ "$1" != -- ]]; do
		settings+=("$1")
		shift
	done
	shift
	run "${run_options[@]}" env -i HOME="$BIN_TEST_HOME" \
		PATH="${BIN_STUB_DIR}:${CB_TEST_UTILS}" CB_TEST_STATE="$BIN_STUB_DIR" \
		TERM=dumb CI=true "${settings[@]}" "${MANTLE_ROOT}/bin/cb" "$@"
}

# @description Stub a provider, recording invocation and raw input.
# @arg $1 string Provider executable name.
cb_stub_backend() {
	cat >"${BIN_STUB_DIR}/${1:?}" <<'EOF'
#!/bin/sh
name=${0##*/}
printf '%s\n' "$@" >>"${CB_TEST_STATE:?}/${name}.calls"
if [ "${CB_TEST_EXIT:-0}" != 0 ]; then exit "$CB_TEST_EXIT"; fi
read_mode=false
case "$name" in
pbpaste|wl-paste|termux-clipboard-get) read_mode=true ;;
xclip|xsel|win32yank.exe)
  for arg do
    case "$arg" in -o|--output) read_mode=true ;; esac
  done
  ;;
powershell.exe)
  case "$*" in *Get-Clipboard*) read_mode=true ;; esac
  ;;
esac
if [ "$read_mode" = true ]; then
  cat "${CB_TEST_STATE}/read.fixture"
else
  cat >"${CB_TEST_STATE}/${name}.stdin"
fi
EOF
	chmod 0755 "${BIN_STUB_DIR}/${1}"
}

# @description Assert that no controlled provider was executed.
assert_no_clipboard_calls() {
	local marker
	for marker in "${BIN_STUB_DIR}/"*.calls; do
		[[ ! -e "$marker" ]] || return 1
	done
}

# @description Capture a read without Bats stripping trailing newlines.
# @arg $1 string Backend name.
# @arg $2 string Output file.
cb_capture_read() {
	# shellcheck disable=SC2016 # The child Bash expands its own positional arguments.
	run env -i HOME="$BIN_TEST_HOME" PATH="${BIN_STUB_DIR}:${CB_TEST_UTILS}" \
		CB_TEST_STATE="$BIN_STUB_DIR" /bin/bash --noprofile --norc -c \
		'"$1" --read --backend "$2" >"$3"' cb-read \
		"${MANTLE_ROOT}/bin/cb" "$1" "$2"
}

# @description Capture output in a private PTY with no terminal emulator.
# @arg $1 string Fixture prefix, including the prepared .input file.
# @arg $@ string Environment assignments, --, then command arguments.
cb_run_pty() {
	local prefix=$1 python
	shift
	python=$(command -v python3) || skip 'python3 is required for the isolated PTY fixture'
	local -a settings=()
	while [[ "$1" != -- ]]; do
		settings+=("$1")
		shift
	done
	shift
	run env -i HOME="$BIN_TEST_HOME" PATH="${BIN_STUB_DIR}:${CB_TEST_UTILS}" \
		CB_TEST_STATE="$BIN_STUB_DIR" TERM=xterm-256color "${settings[@]}" \
		"$python" "${MANTLE_ROOT}/tests/fixtures/clipboard/capture-pty.py" \
		"$prefix" "${MANTLE_ROOT}/bin/cb" "$@"
}
