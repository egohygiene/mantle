# Copyright 2026 Ego Hygiene
# SPDX-License-Identifier: MIT
"""Capture synthetic cb output without a terminal emulator handling escapes."""

import errno
import os
import pty
import select
import subprocess
import sys
import time
import tty
from pathlib import Path


def main():
    prefix = Path(sys.argv[1])
    master, slave = pty.openpty()
    process = None
    try:
        tty.setraw(slave)
        with (
            prefix.with_suffix(".input").open("rb") as source,
            prefix.with_suffix(".stdout").open("wb") as output,
            prefix.with_suffix(".stderr").open("wb") as errors,
        ):
            process = subprocess.Popen(
                sys.argv[2:], stdin=source, stdout=slave, stderr=errors
            )
            os.close(slave)
            slave = None
            deadline = time.monotonic() + 10
            while True:
                if time.monotonic() > deadline:
                    raise TimeoutError("isolated clipboard fixture timed out")
                ready, _, _ = select.select([master], [], [], 0.1)
                if not ready:
                    if process.poll() is not None:
                        break
                    continue
                try:
                    chunk = os.read(master, 65536)
                except OSError as error:
                    if error.errno == errno.EIO:
                        break
                    raise
                if not chunk:
                    break
                output.write(chunk)
            status = process.wait(timeout=2)
            return status if status >= 0 else 128 - status
    finally:
        if process is not None and process.poll() is None:
            process.kill()
            process.wait()
        os.close(master)
        if slave is not None:
            os.close(slave)


if __name__ == "__main__":
    sys.exit(main())
