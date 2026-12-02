#!/usr/bin/env python3
"""Inventory Zlyme's BR2_EXTERNAL package recipes.

This is a static reading of the external tree. It does not configure
Buildroot, run show-info, download sources, or decide which packages
are installed in an image. A recipe's presence is not a shipment.
"""

import argparse
import json
import re
import sys
from pathlib import Path

SCHEMA = "zlyme-package-inventory/2"
DECONFIGS = (
    ("product", "configs/zlyme_my355_defconfig"),
    ("minimal", "configs/zlyme_my355_minimal_defconfig"),
    ("armhf", "configs/zlyme_my355_armhf_defconfig"),
)
LITERAL_KEYS = (
    "BR2_LINUX_KERNEL_CUSTOM_VERSION_VALUE",
    "BR2_TARGET_UBOOT_CUSTOM_VERSION_VALUE",
    "BR2_PACKAGE_ROCKCHIP_RKBIN_TPL_FILENAME",
    "BR2_PACKAGE_ROCKCHIP_RKBIN_BL31_FILENAME",
)
FLOATING = {"main", "master", "HEAD", "trunk", "next", "develop"}
HASH_LINE = re.compile(
    r"^(md5|sha1|sha224|sha256|sha384|sha512)\s+(\S+)\s+(\S+)\s*$"
)
ASSIGN = re.compile(r"^([A-Z][A-Z0-9_]*)\s*=\s*(.*)$")
EVAL = re.compile(r"\$\(eval \$\((host-)?([a-z0-9]+)-package\)\)")
SYMBOL = re.compile(r"^config (BR2_PACKAGE_[A-Z0-9_]+)\s*$")
SELECTED = re.compile(r"^(BR2_PACKAGE_[A-Z0-9_]+)=y\s*$")
LITERAL = re.compile(r'^([A-Z0-9_]+)="(.*)"\s*$')
def selection_value(root, key):
    """Read one key from the Buildroot selection file.

    The file is the same contract scripts/read-buildroot-selection.sh reads.
    """
    path = Path(root) / "board/my355/buildroot-pins/selection"
    if not path.is_file():
        return None
    for line in path.read_text(encoding="utf-8").splitlines():
        if not line or line.lstrip().startswith("#"):
            continue
        parts = line.split()
        if parts and parts[0] == key:
            return parts[1]
    return None
LIMITATIONS = (
    "External recipes only. Buildroot's own package directory is not enumerated.",
    "show-info is not run. Dependency closure and the installed rootfs are not computed.",
    "A direct defconfig symbol is not evidence that the package is shipped.",
    "Make functions and $(shell) values are left unresolved.",
    "A forty-character hex version is a commit pin, separate from any archive hash.",
    "A literal version does not pin a site that contains /raw/main, /raw/master, or /refs/heads/.",
    "An absent .hash file is recorded as absent. It is not rewritten into a hash.",
    "A hash is a source archive only when its filename equals the recipe source name.",
    "That name is a literal SOURCE, SOURCE after substituting a literal $(<package>_VERSION), Buildroot's default <name>-<version>.tar.gz when SOURCE is unset and the site method is wget or absent, <name>-<version>-git4.tar.gz when SITE_METHOD is git, or <name>-<version>-git4-cargo6.tar.gz when that git package is also a cargo package.",
    "A hash is a license file only when its filename equals a literal *_LICENSE_FILES entry. Extensions are not used as proof.",
    "Any other parsed hash stays unclassified. A non-comment line that is not a hash is reported and does not count as an empty hash file.",
    "Column-0 '=' assignments are read. This tree does not use ':=', '?=', or '+=' for version, site, source, or license, so those operators are not interpreted.",
    "License text is copied from the recipe. An unspecified LicenseRef stays unknown.",
)


def _joined_lines(text):
    joined = []
    pending = None
    for line in text.splitlines():
        if pending is None:
            pending = line
        else:
            pending = pending[:-1].rstrip() + " " + line.strip()
        if pending.endswith("\\"):
            continue
        joined.append(pending)
        pending = None
    if pending is not None:
        joined.append(pending)
    return joined


def _assignments(text):
    values = {}
    for line in _joined_lines(text):
        if not line or line[0].isspace() or line.startswith("#"):
            continue
        match = ASSIGN.match(line)
        if match:
            values[match.group(1)] = match.group(2).strip()
    return values


def _status_value(value):
    if value is None:
        return {"status": "absent", "value": None}
    if "$(" in value or "${" in value:
        return {"status": "unresolved", "value": value}
    return {"status": "known", "value": value}


