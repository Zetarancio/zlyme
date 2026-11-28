#!/usr/bin/env python3
"""Offline fixtures for squashfs path reconciliation.

These tests do not configure Buildroot, open an image, download
sources, or contact a license or vulnerability service.
"""

import hashlib
import importlib.util
import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
TOOL = ROOT / "scripts" / "reconcile-rootfs-paths.py"
FIXTURES = Path(__file__).resolve().parent / "fixtures" / "rootfs-reconciliation"
PORTMASTER_LICENSE = "LicenseRef-ROCKNIX-portmaster-compat-unspecified"
PRELOADER_LICENSE = "MIT, LicenseRef-Miyoo-vendor-preloader-unspecified"
FORBIDDEN_NAMES = (
    "my355-fw-installer",
    "portmaster-rocknix-compat",
    "zlyme-preloader",
)


def _load():
    spec = importlib.util.spec_from_file_location("reconcile_rootfs_paths", TOOL)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def _bytes(name):
    return (FIXTURES / name).read_bytes()


def _report(module, file_build="", rootfs_build="", configured_build="", with_configured=True):
    configured = json.loads(_bytes("configured.json").decode("utf-8")) if with_configured else None
    return module.reconcile(
        _bytes("packages-file-list.txt"),
        _bytes("rootfs-paths.txt"),
        "target",
        file_build,
        rootfs_build,
        configured,
        "product" if with_configured else None,
        configured_build,
        {
            "configured_inventory_sha256": None,
            "file_list_build": file_build or None,
            "file_list_sha256": hashlib.sha256(_bytes("packages-file-list.txt")).hexdigest(),
            "rootfs_build": rootfs_build or None,
            "rootfs_list_sha256": hashlib.sha256(_bytes("rootfs-paths.txt")).hexdigest(),
        },
    )


def _by_path(document):
    return {row["path"]: row for row in document["paths"]}


class RootfsReconciliationTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.mod = _load()
        cls.document = _report(cls.mod)

    def test_fixture_names_do_not_impersonate_real_recipes(self):
        text = "\n".join(path.read_text(encoding="utf-8") for path in FIXTURES.iterdir())
        for name in FORBIDDEN_NAMES:
            self.assertNotIn(name, text)

    def test_scope_and_absent_provenance(self):
        document = self.document
        self.assertEqual(document["schema"], "zlyme-rootfs-path-reconciliation/1")
        self.assertEqual(document["artifact_scope"], "squashfs-rootfs")
        self.assertEqual(document["namespace"], "target")
        self.assertFalse(document["build_observed"])
        self.assertEqual(document["byte_provenance"], "not-established")
        self.assertEqual(document["runtime_reachability"], "not-established")
        self.assertEqual(document["supplied_build_relation"], "unverified")
        self.assertFalse(document["release_specific_claim"])
        self.assertEqual(
            document["buildroot_revision_from_configured_inventory"],
            "d5180309b1b66ef3b8eaccca70ad69be8e0729a1",
        )
        encoded = json.dumps(document)
        self.assertNotIn("shipped_file_hash", encoded)
        self.assertNotIn("source_archive", encoded)
        self.assertNotIn('"owner"', encoded)
        for row in document["paths"]:
            self.assertEqual(row["byte_provenance"], "not-established")
            self.assertEqual(row["runtime_reachability"], "not-established")
            self.assertFalse(row["link_followed"])
            self.assertNotIn("selected_package", row)
            self.assertNotIn("owner", row)

    def test_paths_have_the_expected_outcomes(self):
        rows = _by_path(self.document)
        self.assertEqual(
            set(rows),
            {
                "etc/overlay-only.conf",
                "etc/replaced.conf",
                "usr/bin/host-looking",
                "usr/bin/kept",
                "usr/bin/removed",
                "usr/bin/unknown-pkg",
                "usr/lib/escaped",
                "usr/lib/libdemo.so",
                "usr/lib/zlyme-armhf/libexpat.so.1",
                "usr/share/demo/my file.txt",
                "usr/share/demo/note, one.txt",
                "usr/share/demo/名前.txt",
            },
        )
        kept = rows["usr/bin/kept"]
        self.assertEqual(kept["outcome"], "present-in-both")
        self.assertEqual(kept["attribution"], "single-package")
        self.assertEqual(kept["packages"][0]["name"], "pkg-kept")
        self.assertEqual(kept["packages"][0]["installation_records"], 2)
        self.assertEqual(kept["packages"][0]["configured_license"]["value"], "MIT")
        self.assertFalse(kept["packages"][0]["configured_license"]["applies_to_shipped_bytes"])
        replaced = rows["etc/replaced.conf"]
        self.assertEqual(replaced["outcome"], "present-in-both")
        self.assertEqual(replaced["attribution"], "multiple-packages")
        self.assertEqual(
            [item["name"] for item in replaced["packages"]],
            ["pkg-new", "pkg-old"],
        )
        licenses = {
            item["name"]: item["configured_license"]["value"] for item in replaced["packages"]
        }
        self.assertEqual(licenses["pkg-old"], PRELOADER_LICENSE)
        self.assertEqual(licenses["pkg-new"], PORTMASTER_LICENSE)
        self.assertNotIn("configured_license", replaced)
        removed = rows["usr/bin/removed"]
        self.assertEqual(removed["outcome"], "install-only")
        self.assertIsNone(removed["rootfs_kind"])
        self.assertEqual(removed["evidence"], ["target-package-installation-list"])
        overlay = rows["etc/overlay-only.conf"]
        self.assertEqual(overlay["outcome"], "rootfs-only")
        self.assertEqual(overlay["attribution"], "not-established")
        self.assertEqual(overlay["packages"], [])
        self.assertEqual(overlay["evidence"], ["rootfs-path-list"])

    def test_special_paths_are_not_rewritten_or_followed(self):
        rows = _by_path(self.document)
        link = rows["usr/lib/libdemo.so"]
        self.assertEqual(link["rootfs_kind"], "l")
        self.assertEqual(link["link_target"], "libdemo.so.1")
        self.assertTrue(link["link_targets_agree"])
        self.assertFalse(link["link_followed"])
        escaped = rows["usr/lib/escaped"]
        self.assertEqual(escaped["link_target"], "../../outside/secret")
        self.assertNotIn("outside/secret", rows)
        self.assertEqual(rows["usr/share/demo/my file.txt"]["outcome"], "present-in-both")
        self.assertEqual(rows["usr/share/demo/名前.txt"]["outcome"], "present-in-both")
        comma = rows["usr/share/demo/note, one.txt"]
        self.assertEqual(comma["outcome"], "present-in-both")
        self.assertEqual([item["name"] for item in comma["packages"]], ["pkg-comma"])

    def test_armhf_runtime_does_not_invent_an_upstream_package(self):
        row = _by_path(self.document)["usr/lib/zlyme-armhf/libexpat.so.1"]
        self.assertEqual(len(row["packages"]), 1)
        package = row["packages"][0]
        self.assertEqual(package["name"], "zlyme-armhf-runtime")
        self.assertEqual(package["upstream_package"], "not-established")
        self.assertNotIn("libexpat", [item["name"] for item in row["packages"]])
        self.assertNotIn("expat", json.dumps(package))

    def test_unmatched_and_host_records_are_not_runtime_components(self):
        rows = _by_path(self.document)
        unknown = rows["usr/bin/unknown-pkg"]["packages"][0]
        self.assertEqual(unknown["configured_name_status"], "unmatched")
        self.assertNotIn("configured_license", unknown)
        self.assertEqual(unknown["shipped_runtime_component"], "not-established")
        host = rows["usr/bin/host-looking"]["packages"][0]
        self.assertEqual(host["configured_runtime_role"], "host-build")
        self.assertIs(host["shipped_runtime_component"], False)
        self.assertEqual(self.document["unmatched_package_names"], ["not-configured"])

    def test_malformed_entries_do_not_become_paths(self):
        reasons = {(row["source"], row["reason"]) for row in self.document["rejected"]}
        self.assertIn(("file-list", "path-component"), reasons)
        self.assertIn(("file-list", "missing-comma"), reasons)
        self.assertIn(("file-list", "package-name"), reasons)
        self.assertIn(("file-list", "path-empty"), reasons)
        self.assertIn(("rootfs-list", "path-component"), reasons)
        self.assertIn(("rootfs-list", "path-absolute"), reasons)
        self.assertIn(("rootfs-list", "rootfs-record"), reasons)
        encoded_paths = "\n".join(row["path"] for row in self.document["paths"])
        self.assertNotIn("etc/passwd", encoded_paths)
        self.assertNotIn("usr/bin/x", encoded_paths)
        self.assertNotIn("usr/bin/nope", encoded_paths)
        self.assertEqual(self.document["counts"]["rejected"], len(self.document["rejected"]))
        self.assertGreater(self.document["counts"]["rejected"], 0)

    def test_build_identifiers_are_not_silently_joined(self):
        mismatched = _report(self.mod, "build-a", "build-b", "build-a")
        self.assertEqual(mismatched["supplied_build_relation"], "mismatched")
        self.assertFalse(mismatched["release_specific_claim"])
        self.assertFalse(mismatched["build_observed"])
        self.assertEqual(mismatched["configured_relation"], "unverified")
        matched = _report(self.mod, "build-a", "build-a", "build-a")
        self.assertEqual(matched["supplied_build_relation"], "matched")
        self.assertTrue(matched["release_specific_claim"])
        self.assertFalse(matched["build_observed"])
        self.assertEqual(matched["byte_provenance"], "not-established")
        self.assertEqual(matched["configured_relation"], "matched")
        withheld = _report(self.mod, "build-a", "build-a", "other-build")
        self.assertEqual(withheld["configured_relation"], "mismatched")
        kept = _by_path(withheld)["usr/bin/kept"]["packages"][0]
        self.assertEqual(kept["configured_name_status"], "matched")
        self.assertNotIn("configured_license", kept)
        self.assertNotIn("configured_runtime_role", kept)
        self.assertEqual(kept["shipped_runtime_component"], "not-established")

    def test_ambiguous_configured_names_do_not_select_a_license(self):
        inventory = {
            "packages": [
                {
                    "buildroot_name": "pkg-kept",
                    "configuration": "product",
                    "licenses": {"status": "resolved", "value": "MIT"},
                    "runtime_role": "target-configured",
                },
                {
                    "buildroot_name": "pkg-kept",
                    "configuration": "product",
                    "licenses": {"status": "resolved", "value": "GPL-2.0-only"},
                    "runtime_role": "target-configured",
                },
            ],
            "schema": "zlyme-configured-package-inventory/1",
        }
        document = self.mod.reconcile(
            b"pkg-kept,./usr/bin/kept\n",
            b"schema=zlyme-rootfs-path-list/1\nf\tusr/bin/kept\n",
            "target",
            "",
            "",
            inventory,
            "product",
            "",
            {},
        )
        package = document["paths"][0]["packages"][0]
        self.assertEqual(package["configured_name_status"], "ambiguous")
        self.assertNotIn("configured_license", package)

    def test_control_bytes_and_numeric_names_keep_their_records(self):
        broken = self.mod.reconcile(
            b"pkg,./usr/bin/cr\rname\n",
            b"schema=zlyme-rootfs-path-list/1\nf\tusr/bin/cr\rname\n",
            "target",
            "",
            "",
            None,
            None,
            "",
            {},
        )
        self.assertEqual(broken["paths"], [])
        self.assertIn("line-break", {row["reason"] for row in broken["rejected"]})
        numeric = self.mod.reconcile(
            b"4th,./usr/bin/kept\n18xx-ti-utils,./usr/bin/other\n",
            b"schema=zlyme-rootfs-path-list/1\nf\tusr/bin/kept\nf\tusr/bin/other\n",
            "target",
            "",
            "",
            None,
            None,
            "",
            {},
        )
        names = {
            row["path"]: [item["name"] for item in row["packages"]] for row in numeric["paths"]
        }
        self.assertEqual(names["usr/bin/kept"], ["4th"])
        self.assertEqual(names["usr/bin/other"], ["18xx-ti-utils"])
        self.assertEqual(numeric["rejected"], [])

    def test_other_namespaces_and_unsafe_paths_are_rejected(self):
        with self.assertRaises(self.mod.ReconcileError):
            self.mod.reconcile(b"pkg,./usr/bin/a\n", b"schema=zlyme-rootfs-path-list/1\n", "host", "", "", None, None, "", {})
        with self.assertRaises(self.mod.ReconcileError):
            self.mod.reconcile(b"pkg,./usr/bin/a\n", b"not a path list\n", "target", "", "", None, None, "", {})
        with self.assertRaises(self.mod.ReconcileError):
            self.mod.reconcile(
                b"pkg,./usr/bin/a\n",
                b"schema=zlyme-rootfs-path-list/1\n",
                "images",
                "",
                "",
                None,
                None,
                "",
                {},
            )

    def test_command_preserves_inputs_and_is_deterministic(self):
        with tempfile.TemporaryDirectory(prefix="zlyme-rootfs-reconcile-") as temporary:
            work = Path(temporary)
            file_list = work / "packages-file-list.txt"
            rootfs_list = work / "rootfs-paths.txt"
            configured = work / "configured.json"
            output = work / "reconciliation.json"
            file_list.write_bytes(_bytes("packages-file-list.txt"))
            rootfs_list.write_bytes(_bytes("rootfs-paths.txt"))
            configured.write_bytes(_bytes("configured.json"))
            before = file_list.read_bytes()
            first = subprocess.run(
                [
                    sys.executable,
                    str(TOOL),
                    "--namespace",
                    "target",
                    "--file-list",
                    str(file_list),
                    "--rootfs-list",
                    str(rootfs_list),
                    "--configured",
                    str(configured),
                    "--configuration",
                    "product",
                    "--output",
                    str(output),
                ],
                check=False,
                cwd=work,
                capture_output=True,
                text=True,
            )
            self.assertEqual(first.returncode, 0, first.stderr)
            self.assertEqual(file_list.read_bytes(), before)
            second_path = work / "again.json"
            second = subprocess.run(
                [
                    sys.executable,
                    str(TOOL),
                    "--namespace",
                    "target",
                    "--file-list",
                    str(file_list),
                    "--rootfs-list",
                    str(rootfs_list),
                    "--configured",
                    str(configured),
                    "--configuration",
                    "product",
                    "--output",
                    str(second_path),
                ],
                check=False,
                cwd=work,
                capture_output=True,
                text=True,
            )
            self.assertEqual(second.returncode, 0, second.stderr)
            self.assertEqual(output.read_bytes(), second_path.read_bytes())
            report = json.loads(output.read_text(encoding="utf-8"))
            self.assertEqual(
                report["inputs"]["file_list_sha256"],
                hashlib.sha256(before).hexdigest(),
            )
            linked = work / "linked-list.txt"
            os.link(file_list, linked)
            linked_out = work / "from-link.json"
            denied = subprocess.run(
                [
                    sys.executable,
                    str(TOOL),
                    "--namespace",
                    "host",
                    "--file-list",
                    str(file_list),
                    "--rootfs-list",
                    str(rootfs_list),
                    "--output",
                    str(linked_out),
                ],
                check=False,
                cwd=work,
                capture_output=True,
                text=True,
            )
            self.assertEqual(denied.returncode, 1)
            self.assertFalse(linked_out.exists())
            self.assertIn("target", denied.stderr)
            alias = work / "alias.json"
            os.link(file_list, alias)
            overwritten = subprocess.run(
                [
                    sys.executable,
                    str(TOOL),
                    "--namespace",
                    "target",
                    "--file-list",
                    str(file_list),
                    "--rootfs-list",
                    str(rootfs_list),
                    "--output",
                    str(alias),
                ],
                check=False,
                cwd=work,
                capture_output=True,
                text=True,
            )
            self.assertEqual(overwritten.returncode, 1)
            self.assertEqual(file_list.read_bytes(), before)
            self.assertEqual(alias.read_bytes(), before)
            source_link = work / "list-link.txt"
            os.symlink(file_list, source_link)
            followed = subprocess.run(
                [
                    sys.executable,
                    str(TOOL),
                    "--namespace",
                    "target",
                    "--file-list",
                    str(source_link),
                    "--rootfs-list",
                    str(rootfs_list),
                    "--output",
                    str(work / "followed.json"),
                ],
                check=False,
                cwd=work,
                capture_output=True,
                text=True,
            )
            self.assertEqual(followed.returncode, 1)
            self.assertFalse((work / "followed.json").exists())


if __name__ == "__main__":
    unittest.main()
