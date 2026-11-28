#!/usr/bin/env python3
"""Export a configured Buildroot dependency graph as CycloneDX 1.6.

The input is show-info JSON that is already on disk. This tool does not
configure Buildroot, download sources, normalize licenses, scan for
vulnerabilities, or join the static recipe inventory.

A show-info entry establishes that a package is configured and names its
direct dependencies. It does not establish that the build finished, which
directories received files, that a file is inside a firmware image, or
that a component is reachable at runtime. Those are different facts.

CycloneDX 1.6 component scope has three values. required means required
at runtime. optional means not installed or otherwise not callable.
excluded means not reachable in a runtime call graph. If scope is
omitted, consumers SHOULD assume required. None of those statements is
known for every configured package, so package records are not
components and have no scope field. They are configuration data inside
the one document component.

That document component is type data. Its scope is excluded because the
document itself is not a runtime component. The exporter tool is also
excluded, for the same reason: it is a host program. Those two scopes
do not describe configured packages.

Each package is a configuration record, not a CycloneDX software
component. Its direct-dependency properties repeat show-info's direct
dependencies: Buildroot's build, download, extract, and patch
dependencies. They are not CycloneDX dependency edges and they are not
established runtime dependencies.
image_membership=not-established is the membership statement for this
graph.

Source-archive hashes, license-file hashes, and static recipe matches
stay in the inventory tools. This document does not set component
hashes, because a source digest is not the digest of an installed file.
It is not a firmware SBOM. The output path must not be the show-info
file, including another name for that same file.
"""

import argparse
import json
import os
import sys
from pathlib import Path

SCHEMA = "http://cyclonedx.org/schema/bom-1.6.schema.json"
SPEC_VERSION = "1.6"
GRAPH_SCOPE = "configured-dependency-graph"
IMAGE_MEMBERSHIP = "not-established"
TOOL_NAME = "zlyme-configured-cyclonedx"
TOOL_VERSION = "1"
DOCUMENT_DESCRIPTION = (
    "Configured Buildroot dependency graph for one defconfig. "
    "This data document is not a runtime component, which is why its "
    "scope is excluded. The configuration records in its data array are "
    "not components and have no CycloneDX scope. The graph does not "
    "establish that a package was built, where it installed files, "
    "whether a file is in a firmware image, or whether it is reachable "
    "at runtime."
)
TOOL_DESCRIPTION = (
    "Host program that wrote this document. It is not device software."
)
INSTALL_FLAGS = ("install_images", "install_staging", "install_target")
CONFIGURATIONS = {
    "product": "configs/zlyme_my355_defconfig",
    "armhf": "configs/zlyme_my355_armhf_defconfig",
}


class ExportError(Exception):
    """The show-info graph cannot be exported without inventing a fact."""


def _require_object(value, label):
    if not isinstance(value, dict):
        raise ExportError("%s is not an object" % label)
    return value


def _properties(pairs):
    return [
        {"name": name, "value": value}
        for name, value in sorted(pairs)
    ]


def _version(name, entry):
    if "version" not in entry or entry["version"] is None:
        return "unknown", None, None
    value = entry["version"]
    if not isinstance(value, str):
        raise ExportError("%s version is not a string" % name)
    if value == "" or value == "missing":
        return "unknown", None, None
    if "$(" in value or "${" in value:
        return "unresolved", None, value
    return "known", value, None


def _license(name, entry):
    if "licenses" not in entry or entry["licenses"] is None or entry["licenses"] == "":
        return None
    value = entry["licenses"]
    if not isinstance(value, str):
        raise ExportError("%s license declaration is not a string" % name)
    return value


def _dependencies(name, entry, present):
    if "dependencies" not in entry:
        raise ExportError("%s does not list dependencies" % name)
    value = entry["dependencies"]
    if not isinstance(value, list) or any(
        not isinstance(item, str) or item == "" for item in value
    ):
        raise ExportError("%s dependencies are not package names" % name)
    if len(value) != len(set(value)):
        raise ExportError("%s repeats a direct dependency" % name)
    missing = sorted(item for item in value if item not in present)
    if missing:
        raise ExportError(
            "%s depends on %s, which is not in this graph" % (name, ", ".join(missing))
        )
    return sorted(value)


def _record_name(key, entry):
    if "name" not in entry or entry["name"] is None:
        return key
    value = entry["name"]
    if not isinstance(value, str) or value == "":
        raise ExportError("%s has no package name" % key)
    return value


def _install_flags(name, entry):
    pairs = []
    for flag in INSTALL_FLAGS:
        if flag not in entry:
            continue
        value = entry[flag]
        if not isinstance(value, bool):
            raise ExportError("%s %s is not a boolean" % (name, flag))
        pairs.append((flag, "true" if value else "false"))
    return pairs


