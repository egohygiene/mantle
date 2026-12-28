# Direct HTTP downloads

`mantle http-download` downloads a direct HTTP(S) file using curl. It accepts
the request context from a browser session without evaluating shell text or
hard-coding a site's cookie names. It runs only when invoked, never at startup.
Use [hls-download](hls-download.md) for playlists and FFmpeg validation.

## Basic use

```sh
mantle http-download "$URL" --output "video.mp4"
```

The output directory must already exist. The command refuses existing files,
directories and symlinks, including a destination created during the download.
It writes a private temporary file beside the destination, then publishes it
with an exclusive hard link after a complete HTTP 200 response. This requires
a filesystem with hard-link support. Published files have mode 0600. Failed or
interrupted unpublished downloads are cleaned up; retries restart a transfer,
and there is no cross-invocation resume or unconditional `Range: bytes=0-`.

HTTP success does not establish that the bytes are valid video, match a known
checksum or came from a browser. A login page can return HTTP 200. Inspect the
result or use a suitable validator when that matters.

## Private session context

Prefer files outside the repository for cookies, private headers and signed
URLs. Restrict access to them and turn off shell tracing before retrieving
secrets. For example, a private header file can contain these placeholder lines:

```text
Cookie: disclaimer=REPLACE_ME; session=REPLACE_ME
Accept-Language: en-US,en;q=0.9
```

A URL file contains one actual HTTP(S) URL, optionally with a trailing newline.
Then invoke:

```sh
mantle http-download \
  --url-file "$HOME/.config/mantle/private-download-url.txt" \
  --header-file "$HOME/.config/mantle/private-download-headers.txt" \
  --referer "https://referring-site.example/page" \
  --output "video.mp4"
```

`--cookie-file FILE` accepts a Netscape/Mozilla cookie export and honors its
domain, path, expiry and Secure attributes. It does not modify that file.
Alternatively use `--cookie "disclaimer=$DISCLAIMER; session=$SESSION"` or a
Cookie header, choosing only one cookie input. Inline arguments can be visible
in process listings and shell history; file inputs keep their values out of
Mantle's and curl's arguments. Credential context files are bounded UTF-8
regular files, at most 1 MiB each. They are never sourced as code.

Custom headers, cookies and the supplied referer apply only while redirects
remain on the original origin (scheme, host and port). Once an origin is
crossed, that context stays dropped, even if the chain returns. HTTPS-to-HTTP
redirects and non-HTTP targets are refused. Fresh response cookies are retained
in memory for same-origin hops. No cookie jar is persisted.

## Browser identity

For actual browser-profile behavior, install the maintained
[curl-impersonate](https://github.com/lexiforest/curl-impersonate) separately,
then choose a profile supported by that installed version:

```sh
mantle http-download "$URL" \
  --output "video.mp4" \
  --header-file "$HOME/.config/mantle/private-download-headers.txt" \
  --referer "https://referring-site.example/page" \
  --impersonate chrome136
```

The example selects one provider-defined profile, not a promise that it is the
latest browser. The binary must support `--impersonate PROFILE`. Missing tools
or unsupported profiles fail; Mantle never installs them or silently falls
back to plain curl. The profile supplies its own matching User-Agent, client
hints and TLS/HTTP behavior. Mantle rejects User-Agent and client-hint overrides
in this mode. It suppresses the profile's navigation-only `Sec-Fetch-*` headers
because a direct file download has no browser frame or reliable site context.

For a header-only User-Agent, plain mode supports your existing generator:

```sh
mantle http-download "$URL" --output "video.mp4" --user-agent "$(genua)"
```

Or supply a literal value or Mantle's `fake-user-agent` output. This changes the
header only; it does not impersonate TLS. Plain mode does not invent Chromium
client hints from an arbitrary User-Agent or copy browser-version/OS headers.
Transport headers such as Host, Range and Accept-Encoding are managed by the
downloader. `Accept: */*` is the baseline; custom ordinary headers may override
it. `--no-cache` adds Cache-Control/Pragma only when explicitly requested.

## Preview, limits and diagnostics

`--dry-run` prints an offline, redacted JSON plan. It checks inline arguments
without reading credential files, probing tools, requesting URLs or writing
output. File contents and installed profile support are checked during execution.

`--timeout` bounds connection establishment and stalled transfers, not total
download duration. Defaults are 60 seconds, two curl transient retries per hop
and five redirects. Limits are validated and retries have a bounded retry
window. curl's default configuration file is disabled; request settings go to
its stdin. TLS certificate verification remains enabled. curl's detailed error
text and response headers stay in private temporary state and are removed;
public diagnostics contain fixed messages and numeric curl exit codes.

Exit codes are 0 success, 64 invalid input, 65 transfer/response failure,
69 missing dependency, 73 output/local-file failure and 130 interruption.
Help, version and dispatcher discovery do not require Python or curl. Execution
requires Python 3.9+, Bash 3.2+ and the selected curl binary. Linux loopback
fixtures test the real curl path; the impersonation substitute tests delegation,
not native fingerprints. macOS and real provider compatibility need native runs.
