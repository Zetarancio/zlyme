#!/usr/bin/env python3
"""Offline fixtures for the configured CycloneDX exporter.

These tests do not configure Buildroot, download sources, or contact a
license or vulnerability service.
"""

import importlib.util
import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
EXPORTER = ROOT / "scripts" / "export-cyclonedx.py"
FIXTURES = Path(__file__).resolve().parent / "fixtures" / "cyclonedx"
PORTMASTER_LICENSE = "LicenseRef-ROCKNIX-portmaster-compat-unspecified"
PRELOADER_LICENSE = "MIT, LicenseRef-Miyoo-vendor-preloader-unspecified"
INSTALLER_MK = ROOT / "package/boot/my355-fw-installer/my355-fw-installer.mk"
PORTMASTER_MK = (
    ROOT / "package/system/portmaster-rocknix-compat/portmaster-rocknix-compat.mk"
)
PRELOADER_MK = ROOT / "package/system/zlyme-preloader/zlyme-preloader.mk"


def _load():
    spec = importlib.util.spec_from_file_location("export_cyclonedx", EXPORTER)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def _graph(name):
    return json.loads((FIXTURES / name).read_text(encoding="utf-8"))


def _records(document):
    rows = {}
    for item in document["metadata"]["component"]["data"]:
        rows[item["bom-ref"]] = item
    return rows


def _values(record):
    grouped = {}
    for row in record["contents"]["properties"]:
        grouped.setdefault(row["name"], []).append(row["value"])
    return grouped


def _one(record, name):
    found = _values(record)[name]
    if len(found) != 1:
        raise AssertionError("%s %s" % (record["bom-ref"], name))
    return found[0]


class CycloneDxExportTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.mod = _load()
        cls.product = cls.mod.export_document(_graph("product-show-info.json"), "product")
        cls.armhf = cls.mod.export_document(_graph("armhf-show-info.json"), "armhf")

    def test_package_records_do_not_assert_runtime_scope(self):
        """Scope is a runtime-reachability fact this graph does not have.

        required means required at runtime. optional means the component
        is not installed or otherwise not callable. excluded means it is
        not reachable in a runtime call graph. An omitted scope tells a
        consumer to assume required. A configured package is therefore
        not a component. Putting any of those four representations on a
        package record would restate the defect.
        """
        for document in (self.product, self.armhf):
            self.assertNotIn("components", document)
            self.assertNotIn("dependencies", document)
            self.assertNotIn("vulnerabilities", document)
            subject = document["metadata"]["component"]
            self.assertEqual(subject["type"], "data")
            self.assertEqual(subject["scope"], "excluded")
            self.assertIn("not a runtime component", subject["description"])
            self.assertIn("have no CycloneDX scope", subject["description"])
            self.assertEqual(
                document["metadata"]["lifecycles"],
                [{"phase": "pre-build"}],
            )
            packages = [
                item
                for item in subject["data"]
                if item["name"] != "configured-dependency-graph"
            ]
            self.assertTrue(packages)
            for record in packages:
                self.assertEqual(record["type"], "configuration")
                self.assertNotIn("scope", record)
                self.assertNotIn("type", record["contents"])
                encoded = json.dumps(record)
                for token in ('"required"', '"optional"', '"excluded"'):
                    self.assertNotIn(token, encoded)
            tool = document["metadata"]["tools"]["components"][0]
            self.assertEqual(tool["name"], "zlyme-configured-cyclonedx")
            self.assertEqual(tool["type"], "application")
            self.assertEqual(tool["scope"], "excluded")
            self.assertIn("not device software", tool["description"])

    def test_scope_and_provenance_stay_on_the_graph_record(self):
        for configuration, document, defconfig in (
            ("product", self.product, "configs/zlyme_my355_defconfig"),
            ("armhf", self.armhf, "configs/zlyme_my355_armhf_defconfig"),
        ):
            graph = _records(document)["zlyme-configuration:%s:graph" % configuration]
            self.assertEqual(_one(graph, "scope"), "configured-dependency-graph")
            self.assertEqual(_one(graph, "image_membership"), "not-established")
            self.assertEqual(_one(graph, "configuration"), configuration)
            self.assertEqual(_one(graph, "defconfig"), defconfig)
            self.assertTrue((ROOT / defconfig).is_file())
            self.assertEqual(document["bomFormat"], "CycloneDX")
            self.assertEqual(document["specVersion"], "1.6")

    def test_product_and_armhf_graphs_are_distinct(self):
        product = set(_records(self.product))
        armhf = set(_records(self.armhf))
        self.assertIn("fixture-image-helper", product)
        self.assertNotIn("fixture-image-helper", armhf)
        self.assertIn("fixture-armhf-target", armhf)
        self.assertNotIn("fixture-armhf-target", product)

    def test_install_flags_stay_independent(self):
        target = _records(self.product)["fixture-target-lib"]
        self.assertEqual(_one(target, "show-info-type"), "target")
        self.assertEqual(_one(target, "install_target"), "true")
        self.assertEqual(_one(target, "install_staging"), "true")
        self.assertEqual(_one(target, "install_images"), "false")
        helper = _records(self.product)["fixture-image-helper"]
        self.assertEqual(_one(helper, "install_target"), "false")
        self.assertEqual(_one(helper, "install_images"), "true")
        host = _records(self.product)["fixture-host-tool"]
        self.assertEqual(_one(host, "show-info-type"), "host")
        for flag in ("install_target", "install_staging", "install_images"):
            self.assertNotIn(flag, _values(host))
        rootfs = _records(self.product)["fixture-rootfs"]
        self.assertEqual(_one(rootfs, "show-info-type"), "rootfs")
        self.assertEqual(_one(rootfs, "image-name"), "rootfs.squashfs")
        self.assertEqual(rootfs["name"], "fixture-rootfs")
        for flag in ("install_target", "install_staging", "install_images"):
            self.assertNotIn(flag, _values(rootfs))
        both = _records(self.armhf)["fixture-armhf-isolated"]
        self.assertEqual(_one(both, "install_target"), "true")
        self.assertEqual(_one(both, "install_staging"), "true")
        self.assertEqual(_one(both, "install_images"), "true")

    def test_direct_dependencies_match_show_info(self):
        product = _records(self.product)
        self.assertNotIn("direct-dependency", _values(product["fixture-host-tool"]))
        self.assertEqual(
            _values(product["fixture-target-lib"])["direct-dependency"],
            ["fixture-host-tool"],
        )
        self.assertEqual(
            _values(product["fixture-image-helper"])["direct-dependency"],
            ["fixture-host-tool"],
        )
        self.assertEqual(
            _values(product["fixture-rootfs"])["direct-dependency"],
            ["fixture-image-helper"],
        )
        self.assertNotIn(
            "direct-dependency",
            _values(product["fixture-license-portmaster"]),
        )
        armhf = _records(self.armhf)
        self.assertEqual(
            _values(armhf["fixture-armhf-target"])["direct-dependency"],
            ["fixture-armhf-host"],
        )
        self.assertNotIn("direct-dependency", _values(armhf["fixture-armhf-isolated"]))
        self.assertEqual(
            _values(armhf["fixture-armhf-rootfs"])["direct-dependency"],
            ["fixture-armhf-target"],
        )

    def test_licenses_keep_the_original_declaration(self):
        combined = _records(self.product)["fixture-target-lib"]
        self.assertEqual(_one(combined, "license-declaration"), PRELOADER_LICENSE)
        self.assertEqual(_one(combined, "license-declaration-status"), "declared")
        self.assertNotIn("id", json.dumps(combined))
        portmaster = _records(self.product)["fixture-license-portmaster"]
        self.assertEqual(_one(portmaster, "license-declaration"), PORTMASTER_LICENSE)
        rootfs = _records(self.product)["fixture-rootfs"]
        self.assertEqual(_one(rootfs, "license-declaration-status"), "absent")
        self.assertNotIn("license-declaration", _values(rootfs))

    def test_fixture_names_do_not_impersonate_real_recipes(self):
        installer = INSTALLER_MK.read_text(encoding="utf-8")
        self.assertIn("MY355_FW_INSTALLER_LICENSE = MIT\n", installer)
        self.assertIn("MY355_FW_INSTALLER_DEPENDENCIES = host-python3\n", installer)
        self.assertIn("MY355_FW_INSTALLER_INSTALL_TARGET = NO\n", installer)
        self.assertIn("MY355_FW_INSTALLER_INSTALL_IMAGES = YES\n", installer)
        portmaster = PORTMASTER_MK.read_text(encoding="utf-8")
        self.assertIn(
            "PORTMASTER_ROCKNIX_COMPAT_LICENSE = %s\n" % PORTMASTER_LICENSE,
            portmaster,
        )
        preloader = PRELOADER_MK.read_text(encoding="utf-8")
        self.assertIn(
            "ZLYME_PRELOADER_LICENSE = %s\n" % PRELOADER_LICENSE,
            preloader,
        )
        names = set()
        for path in FIXTURES.glob("*.json"):
            text = path.read_text(encoding="utf-8")
            self.assertNotIn("my355-fw-installer", text)
            self.assertNotIn("portmaster-rocknix-compat", text)
            self.assertNotIn("zlyme-preloader", text)
            names.update(json.loads(text))
        self.assertIn("fixture-license-portmaster", names)
        self.assertIn("fixture-target-lib", names)

    def test_known_unknown_and_unresolved_versions_stay_distinct(self):
        product = _records(self.product)
        self.assertEqual(_one(product["fixture-host-tool"], "version"), "3.30.1")
        self.assertEqual(_one(product["fixture-host-tool"], "version-status"), "known")
        unknown = product["fixture-license-portmaster"]
        self.assertEqual(_one(unknown, "version-status"), "unknown")
        self.assertNotIn("version", _values(unknown))
        self.assertNotIn("missing", json.dumps(unknown))
        unresolved = {
            "fixture-unresolved": {
                "dependencies": [],
                "licenses": "MIT",
                "name": "fixture-unresolved",
                "type": "host",
                "version": "$(FOO_VERSION)",
            }
        }
        record = _records(self.mod.export_document(unresolved, "product"))[
            "fixture-unresolved"
        ]
        self.assertEqual(_one(record, "version-status"), "unresolved")
        self.assertEqual(_one(record, "version-expression"), "$(FOO_VERSION)")
        self.assertNotIn("version", _values(record))

    def test_output_is_deterministic_and_offline(self):
        source = EXPORTER.read_text(encoding="utf-8")
        for banned in ("urllib", "requests", "urlopen", "legal-info", "cve-check"):
            self.assertNotIn(banned, source)
        self.assertNotIn('"hashes"', json.dumps(self.product))
        first = self.mod.render(_graph("product-show-info.json"), "product")
        second = self.mod.render(_graph("product-show-info.json"), "product")
        self.assertEqual(first, second)
        with tempfile.TemporaryDirectory() as work:
            output = Path(work) / "product.cdx.json"
            completed = subprocess.run(
                [
                    "python3",
                    str(EXPORTER),
                    "--configuration",
                    "product",
                    "--show-info",
                    str(FIXTURES / "product-show-info.json"),
                    "--output",
                    str(output),
                ],
                check=False,
                capture_output=True,
                text=True,
            )
            self.assertEqual(completed.returncode, 0, completed.stderr)
            self.assertEqual(output.read_text(encoding="utf-8"), first)

    def test_refuses_to_replace_the_show_info_file(self):
        raw = (FIXTURES / "product-show-info.json").read_bytes()
        with tempfile.TemporaryDirectory() as work_name:
            work = Path(work_name)
            source = work / "inventory.json"
            source.write_bytes(raw)
            nested = work / "nested"
            nested.mkdir()
            linked_dir = work / "linked"
            linked_dir.symlink_to(work, target_is_directory=True)
            hard = work / "hard.json"
            os.link(source, hard)
            cases = (
                [str(source), str(source)],
                ["inventory.json", str(source.resolve())],
                ["inventory.json", "./inventory.json"],
                ["nested/../inventory.json", "inventory.json"],
                [str(linked_dir / "inventory.json"), str(source)],
                [str(source), str(hard)],
            )
            for show_info, output in cases:
                completed = subprocess.run(
                    [
                        sys.executable,
                        str(EXPORTER),
                        "--configuration",
                        "product",
                        "--show-info",
                        show_info,
                        "--output",
                        output,
                    ],
                    cwd=work,
                    check=False,
                    capture_output=True,
                    text=True,
                )
                self.assertEqual(completed.returncode, 1, completed.stderr)
                self.assertIn("show-info file", completed.stderr)
                self.assertEqual(source.read_bytes(), raw)
                self.assertEqual(hard.read_bytes(), raw)
            created = work / "created.json"
            first = subprocess.run(
                [
                    sys.executable,
                    str(EXPORTER),
                    "--configuration",
                    "product",
                    "--show-info",
                    str(source),
                    "--output",
                    str(created),
                ],
                cwd=work,
                check=False,
                capture_output=True,
                text=True,
            )
            self.assertEqual(first.returncode, 0, first.stderr)
            self.assertEqual(source.read_bytes(), raw)
            created.write_text("stale\n", encoding="utf-8")
            second = subprocess.run(
                [
                    sys.executable,
                    str(EXPORTER),
                    "--configuration",
                    "product",
                    "--show-info",
                    str(source),
                    "--output",
                    str(created),
                ],
                cwd=work,
                check=False,
                capture_output=True,
                text=True,
            )
            self.assertEqual(second.returncode, 0, second.stderr)
            self.assertNotEqual(created.read_text(encoding="utf-8"), "stale\n")
            self.assertTrue(created.read_text(encoding="utf-8").endswith("\n"))
            self.assertEqual(source.read_bytes(), raw)
            kept = created.read_bytes()
            output_link = work / "output-link.json"
            output_link.symlink_to(created)
            linked = subprocess.run(
                [
                    sys.executable,
                    str(EXPORTER),
                    "--configuration",
                    "product",
                    "--show-info",
                    str(source),
                    "--output",
                    str(output_link),
                ],
                cwd=work,
                check=False,
                capture_output=True,
                text=True,
            )
            self.assertEqual(linked.returncode, 1, linked.stderr)
            self.assertEqual(created.read_bytes(), kept)
            self.assertEqual(source.read_bytes(), raw)

    def test_rejected_graphs_do_not_invent_edges_or_flags(self):
        broken = _graph("product-show-info.json")
        broken["fixture-target-lib"]["dependencies"] = ["not-in-graph"]
        with self.assertRaises(self.mod.ExportError):
            self.mod.export_document(broken, "product")
        repeated = _graph("armhf-show-info.json")
        repeated["fixture-armhf-target"]["dependencies"] = [
            "fixture-armhf-host",
            "fixture-armhf-host",
        ]
        with self.assertRaises(self.mod.ExportError):
            self.mod.export_document(repeated, "armhf")
        with self.assertRaises(self.mod.ExportError):
            self.mod.export_document(_graph("armhf-show-info.json"), "minimal")
        unclear = _graph("armhf-show-info.json")
        unclear["fixture-armhf-target"]["install_images"] = "YES"
        with self.assertRaises(self.mod.ExportError):
            self.mod.export_document(unclear, "armhf")
        missing = _graph("product-show-info.json")
        del missing["fixture-rootfs"]["dependencies"]
        with self.assertRaises(self.mod.ExportError):
            self.mod.export_document(missing, "product")


if __name__ == "__main__":
    unittest.main()
