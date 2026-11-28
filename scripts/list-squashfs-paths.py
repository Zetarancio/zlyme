#!/usr/bin/env python3
"""List regular files and symlinks in one SquashFS image.

The output text is schema zlyme-rootfs-path-list/1. A companion JSON
file, schema zlyme-squashfs-path-list-metadata/1, records the image
digest, the path-list digest, and the limits of that text. The path
list does not assign package ownership, runtime reachability, or
upstream provenance. It does not claim a release.

Extraction uses the unsquashfs binary named by --unsquashfs. The
command is strict, does not follow symlinks, and does not keep
extended attributes. After a zero exit, the tree is walked with
lstat and readlink. Human-readable unsquashfs listings are not parsed.

This tool is for a locally trusted image and a locally trusted
unsquashfs. It is not a sandbox for a hostile image in a privileged
service.
"""

import argparse
import hashlib
import json
import os
import stat
import subprocess
import sys
import tempfile
from pathlib import Path


PATH_LIST_SCHEMA = "zlyme-rootfs-path-list/1"
METADATA_SCHEMA = "zlyme-squashfs-path-list-metadata/1"
PRODUCER = "zlyme-squashfs-path-list"
PRODUCER_VERSION = "1"
LINK_TARGET_MAX = 4096
DEFAULT_TIMEOUT = 180
MAX_TIMEOUT = 3600
EXTRACT_ARGUMENTS = (
    "-strict-errors",
    "-no-xattrs",
    "-quiet",
    "-no-progress",
    "-processors",
    "1",
    "-dest",
)
HELP_MARKERS = (
    b"rict-errors",
    b"do not extract xattrs",
    b"extract to <pathname>",
    b"no verbose output",
    b"do not display the progress bar",
)
COUNT_KEYS = {
    "block-device": "block_devices",
    "character-device": "character_devices",
    "directory": "directories",
    "fifo": "fifos",
    "regular-file": "regular_files",
    "socket": "sockets",
    "symlink": "symlinks",
}
EXCLUDED_TYPES = (
    "block-device",
    "character-device",
    "directory",
    "fifo",
    "socket",
)
LIMITATIONS = (
    "The path list contains regular files and symbolic links only.",
    "Directories, sockets, and FIFOs are counted and are not records.",
    "Character and block devices are not records. unsquashfs cannot create them unless it is root, and -strict-errors makes that failure fatal. This tool refuses root, so an image that contains either device is not listed.",
    "The image root is counted as a directory and is not a path-list record.",
    "This is not an inventory of every SquashFS inode type.",
    "Symbolic links are not followed. Absolute and dangling targets are stored as text.",
    "Extended attributes are not recorded.",
    "A tab, newline, carriage return, other byte below 32, or invalid UTF-8 in a regular-file path or a symlink record fails the run.",
    "A link target longer than 4096 characters fails the run.",
    "The image SHA-256 covers the exact input bytes. It is not a source-archive digest and not a per-file digest.",
    "release_specific_claim and build_observed stay false. The tool accepts no build label.",
    "The tool does not assign package ownership or runtime reachability.",
    "The tool is for a locally trusted image and unsquashfs, not hostile image processing in a privileged service.",
    "A non-zero unsquashfs status publishes nothing. Exit 2 is a failure because unsquashfs can continue after a non-fatal error.",
    "Choose new output paths. If metadata publication fails after the path list is replaced, that path list is removed.",
)


class ListError(ValueError):
    """The image cannot be listed."""


class Unrepresentable(ListError):
    """A regular-file or symlink record cannot be stored losslessly."""

    def __init__(self, kind, raw, reason):
        self.kind = kind
        self.byte_length = len(raw)
        self.sha256 = hashlib.sha256(raw).hexdigest()
        self.reason = reason
        super().__init__(
            "unrepresentable %s: reason=%s byte_length=%d sha256=%s"
            % (kind, reason, self.byte_length, self.sha256)
        )


