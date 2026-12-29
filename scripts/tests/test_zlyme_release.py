#!/usr/bin/env python3
import importlib.util
import io
import json
import os
import sys
import tarfile
import tempfile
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
        os.environ.pop("ZLYME_UPDATE_SELECTION", None)
        os.environ.pop("ZLYME_RELEASE_TEST", None)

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
        os.environ["ZLYME_RELEASE_TEST"] = "1"
        os.environ["ZLYME_UPDATE_SELECTION"] = os.path.join(selection, "selection")
        paths = []

        def fetch(url, dest, token=""):
            self.assertTrue(url.startswith("https://api.github.com/"))
            self.assertEqual(token, "")
            self.assertNotEqual(os.path.dirname(dest), old_stage)
            paths.append(dest)
            with open(dest, "w", encoding="utf-8") as handle:
                json.dump(self.rel, handle)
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
        self.assertTrue(os.path.isfile(os.environ["ZLYME_UPDATE_SELECTION"]))
        selected = self.gh.read_selection()
        self.assertEqual(selected["TAR_NAME"], self.tar["name"])
        with open(os.environ["ZLYME_UPDATE_SELECTION"], encoding="utf-8") as handle:
            self.assertNotIn("TOKEN", handle.read())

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
        os.environ["ZLYME_RELEASE_TEST"] = "1"
        os.environ["ZLYME_UPDATE_SELECTION"] = os.path.join(self.work, "selection")
        os.environ["ZLYME_UPDATE_PROGRESS"] = os.path.join(self.work, "progress")
        os.environ["ZLYME_UPDATE_STAGE"] = self.stage
        os.environ["ZLYME_INSTALLED_VERSION"] = "zlyme44.6"
        os.environ["ZLYME_INSTALLED_ROOT"] = "a" * 64
        os.environ["ZLYME_BATTERY_CAPACITY"] = os.path.join(self.work, "capacity")
        os.environ["ZLYME_POWER_ROOT"] = os.path.join(self.work, "power")
        os.makedirs(os.environ["ZLYME_POWER_ROOT"])
        with open(os.environ["ZLYME_BATTERY_CAPACITY"], "w", encoding="utf-8") as handle:
            handle.write("80\n")
        self.payload = os.path.join(self.work, "payload.tar")
        with tarfile.open(self.payload, "w") as archive:
            version = os.path.join(self.work, "VERSION")
            with open(version, "w", encoding="utf-8") as handle:
                handle.write("zlyme45\n")
            archive.add(version, arcname="VERSION")
        digest = self.gh.sha256_file(self.payload)
        self.sha = os.path.join(self.work, "payload.sha256")
        with open(self.sha, "w", encoding="utf-8") as handle:
            handle.write(digest + "  zlyme-my355-test.tar\n")
        self.size = os.path.getsize(self.payload)
        self.queue_log = os.path.join(self.work, "queue.log")
        helper = os.path.join(self.work, "zlyme-update")
        queued_flag = os.path.join(self.work, "queued")
        with open(helper, "w", encoding="utf-8") as handle:
            handle.write("#!/bin/sh\n")
            handle.write("printf '%s\\n' \"$*\" >> '%s'\n" % ("%s", self.queue_log))
            handle.write("if [ \"$1\" = queue ]; then\n")
            handle.write("  [ -f \"$2\" ] || exit 1\n")
            handle.write("  case \"$2\" in *.part) ;; *) exit 1 ;; esac\n")
            handle.write("  printf 'yes\\n' > '%s'\n" % queued_flag)
            handle.write("  printf 'queued=yes\\n'\n")
            handle.write("  exit 0\n")
            handle.write("fi\n")
            handle.write("if [ \"$1\" = status ]; then\n")
            handle.write("  if [ -f '%s' ]; then printf 'queued=yes\\n'; else printf 'queued=no\\n'; fi\n" % queued_flag)
            handle.write("  exit 0\n")
            handle.write("fi\n")
            handle.write("exit 1\n")
        os.chmod(helper, 0o755)
        os.environ["ZLYME_UPDATE_BIN"] = helper
        self.write_selection()

    def tearDown(self):
        for key in ("ZLYME_UPDATE_SELECTION", "ZLYME_UPDATE_PROGRESS", "ZLYME_UPDATE_STAGE",
                    "ZLYME_INSTALLED_VERSION", "ZLYME_INSTALLED_ROOT", "ZLYME_BATTERY_CAPACITY",
                    "ZLYME_POWER_ROOT", "ZLYME_UPDATE_BIN", "ZLYME_UPDATE_ALLOW_DEV",
                    "ZLYME_RELEASE_TEST", "ZLYME_COEXIST_MARKER"):
            os.environ.pop(key, None)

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
        }
        data.update(overrides)
        body = "".join("%s=%s\n" % item for item in data.items())
        with open(os.environ["ZLYME_UPDATE_SELECTION"], "w", encoding="utf-8") as handle:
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
        os.environ["ZLYME_INSTALLED_VERSION"] = "zlyme21-dev (2026-12-29)"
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

    def test_queue_status_readback_failure(self):
        helper = os.environ["ZLYME_UPDATE_BIN"]
        with open(helper, "w", encoding="utf-8") as handle:
            handle.write("#!/bin/sh\n")
            handle.write("if [ \"$1\" = queue ]; then printf 'queued=yes\\n'; exit 0; fi\n")
            handle.write("if [ \"$1\" = status ]; then printf 'queued=no\\n'; exit 0; fi\n")
            handle.write("exit 1\n")
        os.chmod(helper, 0o755)
        with mock.patch.object(self.gh, "curl_download", side_effect=self.fake_download):
            with self.assertRaises(ValueError):
                self.gh.native_download("releases")

    def test_later_latest_does_not_replace_selection(self):
        self.write_selection(NAME="bound-release")
        with mock.patch.object(self.gh, "curl_download", side_effect=self.fake_download):
            records = self.gh.native_download("releases")
        self.assertIn("NAME=bound-release", records)

    def test_low_battery_refuses_download(self):
        with open(os.environ["ZLYME_BATTERY_CAPACITY"], "w", encoding="utf-8") as handle:
            handle.write("10\n")
        with mock.patch.object(self.gh, "curl_download", side_effect=self.fake_download) as download:
            with self.assertRaises(ValueError):
                self.gh.native_download("releases")
        download.assert_not_called()

    def test_charging_allows_low_battery(self):
        with open(os.environ["ZLYME_BATTERY_CAPACITY"], "w", encoding="utf-8") as handle:
            handle.write("10\n")
        online = os.path.join(os.environ["ZLYME_POWER_ROOT"], "ac")
        os.makedirs(online)
        with open(os.path.join(online, "online"), "w", encoding="utf-8") as handle:
            handle.write("1\n")
        with mock.patch.object(self.gh, "curl_download", side_effect=self.fake_download):
            records = self.gh.native_download("releases")
        self.assertIn("QUEUED=yes", records)

    def test_sysfs_class_symlink_counts_as_charging(self):
        with open(os.environ["ZLYME_BATTERY_CAPACITY"], "w", encoding="utf-8") as handle:
            handle.write("10\n")
        real = os.path.join(self.work, "devices", "ac")
        os.makedirs(real)
        with open(os.path.join(real, "online"), "w", encoding="utf-8") as handle:
            handle.write("1\n")
        os.symlink(real, os.path.join(os.environ["ZLYME_POWER_ROOT"], "ac"))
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
        with tarfile.open(self.payload, "w") as archive:
            version = os.path.join(self.work, "VERSION")
            with open(version, "w", encoding="utf-8") as handle:
                handle.write("zlyme44\n")
            archive.add(version, arcname="VERSION")
        digest = self.gh.sha256_file(self.payload)
        with open(self.sha, "w", encoding="utf-8") as handle:
            handle.write(digest + "  zlyme-my355-test.tar\n")
        self.write_selection(TAR_SIZE=str(os.path.getsize(self.payload)))
        with mock.patch.object(self.gh, "curl_download", side_effect=self.fake_download):
            with self.assertRaises(ValueError):
                self.gh.native_download("releases")
        self.assert_not_queued()

    def test_bootloader_writing_release_is_not_queued(self):
        os.environ["ZLYME_INSTALLED_VERSION"] = "zlyme44.5"
        with tarfile.open(self.payload, "w") as archive:
            version = os.path.join(self.work, "VERSION")
            loader = os.path.join(self.work, "idbloader.img")
            with open(version, "w", encoding="utf-8") as handle:
                handle.write("zlyme44.6\n")
            with open(loader, "wb") as handle:
                handle.write(b"loader")
            archive.add(version, arcname="VERSION")
            archive.add(loader, arcname="idbloader.img")
        digest = self.gh.sha256_file(self.payload)
        with open(self.sha, "w", encoding="utf-8") as handle:
            handle.write(digest + "  zlyme-my355-test.tar\n")
        self.write_selection(TAR_SIZE=str(os.path.getsize(self.payload)))
        with mock.patch.object(self.gh, "curl_download", side_effect=self.fake_download):
            with self.assertRaises(ValueError):
                self.gh.native_download("releases")
        self.assert_not_queued()

    def test_coexist_marker_refuses_queue(self):
        marker = os.path.join(self.work, "coexist-dev")
        with open(marker, "w", encoding="utf-8") as handle:
            handle.write("mode=dev-coexist-zlyme-ui\n")
        os.environ["ZLYME_COEXIST_MARKER"] = marker
        try:
            with mock.patch.object(self.gh, "curl_download", side_effect=self.fake_download) as download:
                with self.assertRaises(ValueError):
                    self.gh.native_download("releases")
            download.assert_not_called()
        finally:
            os.environ.pop("ZLYME_COEXIST_MARKER", None)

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

    def test_production_ignores_helper_override(self):
        os.environ.pop("ZLYME_RELEASE_TEST", None)
        os.environ["ZLYME_UPDATE_BIN"] = os.path.join(self.work, "evil-update")
        with open(os.environ["ZLYME_UPDATE_BIN"], "w", encoding="utf-8") as handle:
            handle.write("#!/bin/sh\nprintf 'pwned\\n'\n")
        os.chmod(os.environ["ZLYME_UPDATE_BIN"], 0o755)
        with self.assertRaises(ValueError):
            self.gh.already_queued()


def json_load(handle):
    import json

    return json.load(handle)


def archive_member(path, name):
    with tarfile.open(path, "r:") as archive:
        return archive.extractfile(name).read().decode()


if __name__ == "__main__":
    unittest.main()
