# Copyright 2026 Ego Hygiene
# SPDX-License-Identifier: MIT
"""Explicit curl orchestration; request secrets travel through stdin, not argv."""

import argparse
import email.parser
import http.cookiejar
import json
import os
from pathlib import Path
import re
import shutil
import signal
import stat
import subprocess
import sys
import tempfile
from types import SimpleNamespace
import urllib.parse
import urllib.request
import warnings


MAX_CONTEXT_BYTES = 1024 * 1024
HEADER_NAME = re.compile(r"[!#$%&'*+.^_`|~0-9A-Za-z-]+")
RESERVED_HEADERS = {
    "host", "content-length", "transfer-encoding", "connection", "range",
    "accept-encoding", "proxy-authorization", "proxy-connection", "upgrade",
    "te", "trailer", "expect",
}
FETCH_HEADERS = ("Sec-Fetch-Dest", "Sec-Fetch-Mode", "Sec-Fetch-Site", "Sec-Fetch-User")


class DownloadError(Exception):
    """Only fixed, public-safe messages may cross the CLI boundary."""

    def __init__(self, message, status=64):
        super().__init__(message)
        self.status = status


class Parser(argparse.ArgumentParser):
    def error(self, message):
        raise DownloadError("Invalid http-download arguments; run 'mantle http-download --help'.")


def read_context(path):
    """Bound reads and refuse special files before consuming credential input."""
    try:
        fd = os.open(path, os.O_RDONLY | os.O_NONBLOCK)
        with os.fdopen(fd, "rb") as stream:
            if not stat.S_ISREG(os.fstat(stream.fileno()).st_mode):
                raise ValueError()
            value = stream.read(MAX_CONTEXT_BYTES + 1)
        if len(value) > MAX_CONTEXT_BYTES:
            raise ValueError()
        return value.decode("utf-8")
    except (OSError, ValueError, UnicodeError):
        raise DownloadError("Request context requires a readable UTF-8 regular file of at most 1 MiB.") from None


def valid_url(value):
    try:
        if not value or any(ord(c) <= 32 or ord(c) == 127 for c in value):
            raise ValueError()
        parsed = urllib.parse.urlsplit(value)
        if (parsed.scheme.lower() not in ("http", "https") or not parsed.hostname
                or parsed.username is not None or parsed.password is not None):
            raise ValueError()
        parsed.port
        return parsed._replace(fragment="").geturl()
    except (ValueError, UnicodeError):
        raise DownloadError("Use an HTTP(S) URL without whitespace or embedded credentials.") from None


def origin(value):
    parsed = urllib.parse.urlsplit(value)
    port = parsed.port if parsed.port is not None else (443 if parsed.scheme == "https" else 80)
    return parsed.scheme.lower(), parsed.hostname.lower(), port


def header_value(value):
    if any(ord(c) < 32 or ord(c) == 127 for c in value):
        raise DownloadError("Request headers cannot contain control characters.")
    try:
        value.encode("latin-1")
    except UnicodeError:
        raise DownloadError("Request header values must be representable as Latin-1.") from None
    return value


def add_header(headers, line):
    header_value(line)
    name, separator, value = line.partition(":")
    if not separator or not HEADER_NAME.fullmatch(name) or name.lower() in headers:
        raise DownloadError("Request headers require unique valid names and a colon.")
    key = name.lower()
    if key in RESERVED_HEADERS or key.startswith(("sec-ch-", "sec-fetch-")):
        raise DownloadError("Transport, client-hint and browser-navigation headers are managed by the downloader.")
    headers[key] = (name, header_value(value.strip()))


