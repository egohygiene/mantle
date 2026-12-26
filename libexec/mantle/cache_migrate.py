#!/usr/bin/env python3
# Copyright 2026 Ego Hygiene
# SPDX-License-Identifier: MIT
"""Explicit, copy-first npm cache preparation; no startup or configuration writes.

The original cache is the retained recovery copy. Rollback quarantines an
unchanged prepared copy instead of deleting bytes. Plans/journals contain local
paths and must remain private. This is one tool-specific pilot, not a HOME mover.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import stat
import subprocess
import sys
import tempfile
from contextlib import contextmanager
from pathlib import Path

MAX_ENTRIES = 4096
MAX_BYTES = 2 * 1024**3
MAX_PLAN = 4 * 1024**2


class Refusal(ValueError):
    pass


def require(value, code):
    if not value:
        raise Refusal(code)


def encoded(value):
    return (json.dumps(value, sort_keys=True, separators=(",", ":")) + "\n").encode()


def checksum(value):
    return hashlib.sha256(encoded(value)).hexdigest()


def path(value):
    selected = Path(value)
    require(selected.is_absolute() and ".." not in selected.parts and len(selected.parts) > 2,
            "ABSOLUTE_BOUNDED_PATH_REQUIRED")
    return selected


@contextmanager
def directory(selected):
    require(hasattr(os, "O_NOFOLLOW"), "PLATFORM_UNAVAILABLE")
    descriptor = os.open("/", os.O_RDONLY | os.O_DIRECTORY)
    try:
        for component in selected.parts[1:]:
            child = os.open(component, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW,
                            dir_fd=descriptor)
            os.close(descriptor)
            descriptor = child
        yield descriptor
    finally:
        os.close(descriptor)


def identity(metadata):
    return [metadata.st_dev, metadata.st_ino]


def inventory(selected):
    rows = []
    total = 0
    with directory(selected) as root:
        require(os.fstat(root).st_uid == os.getuid(), "CACHE_OWNER_MISMATCH")
        root_identity = identity(os.fstat(root))
        def walk(descriptor, prefix, depth):
            nonlocal total
            require(depth <= 16, "CACHE_DEPTH_LIMIT")
            names = []
            with os.scandir(descriptor) as stream:
                for entry in stream:
                    require(len(rows) + len(names) < MAX_ENTRIES, "CACHE_ENTRY_LIMIT")
                    names.append(entry.name)
            for name in sorted(names):
                relative = prefix + name
                metadata = os.stat(name, dir_fd=descriptor, follow_symlinks=False)
                require(metadata.st_uid == os.getuid() and not metadata.st_mode & 0o7000,
                        "CACHE_PERMISSIONS_UNSUPPORTED")
                row = {"path": relative, "identity": identity(metadata),
                       "mode": stat.S_IMODE(metadata.st_mode), "mtime_ns": metadata.st_mtime_ns}
                if stat.S_ISDIR(metadata.st_mode):
                    row["kind"] = "directory"
                    rows.append(row)
                    child = os.open(name, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW,
                                    dir_fd=descriptor)
                    try:
                        walk(child, relative + "/", depth + 1)
                    finally:
                        os.close(child)
                else:
                    require(stat.S_ISREG(metadata.st_mode) and metadata.st_nlink == 1,
                            "CACHE_LINK_OR_SPECIAL_FILE_REFUSED")
                    total += metadata.st_size
                    require(total <= MAX_BYTES, "CACHE_BYTE_LIMIT")
                    descriptor_file = os.open(name, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK,
                                              dir_fd=descriptor)
                    hashed = hashlib.sha256()
                    with os.fdopen(descriptor_file, "rb") as source:
                        before = os.fstat(source.fileno())
                        require(identity(before) == identity(metadata), "CACHE_CHANGED")
                        while True:
                            block = source.read(65536)
                            if not block:
                                break
                            hashed.update(block)
                        after = os.fstat(source.fileno())
                    require((before.st_size, before.st_mtime_ns, before.st_ctime_ns) ==
                            (after.st_size, after.st_mtime_ns, after.st_ctime_ns), "CACHE_CHANGED")
                    row.update(kind="file", bytes=metadata.st_size, sha256=hashed.hexdigest())
                    rows.append(row)
        walk(root, "", 0)
    return {"identity": root_identity, "entries": rows, "bytes": total}


def npm_state(executable):
    results = []
    # These two read-only queries never run package scripts or modify npm config.
    with tempfile.TemporaryDirectory(prefix="mantle-npm-query-") as work:
        for arguments in (("--version",), ("config", "get", "cache")):
            result = subprocess.run([executable, "--logs-max=0", "--no-update-notifier", *arguments], cwd=work, stdin=subprocess.DEVNULL,
                                    stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, timeout=10,
                                    check=False)
            require(result.returncode == 0 and len(result.stdout) <= 4096, "NPM_QUERY_UNAVAILABLE")
            results.append(result.stdout.decode("utf-8").strip())
    require(re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+(?:[-+][A-Za-z0-9.-]+)?", results[0]),
            "NPM_VERSION_UNAVAILABLE")
    return {"version": results[0], "effective_cache": str(path(results[1]))}


def private_read(selected):
    require(selected.is_file() and not selected.is_symlink() and
            selected.stat().st_uid == os.getuid() and selected.stat().st_size <= MAX_PLAN,
            "PRIVATE_RECORD_UNAVAILABLE")
    def pairs(items):
        result = {}
        for key, value in items:
            require(key not in result, "DUPLICATE_RECORD_MEMBER")
            result[key] = value
        return result
    return json.loads(selected.read_text(), object_pairs_hook=pairs)


def create_record(selected, value):
    with directory(selected.parent) as parent:
        descriptor = os.open(selected.name, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW,
                             0o600, dir_fd=parent)
        with os.fdopen(descriptor, "wb") as stream:
            stream.write(encoded(value))
            stream.flush()
            os.fsync(stream.fileno())


def update_record(selected, value):
    require(not selected.is_symlink() and selected.stat().st_uid == os.getuid(),
            "JOURNAL_CHANGED")
    descriptor, temporary = tempfile.mkstemp(prefix=".mantle-journal-", dir=selected.parent)
    try:
        with os.fdopen(descriptor, "wb") as stream:
            stream.write(encoded(value))
            stream.flush()
            os.fsync(stream.fileno())
        os.replace(temporary, selected)
    finally:
        if os.path.exists(temporary):
            os.unlink(temporary)


def plan(source, destination, npm):
    source, destination = path(source), path(destination)
    require(source != destination and source not in destination.parents and destination not in source.parents,
            "CACHE_PATHS_OVERLAP")
    with directory(destination.parent) as parent:
        require(os.fstat(parent).st_uid == os.getuid(), "DESTINATION_PARENT_OWNER_MISMATCH")
    require(not destination.exists() and not destination.is_symlink(), "DESTINATION_EXISTS")
    state = npm_state(npm)
    require(state["effective_cache"] == str(source), "SOURCE_IS_NOT_EFFECTIVE_NPM_CACHE")
    value = {"schema": "mantle.npm-cache-copy-plan/v1", "source": str(source),
             "destination": str(destination), "npm": npm, "tool": state,
             "owner_uid": os.getuid(), "inventory": inventory(source),
             "worker_sha256": hashlib.sha256(Path(__file__).read_bytes()).hexdigest(),
             "cutover": "manual-after-review; no config or environment changes"}
    return {"plan": value, "plan_sha256": checksum(value)}


def admitted(record):
    require(set(record) == {"plan", "plan_sha256"} and checksum(record["plan"]) == record["plan_sha256"],
            "PLAN_INTEGRITY_MISMATCH")
    value = record["plan"]
    require(value["schema"] == "mantle.npm-cache-copy-plan/v1" and value["owner_uid"] == os.getuid()
            and value["worker_sha256"] == hashlib.sha256(Path(__file__).read_bytes()).hexdigest(),
            "PLAN_SUBJECT_MISMATCH")
    # Re-derive all source/tool/path facts rather than trusting edited booleans.
    current = plan(value["source"], value["destination"], value["npm"])
    require(current == record, "STALE_PLAN")
    return value


def portable(rows):
    return [{key: value for key, value in row.items() if key not in ("identity", "mtime_ns")}
            for row in rows]


def apply(record, journal_path):
    selected = admitted(record)
    source, destination = path(selected["source"]), path(selected["destination"])
    journal_path = path(journal_path)
    require(source not in journal_path.parents and destination not in journal_path.parents,
            "JOURNAL_MUST_BE_OUTSIDE_CACHE")
    journal = {"schema": "mantle.npm-cache-copy-journal/v1", "state": "prepared", "selection": record}
    create_record(journal_path, journal)
    try:
        destination.mkdir(mode=0o700)  # Atomic no-overwrite reservation, not replace/rename.
        journal["destination_identity"] = identity(destination.stat())
        journal["state"] = "copying"
        update_record(journal_path, journal)
        for row in selected["inventory"]["entries"]:
            target = destination / row["path"]
            if row["kind"] == "directory":
                target.mkdir(mode=row["mode"])
                continue
            original = source / row["path"]
            with directory(original.parent) as parent:
                descriptor = os.open(original.name, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK,
                                     dir_fd=parent)
            with os.fdopen(descriptor, "rb") as input_stream, target.open("xb") as output:
                require(identity(os.fstat(input_stream.fileno())) == row["identity"], "CACHE_CHANGED")
                hashed, count = hashlib.sha256(), 0
                while True:
                    block = input_stream.read(65536)
                    if not block:
                        break
                    count += len(block)
                    require(count <= row["bytes"], "CACHE_CHANGED")
                    hashed.update(block)
                    output.write(block)
                require(count == row["bytes"] and hashed.hexdigest() == row["sha256"], "CACHE_CHANGED")
            target.chmod(row["mode"])
        require(inventory(source) == selected["inventory"], "CACHE_CHANGED")
        copied = inventory(destination)
        require(portable(copied["entries"]) == portable(selected["inventory"]["entries"]), "COPY_MISMATCH")
        journal.update(state="copied-awaiting-manual-cutover", copied_inventory=copied)
        update_record(journal_path, journal)
    except BaseException:
        journal["state"] = "incomplete-copy-preserved"
        update_record(journal_path, journal)
        raise
    return {"state": journal["state"], "source_preserved": True, "configuration_changed": False,
            "journal": str(journal_path), "destination": str(destination)}


def rollback(journal_path):
    journal_path = path(journal_path)
    journal = private_read(journal_path)
    require(journal["schema"] == "mantle.npm-cache-copy-journal/v1" and
            journal["state"] == "copied-awaiting-manual-cutover", "ROLLBACK_STATE_UNAVAILABLE")
    record = journal["selection"]
    require(checksum(record["plan"]) == record["plan_sha256"], "PLAN_INTEGRITY_MISMATCH")
    selected = record["plan"]
    source, destination = path(selected["source"]), path(selected["destination"])
    require(inventory(source) == selected["inventory"] and inventory(destination) == journal["copied_inventory"],
            "ROLLBACK_CONTENT_CHANGED")
    require(npm_state(selected["npm"]) == selected["tool"], "ROLLBACK_EFFECTIVE_CONFIG_CHANGED")
    # Quarantine preserves every byte even if a same-user writer races the final rename.
    quarantine = Path(tempfile.mkdtemp(prefix=".mantle-cache-rollback-", dir=destination.parent))
    os.rename(destination, quarantine / "copy")
    journal.update(state="prepared-copy-rolled-back", quarantine=str(quarantine), source_preserved=True)
    update_record(journal_path, journal)
    return {"state": journal["state"], "source_preserved": True, "configuration_changed": False,
            "quarantine": str(quarantine), "cleanup_authorized": False}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    draft = commands.add_parser("plan")
    draft.add_argument("--source", required=True)
    draft.add_argument("--destination", required=True)
    draft.add_argument("--npm", default="npm")
    draft.add_argument("--output", type=Path, required=True)
    copy = commands.add_parser("apply")
    copy.add_argument("--plan", type=Path, required=True)
    copy.add_argument("--journal", required=True)
    restore = commands.add_parser("rollback")
    restore.add_argument("--journal", required=True)
    args = parser.parse_args()
    try:
        if args.command == "plan":
            value = plan(args.source, args.destination, args.npm)
            create_record(path(args.output), value)
            result = {"state": "planned", "configuration_changed": False, "plan": str(args.output)}
        elif args.command == "apply":
            result = apply(private_read(args.plan), args.journal)
        else:
            result = rollback(args.journal)
        print(json.dumps(result, sort_keys=True))
        return 0
    except (ValueError, OSError, KeyError, TypeError, UnicodeError, subprocess.SubprocessError):
        print("mantle: cache preparation refused; inspect the private plan/journal and current tool configuration", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
