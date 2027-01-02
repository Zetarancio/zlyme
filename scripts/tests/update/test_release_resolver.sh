#!/bin/sh
# What the release resolver reads from GitHub and tells the shell.
set -eu
# shellcheck source=scripts/tests/lib/test.sh
. "$(dirname "$0")/../lib/test.sh"
# Updater classification allows reinstall. Notes status is three-way.
# The body file is the full text, not a ten-line cut.
python3 - << PY
import importlib.util, os, io, contextlib
p = "$ROOT/package/system/zlyme-session/github-release.py"
spec = importlib.util.spec_from_file_location("gh", p)
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)
# The tool reports an error and exits 0. Here that would skip the rest.
def die(msg, *rest):
    raise AssertionError(msg)
m.die = die
assert m.notes_status({"body": "hello"}) == "present"
assert m.notes_status({"body": ""}) == "empty"
assert m.notes_status({"body": None}) == "empty"
assert m.notes_status({"body": "", "body_status": "unavailable"}) == "unavailable"
# The page of a release is read once, however long an attribute in it is.
import tempfile, time
with tempfile.TemporaryDirectory() as stage:
    m.ATOM_TMP, m.HTML_TMP = stage + "/atom", stage + "/html"
    page = '<a href="/o/r/releases/download/zlyme45/release-manifest.json"><a href="/other"><a href="' + \\
        "!/releases/download/" * 30000
    def http_get(url, dest, token=""):
        with open(dest, "w") as out:
            out.write('<link href="https://github.com/o/r/releases/tag/zlyme45"/>' if url.endswith(".atom") else page)
        return "200", ""
    m.http_get = http_get
    m.is_legacy_full_tar = lambda name: False
    begin = time.monotonic()
    found = m.scrape_html("o/r")
    assert time.monotonic() - begin < 5
    assert "release-manifest.json" in [a["name"] for a in found["assets"]]
root = "a" * 64
assert m.install_match("zlyme44.2 (2026-10-06)", "zlyme44.2", root, "zlyme44.2 (2026-10-05)", root) == "exact-root"
assert m.install_match("zlyme44.2 (2026-10-06)", "zlyme44.2", "", "zlyme44.2 (2026-10-05)", "b" * 64) == "same-version"
assert m.install_match("zlyme44.2", "zlyme44.2", "", "zlyme44.1", "") == "different"
for value in ("exact-root", "same-version", "different"):
    assert value != "reject"
m.INSTALLED_VERSION_OVERRIDE = "zlyme44.2 (2026-10-01)"
m.INSTALLED_ROOT_OVERRIDE = "c" * 64
m.STAGEDIR = "$work"
m.BODY_FILE = "$work/body.txt"
body = "\n".join("line %d" % i for i in range(30)) + "\n\npara\n"
rel = {"name": "zlyme44.2 (2026-10-06)", "tag_name": "zlyme44.2", "body": body, "prerelease": False}
buf = io.StringIO()
with contextlib.redirect_stdout(buf):
    m.emit_rel(rel, False,
        {"name": "zlyme-my355-x.tar", "browser_download_url": "u", "id": 1, "size": 1},
        {"name": "zlyme-my355-x.tar.sha256", "browser_download_url": "s", "id": 2},
        {"TARGET_ROOT_SHA256": "d" * 64})
text = open(m.BODY_FILE, encoding="utf-8").read()
assert text == body, "body was truncated"
out = buf.getvalue()
assert "BODY_STATUS=present" in out
assert "MATCH=same-version" in out
assert text.count("\n") >= 31
PY

echo "$suite ok"
