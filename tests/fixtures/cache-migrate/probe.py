#!/usr/bin/env python3
# Copyright 2026 Ego Hygiene
# SPDX-License-Identifier: MIT
"""Disposable public-command cache preparation scenarios; no real home is inspected."""
import importlib.util
import json
import os
import stat
import sys
import tempfile
from pathlib import Path
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[3]
SPEC = importlib.util.spec_from_file_location("cache_migrate", ROOT / "libexec/mantle/cache_migrate.py")
CACHE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(CACHE)


def refused(operation):
    try:
        operation()
    except (CACHE.Refusal, OSError):
        return
    raise AssertionError("Expected refusal")


def main(case):
    with tempfile.TemporaryDirectory(prefix="mantle-cache-fixture-") as temporary:
        root = Path(temporary)
        source = root / "legacy cache ' Ω"
        destination = root / "prepared cache"
        source.mkdir()
        (source / "_cacache").mkdir()
        (source / "_cacache/content").write_bytes(b"synthetic cached package\n")
        (source / "_cacache/content").chmod(0o640)
        selected = {"version": "11.6.0", "effective_cache": str(source)}
        executable = root / "npm"
        executable.write_text("#!" + sys.executable + "\nimport sys\n"
            + "print(" + repr(selected["version"]) + " if '--version' in sys.argv else "
            + repr(str(source)) + ")\n")
        executable.chmod(0o700)
        record = CACHE.plan(str(source), str(destination), str(executable))
        original = CACHE.inventory(source)
        journal = root / "journal.json"

        if case == "lifecycle":
            assert not destination.exists() and not journal.exists()
            result = CACHE.apply(record, str(journal))
            assert result["source_preserved"] and not result["configuration_changed"]
            assert CACHE.inventory(source) == original
            assert (destination / "_cacache/content").read_bytes() == (source / "_cacache/content").read_bytes()
            assert stat.S_IMODE((destination / "_cacache/content").stat().st_mode) == 0o640
            assert stat.S_IMODE(journal.stat().st_mode) == 0o600
            assert stat.S_IMODE(destination.stat().st_mode) == 0o700
            restored = CACHE.rollback(str(journal))
            assert not destination.exists() and CACHE.inventory(source) == original
            assert (Path(restored["quarantine"]) / "copy/_cacache/content").read_bytes() == (source / "_cacache/content").read_bytes()
            assert restored["cleanup_authorized"] is False
        elif case == "stale":
            (source / "_cacache/content").write_bytes(b"new bytes\n")
            refused(lambda: CACHE.apply(record, str(journal)))
            assert not destination.exists() and not journal.exists()
        elif case == "conflict":
            destination.mkdir()
            (destination / "user-created").write_text("preserve")
            refused(lambda: CACHE.apply(record, str(journal)))
            assert (destination / "user-created").read_text() == "preserve"
        elif case == "symlink":
            (source / "outside-link").symlink_to(root)
            refused(lambda: CACHE.plan(str(source), str(destination), str(executable)))
            assert not destination.exists()
        elif case == "hardlink":
            os.link(source / "_cacache/content", source / "linked-content")
            refused(lambda: CACHE.plan(str(source), str(destination), str(executable)))
        elif case == "fifo":
            os.mkfifo(source / "fifo")
            refused(lambda: CACHE.plan(str(source), str(destination), str(executable)))
        elif case == "changed-copy":
            CACHE.apply(record, str(journal))
            (destination / "new-user-data").write_text("preserve")
            refused(lambda: CACHE.rollback(str(journal)))
            assert (destination / "new-user-data").read_text() == "preserve"
            assert CACHE.inventory(source) == original
        elif case == "config-change":
            with patch.object(CACHE, "npm_state", return_value={"version": "11.7.0", "effective_cache": str(source)}):
                refused(lambda: CACHE.apply(record, str(journal)))
            assert not destination.exists()
        elif case == "interrupted":
            before = CACHE.inventory
            def interrupted(value):
                if Path(value) == destination:
                    raise KeyboardInterrupt()
                return before(value)
            with patch.object(CACHE, "inventory", side_effect=interrupted):
                try:
                    CACHE.apply(record, str(journal))
                except KeyboardInterrupt:
                    pass
                else:
                    raise AssertionError("Expected simulated interruption")
            assert json.loads(journal.read_text())["state"] == "incomplete-copy-preserved"
            assert CACHE.inventory(source) == original
            refused(lambda: CACHE.apply(record, str(journal)))
        elif case == "plan-tampering":
            record["plan"]["source"] = str(root)
            refused(lambda: CACHE.apply(record, str(journal)))
            assert not destination.exists()
        elif case == "journal-conflict":
            journal.write_text("existing user record")
            refused(lambda: CACHE.apply(record, str(journal)))
            assert journal.read_text() == "existing user record" and not destination.exists()
        else:
            raise ValueError("Unknown fixture")


if __name__ == "__main__":
    main(sys.argv[1])
