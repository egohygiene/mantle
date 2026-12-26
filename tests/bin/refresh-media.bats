#!/usr/bin/env bats
# Copyright 2026 Ego Hygiene
# SPDX-License-Identifier: MIT

setup() {
	load 'helpers/environment'
	load 'helpers/assertions'
	bin_test_setup
	cd "$BIN_TEST_HOME"
}

teardown() {
	bin_test_teardown
}

fake_host() {
	export PREFIX="$BIN_TEST_HOME/com.termux/files/usr"
	export TERMUX_VERSION=fixture
	unset PROOT_TMP_DIR PROOT_DISTRIBUTION PROOT_LOADER
	mkdir -p "$PREFIX/bin" "$PREFIX/libexec"
	ln -s "$BASH" "$PREFIX/bin/bash"
	ln -s "$(command -v realpath)" "$PREFIX/bin/realpath"
	ln -s /bin/false "$PREFIX/libexec/termux-api"
	cat >"$PREFIX/bin/timeout" <<'EOF'
#!/bin/bash
shift
exec "$@"
EOF
	cat >"$PREFIX/bin/termux-battery-status" <<'EOF'
#!/bin/bash
echo '{"percentage": 79}'
EOF
	cat >"$PREFIX/bin/termux-media-scan" <<'EOF'
#!/bin/bash
printf '<%s>\n' "$@" >> "$PREFIX/requests"
case "$*" in
*denied*) echo 'permission denied' >&2; exit 17 ;;
*silent*) exit 0 ;;
*) echo 'Finished scanning 1 file(s)' ;;
esac
EOF
	chmod +x "$PREFIX/bin/timeout" "$PREFIX/bin/termux-"*
}

@test "refresh-media exposes help and version but never scans by default" {
	run_bin refresh-media --help
	assert_success
	assert_output_contains 'Usage'
	run_bin refresh-media --version
	assert_valid_version
	run_bin refresh-media --summary
	assert_output_contains 'Termux'
	for flag in -r -- --other; do
		run_bin refresh-media "$flag"
		[ "$status" -eq 2 ]
	done
	run_bin refresh-media
	[ "$status" -eq 2 ]
	run_bin refresh-media --provider
	[ "$status" -eq 69 ]
}

@test "refresh-media inspects the native bridge without scanning or exposing battery data" {
	fake_host
	run "$MANTLE_ROOT/bin/refresh-media" --provider
	assert_success
	assert_output_contains "$PREFIX/bin/termux-media-scan"
	assert_output_not_contains '79'
	run env PROOT_TMP_DIR=/guest "$MANTLE_ROOT/bin/refresh-media" --provider
	[ "$status" -eq 69 ]
	printf '#!/bin/bash\nexit 124\n' >"$PREFIX/bin/termux-battery-status"
	run "$MANTLE_ROOT/bin/refresh-media" --provider
	[ "$status" -eq 69 ]
	assert_output_contains 'signing'
	rm "$PREFIX/bin/termux-media-scan"
	run "$MANTLE_ROOT/bin/refresh-media" --provider
	[ "$status" -eq 69 ]
	assert_output_contains 'missing executable'
	[ ! -e "$PREFIX/requests" ]
}

@test "refresh-media requires explicit recursion and submits only chosen paths" {
	fake_host
	mkdir albums
	touch ./-café.mp4
	run "$MANTLE_ROOT/bin/refresh-media" albums
	[ "$status" -eq 1 ]
	[ ! -e "$PREFIX/requests" ]
	run "$MANTLE_ROOT/bin/refresh-media" -r -- albums -café.mp4
	assert_success
	assert_output_contains 'submitted=2 failed=0'
	assert_output_contains 'completion unverified'
	[ "$(cat "$PREFIX/requests")" = "<-r>
<$(pwd -P)/albums>
<$(pwd -P)/-café.mp4>" ]
}

@test "refresh-media reports partial coverage and refuses ambiguous acknowledgements" {
	fake_host
	touch denied silent 'ok 1.jpg' $'split\nname'
	run "$MANTLE_ROOT/bin/refresh-media" missing denied silent $'split\nname' 'ok 1.jpg'
	[ "$status" -eq 1 ]
	assert_output_contains 'submitted=1 failed=4'
	assert_output_contains 'permission denied'
	assert_output_contains 'status 17'
	assert_output_contains 'unconfirmed'
	[ "$(wc -l <"$PREFIX/requests")" -eq 3 ]
}
