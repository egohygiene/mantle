#!/usr/bin/env bats
# Copyright 2026 Ego Hygiene
# SPDX-License-Identifier: MIT
# Behavioral contracts for cb; host clipboard providers never enter PATH.

setup() {
	load 'helpers/environment'
	load 'helpers/assertions'
	load 'helpers/stubs'
	load 'helpers/clipboard'
	bin_test_setup
	clipboard_test_setup
}

teardown() {
	bin_test_teardown
}

@test "cb help and version work without any clipboard provider" {
	cb_run -- --help
	assert_success
	assert_output_contains "Usage"
	assert_output_contains "--read"
	cb_run -- --version
	assert_success
	assert_valid_version
	assert_no_clipboard_calls
}

@test "cb rejects invalid and conflicting arguments before provider access" {
	local arguments
	for arguments in '--unknown' '--backend' '--backend=' '--backend=unknown' '--file' '--read text'; do
		# Fixed synthetic argument vectors, never evaluated as shell code.
		local -a parts
		IFS=' ' read -r -a parts <<<"$arguments"
		cb_run -- "${parts[@]}"
		assert_status 64
	done
	cb_run -- --read --file -
	assert_status 64
	cb_run -- --doctor --file absent
	assert_status 64
	cb_run -- --doctor text
	assert_status 64
	cb_run -- --doctor --print-backend
	assert_status 64
	cb_run -- --file first --file second
	assert_status 64
	cb_run -- --file first text
	assert_status 64
	assert_no_clipboard_calls
}

@test "cb copies literal inline arguments without adding a newline" {
	cb_stub_backend pbcopy
	cb_run CB_BACKEND=pbcopy -- --quiet -- hello 'two words' '--literal'
	assert_success
	[[ -z "$output" ]]
	printf '%s' 'hello two words --literal' >"${BIN_TEST_HOME}/expected"
	cmp "${BIN_TEST_HOME}/expected" "${BIN_STUB_DIR}/pbcopy.stdin"
}

@test "cb copies raw file bytes including NUL and trailing newlines" {
	cb_stub_backend pbcopy
	printf 'synthetic\000data\r\n\n' >"${BIN_TEST_HOME}/input"
	cb_run CB_BACKEND=pbcopy -- --file "${BIN_TEST_HOME}/input"
	assert_success
	assert_output_contains 'copied to clipboard'
	cmp "${BIN_TEST_HOME}/input" "${BIN_STUB_DIR}/pbcopy.stdin"
}

@test "cb preserves file stdin and empty input contracts" {
	cb_stub_backend pbcopy
	printf '\000line\n\n' >"${BIN_TEST_HOME}/input"
	cb_run CB_BACKEND=pbcopy -- --file - <"${BIN_TEST_HOME}/input"
	assert_success
	cmp "${BIN_TEST_HOME}/input" "${BIN_STUB_DIR}/pbcopy.stdin"
	cb_run CB_BACKEND=pbcopy -- <"${BIN_TEST_HOME}/input"
	assert_success
	cmp "${BIN_TEST_HOME}/input" "${BIN_STUB_DIR}/pbcopy.stdin"
	cb_run CB_BACKEND=pbcopy -- -- ''
	assert_success
	[[ ! -s "${BIN_STUB_DIR}/pbcopy.stdin" ]]
}

@test "cb rejects missing and nonregular input without invoking a provider" {
	cb_stub_backend pbcopy
	cb_run CB_BACKEND=pbcopy -- --file "${BIN_TEST_HOME}/absent"
	assert_status 66
	cb_run CB_BACKEND=pbcopy -- --file "$BIN_TEST_HOME"
	assert_status 66
	assert_no_clipboard_calls
}

@test "cb command-line backend takes precedence over CB_BACKEND" {
	cb_stub_backend pbcopy
	cb_stub_backend wl-copy
	cb_run CB_BACKEND=pbcopy -- --backend=wl-copy -- hello
	assert_success
	[[ -f "${BIN_STUB_DIR}/wl-copy.stdin" ]]
	[[ ! -e "${BIN_STUB_DIR}/pbcopy.calls" ]]
}

