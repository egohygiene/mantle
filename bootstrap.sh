#!/bin/sh
# Copyright 2026 Ego Hygiene
# SPDX-License-Identifier: MIT
# Standalone release bootstrap; the verified Bash installer owns all mutation.

if [ "${1-}" = "--help" ] || [ "${1-}" = "-h" ]; then
	cat <<'HELP'
Usage: sh bootstrap.sh [--source-revision COMMIT] [INSTALLER OPTIONS]

Download and authenticate a published Mantle release, then run its installer.
--pin VERSION selects an exact stable MAJOR.MINOR.PATCH; otherwise use latest.
--source-revision COMMIT additionally requires an independently reviewed commit.
--download-only DIR retains the verified release/evidence in a new DIR without installing.
Installer options include --shell, --prefix, --dry-run, --no-shell-hook and --update.
Only copy installation is supported; use a checkout for --method symlink.

Requires Python 3.9+, Bash 3.2+, curl or wget, Cosign 3.0.6+ and GitHub CLI
2.68.1+ with attestation verification. Install these independently first.
Verification failure stops installation. --dry-run still downloads and verifies.
Linux/WSL and macOS are supported; native PowerShell is a separate future surface.
No published release is implied by the presence of this source bootstrap.
HELP
	exit 0
fi

if ! command -v python3 >/dev/null 2>&1; then
	printf '%s\n' '[mantle:bootstrap:error] Python 3.9+ is required; install it independently and retry.' >&2
	exit 69
fi

exec python3 -I - "$@" <<'PYTHON'
# Copyright 2026 Ego Hygiene
# SPDX-License-Identifier: MIT
"""Trusted standalone orchestration. Never import or run downloaded code."""
import sys

if sys.platform not in {"linux", "darwin"}:
    print("[mantle:bootstrap:error] Linux/WSL and macOS are supported; on Windows, "
          "run this bootstrap using Linux Python inside WSL. Native Windows, "
          "MSYS2 and Git Bash bootstrap is unsupported.", file=sys.stderr)
    sys.exit(69)

try:
    import resource
except ImportError:
    print("[mantle:bootstrap:error] Python with POSIX resource-limit support is required; "
          "install a complete Linux/macOS Python independently and retry.", file=sys.stderr)
    sys.exit(69)

import gzip
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import re
import shutil
import subprocess
import tarfile
import tempfile

REPOSITORY = "egohygiene/mantle"
API = "https://api.github.com/repos/" + REPOSITORY
IDENTITY = "https://github.com/" + REPOSITORY + "/.github/workflows/release.yml@refs/heads/main"
ISSUER = "https://token.actions.githubusercontent.com"
VERSION = re.compile(r"(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)")
REVISION = re.compile(r"[0-9a-f]{40}")
MAX_BYTES = 256 * 1024 * 1024


def fail(message):
    raise ValueError(message)


def digest(path):
    with path.open("rb") as handle:
        result = hashlib.sha256()
        for block in iter(lambda: handle.read(1024 * 1024), b""):
            result.update(block)
    return result.hexdigest()


def read_object(path):
    if path.stat().st_size > 16 * 1024 * 1024:
        fail("release JSON exceeds the size limit")
    def unique_object(pairs):
        result = {}
        for key, value in pairs:
            if key in result:
                fail("duplicate release JSON key")
            result[key] = value
        return result
    value = json.loads(path.read_text(encoding="utf-8"), object_pairs_hook=unique_object)
    if not isinstance(value, dict):
        fail("release JSON must be an object")
    return value


def download(url, path, downloader):
    if downloader[0] == "curl":
        command = [downloader[1], "--proto", "=https", "--proto-redir", "=https",
                   "--tlsv1.2", "--fail", "--location", "--silent", "--show-error",
                   "--connect-timeout", "10", "--max-time", "120",
                   "--max-filesize", str(MAX_BYTES), "--output", "-", url]
    else:
        command = [downloader[1], "--https-only", "--timeout=120", "--tries=2",
                   "--output-document", "-", url]
    def limit_output():
        _, hard = resource.getrlimit(resource.RLIMIT_FSIZE)
        limit = MAX_BYTES if hard == resource.RLIM_INFINITY else min(MAX_BYTES, hard)
        resource.setrlimit(resource.RLIMIT_FSIZE, (limit, limit))
    try:
        with path.open("xb") as output:
            result = subprocess.run(command, check=False, stdout=output,
                                    timeout=120, preexec_fn=limit_output)
    except subprocess.TimeoutExpired:
        fail("download exceeded the 120-second time limit")
    if result.returncode != 0:
        fail("download failed; require an actually published release and working HTTPS access")
    if not path.is_file() or path.stat().st_size > MAX_BYTES:
        fail("download is missing or exceeds the size limit")