def _inode_class(mode):
    if stat.S_ISLNK(mode):
        return "symlink"
    if stat.S_ISREG(mode):
        return "regular-file"
    if stat.S_ISDIR(mode):
        return "directory"
    if stat.S_ISBLK(mode):
        return "block-device"
    if stat.S_ISCHR(mode):
        return "character-device"
    if stat.S_ISFIFO(mode):
        return "fifo"
    if stat.S_ISSOCK(mode):
        return "socket"
    raise ListError("unrecognised inode type %#o" % stat.S_IFMT(mode))


def _field_reason(raw):
    """Return why raw cannot be a text field, or None when it can."""
    if not raw:
        return "empty"
    try:
        text = raw.decode("utf-8")
    except UnicodeError:
        return "utf-8"
    if "\t" in text:
        return "tab"
    if "\n" in text or "\r" in text:
        return "newline"
    if any(ord(character) < 32 for character in text):
        return "control"
    return None


def _check_path(raw, kind):
    reason = _field_reason(raw)
    if reason == "empty":
        raise Unrepresentable(kind, raw, "path-empty")
    if reason:
        raise Unrepresentable(kind, raw, reason)
    text = raw.decode("utf-8")
    if text.startswith("/"):
        raise Unrepresentable(kind, raw, "path-absolute")
    if text.endswith("/"):
        raise Unrepresentable(kind, raw, "path-trailing-separator")
    if any(part in ("", ".", "..") for part in text.split("/")):
        raise Unrepresentable(kind, raw, "path-component")
    return text


def _check_link_target(raw):
    reason = _field_reason(raw)
    if reason == "empty":
        raise Unrepresentable("symlink-target", raw, "link-target-empty")
    if reason:
        raise Unrepresentable("symlink-target", raw, reason)
    text = raw.decode("utf-8")
    if len(text) > LINK_TARGET_MAX:
        raise Unrepresentable("symlink-target", raw, "link-target-length")
    return text


def _excluded_name(raw):
    """Describe an excluded name that the path list cannot carry."""
    reason = _field_reason(raw)
    if reason is None and raw not in (b".", b"..") and b"/" not in raw:
        return None
    if reason is None:
        reason = "path-component"
    return {
        "byte_length": len(raw),
        "reason": reason,
        "sha256": hashlib.sha256(raw).hexdigest(),
    }


def _walk(root):
    root_bytes = os.fsencode(root)
    counts = {key: 0 for key in COUNT_KEYS.values()}
    rows = []
    excluded = []
    seen_directories = set()

    def visit(directory, relative):
        info = os.lstat(directory)
        if not stat.S_ISDIR(info.st_mode):
            raise ListError("extraction destination is not a directory")
        identity = (info.st_dev, info.st_ino)
        if identity in seen_directories:
            raise ListError("directory inode repeated while walking the extraction")
        seen_directories.add(identity)
        counts["directories"] += 1
        try:
            entries = list(os.scandir(directory))
        except OSError as exc:
            raise ListError("cannot read an extracted directory") from exc
        for entry in entries:
            name = entry.name
            if not isinstance(name, bytes):
                name = os.fsencode(name)
            if name in (b"", b".", b"..") or b"/" in name:
                raise ListError("extracted directory entry escapes the destination")
            relative_name = name if not relative else relative + b"/" + name
            expected = root_bytes if not relative_name else root_bytes + b"/" + relative_name
            actual = entry.path if isinstance(entry.path, bytes) else os.fsencode(entry.path)
            if actual != expected:
                raise ListError("extracted entry left the destination")
            try:
                entry_info = entry.stat(follow_symlinks=False)
            except OSError as exc:
                raise ListError("cannot lstat an extracted entry") from exc
            kind = _inode_class(entry_info.st_mode)
            if kind == "symlink":
                try:
                    target = os.readlink(entry.path)
                except OSError as exc:
                    raise ListError("cannot read an extracted symlink") from exc
                if isinstance(target, str):
                    target = os.fsencode(target)
                rows.append(
                    (
                        "l",
                        _check_path(relative_name, "symlink-path"),
                        _check_link_target(target),
                    )
                )
                counts["symlinks"] += 1
            elif kind == "regular-file":
                rows.append(("f", _check_path(relative_name, "regular-file-path"), None))
                counts["regular_files"] += 1
            elif kind == "directory":
                note = _excluded_name(name)
                if note is not None:
                    note["inode_type"] = "directory"
                    excluded.append(note)
                visit(actual, relative_name)
            else:
                counts[COUNT_KEYS[kind]] += 1
                note = _excluded_name(name)
                if note is not None:
                    note["inode_type"] = kind
                    excluded.append(note)

    visit(root_bytes, b"")
    paths = [row[1] for row in rows]
    if len(paths) != len(set(paths)):
        raise ListError("duplicate relative path in the extraction")
    excluded.sort(key=lambda item: (item["inode_type"], item["sha256"], item["reason"]))
    return rows, counts, excluded