@test "cb preserves copy arguments for every command backend" {
	local backend
	for backend in pbcopy wl-copy xclip xsel clip.exe powershell.exe win32yank.exe; do
		cb_stub_backend "$backend"
		cb_run -- --backend "$backend" -- payload
		assert_success
		[[ "$(cat "${BIN_STUB_DIR}/${backend}.stdin")" == payload ]]
	done
	[[ "$(cat "${BIN_STUB_DIR}/xclip.calls")" == $'-selection\nclipboard' ]]
	[[ "$(cat "${BIN_STUB_DIR}/xsel.calls")" == $'--input\n--clipboard' ]]
	[[ "$(cat "${BIN_STUB_DIR}/win32yank.exe.calls")" == -i ]]
	grep -Fq 'Set-Clipboard -Value ([Console]::In.ReadToEnd())' "${BIN_STUB_DIR}/powershell.exe.calls"
}

@test "cb preserves provider errors without reporting a failed copy as success" {
	cb_stub_backend pbcopy
	cb_run CB_BACKEND=pbcopy CB_TEST_EXIT=23 -- -- payload
	assert_status 23
	[[ "$output" != *'copied to clipboard'* && "$output" != *payload* ]]
}

@test "cb requires display context for automatic Wayland and X11 selection" {
	cb_stub_backend wl-copy
	cb_stub_backend xclip
	cb_stub_backend xsel
	cb_run -- --print-backend
	assert_status 69
	cb_run DISPLAY=:fixture -- --print-backend
	assert_success
	[[ "$output" == xclip ]]
	cb_run DISPLAY=:fixture WAYLAND_DISPLAY=fixture -- --print-backend
	assert_success
	[[ "$output" == wl-copy ]]
	assert_no_clipboard_calls
}

@test "cb automatic X11 selection can use xsel" {
	cb_stub_backend xsel
	cb_run DISPLAY=:fixture -- --print-backend
	assert_success
	[[ "$output" == xsel ]]
	assert_no_clipboard_calls
}

@test "cb automatic macOS selection is operation-aware" {
	stub_uname Darwin
	cb_stub_backend pbcopy
	cb_run -- --print-backend
	assert_success
	[[ "$output" == pbcopy ]]
	cb_run -- --read --print-backend
	assert_status 69
	cb_stub_backend pbpaste
	cb_run -- --read --print-backend
	assert_success
	[[ "$output" == pbcopy ]]
	assert_no_clipboard_calls
}

@test "cb Windows selection prefers win32yank and retains copy-only clip fallback" {
	stub_uname MSYS_NT-10.0
	cb_stub_backend clip.exe
	cb_run -- --print-backend
	assert_success
	[[ "$output" == clip.exe ]]
	cb_run -- --read --print-backend
	assert_status 69
	cb_stub_backend powershell.exe
	cb_run -- --read --print-backend
	assert_success
	[[ "$output" == powershell.exe ]]
	cb_stub_backend win32yank.exe
	cb_run -- --print-backend
	assert_success
	[[ "$output" == win32yank.exe ]]
	assert_no_clipboard_calls
}

@test "cb reads provider bytes without adding a message or newline" {
	local backend getter
	printf 'synthetic\000clipboard\r\n\n' >"${BIN_STUB_DIR}/read.fixture"
	for backend in pbcopy wl-copy xclip xsel powershell.exe win32yank.exe termux; do
		case "$backend" in
		pbcopy) getter=pbpaste ;;
		wl-copy) getter=wl-paste ;;
		termux) getter=termux-clipboard-get ;;
		*) getter=$backend ;;
		esac
		cb_stub_backend "$getter"
		cb_capture_read "$backend" "${BIN_TEST_HOME}/read.output"
		assert_success
		[[ -z "$output" ]]
		cmp "${BIN_STUB_DIR}/read.fixture" "${BIN_TEST_HOME}/read.output"
	done
	[[ "$(cat "${BIN_STUB_DIR}/wl-paste.calls")" == --no-newline ]]
	[[ "$(cat "${BIN_STUB_DIR}/xclip.calls")" == $'-selection\nclipboard\n-o' ]]
	[[ "$(cat "${BIN_STUB_DIR}/xsel.calls")" == $'--output\n--clipboard' ]]
	[[ "$(cat "${BIN_STUB_DIR}/win32yank.exe.calls")" == -o ]]
	grep -Fq '[Console]::Out.Write((Get-Clipboard -Raw))' "${BIN_STUB_DIR}/powershell.exe.calls"
}

@test "cb read preserves empty clipboard output" {
	cb_stub_backend pbpaste
	: >"${BIN_STUB_DIR}/read.fixture"
	cb_capture_read pbcopy "${BIN_TEST_HOME}/read.output"
	assert_success
	[[ ! -s "${BIN_TEST_HOME}/read.output" && -z "$output" ]]
}

