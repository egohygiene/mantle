# Copyright 2026 Ego Hygiene
# SPDX-License-Identifier: MIT
"""Synthetic, unsigned release transport fixtures; never cryptographic evidence."""
import hashlib
import io
import json
from pathlib import Path
import sys
import tarfile

output = Path(sys.argv[1])
case = sys.argv[2] if len(sys.argv) > 2 else "valid"
output.mkdir(parents=True, exist_ok=True)
version = "0.1.2"
tag = "v" + version
revision = "a" * 40
source_name = "mantle-" + version
archive_name = source_name + ".tar.gz"
outer_name = "binary-" + tag + ".tar.gz"


def write_json(name, value):
    (output / name).write_text(json.dumps(value) + "\n", encoding="utf-8")


def add_file(archive, name, value):
    entry = tarfile.TarInfo(name)
    entry.size = len(value)
    entry.mode = 0o755 if name.endswith("/install.sh") else 0o644
    archive.addfile(entry, io.BytesIO(value))


receipt = {"schema": "egohygiene.mantle.release/v1", "repository": "egohygiene/mantle",
           "version": version, "tag": tag, "revision": revision, "archive": archive_name,
           "source_state": "clean-commit"}
if case == "receipt-mismatch":
    receipt["revision"] = "b" * 40
installer = b"""#!/usr/bin/env false
printf '%s\\0' "$@" >"$BOOTSTRAP_INSTALL_ARGS"
printf '%s\\n' installer >>"$BOOTSTRAP_EVENTS"
printf 'verified installer fixture\\n' >"$BOOTSTRAP_INSTALLED"
exit "${BOOTSTRAP_INSTALL_STATUS:-0}"
"""
with tarfile.open(output / archive_name, "w:gz") as archive:
    for name, value in [("VERSION", (version + "\n").encode()),
                        ("RELEASE-METADATA.json", json.dumps(receipt).encode()),
                        ("install.sh", installer)]:
        add_file(archive, source_name + "/" + name, value)
    if case == "source-traversal":
        add_file(archive, source_name + "/../escaped", b"unsafe")
    elif case == "source-root":
        add_file(archive, "unrelated/file", b"unsafe")
    elif case in {"source-symlink", "source-hardlink"}:
        entry = tarfile.TarInfo(source_name + "/link")
        entry.type = tarfile.SYMTYPE if case == "source-symlink" else tarfile.LNKTYPE
        entry.linkname = str(output.parent / "escaped")
        archive.addfile(entry)
    elif case == "source-duplicate":
        add_file(archive, "./" + source_name + "/install.sh", installer)
    elif case == "source-conflict":
        add_file(archive, source_name + "/install.sh/child", b"unsafe")

bundle = {archive_name: (output / archive_name).read_bytes(),
          archive_name + ".sigstore.json": b'{"synthetic":"unsigned signature fixture"}\n',
          "attestation.sigstore.json": b'{"synthetic":"unsigned attestation fixture"}\n',
          "provenance.json": b'{"synthetic":true}\n',
          "signature.json": b'{"synthetic":true}\n',
          "sbom.spdx.json": b'{"synthetic":true}\n'}
bundle["SHA256SUMS"] = "".join(hashlib.sha256(value).hexdigest() + "  " + name + "\n"
                              for name, value in sorted(bundle.items())).encode()
if case == "inner-checksum":
    bundle[archive_name] += b"corrupt"
if case == "empty-signature":
    bundle[archive_name + ".sigstore.json"] = b""
if case == "missing-bundle":
    del bundle["attestation.sigstore.json"]
inventory = [{"bytes": len(value), "path": name, "sha256": hashlib.sha256(value).hexdigest()}
             for name, value in sorted(bundle.items())]
evidence = {"schema": "egohygiene.relay-release-evidence/v1",
            "profile": {"id": "binary", "delivery": "github-release"},
            "release_version": tag, "source_revision": revision,
            "bundle": {"files": inventory, "file_count": len(inventory),
                       "total_bytes": sum(item["bytes"] for item in inventory),
                       "verified_checksum_count": len(bundle) - 1,
                       "sha256sums_sha256": hashlib.sha256(bundle["SHA256SUMS"]).hexdigest()}}
if case == "evidence-mismatch":
    evidence["source_revision"] = "b" * 40
write_json("release-evidence.json", evidence)
with tarfile.open(output / outer_name, "w:gz") as archive:
    root = tarfile.TarInfo(".")
    root.type = tarfile.DIRTYPE
    archive.addfile(root)
    for name, value in sorted(bundle.items()):
        add_file(archive, "./" + name, value)
    if case == "outer-traversal":
        add_file(archive, "./../escaped", b"unsafe")
    elif case == "outer-duplicate":
        add_file(archive, archive_name, bundle[archive_name])
    elif case in {"outer-symlink", "outer-hardlink", "outer-fifo"}:
        entry = tarfile.TarInfo("./evil")
        entry.type = {"outer-symlink": tarfile.SYMTYPE, "outer-hardlink": tarfile.LNKTYPE,
                      "outer-fifo": tarfile.FIFOTYPE}[case]
        entry.linkname = str(output.parent / "escaped")
        archive.addfile(entry)
    elif case == "outer-absolute":
        add_file(archive, str(output.parent / "escaped"), b"unsafe")
outer_digest = hashlib.sha256((output / outer_name).read_bytes()).hexdigest()
(output / "release-asset.sha256").write_text(outer_digest + "  " + outer_name + "\n", encoding="utf-8")
if case == "outer-checksum":
    with (output / outer_name).open("ab") as handle:
        handle.write(b"corrupt")
assets = [{"name": name} for name in (outer_name, "release-asset.sha256", "release-evidence.json")]
release = {"tag_name": tag, "draft": False, "prerelease": False, "assets": assets}
if case == "missing-assets":
    release["assets"].pop()
elif case == "duplicate-assets":
    release["assets"].append(assets[0])
elif case == "draft":
    release["draft"] = True
elif case == "prerelease":
    release["prerelease"] = True
elif case == "wrong-tag":
    release["tag_name"] = "v9.9.9"
write_json("release.json", release)
write_json("tag-ref.json", {"ref": "refs/tags/" + tag,
                          "object": {"type": "tag" if case == "annotated-tag" else "commit",
                                     "sha": "b" * 40 if case == "annotated-tag" else revision}})
write_json("tag-object.json", {"object": {"type": "commit", "sha": revision}})
