#!/usr/bin/env python3
"""Compare a target installation list with one squashfs path list.

Buildroot 2026.08 writes each package's target list from the metadata
diff between the start of .stamp_configured and .stamp_installed.
pkg_size_before and pkg_size_after record mtime, inode, mode, type,
and size. comm keeps lines that changed, and the published line
replaces that prefix with the package name. The result is:

    package,./relative/path

The first comma separates the name from the path. A path may contain
more commas. The published line does not keep the type, size, inode,
mtime, or link text. Directories and device nodes are not listed.
Symlink paths are listed because find selects -type l, without the
link target.

Zlyme's defconfigs do not set BR2_PER_PACKAGE_DIRECTORIES, so the
pinned Makefile disables top-level parallel package builds. The diff
is still the whole configure-through-install window, not a trace of
one install command. An earlier package's list is not rewritten when
a later package changes the same path. target-finalize concatenates
output/build/*/.files-list.txt after it has already deleted, stripped,
and rewritten files, and after the overlay copy. It does not rescan
the tree. post-build.sh runs after that concatenation. Rootfs
generation then copies the tree, adds device nodes, and empties /run
and /tmp. None of those steps update the list.

files-list-host.txt, files-list-staging.txt, and the per-package
.files-list-images.txt are other directories. This tool accepts only
an explicit target list and a squashfs path list. It does not open an
image, assign an owner, hash installed bytes, or decide which package
wrote the bytes that remain.
"""

import argparse
import hashlib
import json
import sys
from pathlib import Path


SCHEMA = "zlyme-rootfs-path-reconciliation/1"
ROOTFS_SCHEMA = "zlyme-rootfs-path-list/1"
CONFIGURED_SCHEMA = "zlyme-configured-package-inventory/1"
ARMHF_RUNTIME = "zlyme-armhf-runtime"
CONFIGURATIONS = ("armhf", "minimal", "product")
PACKAGE_NAME = set(
    "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_.+-"
)
LIMITATIONS = (
    "The artifact scope is one squashfs root filesystem, not an OTA archive or an SD-card image.",
    "A path listed in both inputs is not final-byte provenance. The installation list has no content hash.",
    "Strip, path fixups, overlay copies, post-build edits, and rootfs generation can change or remove bytes after the list is written.",
    "one-listed-name and several-listed-names count distinct installation-list names. They do not assign ownership.",
    "Two package names for one path are both kept. The list order is not install order and is not an owner.",
    "A zlyme-armhf-runtime path does not identify the upstream package that built a file inside that tree.",
    "Host, staging, and image-directory lists are different trees and are not accepted as this rootfs.",
    "A configured host-build role does not decide whether a target-list path is present, absent, or reachable.",
    "Supplied build identifiers are compared as strings. Equal strings are not evidence of one build.",
    "release_specific_claim and build_observed stay false. This tool does not observe a build.",
    "A configured-inventory Buildroot revision is not the artifact build identifier and is not compared with it.",
    "Records are split on newline only. A carriage return or other control byte inside a record is rejected.",
    "A rootfs field is separated by a tab, so a tab inside a path or link target cannot be represented and the record is rejected.",
    "No installed-file hash is generated, and a source-archive hash is not reused as one.",
    "Runtime reachability is not established.",
)


class ReconcileError(ValueError):
    """The inputs cannot be compared."""


def _sha256(data):
    return hashlib.sha256(data).hexdigest()


def _package_name(text):
    if not text or not text[0].isalnum():
        return False
    return all(character in PACKAGE_NAME for character in text)


def _records(data):
    """Split on newline only. A carriage return stays inside the record."""
    records = data.split(b"\n")
    if records and records[-1] == b"":
        del records[-1]
    return records


def _embedded_break(raw):
    return b"\r" in raw or any(byte < 32 and byte not in (9,) for byte in raw)


def _components(text, require_dot_slash):
    """Return the relative components, or a rejection reason."""
    if not text or "\x00" in text:
        return "path-empty"
    if text.startswith("/"):
        return "path-absolute"
    if require_dot_slash:
        if not text.startswith("./"):
            return "path-prefix"
        text = text[2:]
    elif text.startswith("./"):
        text = text[2:]
    if text.endswith("/"):
        return "path-trailing-separator"
    if not text:
        return "path-empty"
    parts = text.split("/")
    if any(part in ("", ".", "..") for part in parts):
        return "path-component"
    return parts


def _line_text(raw):
    if len(raw) > 180:
        return None
    try:
        return raw.decode("utf-8")
    except UnicodeError:
        return None


def _reject(source, line, reason, raw):
    row = {"line": line, "reason": reason, "source": source}
    text = _line_text(raw)
    if text is not None:
        row["text"] = text
    return row


