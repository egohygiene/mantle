# Copyright 2026 Ego Hygiene
# SPDX-License-Identifier: MIT
"""Real curl over loopback plus an explicit impersonation-interface substitute."""

from contextlib import contextmanager
import http.server
import importlib.util
import json
import os
from pathlib import Path
import signal
import socketserver
import subprocess
import sys
import tempfile
import threading
import time
import unittest
from unittest.mock import patch


ROOT = Path(__file__).resolve().parents[3]
SPEC = importlib.util.spec_from_file_location("mantle_http_download", ROOT / "libexec/mantle/http_download.py")
MODULE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(MODULE)
PAYLOAD = b"\x00\x01synthetic file\xff\n" * 200


class Server(http.server.ThreadingHTTPServer):
    def server_bind(self):
        socketserver.TCPServer.server_bind(self)
        self.server_name = "localhost"
        self.server_port = self.server_address[1]


class Handler(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        self.server.events.append((self.path, dict(self.headers)))
        self.server.callback(self)

    def log_message(self, *args):
        pass

    def reply(self, status=200, body=PAYLOAD, headers=None):
        self.send_response(status)
        for name, value in (headers or {}).items():
            self.send_header(name, value)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        try:
            self.wfile.write(body)
        except (BrokenPipeError, ConnectionResetError):
            pass


@contextmanager
def server(callback):
    instance = Server(("127.0.0.1", 0), Handler)
    instance.events, instance.callback = [], callback
    thread = threading.Thread(target=instance.serve_forever, daemon=True)
    thread.start()
    try:
        yield instance, "http://127.0.0.1:%d" % instance.server_port
    finally:
        instance.shutdown()
        instance.server_close()
        thread.join(timeout=3)


class DownloadTests(unittest.TestCase):
    def setUp(self):
        self.workspace = tempfile.TemporaryDirectory(prefix="mantle-http-test-")
        self.root = Path(self.workspace.name)
        self.output = self.root / "output file.bin"
        self.env = dict(os.environ, HOME=str(self.root), NO_PROXY="*", no_proxy="*")
        self.env.pop("MANTLE_ROOT", None)
        self.env.pop("BASH_ENV", None)
        self.addCleanup(self.workspace.cleanup)

    def run_cli(self, *arguments, expected=0):
        result = subprocess.run([str(ROOT / "bin/mantle"), "http-download", *map(str, arguments)],
                                env=self.env, capture_output=True, timeout=15)
        self.assertEqual(result.returncode, expected, result.stdout + result.stderr)
        return result

    def clean(self):
        self.assertFalse(self.output.exists())
        self.assertEqual(list(self.root.glob(".mantle-http-*")), [])

    def test_literal_context(self):
        (self.root / ".curlrc").write_text("not-a-valid-curl-option\n")
        source, headers = self.root / "url", self.root / "headers"
        headers.write_text('Cookie: disclaimer=accepted; session=fixture-secret\nX-Literal: $(touch SHOULD-NOT-EXIST) "quoted" \\data\n')
        with server(lambda h: h.reply()) as (fixture, base):
            source.write_text(base + "/video.mp4?token=fixture-secret&list=[a,b]\n")
            result = self.run_cli("--url-file", source, "--header-file", headers,
                                  "--referer", base + "/page#private-fragment", "--user-agent", "fixture-agent",
                                  "--no-cache", "--output", self.output)
            self.assertEqual(self.output.read_bytes(), PAYLOAD)
            path, values = fixture.events[0]
            self.assertIn("list=[a,b]", path)
            self.assertEqual(values["Cookie"], "disclaimer=accepted; session=fixture-secret")
            self.assertEqual(values["X-Literal"], '$(touch SHOULD-NOT-EXIST) "quoted" \\data')
            self.assertEqual(values["User-Agent"], "fixture-agent")
            self.assertEqual(values["Referer"], base + "/page")
            self.assertEqual(values["Cache-Control"], "no-cache")
            self.assertNotIn("Range", values)
            self.assertNotIn("Sec-CH-UA", values)
            self.assertNotIn(b"fixture-secret", result.stdout + result.stderr)
        self.assertEqual(self.output.stat().st_mode & 0o777, 0o600)
        self.assertFalse((self.root / "SHOULD-NOT-EXIST").exists())
        self.assertEqual(list(self.root.glob(".mantle-http-*")), [])

    def test_redirect_scope(self):
        with server(lambda h: h.reply()) as (second, other):
            def route(h):
                if h.path == "/start":
                    h.reply(302, b"", {"Location": "/same"})
                else:
                    h.reply(302, b"", {"Location": other + "/final"})
            with server(route) as (first, base):
                self.run_cli(base + "/start", "--output", self.output, "--cookie", "session=fixture",
                             "--header", "Authorization: Bearer fixture", "--header", "X-Secret: fixture",
                             "--referer", base + "/page")
                self.assertIn("Cookie", first.events[1][1])
                for name in ("Cookie", "Authorization", "X-Secret", "Referer"):
                    self.assertNotIn(name, second.events[0][1])
                self.assertEqual(self.output.read_bytes(), PAYLOAD)

    def test_cookie_file(self):
        cookies = self.root / "cookies.txt"
        content = "# Netscape HTTP Cookie File\n127.0.0.1\tFALSE\t/\tFALSE\t0\tsession\tfixture-cookie\nexample.invalid\tFALSE\t/\tFALSE\t0\tother\tmust-not-send\n127.0.0.1\tFALSE\t/\tFALSE\t1\texpired\tmust-not-send\n127.0.0.1\tFALSE\t/\tTRUE\t0\tsecure\tmust-not-send\n"
        cookies.write_text(content)
        with server(lambda h: h.reply()) as (fixture, base):
            self.run_cli(base + "/file", "--output", self.output, "--cookie-file", cookies)
            self.assertEqual(fixture.events[0][1]["Cookie"], "session=fixture-cookie")
        self.assertEqual(cookies.read_text(), content)

    def test_response_cookies(self):
        def route(h):
            if h.path == "/start":
                h.reply(302, b"", {"Location": "/final", "Set-Cookie": "session=response-cookie; Path=/"})
            else:
                h.reply()
        with server(route) as (fixture, base):
            self.run_cli(base + "/start", "--output", self.output)
            self.assertEqual(fixture.events[1][1]["Cookie"], "session=response-cookie")

    def test_output_conflict(self):
        with server(lambda h: h.reply()) as (fixture, base):
            self.output.write_bytes(b"keep me")
            self.run_cli(base + "/file", "--output", self.output, expected=73)
            self.assertEqual(fixture.events, [])
            self.assertEqual(self.output.read_bytes(), b"keep me")
            self.output.unlink()
            def race(h):
                self.output.write_bytes(b"another writer")
                h.reply()
            fixture.callback = race
            self.run_cli(base + "/file", "--output", self.output, expected=73)
            self.assertEqual(self.output.read_bytes(), b"another writer")

    def test_failures(self):
        for status in (403, 404, 204, 206):
            with self.subTest(status=status), server(lambda h: h.reply(status, b"private-error")) as (_, base):
                result = self.run_cli(base + "/file?token=private-token", "--retry-count", 0,
                                      "--output", self.output, expected=65)
                self.assertNotIn(b"private", result.stdout + result.stderr)
                self.clean()
        def truncated(h):
            h.send_response(200)
            h.send_header("Content-Length", "999999")
            h.end_headers()
            h.wfile.write(b"partial")
        with server(truncated) as (_, base):
            self.run_cli(base + "/file", "--output", self.output, "--retry-count", 0, expected=65)
            self.clean()

    def test_redirect_failures(self):
        for location in ("/loop", "file:///etc/passwd", "http://user:password@example.invalid/file"):
            with server(lambda h: h.reply(302, b"", {"Location": location})) as (_, base):
                self.run_cli(base + "/loop", "--output", self.output, "--max-redirects", 1, expected=65)
                self.clean()
        args = MODULE.parse_args(["https://example.test/start", "--output", str(self.output)])
        response = MODULE.email.parser.Parser().parsestr("Location: http://example.test/file\n")
        with patch.object(MODULE, "transfer", return_value=(302, response)) as transfer:
            with self.assertRaises(MODULE.DownloadError) as caught:
                MODULE.download(args)
            self.assertEqual(caught.exception.status, 65)
            self.assertEqual(transfer.call_count, 1)
        self.clean()

    def test_invalid_context(self):
        with server(lambda h: h.reply()) as (fixture, base):
            for extra in (("--header", "X-Test: safe\r\nInjected: secret"),
                          ("--header", "Host: wrong"), ("--header", "Range: bytes=0-10"),
                          ("--header", "Sec-CH-UA: fake"), ("--timeout", "0"),
                          ("--retry-count", "11"), ("--impersonate", "chrome136", "--user-agent", "Firefox")):
                self.run_cli(base + "/file", "--output", self.output, *extra, expected=64)
            fifo = self.root / "headers.fifo"
            os.mkfifo(fifo)
            self.run_cli(base + "/file", "--output", self.output, "--header-file", fifo, expected=64)
            invalid_cookies = self.root / "bad-cookies"
            invalid_cookies.write_text("# Netscape HTTP Cookie File\nfixture-sensitive-cookie\n")
            result = self.run_cli(base + "/file", "--output", self.output, "--cookie-file", invalid_cookies, expected=64)
            self.assertNotIn(b"fixture-sensitive-cookie", result.stderr)
            self.assertEqual(fixture.events, [])
            self.clean()

    def test_retries_and_missing_backend(self):
        def route(h):
            if len(h.server.events) == 1:
                h.reply(503, b"retry", {"Retry-After": "0"})
            else:
                h.reply()
        with server(route) as (fixture, base):
            self.run_cli(base + "/file", "--output", self.output, "--retry-count", 1)
            self.assertEqual(len(fixture.events), 2)
            self.assertEqual(self.output.read_bytes(), PAYLOAD)
        self.output.unlink()
        args = MODULE.parse_args(["https://example.test/file", "--output", str(self.output), "--impersonate", "chrome136"])
        with patch.object(MODULE.shutil, "which", return_value=None):
            with self.assertRaises(MODULE.DownloadError) as caught:
                MODULE.download(args)
            self.assertEqual(caught.exception.status, 69)
        self.clean()

    def test_dry_run(self):
        with server(lambda h: h.reply()) as (fixture, base):
            self.env["PATH"] = str(self.root)
            args = [base + "/private?secret=fixture-token", "--output", str(self.output),
                    "--header", "Cookie: fixture-secret", "--header-file", str(self.root / "missing"), "--dry-run"]
            result = subprocess.run([sys.executable, str(ROOT / "libexec/mantle/http_download.py"), *args],
                                    env=self.env, capture_output=True, timeout=5)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertFalse(json.loads(result.stdout)["context_files_read"])
            self.assertNotIn(b"fixture-", result.stdout + result.stderr)
            self.assertEqual(fixture.events, [])
            self.clean()

    def test_impersonation_interface(self):
        stub = self.root / "curl-impersonate"
        stub.write_text("#!" + sys.executable + "\n" + '''import json, os, shlex, sys
from pathlib import Path
config = dict()
for line in sys.stdin:
    fields = shlex.split(line)
    if len(fields) >= 3:
        config.setdefault(fields[0], []).append(fields[2])
Path(os.environ["HTTP_TEST_RECEIPT"]).write_text(json.dumps({"argv": sys.argv[1:], "config": config}))
Path(config["output"][0]).write_bytes(b"profile-fixture")
Path(config["dump-header"][0]).write_bytes(b"HTTP/2 200\\r\\nContent-Length: 15\\r\\n\\r\\n")
sys.stdout.write("200")
''')
        stub.chmod(0o700)
        receipt = self.root / "receipt.json"
        self.env.update(PATH=str(self.root) + os.pathsep + self.env["PATH"], HTTP_TEST_RECEIPT=str(receipt))
        self.run_cli("https://example.test/file?token=fixture-private", "--output", self.output,
                     "--impersonate", "chrome136", "--cookie", "session=fixture-secret")
        data = json.loads(receipt.read_text())
        self.assertEqual(data["argv"], ["--disable", "--impersonate", "chrome136", "--config", "-"])
        self.assertNotIn("fixture-", json.dumps(data["argv"]))
        self.assertIn("Cookie: session=fixture-secret", data["config"]["header"])
        self.assertIn("Sec-Fetch-Site:", data["config"]["header"])
        self.assertFalse(any(value.startswith("User-Agent:") for value in data["config"]["header"]))
        self.assertEqual(self.output.read_bytes(), b"profile-fixture")

    def test_interrupt(self):
        def slow(h):
            h.send_response(200)
            h.send_header("Content-Length", "999999")
            h.end_headers()
            h.wfile.write(b"partial")
            h.wfile.flush()
            time.sleep(2)
        with server(slow) as (fixture, base):
            process = subprocess.Popen([str(ROOT / "bin/mantle"), "http-download", base + "/slow",
                                        "--output", str(self.output)], env=self.env,
                                       stdout=subprocess.PIPE, stderr=subprocess.PIPE)
            try:
                deadline = time.monotonic() + 5
                while not fixture.events and time.monotonic() < deadline:
                    time.sleep(0.01)
                self.assertTrue(fixture.events)
                process.send_signal(signal.SIGTERM)
                process.communicate(timeout=5)
                self.assertEqual(process.returncode, 130)
            finally:
                if process.poll() is None:
                    process.kill()
                    process.communicate()
            self.clean()


if __name__ == "__main__":
    unittest.main(argv=[sys.argv[0], "DownloadTests." + sys.argv[1]], verbosity=2)