def _version(value, site_method, site):
    if value is None:
        return {"kind": "absent", "value": None}
    if "$(" in value or "${" in value:
        return {"kind": "unresolved", "value": value}
    if value in FLOATING:
        return {"kind": "floating-branch", "value": value}
    if re.fullmatch(r"[0-9a-f]{40}", value):
        return {"kind": "git-commit", "value": value}
    if site_method == "git" or (site and site.endswith(".git")):
        return {"kind": "git-ref", "value": value}
    return {"kind": "release", "value": value}


def _site_pin(site):
    if site is None:
        return "absent"
    if "$(" in site or "${" in site:
        return "unresolved"
    markers = ("/raw/main", "/raw/master", "/refs/heads/")
    if any(marker in site for marker in markers):
        return "floating-branch"
    return "literal"


def _authority(version_kind, site_method, site_pin):
    if site_pin == "floating-branch" or version_kind == "floating-branch":
        return "floating-branch"
    if version_kind == "unresolved":
        return "not-established"
    if version_kind == "git-commit":
        return "pinned-commit"
    if version_kind == "git-ref":
        return "git-ref"
    if site_method == "local":
        return "local-tree"
    if version_kind == "release":
        return "recipe-version"
    return "not-established"


def _license(declared, files):
    names = files.split() if files else []
    if declared is None:
        return {"declared": None, "files": names, "status": "absent"}
    if "unspecified" in declared:
        status = "deliberately-unknown"
    else:
        status = "declared"
    return {"declared": declared, "files": names, "status": status}


def _source_filename(name, prefix, version, source, site_method, cargo):
    """Return the download filename when the recipe establishes it."""
    literal = None
    if version["kind"] not in ("absent", "unresolved"):
        literal = version["value"]
    if source is None:
        if literal is None or site_method == "local":
            return None
        if site_method in (None, "wget"):
            return "%s-%s.tar.gz" % (name, literal)
        if site_method == "git":
            suffix = "-git4-cargo6.tar.gz" if cargo else "-git4.tar.gz"
            return "%s-%s%s" % (name, literal, suffix)
        return None
    token = "$(%s_VERSION)" % prefix
    if "$(" not in source and "${" not in source:
        return source
    if literal is None or token not in source:
        return None
    remainder = source.replace(token, "")
    if "$(" in remainder or "${" in remainder:
        return None
    return source.replace(token, literal)


def _hash_role(filename, source_name, license_files):
    literal_files = [
        item for item in license_files if "$(" not in item and "${" not in item
    ]
    is_license = filename in literal_files
    is_source = source_name is not None and filename == source_name
    if is_license and is_source:
        return "unclassified"
    if is_license:
        return "license-file"
    if is_source:
        return "source-archive"
    return "unclassified"


def _hashes(path, evidence, source_name, license_files):
    if path is None or not path.is_file():
        return [], "absent", []
    found = []
    unparsed = []
    for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        stripped = line.strip()
        if not stripped or stripped.startswith("#"):
            continue
        match = HASH_LINE.match(stripped)
        if not match:
            unparsed.append({"line": number, "text": stripped})
            continue
        filename = match.group(3)
        found.append(
            {
                "algorithm": match.group(1),
                "evidence": evidence,
                "filename": filename,
                "role": _hash_role(filename, source_name, license_files),
                "value": match.group(2),
            }
        )
    found.sort(key=lambda item: (item["filename"], item["algorithm"], item["value"]))
    if found:
        status = "present"
    elif unparsed:
        status = "unparsed"
    else:
        status = "empty"
    return found, status, unparsed


def _symbols(package_dir):
    found = []
    for name in ("Config.in", "Config.in.host"):
        path = package_dir / name
        if not path.is_file():
            continue
        for line in path.read_text(encoding="utf-8").splitlines():
            match = SYMBOL.match(line)
            if match:
                found.append(match.group(1))
    return sorted(set(found))


def _selected(path, source):
    selected = set()
    literals = []
    if not path.is_file():
        return None, None
    for line in path.read_text(encoding="utf-8").splitlines():
        selected_match = SELECTED.match(line)
        if selected_match:
            selected.add(selected_match.group(1))
        literal_match = LITERAL.match(line)
        if literal_match and literal_match.group(1) in LITERAL_KEYS:
            literals.append(
                {
                    "key": literal_match.group(1),
                    "source": source,
                    "value": literal_match.group(2),
                }
            )
    return selected, literals


def _provides(text):
    target = False
    host = False
    for match in EVAL.finditer(text):
        if match.group(1):
            host = True
        else:
            target = True
    if target and host:
        return "target-and-host"
    if host:
        return "host"
    if target:
        return "target"
    return "absent"