def checksums(path):
    entries = {}
    for line in path.read_text(encoding="utf-8").splitlines():
        match = re.fullmatch(r"([0-9a-f]{64}) [ *]([^/\\\x00-\x1f]+)", line)
        if not match or match[2] in entries or match[2] in {".", ".."}:
            fail("malformed or duplicate checksum inventory")
        entries[match[2]] = match[1]
    if not entries:
        fail("empty checksum inventory")
    return entries


def extract(archive, destination, root=None, allowed=None):
    # Bound decompression before tarfile parses PAX headers or member metadata.
    raw = archive.with_name(archive.name + ".uncompressed")
    with gzip.open(archive, "rb") as compressed, raw.open("xb") as output:
        total = 0
        for block in iter(lambda: compressed.read(1024 * 1024), b""):
            total += len(block)
            if total > MAX_BYTES:
                fail("archive exceeds the uncompressed size limit")
            output.write(block)
    try:
        with tarfile.open(raw, "r:") as source:
            members = {}
            for member in source:
                name = member.name
                while name.startswith("./"):
                    name = name[2:]
                if name in {"", "."} and member.isdir():
                    continue
                parts = name.split("/")
                if (name.startswith("/") or "\\" in name
                        or any(part in {"", ".", ".."} for part in parts)
                        or any(ord(char) < 32 or ord(char) == 127 for char in name)):
                    fail("unsafe archive path")
                if name in members or len(members) >= 20000:
                    fail("duplicate archive member or too many members")
                if member.type not in {tarfile.REGTYPE, tarfile.AREGTYPE, tarfile.DIRTYPE}:
                    fail("archive links and special members are forbidden")
                if member.size < 0 or member.size > MAX_BYTES:
                    fail("archive member exceeds the size limit")
                if root and parts[0] != root:
                    fail("source archive has an unexpected root")
                if allowed is not None and (name not in allowed or not member.isfile()):
                    fail("unexpected outer bundle member")
                members[name] = member
            for name, member in members.items():
                for ancestor in PurePosixPath(name).parents:
                    parent = members.get(str(ancestor))
                    if parent is not None and not parent.isdir():
                        fail("archive file conflicts with a directory")
            destination.mkdir()
            for name, member in sorted(members.items()):
                path = destination / name
                if member.isdir():
                    path.mkdir(parents=True, exist_ok=True)
                else:
                    path.parent.mkdir(parents=True, exist_ok=True)
                    with source.extractfile(member) as contents, path.open("xb") as output:
                        shutil.copyfileobj(contents, output)
                    path.chmod(0o755 if member.mode & 0o111 else 0o644)
            return {name for name, member in members.items() if member.isfile()}
    finally:
        raw.unlink(missing_ok=True)