def render_path_list(rows):
    rendered = []
    for kind, path, target in rows:
        if kind == "f":
            rendered.append("f\t%s" % path)
        elif kind == "l":
            rendered.append("l\t%s\t%s" % (path, target))
        else:
            raise ListError("internal record kind is not f or l")
    lines = ["schema=%s" % PATH_LIST_SCHEMA]
    lines.extend(sorted(rendered))
    return ("\n".join(lines) + "\n").encode("utf-8")


def _metadata(image_sha256, image_size, path_list, counts, excluded, version, timeout):
    document = {
        "build_observed": False,
        "completeness": "representable-regular-files-and-symlinks",
        "counts": {
            "block_devices": counts["block_devices"],
            "character_devices": counts["character_devices"],
            "directories": counts["directories"],
            "fifos": counts["fifos"],
            "path_list_records": counts["regular_files"] + counts["symlinks"],
            "regular_files": counts["regular_files"],
            "sockets": counts["sockets"],
            "symlinks": counts["symlinks"],
        },
        "excluded_from_path_list": list(EXCLUDED_TYPES),
        "excluded_unrepresentable": excluded,
        "exhaustive_inode_inventory": False,
        "image_sha256": image_sha256,
        "image_size": image_size,
        "inode_scope": ["regular-file", "symlink"],
        "input_image_modified": False,
        "limitations": list(LIMITATIONS),
        "path_list_schema": PATH_LIST_SCHEMA,
        "path_list_sha256": hashlib.sha256(path_list).hexdigest(),
        "producer": PRODUCER,
        "producer_version": PRODUCER_VERSION,
        "release_specific_claim": False,
        "schema": METADATA_SCHEMA,
        "symlinks_followed": False,
        "timeout_seconds": timeout,
        "unsquashfs": {
            "arguments": list(EXTRACT_ARGUMENTS),
            "version": version,
        },
        "xattrs_recorded": False,
    }
    return (json.dumps(document, indent=2, sort_keys=True) + "\n").encode("utf-8")


def _hash_file(path):
    digest = hashlib.sha256()
    size = 0
    try:
        handle = os.open(path, os.O_RDONLY | os.O_NOFOLLOW)
    except OSError as exc:
        raise ListError("image could not be opened") from exc
    try:
        info = os.fstat(handle)
        if not stat.S_ISREG(info.st_mode):
            raise ListError("image is not a regular file")
        while True:
            chunk = os.read(handle, 1024 * 1024)
            if not chunk:
                break
            digest.update(chunk)
            size += len(chunk)
    finally:
        os.close(handle)
    return digest.hexdigest(), size


