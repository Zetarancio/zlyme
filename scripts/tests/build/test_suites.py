#!/usr/bin/env python3
"""The test tree and its runner: every suite has an owner, and every result counts."""
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

TESTS = Path(__file__).resolve().parents[1]
ROOT = TESTS.parents[1]


def fail(text):
    sys.exit("suites: " + text)


def check_tree():
    files = [path for path in TESTS.rglob("*") if path.is_file() and "__pycache__" not in path.parts]
    for path in files:
        name = path.relative_to(TESTS)
        if len(name.parts) == 1 and name.name != "run.py":
            fail("%s belongs in the directory of a subsystem" % name)
        if re.search(r"phase[-_]?\d", str(name), re.I):
            fail("%s is named after a phase; name the contract" % name)
        if len(name.parts) == 2 and name.name.startswith("test_") and name.suffix not in (".sh", ".py"):
            fail("%s looks like a suite, and the runner does not start it" % name)
    # A helper that nothing names is dead. Fixture data is named by its directory.
    text = {path: path.read_text(encoding="utf-8", errors="replace") for path in files}
    for path in files:
        name = path.relative_to(TESTS)
        if path.name.startswith("test_") or path.name == "run.py":
            continue
        wanted = path.name if len(name.parts) == 2 else name.parts[1]
        module = "import " + path.stem
        if not any(wanted in body or module in body for other, body in text.items() if other != path):
            fail("nothing uses %s" % name)
    for path in files:
        if re.search(r"^(?:# )?CI: no\.\s*$", text[path], re.M):
            fail("%s leaves Validation without a reason" % path.relative_to(TESTS))


def check_workflow():
    workflow = (ROOT / ".github/workflows/validation.yml").read_text(encoding="utf-8")
    if "scripts/tests/run.py --ci" not in workflow:
        fail("Validation does not run the suites through run.py --ci")
    for name in re.findall(r"scripts/tests/[\w./-]+", workflow):
        if not (ROOT / name).exists():
            fail("Validation names %s, which does not exist" % name)


def check_runner():
    with tempfile.TemporaryDirectory() as scratch:
        tree = Path(scratch) / "scripts/tests"
        (tree / "sample").mkdir(parents=True)
        shutil.copy(TESTS / "run.py", tree)

        def suite(name, body):
            (tree / "sample" / name).write_text("#!/bin/sh\n" + body, encoding="utf-8")

        def run(*arguments):
            done = subprocess.run([sys.executable, str(tree / "run.py"), *arguments],
                                  capture_output=True, text=True, check=False)
            return done.returncode, done.stdout + done.stderr

        suite("test_good.sh", "exit 0\n")
        suite("test_absent.sh", "echo 'absent: not run: a tool' >&2\nexit 77\n")
        suite("test_local.sh", "# CI: no. It needs the lab.\nexit 0\n")
        code, output = run()
        if code or "2 passed, 0 failed, 1 not run" not in output or "NOT RUN sample/test_absent.sh" not in output:
            fail("a missing prerequisite was not reported: " + output)
        code, output = run("--ci")
        if not code or "FAILED  sample/test_absent.sh" not in output or "test_local" in output:
            fail("Validation accepted a suite that did not run: " + output)
        code, output = run("--require-all")
        if code != 1 or "required suites not run: sample/test_absent.sh" not in output or "ok      sample/test_local.sh" not in output:
            fail("the complete gate accepted a missing prerequisite: " + output)
        code, output = run("--require-all", "sample/test_good.sh")
        if code or "1 passed, 0 failed, 0 not run" not in output:
            fail("the complete gate rejected a passing suite: " + output)
        suite("test_bad.sh", "echo reason\nexit 1\n")
        code, output = run("sample/test_good.sh", "sample/test_bad.sh")
        if code != 1 or "reason" not in output or "failed: sample/test_bad.sh" not in output:
            fail("a failing suite was not reported: " + output)
        code, output = run("sample/test_none.sh")
        if not code or "no suite matches" not in output:
            fail("an unknown suite was accepted: " + output)
        code, output = run("--list")
        if "sample/test_local.sh  (local: It needs the lab.)" not in output:
            fail("--list does not give the reason: " + output)
        code, output = run("--ci", "sample/test_local.sh")
        if code != 1 or "no suites selected for execution" not in output:
            fail("Validation accepted an empty selection: " + output)
        for path in (tree / "sample").glob("test_*.sh"):
            path.unlink()
        code, output = run("--require-all")
        if code != 1 or "no suites selected for execution" not in output:
            fail("the complete gate accepted an empty tree: " + output)


check_tree()
check_workflow()
check_runner()
print("suites ok")