def parse_args(argv):
    parser = Parser(add_help=False, allow_abbrev=False)
    parser.add_argument("url", nargs="?")
    parser.add_argument("--url-file")
    parser.add_argument("--output", required=True)
    parser.add_argument("--header", action="append", default=[])
    parser.add_argument("--header-file", action="append", default=[])
    parser.add_argument("--cookie")
    parser.add_argument("--cookie-file")
    parser.add_argument("--referer")
    parser.add_argument("--user-agent")
    parser.add_argument("--impersonate")
    parser.add_argument("--no-cache", action="store_true")
    parser.add_argument("--timeout", type=int, default=60)
    parser.add_argument("--retry-count", type=int, default=2)
    parser.add_argument("--max-redirects", type=int, default=5)
    parser.add_argument("--dry-run", action="store_true")
    args = parser.parse_args(argv)
    if bool(args.url) == bool(args.url_file):
        parser.error("exactly one URL source is required")
    if not 1 <= args.timeout <= 3600 or not 0 <= args.retry_count <= 10 or not 0 <= args.max_redirects <= 20:
        parser.error("network limits out of bounds")
    if args.impersonate and not re.fullmatch(r"[a-z][a-z0-9_]{0,63}", args.impersonate):
        parser.error("invalid browser profile")
    if not args.output or args.output == "-" or any(ord(c) < 32 for c in args.output):
        parser.error("a local output path is required")
    headers = {}
    for line in args.header:
        add_header(headers, line)
    for option, name in ((args.cookie, "Cookie"), (args.referer, "Referer"), (args.user_agent, "User-Agent")):
        if option is not None:
            add_header(headers, name + ":" + option)
    if args.no_cache:
        for name in ("Cache-Control", "Pragma"):
            if name.lower() not in headers:
                add_header(headers, name + ":no-cache")
    # Files are deliberately not read during an offline preview.
    if not args.dry_run:
        for path in args.header_file:
            for line in read_context(path).splitlines():
                if line.strip() and not line.startswith("#"):
                    add_header(headers, line)
    if args.impersonate and "user-agent" in headers:
        raise DownloadError("An impersonation profile owns its User-Agent; omit the custom User-Agent.")
    if args.cookie_file and "cookie" in headers:
        raise DownloadError("Choose either a Cookie header or a cookie file, not both.")
    if "referer" in headers:
        headers["referer"] = ("Referer", valid_url(headers["referer"][1]))
    if args.url:
        args.url = valid_url(args.url)
    elif not args.dry_run:
        args.url = valid_url(read_context(args.url_file).strip())
    args.headers = headers
    return args


def config_line(name, value):
    """Encode literal curl config values without shell parsing or option injection."""
    value = str(value)
    if any(ord(c) < 32 or ord(c) == 127 for c in value):
        raise DownloadError("A request or output setting contains a control character.")
    return name + " = \"" + value.replace("\\", "\\\\").replace("\"", "\\\"") + "\"\n"


def response_headers(path):
    with path.open("rb") as stream:
        raw = stream.read(MAX_CONTEXT_BYTES + 1)
    if len(raw) > MAX_CONTEXT_BYTES:
        raise DownloadError("The response header limit was exceeded.", 65)
    # curl can include proxy CONNECT and informational blocks before the response.
    blocks = [block for block in raw.replace(b"\r\n", b"\n").split(b"\n\n") if block.startswith(b"HTTP/")]
    if not blocks:
        raise DownloadError("curl did not return a usable HTTP response.", 65)
    return email.parser.BytesHeaderParser().parsebytes(blocks[-1].partition(b"\n")[2])


def transfer(binary, args, url, headers, body, head, errors):
    settings = {
        "url": url, "output": body, "dump-header": head, "write-out": "%{http_code}",
        "proto": "=http,https", "connect-timeout": args.timeout,
        "speed-time": args.timeout, "speed-limit": 1, "retry": args.retry_count,
        "retry-max-time": args.timeout * (args.retry_count + 1),
    }
    config = "silent\nshow-error\nfail\ngloboff\ncompressed\n"
    config += "".join(config_line(key, value) for key, value in settings.items())
    for name, value in headers.values():
        config += config_line("header", name + ": " + value)
    if args.impersonate:
        # A file transfer is not a browser navigation. Do not guess site/PSL context.
        for name in FETCH_HEADERS:
            config += config_line("header", name + ":")
    command = [binary, "--disable"]
    if args.impersonate:
        command += ["--impersonate", args.impersonate]
    command += ["--config", "-"]
    environment = dict(os.environ)
    environment.pop("CURL_IMPERSONATE", None)
    environment.pop("CURL_IMPERSONATE_HEADERS", None)
    try:
        with errors.open("wb") as error_stream:
            process = subprocess.Popen(command, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                                       stderr=error_stream, env=environment)
            try:
                output, _ = process.communicate(config.encode("utf-8"))
            except BaseException:
                process.terminate()
                try:
                    process.wait(timeout=2)
                except subprocess.TimeoutExpired:
                    process.kill()
                    process.wait()
                raise
    except OSError:
        raise DownloadError("The selected curl executable could not be started.", 69) from None
    if process.returncode != 0:
        raise DownloadError("curl failed (exit %d); check connectivity, access and installed profile support."
                            % process.returncode, 65)
    if not re.fullmatch(rb"[0-9]{3}", output):
        raise DownloadError("curl returned an unexpected HTTP status report.", 65)
    return int(output), response_headers(head)