def _packages(root):
    package_root = root / "package"
    records = []
    symbol_owner = {}
    if not package_root.is_dir():
        return records, symbol_owner
    for makefile in sorted(package_root.rglob("*.mk")):
        if makefile.parent == package_root:
            continue
        if makefile.stem != makefile.parent.name:
            continue
        text = makefile.read_text(encoding="utf-8")
        if _provides(text) == "absent":
            continue
        prefix = makefile.stem.upper().replace("-", "_")
        assigned = _assignments(text)
        site = assigned.get(prefix + "_SITE")
        site_method = assigned.get(prefix + "_SITE_METHOD")
        source = assigned.get(prefix + "_SOURCE")
        version = _version(
            assigned.get(prefix + "_VERSION"), site_method, site
        )
        symbols = _symbols(makefile.parent)
        for symbol in symbols:
            symbol_owner.setdefault(symbol, makefile.parent.name)
        patches = sorted(
            path.name
            for path in makefile.parent.iterdir()
            if path.is_file() and path.suffix == ".patch"
        )
        hash_path = makefile.parent / (makefile.stem + ".hash")
        license = _license(
            assigned.get(prefix + "_LICENSE"),
            assigned.get(prefix + "_LICENSE_FILES"),
        )
        hash_evidence = None
        if hash_path.is_file():
            hash_evidence = hash_path.relative_to(root).as_posix()
        hashes, hash_status, unparsed_hashes = _hashes(
            hash_path if hash_path.is_file() else None,
            hash_evidence,
            _source_filename(
                makefile.parent.name,
                prefix,
                version,
                source,
                site_method,
                "$(eval $(cargo-package))" in text
                or "$(eval $(host-cargo-package))" in text,
            ),
            license["files"],
        )
        evidence = [makefile.relative_to(root).as_posix()]
        for extra in ("Config.in", "Config.in.host", makefile.stem + ".hash"):
            extra_path = makefile.parent / extra
            if extra_path.is_file():
                evidence.append(extra_path.relative_to(root).as_posix())
        for patch in patches:
            evidence.append(
                (makefile.parent / patch).relative_to(root).as_posix()
            )
        category = makefile.parent.parent.name
        if makefile.parent.parent == package_root:
            category = makefile.parent.name
        records.append(
            {
                "category": category,
                "config_symbols": symbols,
                "dependency_closure": "not-computed",
                "direct_defconfig_selection": [],
                "evidence": evidence,
                "hash_status": hash_status,
                "hashes": hashes,
                "license": license,
                "name": makefile.parent.name,
                "patches": patches,
                "provides": _provides(text),
                "shipped": "not-established",
                "site": _status_value(site),
                "site_method": site_method,
                "site_pin": _site_pin(site),
                "source": _status_value(source),
                "unparsed_hash_lines": unparsed_hashes,
                "version": version,
                "version_authority": _authority(
                    version["kind"], site_method, _site_pin(site)
                ),
            }
        )
    records.sort(key=lambda item: item["name"])
    return records, symbol_owner


def _buildroot(root):
    pinned = selection_value(root, "tag")
    makefile = root / "buildroot" / "Makefile"
    present = "not-established"
    if makefile.is_file():
        text = makefile.read_text(encoding="utf-8", errors="replace")
        present = any(
            line.startswith("show-info:") for line in text.splitlines()
        )
    return {
        "pinned_version": pinned if pinned is not None else "not-established",
        "show_info": {"invoked": False, "target_present": present},
    }


def inventory(root):
    root = root.resolve()
    packages, owners = _packages(root)
    by_name = {record["name"]: record for record in packages}
    literals = []
    unmatched = {}
    for context, relative in DECONFIGS:
        path = root / relative
        selected, found_literals = _selected(path, relative)
        if selected is None:
            unmatched[context] = "not-established"
            continue
        literals.extend(found_literals)
        missing = []
        for symbol in sorted(selected):
            owner = owners.get(symbol)
            if owner is None:
                missing.append(symbol)
                continue
            record = by_name[owner]
            if context not in record["direct_defconfig_selection"]:
                record["direct_defconfig_selection"].append(context)
        unmatched[context] = missing
    for record in packages:
        record["direct_defconfig_selection"].sort()
    literals.sort(key=lambda item: (item["source"], item["key"]))
    return {
        "buildroot": _buildroot(root),
        "defconfig_literals": literals,
        "limitations": list(LIMITATIONS),
        "packages": packages,
        "schema": SCHEMA,
        "scope": "br2-external-recipes",
        "unmatched_defconfig_packages": unmatched,
    }


def main(argv):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--root",
        type=Path,
        default=Path(__file__).resolve().parents[1],
        help="tree that contains package/ and configs/",
    )
    args = parser.parse_args(argv)
    json.dump(inventory(args.root), sys.stdout, indent=2, sort_keys=True)
    sys.stdout.write("\n")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