def parse_file_list(data):
    """Parse a target packages-file-list.txt. Malformed lines are returned."""
    accepted = {}
    rejected = []
    for number, raw in enumerate(_records(data), 1):
        if not raw:
            rejected.append(_reject("file-list", number, "empty-line", raw))
            continue
        if _embedded_break(raw):
            rejected.append(_reject("file-list", number, "line-break", raw))
            continue
        try:
            text = raw.decode("utf-8")
        except UnicodeError:
            rejected.append(_reject("file-list", number, "utf-8", raw))
            continue
        if "," not in text:
            rejected.append(_reject("file-list", number, "missing-comma", raw))
            continue
        name, path = text.split(",", 1)
        if not _package_name(name):
            rejected.append(_reject("file-list", number, "package-name", raw))
            continue
        components = _components(path, True)
        if isinstance(components, str):
            rejected.append(_reject("file-list", number, components, raw))
            continue
        key = "/".join(components)
        accepted.setdefault(key, []).append(name)
    return accepted, rejected


def parse_rootfs_list(data):
    """Parse a zlyme-rootfs-path-list/1 document."""
    lines = _records(data)
    if not lines:
        raise ReconcileError("rootfs path list is empty")
    try:
        header = lines[0].decode("utf-8")
    except UnicodeError as exc:
        raise ReconcileError("rootfs path list header is not UTF-8") from exc
    if header != "schema=%s" % ROOTFS_SCHEMA:
        raise ReconcileError("rootfs path list schema is not %s" % ROOTFS_SCHEMA)
    accepted = {}
    rejected = []
    for number, raw in enumerate(lines[1:], 2):
        if not raw:
            rejected.append(_reject("rootfs-list", number, "empty-line", raw))
            continue
        if _embedded_break(raw):
            rejected.append(_reject("rootfs-list", number, "line-break", raw))
            continue
        try:
            text = raw.decode("utf-8")
        except UnicodeError:
            rejected.append(_reject("rootfs-list", number, "utf-8", raw))
            continue
        fields = text.split("\t")
        kind = fields[0]
        if kind not in ("f", "l") or (kind == "f" and len(fields) != 2) or (
            kind == "l" and len(fields) != 3
        ):
            rejected.append(_reject("rootfs-list", number, "rootfs-record", raw))
            continue
        components = _components(fields[1], False)
        if isinstance(components, str):
            rejected.append(_reject("rootfs-list", number, components, raw))
            continue
        link_target = None
        if kind == "l":
            link_target = fields[2]
            if not link_target or "\x00" in link_target or len(link_target) > 4096:
                rejected.append(_reject("rootfs-list", number, "link-target", raw))
                continue
        key = "/".join(components)
        accepted.setdefault(key, []).append({"kind": kind, "link_target": link_target})
    return accepted, rejected


def _relation(left, right):
    if not left or not right:
        return "unverified"
    if left == right:
        return "matched"
    return "mismatched"


def _configured_link(configured, artifact_relation, file_list_build, rootfs_build, configured_build):
    """Decide whether inventory text may annotate a name.

    Equal supplied strings are not a build observation. A conflict between
    those strings, or between them and the inventory identifier, withholds
    license and role text. Absent identifiers leave a name-only annotation.
    """
    if configured is None:
        return "not-provided", "not-provided"
    if artifact_relation == "mismatched":
        return "mismatched", "withheld"
    present = [item for item in (file_list_build, rootfs_build) if item]
    if configured_build and present and any(item != configured_build for item in present):
        return "mismatched", "withheld"
    return "unverified", "name-only"


def _read_regular(path, label):
    if path.is_symlink() or not path.is_file():
        raise ReconcileError("%s must be a regular file" % label)
    try:
        return path.read_bytes()
    except OSError as exc:
        raise ReconcileError("%s could not be read" % label) from exc


def _same_inode(left, right):
    try:
        if left.expanduser().resolve() == right.expanduser().resolve():
            return True
    except OSError:
        return False
    if not left.exists() or not right.exists():
        return False
    try:
        left_stat = left.stat()
        right_stat = right.stat()
    except OSError:
        return False
    return (left_stat.st_dev, left_stat.st_ino) == (right_stat.st_dev, right_stat.st_ino)


