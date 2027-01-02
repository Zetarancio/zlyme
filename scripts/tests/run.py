#!/usr/bin/env python3
"""Runs the host regression suites.

  run.py                 every suite this host can run
  run.py storage config  the suites of these directories
  run.py PATH...         single suites
  run.py --ci [...]      what Validation runs; a missing prerequisite fails
  run.py --require-all   all selected suites must pass, including local-only ones
  run.py --list [...]    the suites, and why one is not in Validation
  run.py --image FILE    the packed-image check on OUTPUT/images/rootfs.squashfs

A suite is test_*.sh or test_*.py in a directory named after the subsystem that
owns the contract. It exits 0 when it passed and 77 when this host lacks
something it needs. That is reported as not run and is not a pass. It gets its
own TMPDIR and has to leave it empty. A line
"# CI: no. REASON" near the top keeps a suite out of Validation.
"""
import argparse
import concurrent.futures
import os
import re
import signal
import subprocess
import sys
import tempfile
import time
from pathlib import Path

TESTS = Path(__file__).resolve().parent
ROOT = TESTS.parents[1]
NOT_RUN = 77
TIMEOUT = 1200


def suites(names):
    found = sorted(path for path in TESTS.glob("*/test_*") if path.suffix in (".sh", ".py"))
    if not names:
        return found
    chosen = []
    for name in names:
        wanted = name.removeprefix("./").removeprefix("scripts/tests/").strip("/")
        match = [suite for suite in found
                 if wanted in (suite.parent.name, "%s/%s" % (suite.parent.name, suite.name))]
        if not match:
            sys.exit("run.py: no suite matches " + name)
        chosen += [suite for suite in match if suite not in chosen]
    return chosen


def local_reason(suite):
    """Why Validation leaves this suite out. None when it runs there."""
    head = "".join(suite.read_text(encoding="utf-8").splitlines(True)[:12])
    found = re.search(r"^(?:# )?CI: no\. (.+)$", head, re.M)
    return found.group(1) if found else None


def run(suite):
    """Runs one suite with its own TMPDIR. What it leaves there is a failure."""
    with tempfile.TemporaryDirectory(prefix="zlyme-suite.", ignore_cleanup_errors=True) as scratch:
        code, seconds, output = start(suite, scratch)
        left = sorted(os.listdir(scratch))
    if left and code == 0:
        code = 1
        output += "run.py: the suite left scratch files: %s\n" % " ".join(left[:5])
    return suite, code, seconds, output


def start(suite, scratch):
    with suite.open(encoding="utf-8") as text:
        shell = "bash" if "bash" in text.readline() else "sh"
    command = [sys.executable if suite.suffix == ".py" else shell, str(suite)]
    begin = time.monotonic()
    # Its own process group, so a suite that hangs does not leave children.
    with subprocess.Popen(command, cwd=ROOT, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                          stderr=subprocess.STDOUT, start_new_session=True,
                          env=dict(os.environ, PYTHONDONTWRITEBYTECODE="1", TMPDIR=scratch)) as child:
        try:
            output, _ = child.communicate(timeout=TIMEOUT)
            code = child.returncode
        except subprocess.TimeoutExpired:
            os.killpg(child.pid, signal.SIGKILL)
            output, _ = child.communicate()
            output += b"\nrun.py: stopped after %d seconds\n" % TIMEOUT
            code = 1
    return code, time.monotonic() - begin, output.decode("utf-8", "replace")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("names", nargs="*", metavar="DIRECTORY|SUITE")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--ci", action="store_true")
    mode.add_argument("--require-all", action="store_true",
                      help="fail if any selected suite lacks a prerequisite")
    parser.add_argument("--list", action="store_true")
    parser.add_argument("--image", metavar="FILE")
    parser.add_argument("-j", "--jobs", type=int, default=min(6, os.cpu_count() or 1))
    options = parser.parse_args()
    if options.image:
        # Buildroot puts the image in images/, beside the host tools and the
        # target tree that the checker compares one binary with.
        image = Path(options.image).resolve()
        output = image.parent.parent
        environment = dict(os.environ, HOST_DIR=str(output / "host"), TARGET_DIR=str(output / "target"))
        sys.exit(subprocess.run(["bash", str(ROOT / "board/my355/assert-input-rootfs.sh"), str(image)],
                                env=environment, check=False).returncode)
    chosen = suites(options.names)
    if options.list:
        for suite in chosen:
            reason = local_reason(suite)
            print("%s%s" % (suite.relative_to(TESTS), "  (local: %s)" % reason if reason else ""))
        return
    if options.ci:
        chosen = [suite for suite in chosen if local_reason(suite) is None]
    if not chosen:
        sys.exit("run.py: no suites selected for execution")
    failed, absent = [], []
    with concurrent.futures.ThreadPoolExecutor(max(1, options.jobs)) as pool:
        for suite, code, seconds, output in pool.map(run, chosen):
            name = str(suite.relative_to(TESTS))
            if code == NOT_RUN and not options.ci:
                absent.append(name)
                print("NOT RUN %s: %s" % (name, output.strip().rsplit("\n", 1)[-1]), flush=True)
            elif code:
                failed.append(name)
                print("%s\n%sFAILED  %s (exit %d, %.0fs)" % ("-" * 72, output, name, code, seconds), flush=True)
            else:
                print("ok      %s (%.0fs)" % (name, seconds), flush=True)
    print("%d passed, %d failed, %d not run" % (len(chosen) - len(failed) - len(absent), len(failed), len(absent)))
    if failed:
        print("failed: " + " ".join(failed))
    if absent and options.require_all:
        print("required suites not run: " + " ".join(absent))
    if failed or (absent and options.require_all):
        sys.exit(1)


if __name__ == "__main__":
    main()