def _record(key, entry, present):
    kind = entry.get("type")
    if kind not in ("host", "target", "rootfs"):
        raise ExportError("%s has no host, target, or rootfs type" % key)
    status, version, expression = _version(key, entry)
    declaration = _license(key, entry)
    pairs = [("show-info-type", kind), ("version-status", status)]
    if version is not None:
        pairs.append(("version", version))
    if expression is not None:
        pairs.append(("version-expression", expression))
    if declaration is None:
        pairs.append(("license-declaration-status", "absent"))
    else:
        pairs.append(("license-declaration", declaration))
        pairs.append(("license-declaration-status", "declared"))
    pairs.extend(_install_flags(key, entry))
    image_name = entry.get("image_name")
    if isinstance(image_name, str) and image_name != "":
        pairs.append(("image-name", image_name))
    elif image_name is not None and not isinstance(image_name, str):
        raise ExportError("%s image_name is not a string" % key)
    for dependency in _dependencies(key, entry, present):
        pairs.append(("direct-dependency", dependency))
    return {
        "bom-ref": key,
        "contents": {"properties": _properties(pairs)},
        "name": _record_name(key, entry),
        "type": "configuration",
    }


def export_document(graph, configuration):
    """Return a deterministic CycloneDX document for one configuration."""
    if configuration not in CONFIGURATIONS:
        raise ExportError("configuration must be product or armhf")
    graph = _require_object(graph, "show-info")
    document_ref = "zlyme-configuration:%s" % configuration
    graph_ref = document_ref + ":graph"
    reserved = {document_ref, graph_ref}
    collision = sorted(set(graph) & reserved)
    if collision:
        raise ExportError("show-info key collides with the document identity")
    present = set(graph)
    records = [
        _record(key, _require_object(graph[key], key), present)
        for key in sorted(present)
    ]
    graph_record = {
        "bom-ref": graph_ref,
        "contents": {
            "properties": _properties(
                (
                    ("configuration", configuration),
                    ("defconfig", CONFIGURATIONS[configuration]),
                    ("image_membership", IMAGE_MEMBERSHIP),
                    ("scope", GRAPH_SCOPE),
                )
            )
        },
        "name": "configured-dependency-graph",
        "type": "configuration",
    }
    return {
        "$schema": SCHEMA,
        "bomFormat": "CycloneDX",
        "metadata": {
            "component": {
                "bom-ref": document_ref,
                "data": [graph_record] + records,
                "description": DOCUMENT_DESCRIPTION,
                "name": "zlyme-%s-configured-dependency-graph" % configuration,
                "scope": "excluded",
                "type": "data",
            },
            "lifecycles": [{"phase": "pre-build"}],
            "tools": {
                "components": [
                    {
                        "description": TOOL_DESCRIPTION,
                        "name": TOOL_NAME,
                        "scope": "excluded",
                        "type": "application",
                        "version": TOOL_VERSION,
                    }
                ]
            },
        },
        "specVersion": SPEC_VERSION,
    }


def render(graph, configuration):
    return json.dumps(export_document(graph, configuration), indent=2, sort_keys=True) + "\n"


def _read_graph(path):
    if path.is_symlink() or not path.is_file():
        raise ExportError("show-info must be a regular file")
    try:
        value = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, UnicodeError, json.JSONDecodeError) as exc:
        raise ExportError("show-info is not UTF-8 JSON") from exc
    return value


def _same_path(source, output):
    """True when the output path names the same file as the show-info input."""
    try:
        if source.expanduser().resolve() == output.expanduser().resolve():
            return True
    except OSError:
        return False
    if not source.exists() or not output.exists():
        return False
    try:
        return os.path.samefile(source, output)
    except OSError:
        return False


def main(argv):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--configuration", required=True, choices=sorted(CONFIGURATIONS))
    parser.add_argument("--show-info", required=True, type=Path)
    parser.add_argument("--output", required=True, type=Path)
    args = parser.parse_args(argv)
    try:
        if args.output.is_symlink() or args.output.is_dir():
            raise ExportError("output must be a new file or a regular file")
        if _same_path(args.show_info, args.output):
            raise ExportError("output path is the show-info file")
        text = render(_read_graph(args.show_info), args.configuration)
        if args.output.is_symlink() or args.output.is_dir():
            raise ExportError("output must be a new file or a regular file")
        if _same_path(args.show_info, args.output):
            raise ExportError("output path is the show-info file")
        args.output.write_text(text, encoding="utf-8")
    except ExportError as exc:
        print("export-cyclonedx: %s" % exc, file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
