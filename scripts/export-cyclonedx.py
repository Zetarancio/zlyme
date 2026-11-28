#!/usr/bin/env python3
"""Export a configured Buildroot dependency graph as CycloneDX 1.6.

The input is show-info JSON that is already on disk. This tool does not
configure Buildroot, download sources, normalize licenses against a
network schema, or scan for vulnerabilities. A configured package is
not evidence that the package is present in a firmware image.

CycloneDX 1.6 has no host, target, or image-building component type.
Every package therefore uses type library, and the configuration
component uses type application. Neither value is image membership.
The classification property is host, target, image-building,
target+image-building, staging, or not-installed. A target package
that installs both into the target directory and into the image keeps
both facts. Rootfs generators, and target packages that install image
files without installing into the target directory, are image-building.
A target package that installs to staging and not to either of those
directories is staging. A target package that installs to none of them
is not-installed.

The schema treats an omitted component scope as required, meaning
required at runtime. Optional means the component is not installed.
Neither statement is known for a configured package. Every component
therefore uses excluded, the remaining value. The schema also defines
excluded as not reachable in a runtime call graph. That wording is
not image membership. image_membership remains not-established, and
cyclonedx-scope-limit says the scope field does not establish absence.
"""

import argparse
import json
import sys
from pathlib import Path

SCHEMA = "http://cyclonedx.org/schema/bom-1.6.schema.json"
SPEC_VERSION = "1.6"
SCOPE = "configured-dependency-graph"
IMAGE_MEMBERSHIP = "not-established"
TOOL_NAME = "zlyme-configured-cyclonedx"
TOOL_VERSION = "1"
CONFIGURATIONS = {
    "product": "configs/zlyme_my355_defconfig",
    "armhf": "configs/zlyme_my355_armhf_defconfig",
}


class ExportError(Exception):
    """The show-info graph cannot be exported without inventing a fact."""


def _properties(pairs):
    return [
        {"name": name, "value": value}
        for name, value in sorted(pairs)
    ]


def _require_object(value, label):
    if not isinstance(value, dict):
        raise ExportError("%s is not an object" % label)
    return value


def _required_bool(name, entry, key):
    if key not in entry or not isinstance(entry[key], bool):
        raise ExportError("%s %s is not a boolean" % (name, key))
    return entry[key]


def _classification(name, entry):
    kind = entry.get("type")
    if kind not in ("host", "target", "rootfs"):
        raise ExportError("%s has no host, target, or rootfs type" % name)
    if kind == "host":
        return "host"
    if kind == "rootfs":
        return "image-building"
    images = _required_bool(name, entry, "install_images")
    installed = _required_bool(name, entry, "install_target")
    if images and installed:
        return "target+image-building"
    if images:
        return "image-building"
    if installed:
        return "target"
    if _required_bool(name, entry, "install_staging"):
        return "staging"
    return "not-installed"


def _version(name, entry):
    if "version" not in entry:
        return "unknown", None
    value = entry["version"]
    if value is None:
        return "unknown", None
    if not isinstance(value, str):
        raise ExportError("%s version is not a string" % name)
    if value == "" or value == "missing" or "$(" in value or "${" in value:
        return "unknown", None
    return "known", value


def _license(name, entry):
    if "licenses" not in entry:
        return None
    value = entry["licenses"]
    if value is None or value == "":
        return None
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


def _component_name(key, entry):
    # Rootfs show-info entries have no name field. The dictionary key is
    # the Buildroot name, for example rootfs-squashfs.
    if "name" not in entry or entry["name"] is None:
        return key
    value = entry["name"]
    if not isinstance(value, str) or value == "":
        raise ExportError("%s has no package name" % key)
    return value


def export_document(graph, configuration):
    """Return a deterministic CycloneDX document for one configuration."""
    if configuration not in CONFIGURATIONS:
        raise ExportError("configuration must be product or armhf")
    graph = _require_object(graph, "show-info")
    present = set(graph)
    edges = {}
    components = []
    for key in sorted(present):
        entry = _require_object(graph[key], key)
        kind = entry["type"]
        status, version = _version(key, entry)
        declaration = _license(key, entry)
        edges[key] = _dependencies(key, entry, present)
        component = {
            "bom-ref": key,
            "name": _component_name(key, entry),
            "properties": _properties(
                (
                    ("classification", _classification(key, entry)),
                    ("cyclonedx-scope-limit", "does-not-establish-firmware-absence"),
                    ("image_membership", IMAGE_MEMBERSHIP),
                    ("license-declaration", declaration if declaration is not None else "absent"),
                    ("show-info-type", kind),
                    ("version-status", status),
                )
            ),
            "scope": "excluded",
            "type": "library",
        }
        if declaration is not None:
            component["licenses"] = [{"license": {"name": declaration}}]
        if version is not None:
            component["version"] = version
        components.append(component)
    incoming = set()
    for depends in edges.values():
        incoming.update(depends)
    roots = sorted(present - incoming)
    metadata_ref = "zlyme-configuration:%s" % configuration
    dependencies = [{"dependsOn": roots, "ref": metadata_ref}]
    for key in sorted(edges):
        dependencies.append({"dependsOn": edges[key], "ref": key})
    provenance = (
        ("configuration", configuration),
        ("defconfig", CONFIGURATIONS[configuration]),
        ("image_membership", IMAGE_MEMBERSHIP),
        ("metadata-depends-on", "components-with-no-incoming-edge"),
        ("scope", SCOPE),
    )
    return {
        "$schema": SCHEMA,
        "bomFormat": "CycloneDX",
        "components": components,
        "dependencies": dependencies,
        "metadata": {
            "component": {
                "bom-ref": metadata_ref,
                "name": "zlyme-%s-configured-dependency-graph" % configuration,
                "properties": _properties(
                    provenance
                    + (
                        (
                            "cyclonedx-scope-limit",
                            "does-not-establish-firmware-absence",
                        ),
                    )
                ),
                "scope": "excluded",
                "type": "application",
            },
            "properties": _properties(
                pair for pair in provenance if pair[0] != "metadata-depends-on"
            ),
            "tools": {
                "components": [
                    {
                        "name": TOOL_NAME,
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


def main(argv):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--configuration", required=True, choices=sorted(CONFIGURATIONS))
    parser.add_argument("--show-info", required=True, type=Path)
    parser.add_argument("--output", required=True, type=Path)
    args = parser.parse_args(argv)
    try:
        text = render(_read_graph(args.show_info), args.configuration)
        if args.output.is_symlink() or args.output.is_dir():
            raise ExportError("output must be a new file or a regular file")
        args.output.write_text(text, encoding="utf-8")
    except ExportError as exc:
        print("export-cyclonedx: %s" % exc, file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