def _configured_index(document, configuration):
    if not isinstance(document, dict):
        raise ReconcileError("configured inventory is not a JSON object")
    if document.get("schema") != CONFIGURED_SCHEMA:
        raise ReconcileError("configured inventory schema is not %s" % CONFIGURED_SCHEMA)
    packages = document.get("packages")
    if not isinstance(packages, list):
        raise ReconcileError("configured inventory has no package list")
    index = {}
    for record in packages:
        if not isinstance(record, dict):
            raise ReconcileError("configured inventory has a package that is not an object")
        name = record.get("buildroot_name")
        if record.get("configuration") != configuration:
            continue
        if not isinstance(name, str) or not _package_name(name):
            raise ReconcileError("configured inventory has a package name this comparison cannot use")
        index.setdefault(name, []).append(record)
    revision = None
    buildroot = document.get("buildroot")
    if isinstance(buildroot, dict) and isinstance(buildroot.get("revision"), str):
        revision = buildroot["revision"]
    return index, revision


def _license_copy(record):
    licenses = record.get("licenses")
    if not isinstance(licenses, dict):
        return {"applies_to_shipped_bytes": False, "source": "configured-inventory-name", "status": "absent", "value": None}
    value = licenses.get("value")
    if value is not None and not isinstance(value, str):
        value = None
    status = licenses.get("status")
    if not isinstance(status, str):
        status = "absent"
    return {
        "applies_to_shipped_bytes": False,
        "source": "configured-inventory-name",
        "status": status,
        "value": value,
    }


def _package_rows(names, index, metadata):
    rows = []
    counts = {}
    for name in names:
        counts[name] = counts.get(name, 0) + 1
    for name in sorted(counts):
        row = {"installation_records": counts[name], "name": name}
        if name == ARMHF_RUNTIME:
            row["upstream_package"] = "not-established"
        if index is None:
            row["configured_name_status"] = "not-provided"
            row["shipped_runtime_component"] = "not-established"
        else:
            found = index.get(name) or []
            if not found:
                row["configured_name_status"] = "unmatched"
                row["shipped_runtime_component"] = "not-established"
            elif len(found) > 1:
                row["configured_name_status"] = "ambiguous"
                row["shipped_runtime_component"] = "not-established"
            elif metadata == "withheld":
                row["configured_name_status"] = "matched"
                row["shipped_runtime_component"] = "not-established"
            else:
                row["configured_metadata_authority"] = "name-only-unverified"
                row["configured_name_status"] = "matched"
                role = found[0].get("runtime_role")
                if not isinstance(role, str):
                    role = None
                row["configured_runtime_role"] = role
                row["shipped_runtime_component"] = "not-established"
                if role == "host-build":
                    row["target_list_role_conflict"] = "configured-host-build-role"
                row["configured_license"] = _license_copy(found[0])
        rows.append(row)
    return rows


def _rootfs_view(entries):
    kinds = {entry["kind"] for entry in entries}
    if len(kinds) != 1:
        return {
            "kind": "conflict",
            "link_target": None,
            "link_targets_agree": False,
            "records": len(entries),
        }
    kind = next(iter(kinds))
    link_target = None
    agree = True
    if kind == "l":
        targets = {entry["link_target"] for entry in entries}
        agree = len(targets) == 1
        if agree:
            link_target = next(iter(targets))
    return {
        "kind": kind,
        "link_target": link_target,
        "link_targets_agree": agree,
        "records": len(entries),
    }


