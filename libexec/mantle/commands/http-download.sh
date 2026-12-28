#!/usr/bin/env bash
# Copyright 2026 Ego Hygiene
# SPDX-License-Identifier: MIT
# shellcheck shell=bash
# Explicit direct-file downloads; no startup-time dependencies or requests.

set -o errexit
set -o nounset
set -o pipefail

# @description Describe authenticated HTTP downloads without optional dependencies.
# @stdout Usage, request-context controls and output boundaries.
mantle_http_download_usage() {
	cat <<"USAGE"
Usage: mantle http-download URL --output FILE [OPTIONS]
       mantle http-download --url-file FILE --output FILE [OPTIONS]

Download one HTTP(S) file with curl. Existing outputs are never overwritten.

Options:
  --output FILE         Required destination in an existing directory.
  --url-file FILE       Read a signed/private URL from a local UTF-8 file.
  --header NAME:VALUE   Add a request header; may be repeated.
  --header-file FILE    Read headers, one per line, from a private UTF-8 file.
  --cookie VALUE        Set cookies, e.g. "disclaimer=VALUE; session=VALUE".
  --cookie-file FILE    Read a Netscape/Mozilla cookie export without changing it.
  --referer URL         Set the referring page, including http:// or https://.
  --user-agent VALUE    Set a header-only User-Agent in plain curl mode.
  --impersonate PROFILE Use curl-impersonate's matching browser headers and TLS.
  --no-cache            Request revalidation with Cache-Control and Pragma.
  --timeout SECONDS     Connect/stalled-transfer timeout, 1..3600; default 60.
  --retry-count COUNT   curl transient retries per hop, 0..10; default 2.
  --max-redirects COUNT Follow at most 0..20 redirects; default 5.
  --dry-run            Print a redacted offline plan; no tool execution/writes.
  --version            Print the command interface version.
  --help               Show this help without Python or curl.

Python 3.9+ and curl are required; --impersonate requires curl-impersonate.
No tools are installed. A profile owns its User-Agent/client hints; overrides
are rejected. Browser navigation headers are not replayed for file downloads.
Custom headers, cookies and referer are dropped after crossing origins.
HTTPS-to-HTTP redirects are refused. Downloads publish only after HTTP success;
this command does not validate media codecs or prove the file's authenticity.
Prefer --url-file / --header-file to keep secrets out of shell history/argv.
Exit codes: 0 success, 64 usage, 65 transfer, 69 dependency, 73 output, 130 interrupt.
USAGE
}

case "${1:-}" in
--summary)
	printf "Download an HTTP(S) file with scoped credentials and optional browser impersonation.\n"
	exit 0
	;;
--version)
	printf "http-download 1.0.0\n"
	exit 0
	;;
esac

for mantle_http_argument in "$@"; do
	[[ "${mantle_http_argument}" != "--" ]] || break
	if [[ "${mantle_http_argument}" == "--help" || "${mantle_http_argument}" == "-h" ]]; then
		mantle_http_download_usage
		exit 0
	fi
done

if (($# == 0)); then
	mantle_http_download_usage >&2
	exit 64
fi
if [[ -z "${MANTLE_ROOT:-}" ]]; then
	printf "[mantle:error] MANTLE_ROOT is required for command dispatch\n" >&2
	exit 70
fi
if ! command -v python3 >/dev/null 2>&1; then
	printf "[mantle:error] HTTP downloads require Python 3.9 or newer (python3).\n" >&2
	exit 69
fi
exec python3 "${MANTLE_ROOT}/libexec/mantle/http_download.py" "$@"
