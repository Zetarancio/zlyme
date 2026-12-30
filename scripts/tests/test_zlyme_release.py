#!/usr/bin/env python3
import importlib.util
import io
import json
import os
import signal
import subprocess
import sys
import tarfile
import tempfile
import time
import unittest
from unittest import mock

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "scripts"))
import zlyme_release as rel  # noqa: E402


def _load_github_release():
    path = os.path.join(
        ROOT, "package", "system", "nextui", "zlyme", "github-release.py"
    )
    spec = importlib.util.spec_from_file_location("github_release", path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


class VersionTests(unittest.TestCase):
    def test_baseline_and_point(self):
        self.assertEqual(rel.parse_version("zlyme43"), (43, None))
        self.assertTrue(rel.is_baseline("zlyme43"))
        self.assertEqual(rel.parse_version("zlyme43.1"), (43, 1))
        self.assertEqual(rel.parse_version("zlyme43.12"), (43, 12))
        self.assertFalse(rel.is_baseline("zlyme43.12"))

    def test_reject(self):
        for bad in ("zlyme43.0", "zlyme43.", "43", "zlyme43-beta", "zlyme43.1.2", ""):
            with self.assertRaises(rel.ReleaseError):
                rel.parse_version(bad)

    def test_eligible_history(self):
        published = [
            "zlyme43",
            "zlyme43.1",
            "zlyme43.5",
            "zlyme43.6",
            "zlyme43.7",
            "zlyme44",
            "not-a-version",
        ]
        self.assertEqual(rel.eligible_base_versions("zlyme43", published), [])
        self.assertEqual(
            rel.eligible_base_versions("zlyme43.8", published),
            ["zlyme43", "zlyme43.5", "zlyme43.6", "zlyme43.7"],
        )
        self.assertEqual(
            rel.eligible_base_versions("zlyme43.2", ["zlyme43", "zlyme43.1"]),
            ["zlyme43", "zlyme43.1"],
        )

    def test_zlyme44_6_point_release_bases(self):
        published = [
            "zlyme44",
            "zlyme44.2",
            "zlyme44.3",
            "zlyme44.4",
            "zlyme44.5",
        ]
        self.assertFalse(rel.is_baseline("zlyme44.6"))
        try:
            rel.parse_version("zlyme21-dev")
        except rel.ReleaseError:
            pass
        else:
            self.fail("development identity was accepted as a release version")
        self.assertEqual(rel.eligible_base_versions("zlyme44", published), [])
        self.assertEqual(
            rel.eligible_base_versions("zlyme44.6", published),
            ["zlyme44", "zlyme44.3", "zlyme44.4", "zlyme44.5"],
        )
        self.assertFalse(rel.under_cutoff(70, 100))

    def test_installed_hash_selects_transport(self):
        published_root = "a" * 64
        diagnostic_root = "b" * 64
        manifest = {
            "schema": 1,
            "device": "my355",
            "version": "zlyme44.6",
            "source_sha": "abc",
            "root": {"sha256": "e" * 64, "size": 20},
            "full": {"file": "full.tar", "sha256": "d" * 64, "size": 100},
            "deltas": [
                {
                    "from_version": "zlyme44.5",
                    "from_sha256": published_root,
                    "file": "delta-44.5.tar",
                    "sha256": "c" * 64,
                    "size": 10,
                }
            ],
        }
        kind, chosen = rel.choose_transport(manifest, published_root)
        self.assertEqual((kind, chosen["file"]), ("delta", "delta-44.5.tar"))
        kind, chosen = rel.choose_transport(manifest, diagnostic_root)
        self.assertEqual((kind, chosen["file"]), ("full", "full.tar"))
        kind, chosen = rel.choose_transport(manifest, "zlyme44.5")
        self.assertEqual(kind, "full")
        missing = dict(manifest)
        missing["deltas"] = []
        kind, chosen = rel.choose_transport(missing, published_root)
        self.assertEqual(kind, "full")
        invalid = dict(manifest)
        invalid["deltas"] = [
            {
                "from_version": "zlyme44.5",
                "from_sha256": "short",
                "file": "delta-44.5.tar",
                "sha256": "c" * 64,
                "size": 10,
            }
        ]
        with self.assertRaises(rel.ReleaseError):
            rel.choose_transport(invalid, published_root)
        gh = _load_github_release()
        kind, chosen = gh.choose_transport(manifest, published_root)
        self.assertEqual(kind, "delta")
        kind, chosen = gh.choose_transport(manifest, diagnostic_root)
        self.assertEqual(kind, "full")
        kind, chosen = gh.choose_transport(manifest, "zlyme44.5")
        self.assertEqual(kind, "full")

    def test_cutoff(self):
        self.assertTrue(rel.under_cutoff(69, 100))
        self.assertFalse(rel.under_cutoff(70, 100))
        self.assertFalse(rel.under_cutoff(90, 100))


class ManifestTests(unittest.TestCase):
    def setUp(self):
        self.manifest = {
            "schema": 1,
            "device": "my355",
            "version": "zlyme43.1",
            "source_sha": "abc",
            "root": {"sha256": "a" * 64, "size": 10},
            "full": {"file": "full.tar", "sha256": "b" * 64, "size": 100},
            "deltas": [
                {
                    "from_version": "zlyme43",
                    "from_sha256": "c" * 64,
                    "file": "delta-big.tar",
                    "sha256": "d" * 64,
                    "size": 40,
                },
                {
                    "from_version": "zlyme43",
                    "from_sha256": "e" * 64,
                    "file": "delta-small.tar",
                    "sha256": "f" * 64,
                    "size": 10,
                },
            ],
        }

    def test_exact_hash_selects_smallest_delta(self):
        kind, chosen = rel.choose_transport(self.manifest, "e" * 64)
        self.assertEqual(kind, "delta")
        self.assertEqual(chosen["file"], "delta-small.tar")

    def test_other_hash_selects_full(self):
        kind, chosen = rel.choose_transport(self.manifest, "1" * 64)
        self.assertEqual(kind, "full")
        self.assertEqual(chosen["file"], "full.tar")

    def test_github_helper_matches(self):
        gh = _load_github_release()
        gh._UPDATE_PREFIX["v"] = "zlyme-my355-"
        self.assertTrue(gh.manifest_ok(self.manifest))
        kind, chosen = gh.choose_transport(self.manifest, "c" * 64)
        self.assertEqual(kind, "delta")
        self.assertEqual(chosen["file"], "delta-big.tar")
        kind, chosen = gh.choose_transport(self.manifest, "0" * 64)
        self.assertEqual(kind, "full")
        self.assertTrue(gh.is_legacy_full_tar("zlyme-my355-20260930-abc.tar"))
        self.assertFalse(gh.is_legacy_full_tar("zlyme-my355-delta-zlyme43.tar"))
        self.assertFalse(
            gh.is_legacy_full_tar(
                "zlyme-my355-delta-zlyme43-0123456789ab.tar"
            )
        )


class NativePreviewTests(unittest.TestCase):
    def setUp(self):
        self.gh = _load_github_release()
        self.gh._UPDATE_PREFIX["v"] = "zlyme-my355-"
        self.root = "a" * 64
        self.tar = {"name": "zlyme-my355-test.tar", "size": 1048576,
                    "browser_download_url": "https://example.invalid/zlyme-my355-test.tar"}
        self.sidecar = {"name": self.tar["name"] + ".sha256",
                        "browser_download_url": "https://example.invalid/zlyme-my355-test.tar.sha256"}
        self.rel = {"name": "zlyme45\nOK=0", "tag_name": "zlyme-test",
                    "draft": False, "prerelease": False,
                    "body": "Hello\nNOTE=fake\n" + "long " * 1200,
                    "assets": [self.tar, self.sidecar]}

    def tearDown(self):
        pass

    def test_records_are_bounded_and_not_a_queue(self):
        out = self.gh.native_preview_records(self.rel, self.tar, self.sidecar, {},
                                             "releases", "zlyme44.6", self.root)
        self.assertEqual(out[0], "OK=1")
        self.assertNotIn("OK=0", out)
        self.assertIn("NAME=zlyme45 OK=0", out)
        self.assertIn("NOTES_STATUS=truncated", out)
        self.assertEqual(sum(s.startswith("NOTE=") for s in out), 120)
        self.assertFalse(any("URL=" in s or "TOKEN=" in s for s in out))
        with self.assertRaises(ValueError):
            self.gh.native_preview_records(self.rel, self.tar, {"name": "wrong.sha256"}, {},
                                           "releases", "zlyme44.6", self.root)
        with self.assertRaises(ValueError):
            self.gh.native_preview_records(dict(self.rel, prerelease=True), self.tar, self.sidecar, {},
                                           "releases", "zlyme44.6", self.root)

    def test_native_check_private_workspace(self):
        old_stage = self.gh.STAGEDIR
        selection = tempfile.mkdtemp()
        self.gh.SELECTION_FILE = os.path.join(selection, "selection")
        paths = []

        digest = "c" * 64

        def fetch(url, dest, token=""):
            self.assertEqual(token, "")
            self.assertNotEqual(os.path.dirname(dest), old_stage)
            paths.append(dest)
            if url.startswith("https://api.github.com/"):
                with open(dest, "w", encoding="utf-8") as handle:
                    json.dump(self.rel, handle)
                return "200", ""
            self.assertEqual(url, self.sidecar["browser_download_url"])
            with open(dest, "w", encoding="utf-8") as handle:
                handle.write(digest + "  zlyme-my355-test.tar\n")
            return "200", ""

        with mock.patch.object(self.gh, "read_one", return_value="Zetarancio/zlyme"), \
             mock.patch.object(self.gh, "http_get", side_effect=fetch), \
             mock.patch.object(self.gh, "installed_root_sha", return_value=self.root), \
             mock.patch.object(self.gh, "installed_version_text", return_value="zlyme44.6"):
            records = self.gh.native_check("releases")
        self.assertIn("OK=1", records)
        self.assertIn("KIND=full", records)
        self.assertEqual(self.gh.STAGEDIR, old_stage)
        self.assertFalse(self.gh._NATIVE_PREVIEW)
        self.assertTrue(paths)
        self.assertFalse(any(os.path.exists(p) for p in paths))
        self.assertTrue(os.path.isfile(self.gh.SELECTION_FILE))
        selected = self.gh.read_selection()
        self.assertEqual(selected["TAR_NAME"], self.tar["name"])
        self.assertEqual(selected["TAR_SHA256"], digest)
        with open(self.gh.SELECTION_FILE, encoding="utf-8") as handle:
            self.assertNotIn("TOKEN", handle.read())

    def bind_notes(self, body):
        """Write a selection for one release body and return its display records."""
        self.gh.SELECTION_FILE = os.path.join(tempfile.mkdtemp(), "selection")
        rel = dict(self.rel, body=body)
        extra = {"TAR_SHA256": "c" * 64}
        records = self.gh.native_preview_records(rel, self.tar, self.sidecar, extra,
                                                 "releases", "zlyme44.6", self.root)
        self.gh.write_selection(rel, self.tar, self.sidecar, extra, "releases", self.root, records)
        return records

    def test_selection_keeps_the_checked_notes(self):
        body = "# Title\n\n**Bold** and `code`.\n" + "word " * 40 + "\nÉlan \U0001f3ae\n"
        checked = [line for line in self.bind_notes(body) if line.startswith("NOTE=")]
        shown = self.gh.native_selection_records()
        self.assertEqual([line for line in shown if line.startswith("NOTE=")], checked)
        self.assertIn("NOTES_STATUS=present", shown)
        self.assertIn("NOTE=Title", shown)
        self.assertIn("NOTE=Bold and code.", shown)
        self.assertTrue(all(len(line) <= len("NOTE=") + self.gh.NOTE_COLUMNS for line in checked))

    def test_selection_notes_are_bounded(self):
        # Every character is escaped in the file, which is its largest form.
        self.bind_notes(("\U0001f3ae" * 39 + "\n") * 400)
        shown = self.gh.native_selection_records()
        self.assertIn("NOTES_STATUS=truncated", shown)
        self.assertEqual(sum(line.startswith("NOTE=") for line in shown), self.gh.NOTE_LINES)
        self.bind_notes("")
        self.assertIn("NOTES_STATUS=empty", self.gh.native_selection_records())

    def test_damaged_notes_do_not_block_the_selection(self):
        for damage in ("NOTES=[1]", "NOTES={", 'NOTES=["bad\\u0007"]', "NOTES=[]", 'NOTES=["' + "x" * 200 + '"]'):
            self.bind_notes("One line")
            with open(self.gh.SELECTION_FILE, encoding="utf-8") as handle:
                lines = handle.read().splitlines()
            with open(self.gh.SELECTION_FILE, "w", encoding="utf-8") as handle:
                handle.write("\n".join(damage if line.startswith("NOTES=") else line for line in lines) + "\n")
            shown = self.gh.native_selection_records()
            self.assertIn("OK=1", shown, damage)
            self.assertIn("NOTES_STATUS=unavailable", shown, damage)
            self.assertFalse(any(line.startswith("NOTE=") for line in shown), damage)

    def test_release_repo_name_is_bounded(self):
        self.assertTrue(self.gh.release_repo_ok("Zetarancio/zlyme"))
        self.assertFalse(self.gh.release_repo_ok("owner/repo"))
        self.assertFalse(self.gh.release_repo_ok("bad repo/zlyme"))
        self.assertFalse(self.gh.release_repo_ok("Zetarancio/" + ("a" * 101)))
        self.assertTrue(self.gh.release_repo_ok("-" * 80 + "/zlyme"))
        self.assertFalse(self.gh.release_repo_ok("Zetarancio/zlyme/extra"))
        self.assertFalse(self.gh.release_repo_ok("Zétarancio/zlyme"))

    def test_native_tls_and_failed_transfer(self):
        self.gh._NATIVE_PREVIEW = True
        with mock.patch.object(self.gh.os.path, "isfile", return_value=False), \
             mock.patch.object(self.gh, "proxy_curl_args", return_value=["--noproxy", "*"]):
            args = self.gh.curl_meta()
        self.assertEqual(args[:2], ["curl", "--disable"])
        self.assertNotIn("--insecure", args)
        self.assertEqual(args[args.index("--proto-redir") + 1], "=https")
        with mock.patch.object(self.gh, "curl_meta", return_value=["curl"]), \
             mock.patch.object(self.gh.subprocess, "run",
                               return_value=mock.Mock(returncode=63, stdout="200", stderr="too large")):
            self.assertEqual(self.gh.http_get("https://example.invalid", "/tmp/unused")[0], "000")


class DeltaRoundTripTests(unittest.TestCase):
    def test_round_trip_and_wrong_base(self):
        directory = tempfile.mkdtemp()
        old = os.path.join(directory, "old")
        new = os.path.join(directory, "new")
        patch = os.path.join(directory, "patch.zst")
        wrong = os.path.join(directory, "wrong")
        with open(old, "wb") as handle:
            handle.write(b"old-base-content-aaaa\n")
        with open(new, "wb") as handle:
            handle.write(b"old-base-content-aaaa\nnew-line\n")
        with open(wrong, "wb") as handle:
            handle.write(b"different-base\n")
        rel.zstd_patch(old, new, patch)
        self.assertTrue(rel.round_trip_ok(old, new, patch))
        seen = {}

        def fake_run(cmd, capture_output=False):
            seen["cmd"] = list(cmd)

            class Result:
                returncode = 0

            return Result()

        original = rel.subprocess.run
        rel.subprocess.run = fake_run
        try:
            self.assertEqual(rel.zstd_apply(old, patch, os.path.join(directory, "unused")), 0)
        finally:
            rel.subprocess.run = original
        self.assertEqual(
            seen["cmd"][:4],
            ["zstd", "-d", "--memory=2048MB", "--mmap-dict"],
        )
        decoded = os.path.join(directory, "bad")
        self.assertNotEqual(rel.zstd_apply(wrong, patch, decoded), 0)
        self.assertFalse(os.path.exists(decoded) and os.path.getsize(decoded) == os.path.getsize(new))

    def test_delta_tar_members(self):
        directory = tempfile.mkdtemp()
        old = os.path.join(directory, "old")
        new = os.path.join(directory, "new")
        full = os.path.join(directory, "full.tar")
        delta = os.path.join(directory, "delta.tar")
        with open(old, "wb") as handle:
            handle.write(b"root-v1")
        with open(new, "wb") as handle:
            handle.write(b"root-v1-plus")
        stage = os.path.join(directory, "stage")
        os.makedirs(os.path.join(stage, "overlays"))
        os.makedirs(os.path.join(stage, "extlinux"))
        for name, body in (
            ("zlyme", b"root-v1-plus"),
            ("Image.gz", b"kernel"),
            ("rk3566-miyoo-flip.dtb", b"dtb"),
            ("idbloader.img", b"idb"),
            ("u-boot.itb", b"itb"),
            ("VERSION", b"abc\n20260930\n"),
            ("pre-update.sh", b"#!/bin/sh\n"),
            ("post-update.sh", b"#!/bin/sh\n"),
            ("splash.anim", b"splash"),
        ):
            with open(os.path.join(stage, name), "wb") as handle:
                handle.write(body)
        with open(os.path.join(stage, "overlays", "x.dtbo"), "wb") as handle:
            handle.write(b"dtbo")
        with tarfile.open(full, "w:") as archive:
            for name in os.listdir(stage):
                archive.add(os.path.join(stage, name), arcname=name)
        fields = {
            "TYPE": "delta",
            "SCHEMA": "1",
            "DEVICE": "my355",
            "FROM_VERSION": "zlyme43",
            "TARGET_VERSION": "zlyme43.1",
            "BASE_SHA256": rel.sha256_file(old),
            "TARGET_SHA256": rel.sha256_file(new),
            "TARGET_SIZE": str(os.path.getsize(new)),
            "PATCH": "zlyme.patch.zst",
        }
        rel.build_delta_tar(full, old, new, delta, fields)
        with tarfile.open(delta, "r:") as archive:
            names = set(archive.getnames())
        self.assertIn("DELTA-MANIFEST", names)
        self.assertIn("zlyme.patch.zst", names)
        self.assertNotIn("zlyme", names)
        self.assertIn("Image.gz", names)
        text = archive_member(delta, "DELTA-MANIFEST")
        parsed = rel.parse_delta_manifest_text(text)
        self.assertEqual(parsed["BASE_SHA256"], fields["BASE_SHA256"])
        with self.assertRaises(rel.ReleaseError):
            rel.parse_delta_manifest_text(text + "EVIL=$(reboot)\n")


class ReleaseWriterTests(unittest.TestCase):
    def _images(self, directory, root):
        stage = os.path.join(directory, "stage")
        os.makedirs(stage)
        with open(os.path.join(stage, "zlyme"), "wb") as handle:
            handle.write(root)
        with open(os.path.join(stage, "Image.gz"), "wb") as handle:
            handle.write(b"kernel")
        with open(os.path.join(stage, "VERSION"), "wb") as handle:
            handle.write(b"v\n")
        images = os.path.join(directory, "images")
        os.makedirs(images)
        full = os.path.join(images, "zlyme-my355-full.tar")
        with tarfile.open(full, "w:") as archive:
            for name in os.listdir(stage):
                archive.add(os.path.join(stage, name), arcname=name)
        return images

    def test_baseline_writes_no_deltas(self):
        spec = importlib.util.spec_from_file_location(
            "make_release_deltas",
            os.path.join(ROOT, "scripts", "make-release-deltas.py"),
        )
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
        directory = tempfile.mkdtemp()
        images = self._images(directory, b"baseline-root-bytes\n")
        module._write_release(images, "zlyme43", "abc123", bases=[{"unused": True}])
        with open(os.path.join(images, "release-manifest.json"), "r", encoding="utf-8") as handle:
            data = json_load(handle)
        self.assertEqual(data["deltas"], [])
        self.assertFalse(any(name.startswith("zlyme-my355-delta-") for name in os.listdir(images)))

    def _bases(self, directory, old):
        old_path = os.path.join(directory, "old")
        with open(old_path, "wb") as handle:
            handle.write(old)
        return [
            {
                "version": "zlyme43",
                "root_path": old_path,
                "root_sha256": rel.sha256_file(old_path),
            }
        ]

    def test_point_omits_delta_at_cutoff(self):
        spec = importlib.util.spec_from_file_location(
            "make_release_deltas_omit",
            os.path.join(ROOT, "scripts", "make-release-deltas.py"),
        )
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
        directory = tempfile.mkdtemp()
        images = self._images(directory, b"tiny-new\n")
        module._write_release(images, "zlyme43.1", "abc123", self._bases(directory, b"tiny-old\n"))
        with open(os.path.join(images, "release-manifest.json"), "r", encoding="utf-8") as handle:
            data = json_load(handle)
        self.assertEqual(data["deltas"], [])
        self.assertFalse(any("-delta-" in name and name.endswith(".tar") for name in os.listdir(images)))

    def test_point_publishes_a_small_delta(self):
        spec = importlib.util.spec_from_file_location(
            "make_release_deltas_keep",
            os.path.join(ROOT, "scripts", "make-release-deltas.py"),
        )
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
        directory = tempfile.mkdtemp()
        images = self._images(directory, b"A" * 200000 + b"new\n")
        bases = self._bases(directory, b"A" * 200000 + b"old\n")
        module._write_release(images, "zlyme43.1", "abc123", bases)
        with open(os.path.join(images, "release-manifest.json"), "r", encoding="utf-8") as handle:
            data = json_load(handle)
        self.assertEqual(len(data["deltas"]), 1)
        self.assertEqual(data["deltas"][0]["from_version"], "zlyme43")
        self.assertEqual(data["deltas"][0]["from_sha256"], bases[0]["root_sha256"])
        self.assertLess(data["deltas"][0]["size"], int(data["full"]["size"] * rel.DELTA_SIZE_RATIO))
        self.assertIn(bases[0]["root_sha256"][:12], data["deltas"][0]["file"])

    def test_same_version_distinct_roots_do_not_overwrite(self):
        spec = importlib.util.spec_from_file_location(
            "make_release_deltas_roots",
            os.path.join(ROOT, "scripts", "make-release-deltas.py"),
        )
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
        directory = tempfile.mkdtemp()
        images = self._images(directory, b"A" * 200000 + b"target\n")
        old_a = b"A" * 200000 + b"base-a\n"
        old_b = b"A" * 200000 + b"base-b\n"
        path_a = os.path.join(directory, "old-a")
        path_b = os.path.join(directory, "old-b")
        path_a_copy = os.path.join(directory, "old-a-copy")
        for path, body in ((path_a, old_a), (path_b, old_b), (path_a_copy, old_a)):
            with open(path, "wb") as handle:
                handle.write(body)
        bases = [
            {"version": "zlyme43", "root_path": path_a, "root_sha256": rel.sha256_file(path_a)},
            {"version": "zlyme43", "root_path": path_b, "root_sha256": rel.sha256_file(path_b)},
            {"version": "zlyme43", "root_path": path_a_copy, "root_sha256": rel.sha256_file(path_a_copy)},
        ]
        module._write_release(images, "zlyme43.1", "abc123", bases)
        with open(os.path.join(images, "release-manifest.json"), "r", encoding="utf-8") as handle:
            data = json_load(handle)
        self.assertEqual(len(data["deltas"]), 2)
        by_sha = {item["from_sha256"]: item for item in data["deltas"]}
        self.assertEqual(set(by_sha), {bases[0]["root_sha256"], bases[1]["root_sha256"]})
        names = [item["file"] for item in data["deltas"]]
        self.assertEqual(len(set(names)), 2)
        for base in bases[:2]:
            entry = by_sha[base["root_sha256"]]
            self.assertEqual(entry["from_version"], "zlyme43")
            self.assertIn(base["root_sha256"][:12], entry["file"])
            self.assertTrue(entry["file"].startswith("zlyme-my355-delta-zlyme43-"))
            self.assertTrue(os.path.isfile(os.path.join(images, entry["file"])))
            kind, chosen = rel.choose_transport(data, base["root_sha256"])
            self.assertEqual(kind, "delta")
            self.assertEqual(chosen["from_sha256"], base["root_sha256"])
            self.assertEqual(chosen["file"], entry["file"])


class NativeDownloadTests(unittest.TestCase):
    def setUp(self):
        self.gh = _load_github_release()
        self.gh._UPDATE_PREFIX["v"] = "zlyme-my355-"
        self.work = tempfile.mkdtemp()
        self.stage = os.path.join(self.work, "stage")
        os.makedirs(self.stage)
        self.gh.SELECTION_FILE = os.path.join(self.work, "selection")
        self.gh.PROGRESS_FILE = os.path.join(self.work, "progress")
        self.gh.STAGEDIR = self.stage
        self.gh.INSTALLED_VERSION_OVERRIDE = "zlyme44.6"
        self.gh.INSTALLED_ROOT_OVERRIDE = "a" * 64
        self.gh.DEVICE_DTB_OVERRIDE = "rk3566-miyoo-flip.dtb"
        self.gh.BATTERY_FILE = os.path.join(self.work, "capacity")
        self.gh.POWER_SUPPLY_ROOT = os.path.join(self.work, "power")
        os.makedirs(self.gh.POWER_SUPPLY_ROOT)
        with open(self.gh.BATTERY_FILE, "w", encoding="utf-8") as handle:
            handle.write("80\n")
        self.queue_status_fail = False
        self.queued_flag = os.path.join(self.work, "queued")
        real_run = self.gh.subprocess.run

        def fake_run(cmd, *args, **kwargs):
            if isinstance(cmd, (list, tuple)) and cmd and cmd[0] == "/usr/sbin/zlyme-update":
                return self._update_helper(cmd)
            return real_run(cmd, *args, **kwargs)

        self._run_patch = mock.patch.object(self.gh.subprocess, "run", side_effect=fake_run)
        self._run_patch.start()
        self.payload = os.path.join(self.work, "payload.tar")
        self.write_payload("zlyme45\n")
        digest = self.gh.sha256_file(self.payload)
        self.sha = os.path.join(self.work, "payload.sha256")
        with open(self.sha, "w", encoding="utf-8") as handle:
            handle.write(digest + "  zlyme-my355-test.tar\n")
        self.size = os.path.getsize(self.payload)
        self.queue_log = os.path.join(self.work, "queue.log")
        self.write_selection()

    def _update_helper(self, cmd):
        class Result:
            def __init__(self, returncode, stdout="", stderr=""):
                self.returncode = returncode
                self.stdout = stdout
                self.stderr = stderr

        with open(self.queue_log, "a", encoding="utf-8") as handle:
            handle.write(" ".join(cmd[1:]) + "\n")
        if cmd[1] == "queue":
            if len(cmd) < 3 or not os.path.isfile(cmd[2]) or not cmd[2].endswith(".part"):
                return Result(1, "", "queue failed")
            with open(self.queued_flag, "w", encoding="utf-8") as handle:
                handle.write("yes\n")
            return Result(0, "queued=yes\n")
        if cmd[1] == "status":
            if self.queue_status_fail:
                return Result(0, "queued=no\n")
            if os.path.isfile(self.queued_flag):
                return Result(0, "queued=yes\n")
            return Result(0, "queued=no\n")
        return Result(1, "", "unknown")

    def write_payload(self, version_text, extra=None):
        with tarfile.open(self.payload, "w") as archive:
            version = os.path.join(self.work, "VERSION")
            with open(version, "w", encoding="utf-8") as handle:
                handle.write(version_text)
            archive.add(version, arcname="VERSION")
            dtb = os.path.join(self.work, "rk3566-miyoo-flip.dtb")
            with open(dtb, "wb") as handle:
                handle.write(b"dtb")
            archive.add(dtb, arcname="rk3566-miyoo-flip.dtb")
            for name, body in extra or ():
                path = os.path.join(self.work, name)
                with open(path, "wb") as handle:
                    handle.write(body)
                archive.add(path, arcname=name)

    def refresh_payload(self, version_text, extra=None):
        self.write_payload(version_text, extra)
        digest = self.gh.sha256_file(self.payload)
        with open(self.sha, "w", encoding="utf-8") as handle:
            handle.write(digest + "  zlyme-my355-test.tar\n")
        self.size = os.path.getsize(self.payload)
        self.write_selection(TAR_SIZE=str(self.size), TAR_SHA256=digest)

    def tearDown(self):
        self._run_patch.stop()
        os.environ.pop("ZLYME_UPDATE_ALLOW_DEV", None)

    def write_selection(self, **overrides):
        data = {
            "CHANNEL": "releases",
            "TAG": "zlyme45",
            "NAME": "zlyme45",
            "TAR_NAME": "zlyme-my355-test.tar",
            "SHA_NAME": "zlyme-my355-test.tar.sha256",
            "TAR_SIZE": str(self.size),
            "KIND": "full",
            "TARGET_ROOT": "b" * 64,
            "BASE_ROOT": "",
            "INSTALLED_ROOT": "a" * 64,
            "TAR_URL": "https://example.invalid/zlyme-my355-test.tar",
            "SHA_URL": "https://example.invalid/zlyme-my355-test.tar.sha256",
            "TAR_SHA256": self.gh.sha256_file(self.payload),
        }
        data.update(overrides)
        body = "".join("%s=%s\n" % item for item in data.items())
        with open(self.gh.SELECTION_FILE, "w", encoding="utf-8") as handle:
            handle.write(body)

    def fake_download(self, url, dest, resume, expected_size):
        src = self.payload if url.endswith(".tar") else self.sha
        with open(src, "rb") as incoming, open(dest, "wb") as outgoing:
            outgoing.write(incoming.read())

    def assert_not_queued(self):
        if not os.path.exists(self.queue_log):
            return
        with open(self.queue_log, encoding="utf-8") as handle:
            logged = handle.read()
        self.assertNotIn("queue ", logged)

    def test_bound_download_queues_verified_tar(self):
        with mock.patch.object(self.gh, "curl_download", side_effect=self.fake_download):
            records = self.gh.native_download("releases")
        self.assertIn("OK=1", records)
        self.assertIn("QUEUED=yes", records)
        with open(self.queue_log, encoding="utf-8") as handle:
            queued = handle.read()
        self.assertIn("queue ", queued)
        self.assertIn(".part", queued)
        self.assertFalse(os.path.exists(os.path.join(self.stage, "zlyme-my355-test.tar")))
        self.assertFalse(os.path.exists(os.path.join(self.stage, "zlyme-my355-test.tar.part")))

    def test_stale_channel_does_not_download(self):
        with mock.patch.object(self.gh, "curl_download", side_effect=self.fake_download) as download:
            with self.assertRaises(ValueError):
                self.gh.native_download("prereleases")
        download.assert_not_called()

    def test_http_url_is_rejected(self):
        self.write_selection(TAR_URL="http://example.invalid/zlyme-my355-test.tar")
        with self.assertRaises(ValueError):
            self.gh.read_selection()

    def test_development_image_refuses_queue(self):
        self.gh.INSTALLED_VERSION_OVERRIDE = "zlyme21-dev (2026-12-29)"
        with mock.patch.object(self.gh, "curl_download", side_effect=self.fake_download) as download:
            with self.assertRaises(ValueError):
                self.gh.native_download("releases")
        download.assert_not_called()

    def test_hash_mismatch_does_not_queue(self):
        def bad_download(url, dest, resume, expected_size):
            if url.endswith(".sha256"):
                with open(dest, "w", encoding="utf-8") as handle:
                    handle.write("0" * 64 + "\n")
                return
            self.fake_download(url, dest, resume, expected_size)

        with mock.patch.object(self.gh, "curl_download", side_effect=bad_download):
            with self.assertRaises(ValueError):
                self.gh.native_download("releases")
        self.assert_not_queued()
        self.assertFalse(os.path.exists(os.path.join(self.stage, "zlyme-my355-test.tar")))

    def test_changed_checksum_metadata_does_not_queue(self):
        def changed(url, dest, resume, expected_size):
            if url.endswith(".sha256"):
                with open(dest, "w", encoding="utf-8") as handle:
                    handle.write(("d" * 64) + "\n")
                return
            self.fake_download(url, dest, resume, expected_size)

        with mock.patch.object(self.gh, "curl_download", side_effect=changed):
            with self.assertRaises(ValueError):
                self.gh.native_download("releases")
        self.assert_not_queued()

    def test_queue_status_readback_failure(self):
        self.queue_status_fail = True
        with mock.patch.object(self.gh, "curl_download", side_effect=self.fake_download):
            with self.assertRaises(ValueError):
                self.gh.native_download("releases")

    def test_later_latest_does_not_replace_selection(self):
        self.write_selection(NAME="bound-release")
        with mock.patch.object(self.gh, "curl_download", side_effect=self.fake_download):
            records = self.gh.native_download("releases")
        self.assertIn("NAME=bound-release", records)

    def test_low_battery_refuses_download(self):
        with open(self.gh.BATTERY_FILE, "w", encoding="utf-8") as handle:
            handle.write("10\n")
        with mock.patch.object(self.gh, "curl_download", side_effect=self.fake_download) as download:
            with self.assertRaises(ValueError):
                self.gh.native_download("releases")
        download.assert_not_called()

    def test_charging_allows_low_battery(self):
        with open(self.gh.BATTERY_FILE, "w", encoding="utf-8") as handle:
            handle.write("10\n")
        online = os.path.join(self.gh.POWER_SUPPLY_ROOT, "charger")
        os.makedirs(online)
        with open(os.path.join(online, "online"), "w", encoding="utf-8") as handle:
            handle.write("1\n")
        with mock.patch.object(self.gh, "curl_download", side_effect=self.fake_download):
            records = self.gh.native_download("releases")
        self.assertIn("QUEUED=yes", records)

    def test_sysfs_class_symlink_counts_as_charging(self):
        with open(self.gh.BATTERY_FILE, "w", encoding="utf-8") as handle:
            handle.write("10\n")
        real = os.path.join(self.work, "devices", "charger")
        os.makedirs(real)
        with open(os.path.join(real, "online"), "w", encoding="utf-8") as handle:
            handle.write("1\n")
        os.symlink(real, os.path.join(self.gh.POWER_SUPPLY_ROOT, "charger"))
        cap, charging = self.gh.battery_allows_download()
        self.assertEqual(cap, 10)
        self.assertTrue(charging)
        with mock.patch.object(self.gh, "curl_download", side_effect=self.fake_download):
            records = self.gh.native_download("releases")
        self.assertIn("QUEUED=yes", records)

    def test_insufficient_space_refuses_download(self):
        with mock.patch.object(self.gh, "free_bytes", return_value=0), \
             mock.patch.object(self.gh, "curl_download", side_effect=self.fake_download) as download:
            with self.assertRaises(ValueError):
                self.gh.native_download("releases")
        download.assert_not_called()

    def test_queue_copy_space_refuses_download(self):
        need = self.size + self.gh.DOWNLOAD_SLACK_BYTES
        with mock.patch.object(self.gh, "free_bytes", return_value=need), \
             mock.patch.object(self.gh, "curl_download", side_effect=self.fake_download) as download:
            with self.assertRaises(ValueError):
                self.gh.native_download("releases")
        download.assert_not_called()

    def test_already_queued_refuses_download(self):
        with open(os.path.join(self.work, "queued"), "w", encoding="utf-8") as handle:
            handle.write("yes\n")
        with mock.patch.object(self.gh, "curl_download", side_effect=self.fake_download) as download:
            with self.assertRaises(ValueError):
                self.gh.native_download("releases")
        download.assert_not_called()

    def test_matching_partial_resumes_without_redownload(self):
        part = os.path.join(self.stage, "zlyme-my355-test.tar.part")
        with open(self.payload, "rb") as incoming, open(part, "wb") as outgoing:
            outgoing.write(incoming.read())

        def sha_only(url, dest, resume, expected_size):
            if url.endswith(".tar"):
                raise AssertionError("matching partial was downloaded again")
            self.fake_download(url, dest, resume, expected_size)

        with mock.patch.object(self.gh, "curl_download", side_effect=sha_only):
            records = self.gh.native_download("releases")
        self.assertIn("QUEUED=yes", records)

    def test_cancel_keeps_partial_and_does_not_queue(self):
        def cancelled(url, dest, resume, expected_size):
            with open(dest, "wb") as handle:
                handle.write(b"partial")
            raise ValueError("Download cancelled. Partial file kept for resume.")

        with mock.patch.object(self.gh, "curl_download", side_effect=cancelled):
            with self.assertRaises(ValueError):
                self.gh.native_download("releases")
        self.assertTrue(os.path.isfile(os.path.join(self.stage, "zlyme-my355-test.tar.part")))
        self.assert_not_queued()

    def test_downgrade_is_not_queued(self):
        self.refresh_payload("zlyme44\n")
        with mock.patch.object(self.gh, "curl_download", side_effect=self.fake_download):
            with self.assertRaises(ValueError):
                self.gh.native_download("releases")
        self.assert_not_queued()

    def test_bootloader_writing_release_is_not_queued(self):
        self.gh.INSTALLED_VERSION_OVERRIDE = "zlyme44.5"
        self.refresh_payload("zlyme44.6\n", extra=(("idbloader.img", b"loader"),))
        with mock.patch.object(self.gh, "curl_download", side_effect=self.fake_download):
            with self.assertRaises(ValueError):
                self.gh.native_download("releases")
        self.assert_not_queued()

    def test_coexist_marker_refuses_queue(self):
        marker = os.path.join(self.work, "coexist-dev")
        with open(marker, "w", encoding="utf-8") as handle:
            handle.write("mode=dev-coexist-zlyme-ui\n")
        self.gh.COEXIST_MARKER_FILE = marker
        with mock.patch.object(self.gh, "curl_download", side_effect=self.fake_download) as download:
            with self.assertRaises(ValueError):
                self.gh.native_download("releases")
        download.assert_not_called()

    def test_download_curl_never_uses_insecure(self):
        captured = []

        class FakeProc:
            def __init__(self):
                self.returncode = 0
                self.stderr = io.StringIO("")

            def poll(self):
                return 0

            def wait(self, timeout=None):
                return 0

            def kill(self):
                return None

        real_popen = self.gh.subprocess.Popen

        def curl_argv(cmd):
            if cmd and cmd[0] == "curl":
                return cmd
            if cmd and "curl" in cmd:
                return cmd[cmd.index("curl"):]
            return None

        def fake_popen(cmd, stdout=None, stderr=None, text=None, **kwargs):
            curl = curl_argv(cmd)
            if curl is None:
                return real_popen(cmd, stdout=stdout, stderr=stderr, text=text, **kwargs)
            captured.append(curl)
            dest = curl[curl.index("-o") + 1]
            src = self.payload if dest.endswith(".tar.part") else self.sha
            with open(src, "rb") as incoming, open(dest, "wb") as outgoing:
                outgoing.write(incoming.read())
            return FakeProc()

        with mock.patch.object(self.gh.subprocess, "Popen", side_effect=fake_popen), \
             mock.patch.object(self.gh, "proxy_curl_args", return_value=["--noproxy", "*"]):
            records = self.gh.native_download("releases")
        self.assertIn("QUEUED=yes", records)
        self.assertTrue(captured)
        for cmd in captured:
            self.assertNotIn("--insecure", cmd)
            self.assertIn("--fail", cmd)
            self.assertEqual(cmd[cmd.index("--proto") + 1], "=https")

    def test_production_helper_path_is_fixed(self):
        self._run_patch.stop()
        seen = []
        real_run = self.gh.subprocess.run

        def capture(cmd, *args, **kwargs):
            seen.append(list(cmd))
            return real_run(cmd, *args, **kwargs)

        with mock.patch.object(self.gh.subprocess, "run", side_effect=capture):
            try:
                self.gh.already_queued()
            except OSError:
                pass
        self.assertEqual(seen[0][:2], ["/usr/sbin/zlyme-update", "status"])
        self._run_patch.start()

    def test_missing_battery_capacity_fails_closed(self):
        os.remove(self.gh.BATTERY_FILE)
        with mock.patch.object(self.gh, "curl_download", side_effect=self.fake_download) as download:
            with self.assertRaises(ValueError):
                self.gh.native_download("releases")
        download.assert_not_called()

    def test_malformed_and_zero_battery_fail_closed(self):
        for value in ("", "ten", "0", "101", "-1"):
            with open(self.gh.BATTERY_FILE, "w", encoding="utf-8") as handle:
                handle.write(value + "\n")
            with mock.patch.object(self.gh, "curl_download", side_effect=self.fake_download) as download:
                with self.assertRaises(ValueError):
                    self.gh.native_download("releases")
            download.assert_not_called()

    def test_unrelated_online_supply_is_not_charging(self):
        with open(self.gh.BATTERY_FILE, "w", encoding="utf-8") as handle:
            handle.write("10\n")
        online = os.path.join(self.gh.POWER_SUPPLY_ROOT, "usb")
        os.makedirs(online)
        with open(os.path.join(online, "online"), "w", encoding="utf-8") as handle:
            handle.write("1\n")
        with mock.patch.object(self.gh, "curl_download", side_effect=self.fake_download) as download:
            with self.assertRaises(ValueError):
                self.gh.native_download("releases")
        download.assert_not_called()

    def test_delta_without_valid_hashes_is_rejected(self):
        self.write_selection(KIND="delta", BASE_ROOT="", INSTALLED_ROOT="")
        with mock.patch.object(self.gh, "curl_download", side_effect=self.fake_download) as download:
            with self.assertRaises(ValueError):
                self.gh.native_download("releases")
        download.assert_not_called()

    def test_malformed_version_is_not_queued(self):
        self.refresh_payload("not-a-version\n")
        with mock.patch.object(self.gh, "curl_download", side_effect=self.fake_download):
            with self.assertRaises(ValueError):
                self.gh.native_download("releases")
        self.assert_not_queued()

    def test_missing_device_dtb_is_not_queued(self):
        self.gh.DEVICE_DTB_OVERRIDE = "other-board.dtb"
        with mock.patch.object(self.gh, "curl_download", side_effect=self.fake_download):
            with self.assertRaises(ValueError):
                self.gh.native_download("releases")
        self.assert_not_queued()

    def test_stale_selection_is_rejected_before_commit(self):
        def rewrite_then_download(url, dest, resume, expected_size):
            self.fake_download(url, dest, resume, expected_size)
            if url.endswith(".sha256"):
                self.write_selection(NAME="replaced-release")

        with mock.patch.object(self.gh, "curl_download", side_effect=rewrite_then_download):
            with self.assertRaises(ValueError):
                self.gh.native_download("releases")
        self.assert_not_queued()

    def _spawn_download(self, extra_env=None):
        runner = os.path.join(self.work, "run-download.py")
        with open(runner, "w", encoding="utf-8") as handle:
            handle.write(
                "import importlib.util, os, sys\n"
                "path = sys.argv[1]\n"
                "spec = importlib.util.spec_from_file_location('github_release', path)\n"
                "gh = importlib.util.module_from_spec(spec)\n"
                "spec.loader.exec_module(gh)\n"
                "gh._UPDATE_PREFIX['v'] = 'zlyme-my355-'\n"
                "gh.SELECTION_FILE = sys.argv[2]\n"
                "gh.PROGRESS_FILE = sys.argv[3]\n"
                "gh.STAGEDIR = sys.argv[4]\n"
                "gh.BATTERY_FILE = sys.argv[5]\n"
                "gh.POWER_SUPPLY_ROOT = sys.argv[6]\n"
                "gh.INSTALLED_VERSION_OVERRIDE = 'zlyme44.6'\n"
                "gh.INSTALLED_ROOT_OVERRIDE = 'a' * 64\n"
                "gh.DEVICE_DTB_OVERRIDE = 'rk3566-miyoo-flip.dtb'\n"
                "queued = sys.argv[7]\n"
                "real = gh.subprocess.run\n"
                "def fake(cmd, *args, **kwargs):\n"
                "    if isinstance(cmd, (list, tuple)) and cmd and cmd[0] == '/usr/sbin/zlyme-update':\n"
                "        class R:\n"
                "            def __init__(self, code, out='', err=''):\n"
                "                self.returncode = code\n"
                "                self.stdout = out\n"
                "                self.stderr = err\n"
                "        if cmd[1] == 'queue':\n"
                "            open(queued, 'w').write('yes\\n')\n"
                "            return R(0, 'queued=yes\\n')\n"
                "        if cmd[1] == 'status':\n"
                "            return R(0, 'queued=yes\\n' if os.path.isfile(queued) else 'queued=no\\n')\n"
                "        return R(1, '', 'unknown')\n"
                "    return real(cmd, *args, **kwargs)\n"
                "gh.subprocess.run = fake\n"
                "print('\\n'.join(gh.native_download('releases')))\n"
            )
        env = os.environ.copy()
        if extra_env:
            env.update(extra_env)
        return subprocess.Popen(
            [sys.executable, runner,
             os.path.join(ROOT, "package", "system", "nextui", "zlyme", "github-release.py"),
             self.gh.SELECTION_FILE, self.gh.PROGRESS_FILE, self.stage,
             self.gh.BATTERY_FILE, self.gh.POWER_SUPPLY_ROOT, self.queued_flag],
            stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, env=env,
        )

    def test_sigterm_during_checksum_download_does_not_queue(self):
        bindir = os.path.join(self.work, "bin")
        os.makedirs(bindir)
        curl = os.path.join(bindir, "curl")
        with open(curl, "w", encoding="utf-8") as handle:
            handle.write(
                "#!/bin/sh\n"
                "dest=\n"
                "prev=\n"
                "for arg in \"$@\"; do\n"
                "  if [ \"$prev\" = \"-o\" ]; then dest=$arg; fi\n"
                "  prev=$arg\n"
                "done\n"
                "case \"$dest\" in\n"
                "  *.sha256.part) sleep 8; exit 0 ;;\n"
                "esac\n"
                "cp \"$PAYLOAD\" \"$dest\"\n"
            )
        os.chmod(curl, 0o755)
        part = os.path.join(self.stage, "zlyme-my355-test.tar.part")
        with open(self.payload, "rb") as incoming, open(part, "wb") as outgoing:
            outgoing.write(incoming.read())
        proc = self._spawn_download({"PATH": bindir + os.pathsep + os.environ.get("PATH", ""),
                                     "PAYLOAD": self.payload})
        deadline = time.time() + 5
        while time.time() < deadline and not os.path.exists(os.path.join(self.stage, "zlyme-my355-test.tar.sha256.part")):
            time.sleep(0.05)
        proc.send_signal(signal.SIGTERM)
        out, err = proc.communicate(timeout=10)
        self.assertNotEqual(proc.returncode, None)
        self.assertNotIn("QUEUED=yes", out)
        self.assertFalse(os.path.isfile(self.queued_flag))
        self.assertTrue(os.path.isfile(part))

    def test_sigterm_during_archive_inspect_does_not_queue(self):
        bindir = os.path.join(self.work, "bin-tar")
        os.makedirs(bindir)
        tar = os.path.join(bindir, "tar")
        with open(tar, "w", encoding="utf-8") as handle:
            handle.write(
                "#!/bin/sh\n"
                "sleep 8\n"
                "exec /bin/tar \"$@\"\n"
            )
        os.chmod(tar, 0o755)
        part = os.path.join(self.stage, "zlyme-my355-test.tar.part")
        with open(self.payload, "rb") as incoming, open(part, "wb") as outgoing:
            outgoing.write(incoming.read())
        sha_part = os.path.join(self.stage, "zlyme-my355-test.tar.sha256.part")
        with open(self.sha, "rb") as incoming, open(sha_part, "wb") as outgoing:
            outgoing.write(incoming.read())

        def already_complete(url, dest, resume, expected_size):
            raise AssertionError("complete files should not download")

        # The subprocess uses real curl unless PATH supplies one. Provide a
        # curl that copies the already prepared files if a download starts.
        curl = os.path.join(bindir, "curl")
        with open(curl, "w", encoding="utf-8") as handle:
            handle.write(
                "#!/bin/sh\n"
                "dest=\n"
                "prev=\n"
                "for arg in \"$@\"; do\n"
                "  if [ \"$prev\" = \"-o\" ]; then dest=$arg; fi\n"
                "  prev=$arg\n"
                "done\n"
                "case \"$dest\" in\n"
                "  *.sha256.part) cp \"$SHA\" \"$dest\" ;;\n"
                "  *) cp \"$PAYLOAD\" \"$dest\" ;;\n"
                "esac\n"
            )
        os.chmod(curl, 0o755)
        proc = self._spawn_download({
            "PATH": bindir + os.pathsep + os.environ.get("PATH", ""),
            "PAYLOAD": self.payload,
            "SHA": self.sha,
        })
        time.sleep(0.6)
        started = time.time()
        proc.send_signal(signal.SIGTERM)
        try:
            out, _err = proc.communicate(timeout=20)
        except subprocess.TimeoutExpired:
            proc.kill()
            proc.communicate(timeout=5)
            raise
        self.assertLess(time.time() - started, 4)
        self.assertNotIn("QUEUED=yes", out)
        self.assertFalse(os.path.isfile(self.queued_flag))

    def test_sigterm_during_hashing_does_not_queue(self):
        self.refresh_payload("zlyme45\n", extra=(("pad.bin", b"\0" * (32 * 1024 * 1024)),))
        part = os.path.join(self.stage, "zlyme-my355-test.tar.part")
        with open(self.payload, "rb") as incoming, open(part, "wb") as outgoing:
            outgoing.write(incoming.read())
        sha_part = os.path.join(self.stage, "zlyme-my355-test.tar.sha256.part")
        with open(self.sha, "rb") as incoming, open(sha_part, "wb") as outgoing:
            outgoing.write(incoming.read())
        bindir = os.path.join(self.work, "bin-hash")
        os.makedirs(bindir)
        curl = os.path.join(bindir, "curl")
        with open(curl, "w", encoding="utf-8") as handle:
            handle.write("#!/bin/sh\nexit 1\n")
        os.chmod(curl, 0o755)
        proc = self._spawn_download({"PATH": bindir + os.pathsep + os.environ.get("PATH", "")})
        time.sleep(0.05)
        proc.send_signal(signal.SIGTERM)
        out, _err = proc.communicate(timeout=20)
        self.assertNotIn("QUEUED=yes", out)
        self.assertFalse(os.path.isfile(self.queued_flag))
        self.assertTrue(os.path.isfile(part))

    def test_late_cancel_after_commit_reports_queued(self):
        self._run_patch.stop()
        real_run = self.gh.subprocess.run

        def slow_queue(cmd, *args, **kwargs):
            if isinstance(cmd, (list, tuple)) and cmd and cmd[0] == "/usr/sbin/zlyme-update":
                if cmd[1] == "queue":
                    self.gh._NATIVE_CANCEL = True
                    time.sleep(0.2)
                return self._update_helper(cmd)
            return real_run(cmd, *args, **kwargs)

        self._run_patch = mock.patch.object(self.gh.subprocess, "run", side_effect=slow_queue)
        self._run_patch.start()
        with mock.patch.object(self.gh, "curl_download", side_effect=self.fake_download):
            records = self.gh.native_download("releases")
        self.assertIn("QUEUED=yes", records)
        self.assertTrue(os.path.isfile(self.queued_flag))


def json_load(handle):
    import json

    return json.load(handle)


def archive_member(path, name):
    with tarfile.open(path, "r:") as archive:
        return archive.extractfile(name).read().decode()


if __name__ == "__main__":
    unittest.main()