def reconcile(
    file_list,
    rootfs_list,
    namespace,
    file_list_build,
    rootfs_build,
    configured,
    configuration,
    configured_build,
    input_digests,
):
    if namespace != "target":
        raise ReconcileError(
            "only a target installation list can be compared with a squashfs; "
            "host, staging, and image-directory lists are different trees"
        )
    if configured is not None and configuration not in CONFIGURATIONS:
        raise ReconcileError("configured inventory requires configuration product, minimal, or armhf")
    installed, file_rejected = parse_file_list(file_list)
    present, rootfs_rejected = parse_rootfs_list(rootfs_list)
    index = None
    buildroot_revision = None
    if configured is not None:
        index, buildroot_revision = _configured_index(configured, configuration)
    artifact_relation = _relation(file_list_build, rootfs_build)
    configured_relation, metadata = _configured_link(
        configured, artifact_relation, file_list_build, rootfs_build, configured_build
    )
    rejected = sorted(file_rejected + rootfs_rejected, key=lambda item: (item["source"], item["line"]))
    paths = []
    for key in sorted(set(installed) | set(present)):
        names = installed.get(key) or []
        rootfs_entries = present.get(key)
        if names and rootfs_entries:
            outcome = "present-in-both"
        elif names:
            outcome = "install-only"
        else:
            outcome = "rootfs-only"
        distinct = sorted(set(names))
        if not names:
            attribution = "not-established"
        elif len(distinct) == 1:
            attribution = "one-listed-name"
        else:
            attribution = "several-listed-names"
        evidence = []
        if names:
            evidence.append("target-package-installation-list")
        if rootfs_entries:
            evidence.append("rootfs-path-list")
        view = (
            _rootfs_view(rootfs_entries)
            if rootfs_entries
            else {"kind": None, "link_target": None, "records": 0}
        )
        row = {
            "attribution": attribution,
            "byte_provenance": "not-established",
            "evidence": evidence,
            "link_followed": False,
            "outcome": outcome,
            "packages": _package_rows(names, index, metadata),
            "path": key,
            "rootfs_kind": view["kind"],
            "rootfs_records": view["records"],
            "runtime_reachability": "not-established",
        }
        if view["kind"] == "l":
            row["link_targets_agree"] = view["link_targets_agree"]
            if view["link_target"] is not None:
                row["link_target"] = view["link_target"]
        paths.append(row)
    unmatched = sorted(
        {
            package["name"]
            for row in paths
            for package in row["packages"]
            if package.get("configured_name_status") == "unmatched"
        }
    )
    return {
        "artifact_scope": "squashfs-rootfs",
        "attribution_contract": (
            "one-listed-name and several-listed-names count distinct "
            "installation-list package names. They do not assign ownership."
        ),
        "build_observed": False,
        "buildroot_revision_from_configured_inventory": buildroot_revision,
        "byte_provenance": "not-established",
        "configuration": configuration if configured is not None else None,
        "configured_relation": configured_relation,
        "counts": {
            "install_only": sum(1 for row in paths if row["outcome"] == "install-only"),
            "one_listed_name": sum(1 for row in paths if row["attribution"] == "one-listed-name"),
            "present_in_both": sum(1 for row in paths if row["outcome"] == "present-in-both"),
            "rejected": len(rejected),
            "rootfs_only": sum(1 for row in paths if row["outcome"] == "rootfs-only"),
            "several_listed_names": sum(
                1 for row in paths if row["attribution"] == "several-listed-names"
            ),
            "unmatched_package_names": len(unmatched),
        },
        "inputs": input_digests,
        "limitations": list(LIMITATIONS),
        "namespace": "target",
        "paths": paths,
        "rejected": rejected,
        "release_specific_claim": False,
        "runtime_reachability": "not-established",
        "schema": SCHEMA,
        "supplied_build_relation": artifact_relation,
        "supplied_identifiers_are_build_evidence": False,
        "unmatched_package_names": unmatched,
    }


def render(document):
    return json.dumps(document, indent=2, sort_keys=True) + "\n"


def main(argv):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--namespace", required=True)
    parser.add_argument("--file-list", required=True, type=Path)
    parser.add_argument("--rootfs-list", required=True, type=Path)
    parser.add_argument("--output", required=True, type=Path)
    parser.add_argument("--file-list-build", default="")
    parser.add_argument("--rootfs-build", default="")
    parser.add_argument("--configured", type=Path)
    parser.add_argument("--configuration", default="")
    parser.add_argument("--configured-build", default="")
    args = parser.parse_args(argv)
    try:
        inputs = [args.file_list, args.rootfs_list]
        if args.configured is not None:
            inputs.append(args.configured)
        if args.output.is_symlink() or args.output.is_dir():
            raise ReconcileError("output must be a new file or a regular file")
        for source in inputs:
            if _same_inode(source, args.output):
                raise ReconcileError("output path is an input file")
        file_list = _read_regular(args.file_list, "file list")
        rootfs_list = _read_regular(args.rootfs_list, "rootfs path list")
        configured = None
        configured_digest = None
        if args.configured is not None:
            raw = _read_regular(args.configured, "configured inventory")
            configured_digest = _sha256(raw)
            try:
                configured = json.loads(raw.decode("utf-8"))
            except (UnicodeError, json.JSONDecodeError) as exc:
                raise ReconcileError("configured inventory is not UTF-8 JSON") from exc
        if args.output.is_symlink() or args.output.is_dir():
            raise ReconcileError("output must be a new file or a regular file")
        for source in inputs:
            if _same_inode(source, args.output):
                raise ReconcileError("output path is an input file")
        document = reconcile(
            file_list,
            rootfs_list,
            args.namespace,
            args.file_list_build,
            args.rootfs_build,
            configured,
            args.configuration or None,
            args.configured_build,
            {
                "configured_inventory_sha256": configured_digest,
                "file_list_build": args.file_list_build or None,
                "file_list_sha256": _sha256(file_list),
                "rootfs_build": args.rootfs_build or None,
                "rootfs_list_sha256": _sha256(rootfs_list),
            },
        )
        args.output.write_text(render(document), encoding="utf-8")
    except ReconcileError as exc:
        print("reconcile-rootfs-paths: %s" % exc, file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