@test "cb read refuses copy-only and missing getter backends without access" {
	cb_stub_backend clip.exe
	cb_stub_backend pbcopy
	cb_run -- --read --backend clip.exe
	assert_status 69
	assert_output_contains copy-only
	cb_run CB_OSC52=1 -- --read --backend osc52
	assert_status 69
	cb_run -127 -- --read --backend pbcopy
	assert_status 127
	cb_run -127 -- --backend win32yank.exe --print-backend
	assert_status 127
	assert_no_clipboard_calls
}

@test "cb read preserves the getter failure status" {
	cb_stub_backend pbpaste
	cb_run CB_TEST_EXIT=17 -- --read --backend pbcopy
	assert_status 17
	[[ -z "$output" ]]
}

@test "cb doctor and print-backend never run the selected provider" {
	cb_stub_backend pbcopy
	cb_stub_backend pbpaste
	cb_run DEBUG=1 -- --doctor --backend pbcopy
	assert_success
	assert_output_contains 'backend: pbcopy'
	assert_output_contains 'operation: copy'
	assert_output_contains 'read: available'
	[[ "$output" != *'synthetic clipboard'* ]]
	cb_run -- --read --print-backend --backend pbcopy
	assert_success
	[[ "$output" == pbcopy ]]
	assert_no_clipboard_calls
}

@test "cb doctor distinguishes missing getters from unsupported reads" {
	cb_stub_backend wl-copy
	cb_run -- --doctor --backend wl-copy
	assert_success
	assert_output_contains 'read: missing'
	cb_stub_backend clip.exe
	cb_run -- --doctor --backend clip.exe
	assert_success
	assert_output_contains 'read: unsupported'
	cb_stub_backend pbpaste
	cb_run -- --read --doctor --backend pbcopy
	assert_success
	assert_output_contains 'copy: missing'
	assert_output_contains 'operation: read'
	assert_no_clipboard_calls
}

@test "cb native Termux detection precedes generic Linux GUI backends" {
	cb_stub_backend termux-clipboard-set
	cb_stub_backend termux-clipboard-get
	cb_stub_backend wl-copy
	cb_run TERMUX_VERSION=fixture WAYLAND_DISPLAY=fixture -- --print-backend
	assert_success
	[[ "$output" == termux ]]
	cb_run PREFIX=/data/data/com.termux/files/usr -- --read --print-backend
	assert_success
	[[ "$output" == termux ]]
	assert_no_clipboard_calls
	cb_run TERMUX_VERSION=fixture -- -- literal
	assert_success
	[[ "$(cat "${BIN_STUB_DIR}/termux-clipboard-set.stdin")" == literal ]]
}

@test "cb avoids installed Termux commands outside a declared Termux context" {
	cb_stub_backend termux-clipboard-set
	cb_run -- --print-backend
	assert_status 69
	assert_no_clipboard_calls
}

@test "cb uses an explicit literal Termux host directory with spaces" {
	local bridge="${BIN_TEST_HOME}/host commands"
	mkdir "$bridge"
	cb_stub_backend termux-clipboard-set
	cb_stub_backend termux-clipboard-get
	cp "${BIN_STUB_DIR}/termux-clipboard-set" "${BIN_STUB_DIR}/termux-clipboard-get" "$bridge/"
	cb_run "CB_TERMUX_HOST_BIN=$bridge" -- -- 'host input'
	assert_success
	[[ "$(cat "${BIN_STUB_DIR}/termux-clipboard-set.stdin")" == 'host input' ]]
	cb_run "CB_TERMUX_HOST_BIN=$bridge" -- --read
	assert_success
	[[ "$output" == 'synthetic clipboard' ]]
}

@test "cb bridge inspection hides paths and never runs bridge commands" {
	local bridge="${BIN_TEST_HOME}/host commands"
	mkdir "$bridge"
	cb_stub_backend termux-clipboard-set
	cp "${BIN_STUB_DIR}/termux-clipboard-set" "$bridge/"
	cb_run "CB_TERMUX_HOST_BIN=$bridge" -- --doctor
	assert_success
	assert_output_contains 'backend: termux-host'
	assert_output_contains 'read: missing'
	[[ "$output" != *"$bridge"* ]]
	assert_no_clipboard_calls
}

@test "cb rejects relative bridge configuration and unavailable host commands" {
	cb_stub_backend xclip
	cb_run CB_TERMUX_HOST_BIN=relative -- --print-backend
	assert_status 64
	cb_run "CB_TERMUX_HOST_BIN=${BIN_TEST_HOME}/absent" DISPLAY=:fixture -- --print-backend
	assert_status 69
	cb_run -127 "CB_TERMUX_HOST_BIN=$BIN_TEST_HOME" -- --read --backend termux-host
	assert_status 127
	assert_no_clipboard_calls
}