def main():
    if sys.version_info < (3, 9):
        fail("Python 3.9+ is required; install it independently and retry")
    arguments = sys.argv[1:]
    forwarded = []
    version = None
    expected_revision = None
    download_only = None
    method_explicit = False
    index = 0
    value_options = {"--pin", "--source-revision", "--download-only", "--prefix", "--shell", "--method"}
    flags = {"--dry-run", "--environment-diff", "--no-shell-hook", "--update"}
    while index < len(arguments):
        option = arguments[index]
        if option in value_options:
            if index + 1 >= len(arguments):
                fail(option + " requires a value")
            value = arguments[index + 1]
            if option == "--pin":
                if version is not None or not VERSION.fullmatch(value):
                    fail("--pin requires one exact stable MAJOR.MINOR.PATCH without v")
                version = value
            elif option == "--source-revision":
                if expected_revision is not None or not REVISION.fullmatch(value):
                    fail("--source-revision requires one full lowercase commit SHA")
                expected_revision = value
            elif option == "--download-only":
                if download_only is not None or not value:
                    fail("--download-only requires one new destination directory")
                download_only = Path(value)
            elif option == "--method":
                if value != "copy":
                    fail("bootstrap supports --method copy only; use a source checkout for symlink mode")
                method_explicit = True
            if option not in {"--source-revision", "--download-only"}:
                forwarded.extend([option, value])
            index += 2
        elif option in flags:
            forwarded.append(option)
            index += 1
        else:
            fail("unsupported bootstrap option: " + option + "; use --help or the installed lifecycle entrypoint")

    commands = {}
    for command in ("bash", "cosign", "gh"):
        commands[command] = shutil.which(command)
        if not commands[command]:
            fail(command + " is required; install the documented verifier prerequisites independently and retry")
    downloader = next(((name, shutil.which(name)) for name in ("curl", "wget") if shutil.which(name)), None)
    if downloader is None:
        fail("curl or wget is required; install one independently and retry")
    if subprocess.run([commands["bash"], "-c", '(( BASH_VERSINFO[0] > 3 || (BASH_VERSINFO[0] == 3 && BASH_VERSINFO[1] >= 2) ))'],
                      check=False).returncode != 0:
        fail("Bash 3.2+ is required")
    help_result = subprocess.run([commands["gh"], "attestation", "verify", "--help"],
                                 check=False, capture_output=True, text=True)
    required_flags = ("--bundle", "--cert-identity", "--cert-oidc-issuer",
                      "--source-ref", "--source-digest", "--deny-self-hosted-runners")
    if help_result.returncode != 0 or any(flag not in help_result.stdout for flag in required_flags):
        fail("GitHub CLI 2.68.1+ with the documented attestation verification flags is required")

    with tempfile.TemporaryDirectory(prefix="mantle-bootstrap-") as temporary:
        work = Path(temporary)

        def fetch_json(url, name):
            path = work / name
            download(url, path, downloader)
            return read_object(path)

        release = fetch_json(API + ("/releases/tags/v" + version if version else "/releases/latest"), "release.json")
        tag = release.get("tag_name")
        if (not isinstance(tag, str) or not tag.startswith("v") or not VERSION.fullmatch(tag[1:])
                or release.get("draft") is not False or release.get("prerelease") is not False
                or version is not None and tag != "v" + version):
            fail("release metadata does not identify the requested published stable release")
        selected = tag[1:]
        outer_name = "binary-" + tag + ".tar.gz"
        required_assets = {outer_name, "release-asset.sha256", "release-evidence.json"}
        assets = release.get("assets")
        if not isinstance(assets, list) or any(not isinstance(asset, dict) for asset in assets):
            fail("release asset inventory is missing or malformed")
        names = [asset.get("name") for asset in assets]
        if any(names.count(name) != 1 for name in required_assets):
            fail("published release is missing unique bootstrap assets")

        reference = fetch_json(API + "/git/ref/tags/" + tag, "tag-ref.json")
        if reference.get("ref") != "refs/tags/" + tag:
            fail("tag lookup returned an unexpected reference")
        obj = reference.get("object")
        for depth in range(8):
            if not isinstance(obj, dict) or not REVISION.fullmatch(str(obj.get("sha", ""))):
                fail("tag does not resolve to a full source revision")
            if obj.get("type") == "commit":
                revision = obj["sha"]
                break
            if obj.get("type") != "tag":
                fail("tag does not point to a commit")
            obj = fetch_json(API + "/git/tags/" + obj["sha"], "tag-" + str(depth) + ".json").get("object")
        else:
            fail("annotated tag chain exceeds the depth limit")
        if expected_revision is not None and expected_revision != revision:
            fail("release tag differs from --source-revision")

        base = "https://github.com/" + REPOSITORY + "/releases/download/" + tag + "/"
        for name in sorted(required_assets):
            download(base + name, work / name, downloader)
        outer_sums = checksums(work / "release-asset.sha256")
        if outer_sums != {outer_name: digest(work / outer_name)}:
            fail("outer release checksum mismatch")
        archive_name = "mantle-" + selected + ".tar.gz"
        required = {archive_name, archive_name + ".sigstore.json", "attestation.sigstore.json",
                    "SHA256SUMS", "provenance.json", "signature.json", "sbom.spdx.json"}
        bundle = work / "bundle"
        files = extract(work / outer_name, bundle, allowed=required | {"qualification.json"})
        if not required <= files:
            fail("outer release bundle is incomplete")
        if any((bundle / name).stat().st_size == 0 for name in required):
            fail("outer release bundle contains an empty required file")
        sums = checksums(bundle / "SHA256SUMS")
        if set(sums) != files - {"SHA256SUMS"} or any(digest(bundle / name) != checksum for name, checksum in sums.items()):
            fail("inner bundle checksum mismatch or incomplete inventory")
        evidence = read_object(work / "release-evidence.json")
        recorded = evidence.get("bundle", {})
        profile = evidence.get("profile", {})
        if not isinstance(recorded, dict) or not isinstance(profile, dict):
            fail("malformed Relay bundle evidence")
        inventory = recorded.get("files", [])
        expected_files = [{"bytes": (bundle / name).stat().st_size, "path": name, "sha256": digest(bundle / name)}
                          for name in sorted(files)]
        if (evidence.get("schema") != "egohygiene.relay-release-evidence/v1"
                or evidence.get("release_version") != tag or evidence.get("source_revision") != revision
                or profile.get("id") != "binary"
                or recorded.get("file_count") != len(files)
                or recorded.get("total_bytes") != sum(item["bytes"] for item in expected_files)
                or recorded.get("verified_checksum_count") != len(sums)
                or recorded.get("sha256sums_sha256") != digest(bundle / "SHA256SUMS")
                or not isinstance(inventory, list) or sorted(inventory, key=lambda item: item["path"]) != expected_files):
            fail("Relay evidence does not match the selected tag, source and bundle")

        archive = bundle / archive_name
        print("[mantle:bootstrap] Verifying " + tag + " at " + revision, file=sys.stderr, flush=True)
        signature = [commands["cosign"], "verify-blob", "--bundle", str(bundle / (archive_name + ".sigstore.json")),
                     "--certificate-identity", IDENTITY, "--certificate-oidc-issuer", ISSUER, str(archive)]
        if subprocess.run(signature, check=False).returncode != 0:
            fail("Sigstore signature verification failed; require Cosign 3.0.6+ and authentic release evidence")
        attestation = [commands["gh"], "attestation", "verify", str(archive),
                       "--bundle", str(bundle / "attestation.sigstore.json"), "--repo", REPOSITORY,
                       "--cert-identity", IDENTITY, "--cert-oidc-issuer", ISSUER,
                       "--source-ref", "refs/heads/main", "--source-digest", revision,
                       "--deny-self-hosted-runners"]
        if subprocess.run(attestation, check=False, env=dict(os.environ, GH_HOST="github.com")).returncode != 0:
            fail("GitHub provenance verification failed; installation stopped")

        source_root = "mantle-" + selected
        extracted = work / "source"
        source_files = extract(archive, extracted, root=source_root)
        if not {source_root + "/" + name for name in ("VERSION", "RELEASE-METADATA.json", "install.sh")} <= source_files:
            fail("verified source is missing its installer, version or receipt")
        payload = extracted / source_root
        receipt = read_object(payload / "RELEASE-METADATA.json")
        if ((payload / "VERSION").read_text(encoding="utf-8") != selected + "\n"
                or receipt.get("schema") != "egohygiene.mantle.release/v1"
                or receipt.get("repository") != REPOSITORY or receipt.get("version") != selected
                or receipt.get("tag") != tag or receipt.get("revision") != revision
                or receipt.get("archive") != archive_name or receipt.get("source_state") != "clean-commit"):
            fail("verified source version or receipt differs from the selected release")
        if download_only is not None:
            # Exclusive creation preserves any pre-existing destination. Retained
            # data is authenticated and source members have already been checked.
            download_only.mkdir()
            for name in sorted(files | required_assets):
                origin = bundle / name if name in files else work / name
                with origin.open("rb") as contents, (download_only / name).open("xb") as output:
                    shutil.copyfileobj(contents, output)
            print("[mantle:bootstrap] Verified release retained in " + str(download_only), file=sys.stderr)
            return 0
        if not method_explicit:
            forwarded = ["--method", "copy"] + forwarded
        if version is None:
            forwarded = ["--pin", selected] + forwarded
        return subprocess.run([commands["bash"], str(payload / "install.sh")] + forwarded, check=False).returncode


try:
    sys.exit(main())
except (ValueError, OSError, EOFError, tarfile.TarError, KeyError, TypeError) as error:
    print("[mantle:bootstrap:error] " + str(error), file=sys.stderr)
    sys.exit(1)
except KeyboardInterrupt:
    sys.exit(130)
PYTHON