def _same_inode(left, right):
    try:
        if left.expanduser().resolve() == right.expanduser().resolve():
            return True
    except OSError as exc:
        raise ListError("path could not be resolved") from exc
    if not left.exists() or not right.exists():
        return False
    try:
        left_stat = left.stat()
        right_stat = right.stat()
    except OSError as exc:
        raise ListError("path could not be resolved") from exc
    return (left_stat.st_dev, left_stat.st_ino) == (right_stat.st_dev, right_stat.st_ino)


def _reject_output(path, label):
    if path.is_symlink():
        raise ListError("%s is a symlink" % label)
    if path.exists() and path.is_dir():
        raise ListError("%s is a directory" % label)
    if path.exists() and not path.is_file():
        raise ListError("%s is not a regular file" % label)
    parent = path.parent
    if parent.is_symlink() or not parent.is_dir():
        raise ListError("%s directory is not a directory" % label)


def _within(path, root):
    try:
        path.resolve().relative_to(root.resolve())
    except (OSError, ValueError):
        return False
    return True


def _buildroot_output(image):
    """Return a Buildroot output directory that contains this image, if obvious."""
    for parent in image.resolve().parents:
        if parent.name != "images":
            continue
        output = parent.parent
        if (output / "build").is_dir() and (output / "host").is_dir():
            return output
    return None


def _tool_env():
    env = os.environ.copy()
    env.pop("PAGER", None)
    env.pop("SQFS_CMDLINE", None)
    return env


def _run_tool(command, timeout):
    try:
        return subprocess.run(
            command,
            capture_output=True,
            cwd=os.sep,
            env=_tool_env(),
            timeout=timeout,
        )
    except subprocess.TimeoutExpired as exc:
        raise ListError("unsquashfs exceeded the time limit") from exc
    except OSError as exc:
        raise ListError("unsquashfs could not be started") from exc


def _sanitize(data):
    if not data:
        return ""
    cleaned = bytearray()
    for byte in data[:800]:
        if byte in (9, 10, 13) or 32 <= byte < 127:
            cleaned.append(byte)
        else:
            cleaned.append(ord("?"))
    return " ".join(cleaned.decode("ascii").split())[:400]


def _require_tool(tool):
    """Return the version and the absolute regular file that will be executed.

    A relative path is resolved from the caller's working directory. The
    later command runs with cwd / so the path must already be absolute.
    """
    try:
        target = tool.expanduser().resolve()
    except OSError as exc:
        raise ListError("unsquashfs could not be resolved") from exc
    if not target.is_absolute() or target.is_symlink() or not target.is_file():
        raise ListError("unsquashfs must be an executable regular file")
    if not os.access(target, os.X_OK):
        raise ListError("unsquashfs must be an executable regular file")
    result = _run_tool([str(target), "-no-pager", "-help-all"], 15)
    text = result.stdout + result.stderr
    if result.returncode != 0 or any(marker not in text for marker in HELP_MARKERS):
        raise ListError(
            "unsquashfs help does not describe strict-errors, no-xattrs, dest, quiet, and no-progress"
        )
    version = _run_tool([str(target), "-version"], 15)
    # unsquashfs 4.7.5 prints the version and then exits 1 because no
    # filesystem operand was given. The version line is the evidence.
    if not version.stdout:
        raise ListError("unsquashfs -version produced no version text")
    line = version.stdout.splitlines()[0]
    if not line or any(byte < 32 or byte == 127 for byte in line):
        raise ListError("unsquashfs version text is not usable")
    try:
        text = line.decode("utf-8")
    except UnicodeError as exc:
        raise ListError("unsquashfs version text is not UTF-8") from exc
    if not text.startswith("unsquashfs version "):
        raise ListError("unsquashfs version text is not usable")
    return text, target


def _extract(tool, image, destination, timeout):
    command = [str(tool), *EXTRACT_ARGUMENTS, str(destination), str(image)]
    result = _run_tool(command, timeout)
    if result.returncode != 0:
        detail = _sanitize(result.stderr or result.stdout)
        message = "unsquashfs failed with exit %s" % result.returncode
        if detail:
            message = "%s: %s" % (message, detail)
        raise ListError(message)


