#!/usr/bin/env python3
"""Relative links and repo paths in the canonical maintainer docs."""
import os
import re
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
DOCS = (
    "AGENTS.md",
    "README.md",
    "docs/MAINTENANCE.md",
    "docs/ARCHITECTURE.md",
    "docs/architecture/audio.md",
    "docs/DEVICE_PORTING.md",
    "docs/DEVELOPMENT.md",
    "docs/OPERATIONS.md",
    "docs/UPSTREAMS.md",
    "docs/ROADMAP.md",
    "docs/LOGBOOK.md",
    "docs/ENGINEERING_PRINCIPLES.md",
    "docs/AUDITING.md",
    "docs/USER_GUIDE.md",
    "docs/WRITING.md",
    "docs/README.md",
    "CONTRIBUTING.md",
    "CHANGELOG.md",
    "docs/decisions/0006-root-image-lifecycle.md",
    "docs/decisions/0007-pipewire-audio.md",
    "docs/decisions/0008-gpu-and-panvk.md",
    "docs/decisions/0009-portmaster-isolation.md",
    "docs/decisions/0010-multi-library-ownership.md",
    "docs/decisions/0011-context-sensitive-button-layouts.md",
    "docs/decisions/0012-diagnostic-logging.md",
    "docs/research/README.md",
    "docs/research/phase-17-plan.md",
    "docs/research/phase-17c-agent-instruction-map.md",
    "docs/research/phase-17c-agent-clause-ledger.md",
    "docs/research/phase-17-upstream-monitor.md",
    "docs/research/phase-17g5-kernel-upgrade-preflight.md",
    "docs/research/phase-19-plan.md",
    "docs/research/phase-21-plan.md",
    "docs/research/phase-21-capability-record.md",
)

# Archived notes keep historical backtick paths. Their Markdown links
# and anchors are still checked. Backtick paths are not.
def archive_docs():
    found = []
    root = os.path.join(ROOT, "docs", "archive")
    for dirpath, _dirnames, filenames in os.walk(root):
        for name in filenames:
            if name.endswith(".md"):
                full = os.path.join(dirpath, name)
                found.append(os.path.relpath(full, ROOT).replace(os.sep, "/"))
    return tuple(sorted(found))


ARCHIVE = archive_docs()


def phase_docs():
    found = []
    root = os.path.join(ROOT, "docs", "phases")
    for dirpath, _dirnames, filenames in os.walk(root):
        for name in filenames:
            if name.endswith(".md"):
                full = os.path.join(dirpath, name)
                found.append(os.path.relpath(full, ROOT).replace(os.sep, "/"))
    return tuple(sorted(found))


PHASES = phase_docs()
# Logbook and roadmap name old paths, file:line citations, and the
# hardware wiki. The Phase 19 plan names retired branch tips, files that
# are not on main, and proposed files that do not exist yet. Link targets
# in this repository are still checked. Backtick paths are checked only
# in the current-contract documents.
PATH_DOCS = set(DOCS) - {
    "docs/ROADMAP.md",
    "docs/LOGBOOK.md",
    "docs/research/phase-17-upstream-monitor.md",
    "docs/research/phase-17g5-kernel-upgrade-preflight.md",
    "docs/research/phase-19-plan.md",
    # Active working records mix dated source observations and planned paths.
    # Their Markdown links and anchors are checked, not historical backticks.
    "docs/research/phase-21-plan.md",
    "docs/research/phase-21-capability-record.md",
}
LINK = re.compile(r"\]\(([^()\s]+)\)")
TICK = re.compile(r"`([^`\n]+)`")
REPO_PREFIXES = (
    "docs/",
    "board/",
    "package/",
    "scripts/",
    ".github/",
    ".cursor/",
    ".opencode/",
    "configs/",
)

# One sentence in the Phase 17 plan records which filename this checker
# omitted when that plan was written. Only that exact line may name the
# retired file. A later occurrence, including one in the same file, is
# still a missing path.
HISTORICAL_OMITTED_DOC = "docs/research/phase-17-plan.md"
HISTORICAL_OMITTED_PATH = "docs/research/phase-18-plan.md"
HISTORICAL_OMITTED_LINE = (
    "`scripts/tests/test_doc_links.py` checks an explicit list. That list "
    "includes `docs/ROADMAP.md`, `docs/README.md`, and "
    "`docs/research/README.md`. When this plan was written, it did not "
    "include `docs/research/phase-17-plan.md` or "
    "`docs/research/phase-18-plan.md`. 17B1 added those two files, the "
    "17A inventory, and the 17B decision record. Most other research "
    "files are still outside the list. Inside the listed files it checks "
    "Markdown links and heading anchors. Backtick paths are checked only "
    "outside the roadmap, the logbook, and the Phase 10 audit. A new "
    "subdocument is invisible to this test until the list names it."
)
# Closed Phase 17 records name files that a session read. NextUI left the
# tree in Phase 21 Gate 2, and Gate 3 moved the tests. A current document may
# not name that package or a test that is not there.
CLOSED_PLANS = ("docs/research/phase-17-plan.md",)
CLOSED_PATHS = ("package/system/nextui/", "scripts/tests/")


def exists(path):
    return os.path.exists(os.path.join(ROOT, path))


def anchors(path):
    """GitHub heading slugs for a Markdown file, outside code fences."""
    found = set()
    fenced = False
    for line in open(os.path.join(ROOT, path), encoding="utf-8"):
        if line.startswith("```"):
            fenced = not fenced
            continue
        title = line.lstrip("#")
        if not fenced and 0 < len(line) - len(title) < 7 and title.startswith(" "):
            slug = re.sub(r"[^\w\- ]", "", title.strip().rstrip("# ").lower())
            found.add(slug.replace(" ", "-"))
    return found


def main():
    bad = []
    for rel in DOCS + ARCHIVE + PHASES:
        full = os.path.join(ROOT, rel)
        text = open(full, encoding="utf-8").read()
        base = os.path.dirname(rel)
        for target in LINK.findall(text):
            if target.startswith(("http://", "https://", "mailto:")):
                continue
            path, _, fragment = target.partition("#")
            resolved = os.path.normpath(os.path.join(base, path)) if path else rel
            if not exists(resolved):
                bad.append("%s -> %s" % (rel, target))
                continue
            if fragment and resolved.endswith(".md") and fragment not in anchors(resolved):
                bad.append("%s -> %s (no such heading)" % (rel, target))
        if rel not in PATH_DOCS:
            continue
        for lineno, line in enumerate(text.splitlines(), 1):
            if re.search(r"\bdo not\b", line, re.IGNORECASE):
                continue
            for raw in TICK.findall(line):
                token = raw.strip()
                if not token.startswith(REPO_PREFIXES) and token not in (
                    "AGENTS.md",
                    "README.md",
                    "ZLYME_VERSION",
                ):
                    continue
                if any(ch in token for ch in "*$?<>|"):
                    continue
                path = token.split()[0].rstrip(".,:;")
                if (
                    rel == HISTORICAL_OMITTED_DOC
                    and line == HISTORICAL_OMITTED_LINE
                    and path == HISTORICAL_OMITTED_PATH
                ):
                    continue
                if rel in CLOSED_PLANS and path.startswith(CLOSED_PATHS):
                    continue
                if not exists(path):
                    bad.append("%s:%s `%s`" % (rel, lineno, token))
    if bad:
        print("\n".join(bad), file=sys.stderr)
        return 1
    print("doc links ok")
    return 0


if __name__ == "__main__":
    sys.exit(main())
