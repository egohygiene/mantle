#!/usr/bin/env bash
# Copyright 2026 Ego Hygiene
# SPDX-License-Identifier: MIT
# shellcheck shell=bash
# Explicit npm cache preparation; never loaded by shell startup.
set -o errexit
set -o nounset
set -o pipefail

# @description Print the optional cache preparation interface without dependencies.
# @stdout Usage and the manual cutover boundary.
mantle_cache_migrate_usage() {
	printf "%s\n" \
		"Usage: mantle cache-migrate plan --source PATH --destination PATH --output PLAN [--npm EXECUTABLE]" \
		"       mantle cache-migrate apply --plan PLAN --journal JOURNAL" \
		"       mantle cache-migrate rollback --journal JOURNAL" \
		"Prepare one effective npm cache by copying; preserve its original and all configuration." \
		"Plans and journals contain private paths. Rollback quarantines an unchanged copy." \
		"Python 3.9+ and an explicit usable npm installation are required for selected operations."
}

case "${1:-}" in
--summary)
	printf "Prepare a bounded npm cache copy with explicit recovery.\n"
	exit 0
	;;
--help | -h | "")
	mantle_cache_migrate_usage
	exit 0
	;;
esac

if ! command -v python3 >/dev/null 2>&1; then
	printf "[mantle:error] cache preparation requires Python 3.9 or newer.\n" >&2
	exit 69
fi
exec python3 "${MANTLE_ROOT:?}/libexec/mantle/cache_migrate.py" "$@"
