#!/usr/bin/env python3
"""Host-side tests for the SquashFS path-list producer.

The walk, encoding, alias, and publication tests always run. The image
round trip runs only when unsquashfs and mksquashfs advertise the options
this producer requires. A distribution binary whose help does not is
ignored. A device node is not created on the host here:
an ordinary user cannot mknod. Character and block modes are classified
from their stat bits. A link target longer than the kernel accepts is
rejected by the encoding validator.
"""

import contextlib
import hashlib
import importlib.util
import io
import json
import os
import shutil
import socket
import stat
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
TOOL = ROOT / "scripts" / "list-squashfs-paths.py"
RECONCILER = ROOT / "scripts" / "reconcile-rootfs-paths.py"
HOST_UNSQUASHFS = Path("/home/ale/ZETAOS/output/host/bin/unsquashfs")
HOST_MKSQUASHFS = Path("/home/ale/ZETAOS/output/host/bin/mksquashfs")
FORBIDDEN_NAMES = (
    "my355-fw-installer",
    "portmaster-rocknix-compat",
    "zlyme-preloader",
)
RECORDS = (
    "f\tusr/bin/kept",
    "f\tusr/bin/kept-also",
    "f\tusr/share/demo/comma,name.txt",
    "f\tusr/share/demo/note -> one.txt",
    "f\tusr/share/demo/space name.txt",
    "f\tusr/share/demo/名前.txt",
    "l\tlinks/usrdir\t../usr",
    "l\tsubdir/escape\t../../outside/LEAKED.txt",
    "l\tusr/bin/gone\tmissing",
    "l\tusr/lib/abs\t/etc/hostname",
    "l\tusr/lib/libdemo.so\tlibdemo.so.1",
)
FILE_LIST = (
    "fixture-kept,./usr/bin/kept\n"
    "fixture-arrow,./usr/share/demo/note -> one.txt\n"
    "fixture-comma,./usr/share/demo/comma,name.txt\n"
    "fixture-link,./usr/bin/gone\n"
).encode("utf-8")
STUB = """#!/usr/bin/env python3
import os
import sys

args = sys.argv[1:]
if "-help-all" in args:
    sys.stdout.buffer.write(
        b"rict-errors\\n"
        b"do not extract xattrs\\n"
        b"extract to <pathname>\\n"
        b"no verbose output\\n"
        b"do not display the progress bar\\n"
    )
    raise SystemExit(0)
if "-version" in args:
    print("unsquashfs version test-stub")
    raise SystemExit(0)
dest = args[args.index("-dest") + 1]
%s
"""


def _load(path, name):
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def _help_has(path, markers):
    try:
        result = subprocess.run([str(path), "-help-all"], capture_output=True, timeout=15)
    except (OSError, subprocess.TimeoutExpired):
        return False
    text = result.stdout + result.stderr
    return result.returncode == 0 and all(marker in text for marker in markers)


def _tools():
    candidates = []
    env_unsquashfs = os.environ.get("ZLYME_UNSQUASHFS")
    env_mksquashfs = os.environ.get("ZLYME_MKSQUASHFS")
    if env_unsquashfs and env_mksquashfs:
        candidates.append((Path(env_unsquashfs), Path(env_mksquashfs)))
    if HOST_UNSQUASHFS.is_file() and HOST_MKSQUASHFS.is_file():
        candidates.append((HOST_UNSQUASHFS, HOST_MKSQUASHFS))
    found_unsquashfs = shutil.which("unsquashfs")
    found_mksquashfs = shutil.which("mksquashfs")
    if found_unsquashfs and found_mksquashfs:
        candidates.append((Path(found_unsquashfs), Path(found_mksquashfs)))
    unsquashfs_markers = (
        b"rict-errors",
        b"do not extract xattrs",
        b"extract to <pathname>",
        b"no verbose output",
        b"do not display the progress bar",
    )
    for unsquashfs, mksquashfs in candidates:
        if _help_has(unsquashfs, unsquashfs_markers) and _help_has(
            mksquashfs, (b"noappend", b"pseudo")
        ):
            return unsquashfs, mksquashfs
    return None


def _expected_list():
    body = "\n".join(sorted(RECORDS))
    return ("schema=zlyme-rootfs-path-list/1\n%s\n" % body).encode("utf-8")