@test "cb OSC 52 is disabled by default and refuses redirected stdout" {
	cb_run -- --backend osc52 -- literal
	assert_status 69
	cb_run CB_OSC52=1 TERM=xterm -- --backend osc52 -- literal
	assert_status 69
	[[ "$output" != *$'\033'* ]]
	assert_no_clipboard_calls
}

@test "cb validates OSC 52 bounds as literal bounded decimal values" {
	local bound
	for bound in 0 -1 100001 99999999999999999999 '1+2' '1e3'; do
		cb_run "CB_OSC52_MAX_BYTES=$bound" -- --backend osc52
		assert_status 64
	done
	cb_run CB_OSC52=yes -- --backend osc52
	assert_status 64
	assert_no_clipboard_calls
}

@test "cb OSC 52 encodes binary input only into an isolated terminal" {
	local prefix="${BIN_TEST_HOME}/terminal"
	printf '\000\001\nx\r\n' >"${prefix}.input"
	cb_run_pty "$prefix" CB_OSC52=1 -- --backend osc52 --quiet
	assert_success
	printf '\033]52;c;AAEKeA0K\a' >"${BIN_TEST_HOME}/expected"
	cmp "${BIN_TEST_HOME}/expected" "${prefix}.stdout"
	[[ ! -s "${prefix}.stderr" ]]
}

@test "cb OSC 52 enforces the raw-byte boundary before emitting escapes" {
	local prefix="${BIN_TEST_HOME}/terminal"
	printf hello >"${prefix}.input"
	cb_run_pty "$prefix" CB_OSC52=1 CB_OSC52_MAX_BYTES=5 -- --backend osc52 --quiet
	assert_success
	printf '\033]52;c;aGVsbG8=\a' >"${BIN_TEST_HOME}/expected"
	cmp "${BIN_TEST_HOME}/expected" "${prefix}.stdout"
	cb_run_pty "$prefix" CB_OSC52=1 CB_OSC52_MAX_BYTES=4 -- --backend osc52 --quiet
	assert_status 65
	[[ ! -s "${prefix}.stdout" ]]
	grep -Fq 'nothing was emitted' "${prefix}.stderr"
	! grep -Fq hello "${prefix}.stderr"
}

@test "cb OSC 52 rejects over-bound input sharing the same base64 length" {
	local prefix="${BIN_TEST_HOME}/terminal"
	printf ab >"${prefix}.input"
	cb_run_pty "$prefix" CB_OSC52=1 CB_OSC52_MAX_BYTES=1 -- --backend osc52 --quiet
	assert_status 65
	[[ ! -s "${prefix}.stdout" ]]
}

@test "cb OSC 52 supports empty input and one explicit tmux passthrough wrapper" {
	local prefix="${BIN_TEST_HOME}/terminal"
	: >"${prefix}.input"
	cb_run_pty "$prefix" CB_OSC52=1 TMUX=fixture -- --backend osc52 --quiet
	assert_success
	printf '\033Ptmux;\033\033]52;c;\a\033\\' >"${BIN_TEST_HOME}/expected"
	cmp "${BIN_TEST_HOME}/expected" "${prefix}.stdout"
}

@test "cb OSC 52 automatic fallback requires opt-in and a usable terminal" {
	local prefix="${BIN_TEST_HOME}/terminal"
	printf hello >"${prefix}.input"
	cb_run_pty "$prefix" -- --quiet
	assert_status 69
	[[ ! -s "${prefix}.stdout" ]]
	cb_run_pty "$prefix" CB_OSC52=1 -- --quiet
	assert_success
	printf '\033]52;c;aGVsbG8=\a' >"${BIN_TEST_HOME}/expected"
	cmp "${BIN_TEST_HOME}/expected" "${prefix}.stdout"
	cb_run_pty "$prefix" CB_OSC52=1 TERM=dumb -- --quiet
	assert_status 69
	[[ ! -s "${prefix}.stdout" ]]
}

@test "cb OSC 52 emits no terminal bytes when its encoder fails" {
	local prefix="${BIN_TEST_HOME}/terminal"
	printf hello >"${prefix}.input"
	make_stub base64 23
	cb_run_pty "$prefix" CB_OSC52=1 -- --backend osc52 --quiet
	assert_status 23
	[[ ! -s "${prefix}.stdout" ]]
}