def download(args):
    binary = shutil.which("curl-impersonate" if args.impersonate else "curl")
    if not binary:
        raise DownloadError("Install curl-impersonate for --impersonate, or use plain mode with curl."
                            if args.impersonate else "HTTP downloads require curl in PATH.", 69)
    target = Path(args.output).absolute()
    if os.path.lexists(target):
        raise DownloadError("The requested output already exists; choose a new destination.", 73)
    if not target.parent.is_dir():
        raise DownloadError("The output directory must already exist.", 73)
    with tempfile.TemporaryDirectory(prefix=".mantle-http-", dir=target.parent) as work:
        work = Path(work)
        body, head, errors = work / "body", work / "headers", work / "errors"
        body.touch(mode=0o600)
        jar = http.cookiejar.MozillaCookieJar()
        if args.cookie_file:
            cookie_copy = work / "cookies"
            cookie_copy.write_text(read_context(args.cookie_file), encoding="utf-8")
            try:
                # Mozilla exports use zero for session cookies; CookieJar instead
                # treats zero as expired. Other expired cookies still fail the
                # jar's normal per-request expiry checks.
                with warnings.catch_warnings():
                    warnings.simplefilter("ignore", UserWarning)
                    jar.load(str(cookie_copy), ignore_discard=True, ignore_expires=True)
                for cookie in jar:
                    if cookie.expires == 0:
                        cookie.expires, cookie.discard = None, True
            except (OSError, ValueError, http.cookiejar.LoadError):
                raise DownloadError("The cookie file must be a valid Netscape/Mozilla export.") from None
        url, allowed = args.url, True
        for hop in range(args.max_redirects + 1):
            headers = {"accept": ("Accept", "*/*")}
            request = urllib.request.Request(url)
            if allowed:
                headers.update(args.headers)
                if "cookie" not in headers:
                    jar.add_cookie_header(request)
                    if request.has_header("Cookie"):
                        headers["cookie"] = ("Cookie", request.get_header("Cookie"))
            status, response = transfer(binary, args, url, headers, body, head, errors)
            if allowed:
                with warnings.catch_warnings():
                    # stdlib parser bug warnings can contain raw Set-Cookie data.
                    warnings.simplefilter("ignore", UserWarning)
                    jar.extract_cookies(SimpleNamespace(info=lambda: response), request)
            if status in (301, 302, 303, 307, 308):
                locations = response.get_all("Location", [])
                if len(locations) != 1 or hop == args.max_redirects:
                    raise DownloadError("The redirect is ambiguous, missing a location or exceeds the limit.", 65)
                try:
                    following = valid_url(urllib.parse.urljoin(url, locations[0]))
                except DownloadError:
                    raise DownloadError("The server returned an invalid HTTP(S) redirect.", 65) from None
                if origin(url)[0] == "https" and origin(following)[0] != "https":
                    raise DownloadError("HTTPS-to-HTTP redirects are refused.", 65)
                allowed = allowed and origin(url) == origin(following)
                url = following
                continue
            if status != 200:
                raise DownloadError("Expected a complete HTTP 200 file response; nothing was published.", 65)
            # Atomic, exclusive publication on the same filesystem; no rename overwrite race.
            try:
                os.link(body, target)
            except OSError:
                raise DownloadError("Could not publish without overwriting; check the destination and hard-link support.", 73) from None
            print("Download complete.")
            return


def main(argv=None):
    try:
        args = parse_args(sys.argv[1:] if argv is None else argv)
        if args.dry_run:
            print(json.dumps({"mode": "dry-run", "backend": "curl-impersonate" if args.impersonate else "curl",
                              "profile": args.impersonate, "source": "<redacted>", "output": "<redacted>",
                              "inline_header_count": len(args.headers), "header_file_count": len(args.header_file),
                              "context_files_read": False, "max_redirects": args.max_redirects,
                              "retry_count": args.retry_count, "timeout": args.timeout}))
        else:
            download(args)
        return 0
    except DownloadError as error:
        print("[mantle:error] " + str(error), file=sys.stderr)
        return error.status
    except KeyboardInterrupt:
        print("[mantle:error] Download interrupted; inspect the destination before retrying.", file=sys.stderr)
        return 130
    except (OSError, ValueError, UnicodeError):
        print("[mantle:error] Download failed while handling local files or the HTTP response.", file=sys.stderr)
        return 73


if __name__ == "__main__":
    def interrupted(signum, frame):
        raise KeyboardInterrupt()

    signal.signal(signal.SIGTERM, interrupted)
    sys.exit(main())