def _populate(source, outside):
    binary = source / "usr" / "bin"
    library = source / "usr" / "lib"
    demo = source / "usr" / "share" / "demo"
    binary.mkdir(parents=True)
    library.mkdir()
    demo.mkdir(parents=True)
    (source / "subdir").mkdir()
    (source / "links").mkdir()
    kept = binary / "kept"
    kept.write_text("kept\n", encoding="utf-8")
    os.link(kept, binary / "kept-also")
    os.symlink("missing", binary / "gone")
    os.symlink("libdemo.so.1", library / "libdemo.so")
    os.symlink("/etc/hostname", library / "abs")
    os.mkfifo(library / "ignored.fifo")
    sock = socket.socket(socket.AF_UNIX)
    try:
        sock.bind(os.fsencode(library / "ignored.sock"))
    finally:
        sock.close()
    (demo / "comma,name.txt").write_text("comma\n", encoding="utf-8")
    (demo / "note -> one.txt").write_text("arrow\n", encoding="utf-8")
    (demo / "space name.txt").write_text("space\n", encoding="utf-8")
    (demo / "名前.txt").write_text("name\n", encoding="utf-8")
    outside.mkdir()
    (outside / "LEAKED.txt").write_text("secret\n", encoding="utf-8")
    os.symlink("../../outside/LEAKED.txt", source / "subdir" / "escape")
    os.symlink("../usr", source / "links" / "usrdir")


def _write_stub(directory, body):
    path = directory / "unsquashfs-stub"
    path.write_text(STUB % body, encoding="utf-8")
    path.chmod(0o755)
    return path


class ProducerTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.mod = _load(TOOL, "list_squashfs_paths")
        cls.reconcile = _load(RECONCILER, "reconcile_rootfs_paths")
        cls.tools = _tools()

    def _cli(self, args):
        error = io.StringIO()
        with contextlib.redirect_stderr(error):
            code = self.mod.main(args)
        return code, error.getvalue()

    def _reconcile(self, file_list, path_list):
        return self.reconcile.reconcile(
            file_list,
            path_list,
            "target",
            "",
            "",
            None,
            None,
            "",
            {
                "configured_inventory_sha256": None,
                "file_list_build": None,
                "file_list_sha256": hashlib.sha256(file_list).hexdigest(),
                "rootfs_build": None,
                "rootfs_list_sha256": hashlib.sha256(path_list).hexdigest(),
            },
        )

    def test_schema_and_arguments_are_fixed(self):
        self.assertEqual(self.mod.PATH_LIST_SCHEMA, "zlyme-rootfs-path-list/1")
        self.assertNotIn("-force", self.mod.EXTRACT_ARGUMENTS)
        self.assertNotIn("-ignore-errors", self.mod.EXTRACT_ARGUMENTS)
        self.assertNotIn("-no-exit-code", self.mod.EXTRACT_ARGUMENTS)
        self.assertNotIn("-follow-symlinks", self.mod.EXTRACT_ARGUMENTS)
        self.assertNotIn("-missing-symlinks", self.mod.EXTRACT_ARGUMENTS)
        self.assertIn("-strict-errors", self.mod.EXTRACT_ARGUMENTS)
        self.assertIn("-no-xattrs", self.mod.EXTRACT_ARGUMENTS)

    def test_inode_classes_cover_special_files(self):
        self.assertEqual(self.mod._inode_class(stat.S_IFREG), "regular-file")
        self.assertEqual(self.mod._inode_class(stat.S_IFLNK), "symlink")
        self.assertEqual(self.mod._inode_class(stat.S_IFDIR), "directory")
        self.assertEqual(self.mod._inode_class(stat.S_IFBLK), "block-device")
        self.assertEqual(self.mod._inode_class(stat.S_IFCHR), "character-device")
        self.assertEqual(self.mod._inode_class(stat.S_IFIFO), "fifo")
        self.assertEqual(self.mod._inode_class(stat.S_IFSOCK), "socket")
        with self.assertRaises(self.mod.ListError):
            self.mod._inode_class(0)

    def test_validator_rejects_unrepresentable_fields(self):
        cases = (
            (b"zq9\nxq9", "newline"),
            (b"zq9\rxq9", "newline"),
            (b"zq9\txq9", "tab"),
            (b"zq9\x1fxq9", "control"),
            (b"zq9\xffxq9", "utf-8"),
            (b"usr/../kept", "path-component"),
        )
        for raw, reason in cases:
            with self.assertRaises(self.mod.Unrepresentable) as caught:
                self.mod._check_path(raw, "regular-file-path")
            self.assertEqual(caught.exception.reason, reason)
            self.assertEqual(caught.exception.byte_length, len(raw))
            self.assertEqual(caught.exception.sha256, hashlib.sha256(raw).hexdigest())
            message = str(caught.exception)
            self.assertNotIn("zq9", message)
            self.assertNotIn("xq9", message)
        self.assertEqual(self.mod._check_path("名前".encode("utf-8"), "regular-file-path"), "名前")
        self.assertEqual(self.mod._check_path(b"note -> one.txt", "regular-file-path"), "note -> one.txt")
        self.assertEqual(self.mod._check_link_target(b"/etc/hostname"), "/etc/hostname")
        self.assertEqual(self.mod._check_link_target(b"a" * 4096), "a" * 4096)
        with self.assertRaises(self.mod.Unrepresentable) as caught:
            self.mod._check_link_target(b"a" * 4097)
        self.assertEqual(caught.exception.reason, "link-target-length")
        with self.assertRaises(self.mod.Unrepresentable) as caught:
            self.mod._check_link_target(b"")
        self.assertEqual(caught.exception.reason, "link-target-empty")
        with self.assertRaises(self.mod.Unrepresentable) as caught:
            self.mod._check_link_target(b"bad\ttarget")
        self.assertEqual(caught.exception.reason, "tab")
        self.assertNotIn("bad", str(caught.exception))

    def test_walk_lists_the_fixture_tree_without_following_links(self):
        with tempfile.TemporaryDirectory(prefix="zlyme-walk-") as temporary:
            root = Path(temporary)
            source = root / "src"
            _populate(source, root / "outside")
            rows, counts, excluded = self.mod._walk(source)
            rendered = self.mod.render_path_list(rows)
        self.assertEqual(rendered, _expected_list())
        self.assertEqual(excluded, [])
        self.assertEqual(counts["regular_files"], 6)
        self.assertEqual(counts["symlinks"], 5)
        self.assertEqual(counts["directories"], 8)
        self.assertEqual(counts["fifos"], 1)
        self.assertEqual(counts["sockets"], 1)
        self.assertEqual(counts["block_devices"], 0)
        self.assertEqual(counts["character_devices"], 0)
        leaked = [line for line in rendered.splitlines() if b"LEAKED" in line]
        self.assertEqual(leaked, [b"l\tsubdir/escape\t../../outside/LEAKED.txt"])
        self.assertNotIn(b"ignored.fifo", rendered)
        self.assertNotIn(b"ignored.sock", rendered)
        accepted, rejected = self.reconcile.parse_rootfs_list(rendered)
        self.assertEqual(rejected, [])
        self.assertEqual(accepted["usr/share/demo/note -> one.txt"][0]["kind"], "f")
        self.assertEqual(accepted["usr/bin/gone"][0]["link_target"], "missing")
        self.assertEqual(accepted["usr/lib/abs"][0]["link_target"], "/etc/hostname")

    def test_walk_fails_closed_on_unrepresentable_members(self):
        with tempfile.TemporaryDirectory(prefix="zlyme-badwalk-") as temporary:
            root = Path(temporary)
            newline = root / "zq9\nxq9"
            newline.write_text("x", encoding="utf-8")
            with self.assertRaises(self.mod.Unrepresentable) as caught:
                self.mod._walk(root)
            self.assertEqual(caught.exception.reason, "newline")
            self.assertNotIn("zq9", str(caught.exception))
            newline.unlink()
            os.symlink("zq9\txq9", root / "link-bad")
            with self.assertRaises(self.mod.Unrepresentable) as caught:
                self.mod._walk(root)
            self.assertEqual(caught.exception.reason, "tab")
            self.assertEqual(caught.exception.kind, "symlink-target")
            self.assertNotIn("zq9", str(caught.exception))

    def test_bad_directory_name_does_not_drop_a_sibling_file(self):
        with tempfile.TemporaryDirectory(prefix="zlyme-baddir-") as temporary:
            root = Path(temporary)
            (root / "kept").write_text("kept\n", encoding="utf-8")
            (root / "zq9\nxq9").mkdir()
            rows, counts, excluded = self.mod._walk(root)
        rendered = self.mod.render_path_list(rows)
        self.assertEqual(rendered, b"schema=zlyme-rootfs-path-list/1\nf\tkept\n")
        self.assertEqual(counts["regular_files"], 1)
        self.assertEqual(len(excluded), 1)
        self.assertEqual(excluded[0]["inode_type"], "directory")
        self.assertEqual(excluded[0]["reason"], "newline")
        self.assertNotIn("zq9", repr(excluded))

    def test_file_inside_an_unrepresentable_directory_fails(self):
        with tempfile.TemporaryDirectory(prefix="zlyme-baddir-file-") as temporary:
            root = Path(temporary)
            nested = root / "zq9\nxq9"
            nested.mkdir()
            (nested / "kept").write_text("kept\n", encoding="utf-8")
            with self.assertRaises(self.mod.Unrepresentable) as caught:
                self.mod._walk(root)
            self.assertNotIn("zq9", str(caught.exception))

    def test_delete_character_remains_representable(self):
        with tempfile.TemporaryDirectory(prefix="zlyme-del-") as temporary:
            root = Path(temporary)
            os.open(os.path.join(os.fsencode(root), b"del\x7fname"), os.O_CREAT | os.O_WRONLY, 0o644)
            rows, _, _ = self.mod._walk(root)
            rendered = self.mod.render_path_list(rows)
        accepted, rejected = self.reconcile.parse_rootfs_list(rendered)
        self.assertEqual(rejected, [])
        self.assertIn("del\x7fname", accepted)

    def test_aliases_and_special_outputs_are_rejected(self):
        with tempfile.TemporaryDirectory(prefix="zlyme-alias-") as temporary:
            root = Path(temporary)
            image = root / "image.sqfs"
            image.write_bytes(b"not a squashfs, left untouched")
            before = image.read_bytes()
            nested = root / "nested"
            nested.mkdir()
            output = nested / ".." / "image.sqfs"
            metadata = root / "meta.json"
            code, error = self._cli(
                [
                    "--image",
                    str(image),
                    "--unsquashfs",
                    "/bin/false",
                    "--output",
                    str(output),
                    "--metadata",
                    str(metadata),
                    "--timeout-seconds",
                    "30",
                ]
            )
            self.assertEqual(code, 1)
            self.assertIn("aliases", error)
            self.assertFalse(metadata.exists())
            self.assertEqual(image.read_bytes(), before)
            linked = root / "linked.sqfs"
            os.link(image, linked)
            code, error = self._cli(
                [
                    "--image",
                    str(image),
                    "--unsquashfs",
                    "/bin/false",
                    "--output",
                    str(linked),
                    "--metadata",
                    str(metadata),
                    "--timeout-seconds",
                    "30",
                ]
            )
            self.assertEqual(code, 1)
            self.assertIn("aliases", error)
            self.assertEqual(image.read_bytes(), before)
            symlink = root / "out-link"
            symlink.symlink_to(root / "other")
            code, error = self._cli(
                [
                    "--image",
                    str(image),
                    "--unsquashfs",
                    "/bin/false",
                    "--output",
                    str(symlink),
                    "--metadata",
                    str(metadata),
                    "--timeout-seconds",
                    "30",
                ]
            )
            self.assertEqual(code, 1)
            self.assertIn("symlink", error)
            directory = root / "out-dir"
            directory.mkdir()
            code, error = self._cli(
                [
                    "--image",
                    str(image),
                    "--unsquashfs",
                    "/bin/false",
                    "--output",
                    str(directory),
                    "--metadata",
                    str(root / "meta.json"),
                    "--timeout-seconds",
                    "30",
                ]
            )
            self.assertEqual(code, 1)
            self.assertIn("directory", error)
            self.assertEqual(image.read_bytes(), before)

    def test_same_output_and_metadata_path_is_rejected(self):
        with tempfile.TemporaryDirectory(prefix="zlyme-same-") as temporary:
            root = Path(temporary)
            image = root / "image.sqfs"
            image.write_bytes(b"image")
            shared = root / "both"
            code, error = self._cli(
                [
                    "--image",
                    str(image),
                    "--unsquashfs",
                    "/bin/false",
                    "--output",
                    str(shared),
                    "--metadata",
                    str(shared),
                    "--timeout-seconds",
                    "30",
                ]
            )
        self.assertEqual(code, 1)
        self.assertIn("aliases", error)
        self.assertFalse(shared.exists())

    def test_extraction_destinations_are_confined(self):
        repository = Path(__file__).resolve().parents[2]
        with tempfile.TemporaryDirectory(prefix="zlyme-guard-") as temporary:
            root = Path(temporary)
            image = root / "in" / "image.sqfs"
            image.parent.mkdir()
            image.write_bytes(b"image")
            with self.assertRaises(self.mod.ListError):
                self.mod._guard_destination(image.parent / "extract", image, repository)
            with self.assertRaises(self.mod.ListError):
                self.mod._guard_destination(repository / "scripts", image, repository)
            output = root / "output"
            (output / "images").mkdir(parents=True)
            (output / "build").mkdir()
            (output / "host").mkdir()
            firmware = output / "images" / "root.sqfs"
            firmware.write_bytes(b"image")
            self.assertEqual(self.mod._buildroot_output(firmware), output)
            with self.assertRaises(self.mod.ListError):
                self.mod._guard_destination(output / "host", firmware, repository)
            self.mod._guard_destination(root / "elsewhere", image, repository)

    def test_stub_failure_publishes_nothing(self):
        with tempfile.TemporaryDirectory(prefix="zlyme-stub-fail-") as temporary:
            root = Path(temporary)
            image = root / "image.sqfs"
            image.write_bytes(b"unchanged image bytes")
            before = image.read_bytes()
            stub = _write_stub(
                root,
                "os.makedirs(dest, exist_ok=True)\n"
                "open(os.path.join(dest, 'partial'), 'w', encoding='utf-8').write("
                "'schema=zlyme-rootfs-path-list/1\\n')\n"
                "sys.stderr.write('FATAL ERROR: injected\\n')\n"
                "raise SystemExit(2)\n",
            )
            output = root / "paths.txt"
            metadata = root / "paths.json"
            code, error = self._cli(
                [
                    "--image",
                    str(image),
                    "--unsquashfs",
                    str(stub),
                    "--output",
                    str(output),
                    "--metadata",
                    str(metadata),
                    "--timeout-seconds",
                    "30",
                ]
            )
            self.assertEqual(code, 1)
            self.assertIn("exit 2", error)
            self.assertFalse(output.exists())
            self.assertFalse(metadata.exists())
            self.assertEqual(list(root.glob(".zlyme-path-list-*")), [])
            self.assertEqual(image.read_bytes(), before)

    def test_stub_newline_publishes_nothing(self):
        with tempfile.TemporaryDirectory(prefix="zlyme-stub-nl-") as temporary:
            root = Path(temporary)
            image = root / "image.sqfs"
            image.write_bytes(b"unchanged")
            stub = _write_stub(
                root,
                "fd = os.open(os.path.join(dest, 'zq9\\nxq9'), os.O_CREAT | os.O_WRONLY, 0o644)\n"
                "os.close(fd)\n"
                "raise SystemExit(0)\n",
            )
            output = root / "paths.txt"
            metadata = root / "paths.json"
            code, error = self._cli(
                [
                    "--image",
                    str(image),
                    "--unsquashfs",
                    str(stub),
                    "--output",
                    str(output),
                    "--metadata",
                    str(metadata),
                    "--timeout-seconds",
                    "30",
                ]
            )
            self.assertEqual(code, 1)
            self.assertIn("reason=newline", error)
            self.assertIn("byte_length=", error)
            self.assertIn("sha256=", error)
            self.assertNotIn("zq9", error)
            self.assertNotIn("xq9", error)
            self.assertFalse(output.exists())
            self.assertFalse(metadata.exists())
            self.assertEqual(image.read_bytes(), b"unchanged")

    def test_stub_success_matches_the_reconciler_and_cleans_up(self):
        with tempfile.TemporaryDirectory(prefix="zlyme-stub-ok-") as temporary:
            root = Path(temporary)
            image = root / "in" / "image.sqfs"
            image.parent.mkdir()
            payload = b"stub image bytes"
            image.write_bytes(payload)
            stub = _write_stub(
                root,
                "os.makedirs(os.path.join(dest, 'usr', 'bin'), exist_ok=True)\n"
                "open(os.path.join(dest, 'usr', 'bin', 'kept'), 'w', encoding='utf-8').write('kept\\n')\n"
                "os.symlink('missing', os.path.join(dest, 'usr', 'bin', 'gone'))\n"
                "raise SystemExit(0)\n",
            )
            output = root / "paths.txt"
            metadata = root / "paths.json"
            previous = os.environ.get("TMPDIR")
            os.environ["TMPDIR"] = str(root / "extract-parent")
            (root / "extract-parent").mkdir()
            try:
                code, error = self._cli(
                    [
                        "--image",
                        str(image),
                        "--unsquashfs",
                        str(stub),
                        "--output",
                        str(output),
                        "--metadata",
                        str(metadata),
                        "--timeout-seconds",
                        "30",
                    ]
                )
            finally:
                if previous is None:
                    os.environ.pop("TMPDIR", None)
                else:
                    os.environ["TMPDIR"] = previous
            self.assertEqual(code, 0, error)
            self.assertEqual(list((root / "extract-parent").glob("zlyme-squashfs-list-*")), [])
            text = output.read_bytes()
            self.assertEqual(
                text,
                b"schema=zlyme-rootfs-path-list/1\n"
                b"f\tusr/bin/kept\n"
                b"l\tusr/bin/gone\tmissing\n",
            )
            document = json.loads(metadata.read_text(encoding="utf-8"))
            self.assertEqual(document["schema"], "zlyme-squashfs-path-list-metadata/1")
            self.assertEqual(document["image_sha256"], hashlib.sha256(payload).hexdigest())
            self.assertEqual(document["image_size"], len(payload))
            self.assertEqual(document["path_list_sha256"], hashlib.sha256(text).hexdigest())
            self.assertEqual(document["completeness"], "representable-regular-files-and-symlinks")
            self.assertFalse(document["exhaustive_inode_inventory"])
            self.assertFalse(document["release_specific_claim"])
            self.assertFalse(document["build_observed"])
            self.assertFalse(document["symlinks_followed"])
            self.assertFalse(document["xattrs_recorded"])
            self.assertFalse(document["input_image_modified"])
            self.assertEqual(document["inode_scope"], ["regular-file", "symlink"])
            self.assertEqual(image.read_bytes(), payload)
            report = self._reconcile(
                b"fixture-kept,./usr/bin/kept\nfixture-link,./usr/bin/gone\n",
                text,
            )
            self.assertEqual(report["rejected"], [])
            self.assertFalse(report["release_specific_claim"])
            self.assertFalse(report["build_observed"])
            self.assertEqual(report["byte_provenance"], "not-established")
            by_path = {row["path"]: row for row in report["paths"]}
            self.assertEqual(by_path["usr/bin/kept"]["outcome"], "present-in-both")
            self.assertEqual(by_path["usr/bin/kept"]["attribution"], "one-listed-name")
            self.assertEqual(by_path["usr/bin/gone"]["rootfs_kind"], "l")
            self.assertEqual(by_path["usr/bin/gone"]["link_target"], "missing")
            self.assertFalse(by_path["usr/bin/gone"]["link_followed"])
            for name in FORBIDDEN_NAMES:
                self.assertNotIn(name, metadata.read_text(encoding="utf-8"))

    def test_publish_removes_a_path_list_when_metadata_fails(self):
        with tempfile.TemporaryDirectory(prefix="zlyme-rollback-") as temporary:
            root = Path(temporary)
            image = root / "image.sqfs"
            image.write_bytes(b"image")
            stub = _write_stub(
                root,
                "os.makedirs(os.path.join(dest, 'usr'), exist_ok=True)\n"
                "open(os.path.join(dest, 'usr', 'kept'), 'w', encoding='utf-8').write('kept\\n')\n"
                "raise SystemExit(0)\n",
            )
            output = root / "paths.txt"
            metadata = root / "paths.json"
            real = self.mod._write_bytes
            calls = {"n": 0}

            def flaky(path, data):
                calls["n"] += 1
                if calls["n"] == 2:
                    raise OSError("injected")
                real(path, data)

            self.mod._write_bytes = flaky
            try:
                with self.assertRaises(self.mod.ListError):
                    self.mod.produce(image, stub, output, metadata, 30)
            finally:
                self.mod._write_bytes = real
            self.assertFalse(output.exists())
            self.assertFalse(metadata.exists())
            self.assertEqual(list(root.glob(".zlyme-path-list-*")), [])
            self.assertGreaterEqual(calls["n"], 2)

    def test_relative_unsquashfs_is_resolved_from_the_working_directory(self):
        keep = (
            "open(os.path.join(dest, 'kept'), 'w', encoding='utf-8').write('kept\\n')\n"
            "raise SystemExit(0)\n"
        )
        with tempfile.TemporaryDirectory(prefix="zlyme-rel-") as temporary:
            root = Path(temporary)
            image = root / "in" / "image.sqfs"
            image.parent.mkdir()
            image.write_bytes(b"img")
            bindir = root / "bin"
            bindir.mkdir()
            _write_stub(bindir, keep).rename(bindir / "unsquashfs")
            output = root / "paths.txt"
            metadata = root / "paths.json"
            previous = os.getcwd()
            os.chdir(root)
            try:
                code, error = self._cli(
                    [
                        "--image",
                        str(image),
                        "--unsquashfs",
                        "bin/unsquashfs",
                        "--output",
                        str(output),
                        "--metadata",
                        str(metadata),
                        "--timeout-seconds",
                        "30",
                    ]
                )
            finally:
                os.chdir(previous)
            self.assertEqual(code, 0, error)
            self.assertEqual(
                output.read_bytes(),
                b"schema=zlyme-rootfs-path-list/1\nf\tkept\n",
            )
            decoy = Path("/tmp/unsquashfs")
            if decoy.exists():
                return
            nested = root / "tmp"
            nested.mkdir()
            _write_stub(nested, keep).rename(nested / "unsquashfs")
            decoy_src = root / "decoy-src"
            decoy_src.mkdir()
            shutil.copyfile(_write_stub(decoy_src, "raise SystemExit(0)\n"), decoy)
            decoy.chmod(0o755)
            collided = root / "collided.txt"
            try:
                os.chdir(root)
                code, error = self._cli(
                    [
                        "--image",
                        str(image),
                        "--unsquashfs",
                        "tmp/unsquashfs",
                        "--output",
                        str(collided),
                        "--metadata",
                        str(root / "collided.json"),
                        "--timeout-seconds",
                        "30",
                    ]
                )
            finally:
                os.chdir(previous)
                decoy.unlink(missing_ok=True)
            self.assertEqual(code, 0, error)
            self.assertIn(b"f\tkept\n", collided.read_bytes())
            self.assertFalse(decoy.exists())

    def test_device_node_image_publishes_nothing(self):
        if self.tools is None:
            self.skipTest("unsquashfs and mksquashfs are not available")
        unsquashfs, mksquashfs = self.tools
        with tempfile.TemporaryDirectory(prefix="zlyme-devnode-") as temporary:
            root = Path(temporary)
            source = root / "src"
            (source / "dev").mkdir(parents=True)
            (source / "kept").write_text("kept\n", encoding="utf-8")
            image = root / "image.sqfs"
            result = subprocess.run(
                [
                    str(mksquashfs),
                    str(source),
                    str(image),
                    "-noappend",
                    "-no-xattrs",
                    "-all-root",
                    "-processors",
                    "1",
                    "-p",
                    "dev/console c 644 0 0 5 1",
                    "-p",
                    "dev/loop0 b 644 0 0 7 0",
                ],
                capture_output=True,
                timeout=60,
            )
            self.assertEqual(result.returncode, 0, result.stderr.decode("utf-8", "replace")[-400:])
            before = image.read_bytes()
            output = root / "paths.txt"
            metadata = root / "paths.json"
            code, error = self._cli(self._args(image, unsquashfs, output, metadata))
            self.assertEqual(code, 1)
            self.assertIn("unsquashfs failed", error)
            self.assertFalse(output.exists())
            self.assertFalse(metadata.exists())
            self.assertEqual(list(root.glob(".zlyme-path-list-*")), [])
            self.assertEqual(image.read_bytes(), before)

    def test_root_is_refused(self):
        real = os.geteuid
        self.mod.os.geteuid = lambda: 0
        try:
            with self.assertRaises(self.mod.ListError) as caught:
                self.mod.produce(Path("image"), Path("tool"), Path("out"), Path("meta"), 30)
        finally:
            self.mod.os.geteuid = real
        self.assertIn("root", str(caught.exception))

    def test_cli_entrypoint_rejects_a_build_label(self):
        error = io.StringIO()
        with self.assertRaises(SystemExit):
            with contextlib.redirect_stderr(error):
                self.mod.main(
                    [
                        "--image",
                        "image",
                        "--unsquashfs",
                        "unsquashfs",
                        "--output",
                        "out",
                        "--metadata",
                        "meta",
                        "--build",
                        "label",
                    ]
                )
        self.assertIn("unrecognized arguments", error.getvalue())

    def test_round_trip_and_pathological_images(self):
        if self.tools is None:
            self.skipTest("unsquashfs and mksquashfs are not available")
        unsquashfs, mksquashfs = self.tools
        with tempfile.TemporaryDirectory(prefix="zlyme-round-") as temporary:
            root = Path(temporary)
            source = root / "src"
            outside = root / "outside"
            _populate(source, outside)
            leaked_before = (outside / "LEAKED.txt").read_bytes()
            hostname = Path("/etc/hostname")
            hostname_before = hostname.stat().st_mtime_ns if hostname.exists() else None
            image = root / "image.sqfs"
            self._make_image(mksquashfs, source, image)
            before = image.read_bytes()
            output = root / "paths.txt"
            metadata = root / "paths.json"
            code, error = self._cli(self._args(image, unsquashfs, output, metadata))
            self.assertEqual(code, 0, error)
            first = output.read_bytes()
            first_meta = metadata.read_bytes()
            self.assertEqual(first, _expected_list())
            self.assertEqual(image.read_bytes(), before)
            code, error = self._cli(self._args(image, unsquashfs, output, metadata))
            self.assertEqual(code, 0, error)
            self.assertEqual(output.read_bytes(), first)
            self.assertEqual(metadata.read_bytes(), first_meta)
            document = json.loads(first_meta.decode("utf-8"))
            self.assertEqual(document["image_sha256"], hashlib.sha256(before).hexdigest())
            self.assertEqual(document["image_size"], len(before))
            self.assertEqual(document["path_list_sha256"], hashlib.sha256(first).hexdigest())
            self.assertEqual(document["counts"]["regular_files"], 6)
            self.assertEqual(document["counts"]["symlinks"], 5)
            self.assertEqual(document["counts"]["fifos"], 1)
            self.assertEqual(document["counts"]["sockets"], 1)
            self.assertEqual(document["counts"]["path_list_records"], 11)
            self.assertEqual(document["excluded_unrepresentable"], [])
            self.assertTrue(document["unsquashfs"]["version"].startswith("unsquashfs version "))
            self.assertNotIn("-force", document["unsquashfs"]["arguments"])
            self.assertEqual((outside / "LEAKED.txt").read_bytes(), leaked_before)
            if hostname_before is not None:
                self.assertEqual(hostname.stat().st_mtime_ns, hostname_before)
            for name in FORBIDDEN_NAMES:
                self.assertNotIn(name, FILE_LIST.decode("utf-8"))
            report = self._reconcile(FILE_LIST, first)
            self.assertEqual(report["rejected"], [])
            self.assertFalse(report["release_specific_claim"])
            self.assertFalse(report["supplied_identifiers_are_build_evidence"])
            self.assertEqual(report["byte_provenance"], "not-established")
            by_path = {row["path"]: row for row in report["paths"]}
            arrow = by_path["usr/share/demo/note -> one.txt"]
            self.assertEqual(arrow["rootfs_kind"], "f")
            self.assertEqual(arrow["outcome"], "present-in-both")
            self.assertEqual(arrow["attribution"], "one-listed-name")
            comma = by_path["usr/share/demo/comma,name.txt"]
            self.assertEqual(comma["outcome"], "present-in-both")
            link = by_path["usr/bin/gone"]
            self.assertEqual(link["rootfs_kind"], "l")
            self.assertFalse(link["link_followed"])
            self.assertEqual(by_path["usr/lib/abs"]["outcome"], "rootfs-only")
            self.assertEqual(by_path["subdir/escape"]["link_target"], "../../outside/LEAKED.txt")
            self._assert_image_failure(mksquashfs, unsquashfs, root, "newline", "zq9\nxq9", "newline")
            self._assert_image_failure(mksquashfs, unsquashfs, root, "tab", "zq9\txq9", "tab")
            self._assert_link_failure(mksquashfs, unsquashfs, root)
            self._assert_utf8_failure(mksquashfs, unsquashfs, root)
            plain = root / "plain.txt"
            plain.write_bytes(b"this is not a squashfs")
            plain_before = plain.read_bytes()
            bad_out = root / "bad-paths.txt"
            bad_meta = root / "bad-meta.json"
            code, error = self._cli(self._args(plain, unsquashfs, bad_out, bad_meta))
            self.assertEqual(code, 1)
            self.assertIn("unsquashfs failed", error)
            self.assertFalse(bad_out.exists())
            self.assertFalse(bad_meta.exists())
            self.assertEqual(plain.read_bytes(), plain_before)

    def _args(self, image, unsquashfs, output, metadata):
        return [
            "--image",
            str(image),
            "--unsquashfs",
            str(unsquashfs),
            "--output",
            str(output),
            "--metadata",
            str(metadata),
            "--timeout-seconds",
            "60",
        ]

    def _make_image(self, mksquashfs, source, image):
        result = subprocess.run(
            [
                str(mksquashfs),
                str(source),
                str(image),
                "-noappend",
                "-no-xattrs",
                "-all-root",
                "-processors",
                "1",
            ],
            capture_output=True,
            timeout=60,
        )
        if result.returncode != 0:
            self.fail(result.stderr.decode("utf-8", "replace")[-400:])

    def _assert_image_failure(self, mksquashfs, unsquashfs, root, label, name, reason):
        source = root / ("%s-src" % label)
        source.mkdir()
        os.open(os.path.join(os.fsencode(source), os.fsencode(name)), os.O_CREAT | os.O_WRONLY, 0o644)
        image = root / ("%s.sqfs" % label)
        self._make_image(mksquashfs, source, image)
        before = image.read_bytes()
        output = root / ("%s-paths.txt" % label)
        metadata = root / ("%s-meta.json" % label)
        code, error = self._cli(self._args(image, unsquashfs, output, metadata))
        self.assertEqual(code, 1)
        self.assertIn("reason=%s" % reason, error)
        self.assertNotIn("zq9", error)
        self.assertNotIn("xq9", error)
        self.assertFalse(output.exists())
        self.assertFalse(metadata.exists())
        self.assertEqual(image.read_bytes(), before)

    def _assert_link_failure(self, mksquashfs, unsquashfs, root):
        source = root / "link-src"
        source.mkdir()
        os.symlink("zq9\txq9", source / "link-bad")
        image = root / "link.sqfs"
        self._make_image(mksquashfs, source, image)
        before = image.read_bytes()
        output = root / "link-paths.txt"
        metadata = root / "link-meta.json"
        code, error = self._cli(self._args(image, unsquashfs, output, metadata))
        self.assertEqual(code, 1)
        self.assertIn("reason=tab", error)
        self.assertIn("symlink-target", error)
        self.assertNotIn("zq9", error)
        self.assertFalse(output.exists())
        self.assertFalse(metadata.exists())
        self.assertEqual(image.read_bytes(), before)

    def _assert_utf8_failure(self, mksquashfs, unsquashfs, root):
        source = root / "utf8-src"
        source.mkdir()
        os.open(os.path.join(os.fsencode(source), b"zq9\xffxq9"), os.O_CREAT | os.O_WRONLY, 0o644)
        image = root / "utf8.sqfs"
        self._make_image(mksquashfs, source, image)
        before = image.read_bytes()
        output = root / "utf8-paths.txt"
        metadata = root / "utf8-meta.json"
        code, error = self._cli(self._args(image, unsquashfs, output, metadata))
        self.assertEqual(code, 1)
        self.assertIn("reason=utf-8", error)
        self.assertNotIn("zq9", error)
        self.assertFalse(output.exists())
        self.assertFalse(metadata.exists())
        self.assertEqual(image.read_bytes(), before)
        try:
            os.symlink("a" * 4097, source / "too-long")
        except OSError:
            with self.assertRaises(self.mod.Unrepresentable):
                self.mod._check_link_target(b"a" * 4097)
            return
        self.fail("the kernel accepted a 4097-byte symlink; extend the image fixture")


if __name__ == "__main__":
    unittest.main()
