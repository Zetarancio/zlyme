#!/usr/bin/env python3
"""Offline fixtures for the configured CycloneDX exporter.

These tests do not configure Buildroot, download sources, or contact
a license or vulnerability service.
"""

import importlib.util
import json
import subprocess
import tempfile
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
EXPORTER = ROOT / "scripts" / "export-cyclonedx.py"
FIXTURES = Path(__file__).resolve().parent / "fixtures" / "cyclonedx"
PRELOADER_LICENSE = "MIT, LicenseRef-Miyoo-vendor-preloader-unspecified"
INSTALLER_LICENSE = "LicenseRef-ROCKNIX-portmaster-compat-unspecified"


def _load():
    spec = importlib.util.spec_from_file_location("export_cyclonedx", EXPORTER)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def _graph(name):
    return json.loads((FIXTURES / name).read_text(encoding="utf-8"))


def _by_ref(document):
    return {item["bom-ref"]: item for item in document["components"]}


def _prop(item, name):
    found = [row["value"] for row in item["properties"] if row["name"] == name]
    if len(found) != 1:
        raise AssertionError("%s property %s" % (item.get("bom-ref") or item.get("name"), name))
    return found[0]


def _types(document):
    found = [document["metadata"]["component"]["type"]]
    found.extend(item["type"] for item in document["components"])
    found.extend(item["type"] for item in document["metadata"]["tools"]["components"])
    return found


class CycloneDxExportTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.mod = _load()
        cls.product = cls.mod.export_document(_graph("product-show-info.json"), "product")
        cls.armhf = cls.mod.export_document(_graph("armhf-show-info.json"), "armhf")

    def test_scope_and_provenance_stay_on_the_document(self):
        for configuration, document, defconfig in (
            ("product", self.product, "configs/zlyme_my355_defconfig"),
            ("armhf", self.armhf, "configs/zlyme_my355_armhf_defconfig"),
        ):
            meta = document["metadata"]
            self.assertEqual(document["bomFormat"], "CycloneDX")
            self.assertEqual(document["specVersion"], "1.6")
            self.assertNotIn("vulnerabilities", document)
            self.assertNotIn("serialNumber", document)
            self.assertNotIn("timestamp", meta)
            for carrier in (meta, meta["component"]):
                self.assertEqual(_prop(carrier, "scope"), "configured-dependency-graph")
                self.assertEqual(_prop(carrier, "image_membership"), "not-established")
                self.assertEqual(_prop(carrier, "configuration"), configuration)
                self.assertEqual(_prop(carrier, "defconfig"), defconfig)
                self.assertTrue((ROOT / defconfig).is_file())
            self.assertEqual(meta["component"]["type"], "application")
            self.assertEqual(meta["component"]["scope"], "excluded")
            self.assertEqual(
                _prop(meta["component"], "cyclonedx-scope-limit"),
                "does-not-establish-firmware-absence",
            )
            for item in document["components"]:
                self.assertEqual(item["scope"], "excluded")
                self.assertNotEqual(item["scope"], "required")
            self.assertEqual(
                _prop(meta["component"], "metadata-depends-on"),
                "components-with-no-incoming-edge",
            )

    def test_product_and_armhf_graphs_are_distinct(self):
        product_names = {item["name"] for item in self.product["components"]}
        armhf_names = {item["name"] for item in self.armhf["components"]}
        self.assertIn("my355-fw-installer", product_names)
        self.assertNotIn("my355-fw-installer", armhf_names)
        self.assertIn("box86-armhf", armhf_names)
        self.assertNotIn("box86-armhf", product_names)
        self.assertNotEqual(
            _prop(self.product["metadata"], "configuration"),
            _prop(self.armhf["metadata"], "configuration"),
        )

    def test_classifications_follow_show_info(self):
        product = _by_ref(self.product)
        self.assertEqual(_prop(product["host-cmake"], "classification"), "host")
        self.assertEqual(_prop(product["host-cmake"], "show-info-type"), "host")
        self.assertEqual(_prop(product["preloader"], "classification"), "target")
        self.assertEqual(_prop(product["my355-fw-installer"], "classification"), "image-building")
        both = {
            "linux": {
                "dependencies": [],
                "install_images": True,
                "install_target": True,
                "licenses": "GPL-2.0",
                "name": "linux",
                "type": "target",
                "version": "6.12.0",
            }
        }
        kernel = self.mod.export_document(both, "product")
        self.assertEqual(
            _prop(_by_ref(kernel)["linux"], "classification"),
            "target+image-building",
        )
        self.assertEqual(_prop(_by_ref(kernel)["linux"], "show-info-type"), "target")
        staging_only = {
            "wayland-protocols": {
                "dependencies": [],
                "install_images": False,
                "install_staging": True,
                "install_target": False,
                "licenses": "MIT",
                "name": "wayland-protocols",
                "type": "target",
                "version": "1.38",
            }
        }
        staged = self.mod.export_document(staging_only, "product")
        self.assertEqual(
            _prop(_by_ref(staged)["wayland-protocols"], "classification"),
            "staging",
        )
        nowhere = {
            "empty-target": {
                "dependencies": [],
                "install_images": False,
                "install_staging": False,
                "install_target": False,
                "licenses": "MIT",
                "name": "empty-target",
                "type": "target",
                "version": "0",
            }
        }
        empty = self.mod.export_document(nowhere, "product")
        self.assertEqual(
            _prop(_by_ref(empty)["empty-target"], "classification"),
            "not-installed",
        )
        self.assertEqual(_prop(product["my355-fw-installer"], "show-info-type"), "target")
        self.assertEqual(_prop(product["rootfs-squashfs"], "classification"), "image-building")
        self.assertEqual(_prop(product["rootfs-squashfs"], "show-info-type"), "rootfs")
        self.assertEqual(product["rootfs-squashfs"]["name"], "rootfs-squashfs")
        self.assertEqual(_by_ref(self.armhf)["rootfs-tar"]["name"], "rootfs-tar")
        armhf = _by_ref(self.armhf)
        self.assertEqual(_prop(armhf["host-gcc"], "classification"), "host")
        self.assertEqual(_prop(armhf["box86-armhf"], "classification"), "target")
        for item in list(product.values()) + list(armhf.values()):
            self.assertEqual(_prop(item, "image_membership"), "not-established")
        self.assertNotIn("firmware", _types(self.product) + _types(self.armhf))

    def test_direct_dependencies_match_show_info(self):
        edges = {item["ref"]: item["dependsOn"] for item in self.product["dependencies"]}
        self.assertEqual(edges["host-cmake"], [])
        self.assertEqual(edges["preloader"], ["host-cmake"])
        self.assertEqual(edges["my355-fw-installer"], ["preloader"])
        self.assertEqual(edges["rootfs-squashfs"], ["my355-fw-installer"])
        self.assertEqual(edges["zlyme-configuration:product"], ["rootfs-squashfs"])
        armhf = {item["ref"]: item["dependsOn"] for item in self.armhf["dependencies"]}
        self.assertEqual(armhf["box86-armhf"], ["host-gcc"])
        self.assertEqual(armhf["host-gcc"], [])
        self.assertEqual(armhf["skeleton-init-none"], [])
        self.assertEqual(armhf["rootfs-tar"], ["skeleton-init-none"])
        self.assertEqual(
            armhf["zlyme-configuration:armhf"],
            ["box86-armhf", "rootfs-tar"],
        )

    def test_licenses_keep_the_original_declaration(self):
        preloader = _by_ref(self.product)["preloader"]
        self.assertEqual(preloader["licenses"], [{"license": {"name": PRELOADER_LICENSE}}])
        self.assertEqual(_prop(preloader, "license-declaration"), PRELOADER_LICENSE)
        self.assertNotIn("id", preloader["licenses"][0]["license"])
        installer = _by_ref(self.product)["my355-fw-installer"]
        self.assertEqual(installer["licenses"], [{"license": {"name": INSTALLER_LICENSE}}])
        rootfs = _by_ref(self.product)["rootfs-squashfs"]
        self.assertNotIn("licenses", rootfs)
        self.assertEqual(_prop(rootfs, "license-declaration"), "absent")

    def test_known_and_unknown_versions_stay_distinct(self):
        product = _by_ref(self.product)
        self.assertEqual(product["host-cmake"]["version"], "3.30.1")
        self.assertEqual(_prop(product["host-cmake"], "version-status"), "known")
        self.assertNotIn("version", product["rootfs-squashfs"])
        self.assertEqual(_prop(product["rootfs-squashfs"], "version-status"), "unknown")
        box = _by_ref(self.armhf)["box86-armhf"]
        self.assertNotIn("version", box)
        self.assertEqual(_prop(box, "version-status"), "unknown")
        self.assertNotIn("missing", json.dumps(box))

    def test_output_is_deterministic_and_offline(self):
        source = EXPORTER.read_text(encoding="utf-8")
        for banned in ("urllib", "requests", "urlopen", "legal-info", "cve-check"):
            self.assertNotIn(banned, source)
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
                text=True,
                capture_output=True,
            )
            self.assertEqual(completed.returncode, 0, completed.stderr)
            self.assertEqual(output.read_text(encoding="utf-8"), first)

    def test_rejected_graphs_do_not_invent_edges_or_configurations(self):
        broken = _graph("product-show-info.json")
        broken["preloader"]["dependencies"] = ["not-in-graph"]
        with self.assertRaises(self.mod.ExportError):
            self.mod.export_document(broken, "product")
        with self.assertRaises(self.mod.ExportError):
            self.mod.export_document(_graph("armhf-show-info.json"), "minimal")
        unclear = _graph("armhf-show-info.json")
        unclear["box86-armhf"]["install_images"] = "YES"
        with self.assertRaises(self.mod.ExportError):
            self.mod.export_document(unclear, "armhf")
        missing_flag = _graph("product-show-info.json")
        del missing_flag["preloader"]["install_target"]
        with self.assertRaises(self.mod.ExportError):
            self.mod.export_document(missing_flag, "product")
        missing_staging = {
            "wayland-protocols": {
                "dependencies": [],
                "install_images": False,
                "install_target": False,
                "licenses": "MIT",
                "name": "wayland-protocols",
                "type": "target",
                "version": "1.38",
            }
        }
        with self.assertRaises(self.mod.ExportError):
            self.mod.export_document(missing_staging, "product")


if __name__ == "__main__":
    unittest.main()