def _guard_destination(destination, image, repository):
    if _within(destination, repository):
        raise ListError("extraction directory is inside the repository")
    if _within(destination, image.parent):
        raise ListError("extraction directory is inside the image directory")
    output = _buildroot_output(image)
    if output is not None and _within(destination, output):
        raise ListError("extraction directory is inside the Buildroot output tree")


def _write_temp(parent, data):
    handle = tempfile.NamedTemporaryFile(
        dir=parent, prefix=".zlyme-path-list-", suffix=".tmp", delete=False
    )
    try:
        handle.write(data)
        handle.flush()
        os.fsync(handle.fileno())
    finally:
        handle.close()
    return Path(handle.name)


def _publish(output, metadata, path_list, meta_bytes):
    temps = []
    published = []
    try:
        list_tmp = _write_temp(output.parent, path_list)
        temps.append(list_tmp)
        meta_tmp = _write_temp(metadata.parent, meta_bytes)
        temps.append(meta_tmp)
        os.replace(list_tmp, output)
        temps.remove(list_tmp)
        published.append(output)
        os.replace(meta_tmp, metadata)
        temps.remove(meta_tmp)
    except Exception:
        for path in published:
            try:
                os.unlink(path)
            except OSError:
                pass
        raise
    finally:
        for path in temps:
            try:
                os.unlink(path)
            except OSError:
                pass


def produce(image, unsquashfs, output, metadata, timeout):
    if hasattr(os, "geteuid") and os.geteuid() == 0:
        raise ListError("refusing to run as root")
    if timeout < 1 or timeout > MAX_TIMEOUT:
        raise ListError("timeout must be from 1 to %s seconds" % MAX_TIMEOUT)
    if image.is_symlink() or not image.is_file():
        raise ListError("image must be a regular file")
    _reject_output(output, "output")
    _reject_output(metadata, "metadata")
    paths = (image, output, metadata)
    for index, left in enumerate(paths):
        for right in paths[index + 1 :]:
            if _same_inode(left, right):
                raise ListError("output path aliases an input or the other output")
    version, tool = _require_tool(unsquashfs)
    image_sha256, image_size = _hash_file(image)
    repository = Path(__file__).resolve().parents[1]
    outcome_error = None
    walked = None
    try:
        with tempfile.TemporaryDirectory(prefix="zlyme-squashfs-list-") as temporary:
            destination = Path(temporary)
            _guard_destination(destination, image, repository)
            try:
                image_path = image.resolve()
            except OSError as exc:
                raise ListError("image path could not be resolved") from exc
            _extract(tool, image_path, destination, timeout)
            walked = _walk(destination)
    except ListError as exc:
        outcome_error = exc
    again_sha256, again_size = _hash_file(image)
    if (image_sha256, image_size) != (again_sha256, again_size):
        raise ListError("input image changed")
    if outcome_error is not None:
        raise outcome_error
    rows, counts, excluded = walked
    path_list = render_path_list(rows)
    meta_bytes = _metadata(
        image_sha256, image_size, path_list, counts, excluded, version, timeout
    )
    try:
        _publish(output, metadata, path_list, meta_bytes)
    except OSError as exc:
        raise ListError("could not publish the path list") from exc


def main(argv):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--image", required=True, type=Path)
    parser.add_argument("--unsquashfs", required=True, type=Path)
    parser.add_argument("--output", required=True, type=Path)
    parser.add_argument("--metadata", required=True, type=Path)
    parser.add_argument("--timeout-seconds", type=int, default=DEFAULT_TIMEOUT)
    args = parser.parse_args(argv)
    try:
        produce(
            args.image,
            args.unsquashfs,
            args.output,
            args.metadata,
            args.timeout_seconds,
        )
    except ListError as exc:
        print("list-squashfs-paths: %s" % exc, file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
