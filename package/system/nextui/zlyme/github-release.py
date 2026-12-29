#!/usr/bin/python3
# Resolve the GitHub release tar + sha256 for Settings → Update.
# Prints KEY=value lines (no JSON on stdout). Body goes to BODY_FILE.
import argparse
import hashlib
import json
import os
import re
import subprocess
import sys
import tempfile
import textwrap

REPO_FILE = "/usr/share/zlyme/github-repo"
TOKEN_FILE = "/storage/.config/github-token"
STAGEDIR = "/storage/.update"
JSON_TMP = os.path.join(STAGEDIR, ".latest.json")
ATOM_TMP = os.path.join(STAGEDIR, ".releases.atom")
HTML_TMP = os.path.join(STAGEDIR, ".assets.html")
BODY_FILE = os.path.join(STAGEDIR, ".release-body.txt")
MANIFEST_NAME = "release-manifest.json"
# Download stays on /storage while the pending tree or reconstructed root is written.
STAGING_SLACK_BYTES = 64 * 1024 * 1024
_HEX64 = re.compile(r"^[0-9a-fA-F]{64}$")
_NATIVE_PREVIEW = False


def die(msg):
    sys.stdout.write("OK=0\nERROR=%s\n" % msg.replace("\n", " ").strip())
    sys.exit(0)


def read_one(path):
    try:
        with open(path, "r", encoding="utf-8", errors="replace") as f:
            return f.read().strip().replace("\r", "").replace("\n", "").replace(" ", "")
    except OSError:
        return ""


def ca_args():
    for p in (
        "/etc/ssl/certs/ca-certificates.crt",
        "/etc/pki/tls/certs/ca-bundle.crt",
        "/etc/ssl/cert.pem",
    ):
        if os.path.isfile(p):
            return ["--cacert", p]
    # Never turn a missing CA bundle into unauthenticated release metadata.
    return []


def proxy_curl_args():
    """argv from zlyme-proxy. A missing helper or a bad file means no proxy."""
    try:
        proc = subprocess.run(
            ["zlyme-proxy", "curl-args"],
            capture_output=True,
            text=True,
            timeout=5,
        )
    except (OSError, subprocess.TimeoutExpired):
        return ["--noproxy", "*"]
    if proc.returncode != 0:
        return ["--noproxy", "*"]
    args = [line.strip() for line in (proc.stdout or "").splitlines() if line.strip()]
    return args or ["--noproxy", "*"]


def curl_meta():
    native = ["--disable", "--proto", "=https", "--proto-redir", "=https",
              "--max-filesize", "2097152"] if _NATIVE_PREVIEW else []
    return ["curl"] + native + [
        "-sS",
        "-L",
        "--connect-timeout",
        "15",
        "--max-time",
        "30",
        "-A",
        "zlyme-update",
    ] + proxy_curl_args() + ca_args()


def http_get(url, dest, token=""):
    cmd = curl_meta()
    if token:
        cmd += ["-H", "Authorization: Bearer %s" % token]
    cmd += ["-o", dest, "-w", "%{http_code}", url]
    try:
        p = subprocess.run(cmd, capture_output=True, text=True)
    except OSError as e:
        return "000", str(e)
    if p.returncode != 0:
        return "000", p.stderr or ""
    code = (p.stdout or "").strip() or "000"
    return code, p.stderr or ""


def device_value(key):
    path = "/usr/share/zlyme/device.conf"
    try:
        with open(path, "r", encoding="utf-8") as f:
            for raw in f:
                line = raw.strip()
                if not line or line.startswith("#"):
                    continue
                if line.startswith(key + "="):
                    val = line.split("=", 1)[1].strip().strip("'\"")
                    if val:
                        return val
    except OSError as e:
        die("cannot read %s (%s)" % (path, e))
    die("missing %s in %s" % (key, path))


_UPDATE_PREFIX = {"v": None}


def update_prefix():
    if _UPDATE_PREFIX["v"] is None:
        _UPDATE_PREFIX["v"] = device_value("ZLYME_UPDATE_PREFIX") + "-"
    return _UPDATE_PREFIX["v"]


def load_json(path):
    with open(path, "r", encoding="utf-8") as f:
        return json.load(f)


def pick_release(data, channel):
    if isinstance(data, dict) and data.get("assets") is not None and data.get("tag_name"):
        if channel == "releases" and data.get("prerelease"):
            return None
        return data
    if not isinstance(data, list):
        return None
    published = [r for r in data if isinstance(r, dict) and not r.get("draft")]
    if channel == "releases":
        pool = [r for r in published if not r.get("prerelease")]
    else:
        pool = published
    return pool[0] if pool else None


def is_legacy_full_tar(name):
    return (
        name.startswith(update_prefix())
        and name.endswith(".tar")
        and not name.endswith(".sha256")
        and "-delta-" not in name
    )


def find_assets(rel):
    tar_a = None
    sha_a = None
    for a in rel.get("assets") or []:
        name = a.get("name") or ""
        if is_legacy_full_tar(name) and tar_a is None:
            tar_a = a
        elif name.startswith(update_prefix()) and (
            name.endswith(".tar.sha256") or name.endswith(".sha256")
        ):
            if sha_a is None and "-delta-" not in name:
                sha_a = a
    return tar_a, sha_a


def asset_named(rel, name):
    for asset in rel.get("assets") or []:
        if asset.get("name") == name:
            return asset
    return None


def sha256_file(path):
    digest = hashlib.sha256()
    with open(path, "rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def manifest_ok(data, device="my355"):
    if not isinstance(data, dict) or data.get("schema") != 1:
        return False
    if data.get("device") != device:
        return False
    root = data.get("root") if isinstance(data.get("root"), dict) else {}
    full = data.get("full") if isinstance(data.get("full"), dict) else {}
    if not _HEX64.fullmatch(str(root.get("sha256") or "")):
        return False
    if not full.get("file") or not _HEX64.fullmatch(str(full.get("sha256") or "")):
        return False
    for item in data.get("deltas") or []:
        if not isinstance(item, dict):
            return False
        if not item.get("file") or not _HEX64.fullmatch(str(item.get("from_sha256") or "")):
            return False
        if not _HEX64.fullmatch(str(item.get("sha256") or "")):
            return False
    return True


def choose_transport(manifest, installed_sha):
    """Smallest delta whose from_sha256 is the installed root, else full."""
    installed = (installed_sha or "").lower()
    matches = []
    for item in manifest.get("deltas") or []:
        if str(item.get("from_sha256") or "").lower() == installed and installed:
            matches.append(item)
    if matches:
        matches.sort(key=lambda item: int(item.get("size") or 0))
        return "delta", matches[0]
    return "full", manifest["full"]


def staging_need(transport, root):
    return int(transport.get("size") or 0) + int(root.get("size") or 0) + STAGING_SLACK_BYTES


def scrape_html(repo):
    atom_url = "https://github.com/%s/releases.atom" % repo
    try:
        os.remove(ATOM_TMP)
    except OSError:
        pass
    try:
        os.remove(HTML_TMP)
    except OSError:
        pass
    code, _ = http_get(atom_url, ATOM_TMP)
    if code != "200":
        return None
    text = open(ATOM_TMP, "r", encoding="utf-8", errors="replace").read()
    m = re.search(r"/releases/tag/([^<>\"\s]+)", text)
    if not m:
        return None
    tag = m.group(1)
    exp = "https://github.com/%s/releases/expanded_assets/%s" % (repo, tag)
    code, _ = http_get(exp, HTML_TMP)
    if code != "200":
        return None
    html = open(HTML_TMP, "r", encoding="utf-8", errors="replace").read()
    hrefs = re.findall(r'href="([^"]+/releases/download/[^"]+)"', html)
    assets = []
    for href in hrefs:
        url = ("https://github.com" + href) if href.startswith("/") else href
        name = url.rsplit("/", 1)[-1]
        assets.append(
            {
                "id": 0,
                "name": name,
                "browser_download_url": url,
                "size": 0,
            }
        )
    if not any(is_legacy_full_tar(a["name"]) or a["name"] == MANIFEST_NAME for a in assets):
        return None
    return {
        "tag_name": tag,
        "assets": assets,
        "prerelease": True,
        "body": "",
        "body_status": "unavailable",
    }


_VERSION_TOKEN = re.compile(r"zlyme[0-9]+(?:\.[0-9]+)?")


def version_token(text):
    match = _VERSION_TOKEN.search(text or "")
    return match.group(0) if match else ""


def notes_status(rel):
    """present, empty, or unavailable. Empty is not the fallback failure."""
    if rel.get("body_status") == "unavailable":
        return "unavailable"
    body = rel.get("body")
    if body is None or not str(body).strip():
        return "empty"
    return "present"


def installed_version_text():
    override = os.environ.get("ZLYME_INSTALLED_VERSION")
    if override:
        return override
    try:
        with open("/etc/os-release", encoding="utf-8") as handle:
            for line in handle:
                if line.startswith("VERSION="):
                    return line.split("=", 1)[1].strip().strip('"')
    except OSError:
        pass
    return read_one("/usr/share/zlyme/version")


def installed_root_sha():
    override = os.environ.get("ZLYME_INSTALLED_ROOT")
    if override:
        return override.strip().lower()
    if os.path.isfile("/boot/zlyme"):
        return sha256_file("/boot/zlyme")
    return ""


def install_match(name, tag, target_root, installed_ver, installed_root):
    """Classify only. Callers still allow a deliberate redownload."""
    root = (target_root or "").strip().lower()
    have = (installed_root or "").strip().lower()
    if _HEX64.match(root) and _HEX64.match(have) and root == have:
        return "exact-root"
    avail = version_token(name) or version_token(tag)
    inst = version_token(installed_ver)
    if avail and inst and avail == inst:
        return "same-version"
    return "different"


def emit_rel(rel, use_auth, tar_a=None, sha_a=None, extra=None):
    if tar_a is None or sha_a is None:
        tar_a, sha_a = find_assets(rel)
    if not tar_a:
        die("No %s*.tar in this release" % update_prefix())
    if not sha_a:
        die("No sha256 next to that tar")
    body = rel.get("body") or ""
    os.makedirs(STAGEDIR, exist_ok=True)
    with open(BODY_FILE, "w", encoding="utf-8") as f:
        f.write(body)
    tag = rel.get("tag_name") or ""
    name = (rel.get("name") or "").replace("\n", " ").replace("\r", "")
    pre = 1 if rel.get("prerelease") else 0
    tar_id = tar_a.get("id") or 0
    sha_id = sha_a.get("id") or 0
    tar_size = tar_a.get("size") or 0
    sys.stdout.write("OK=1\n")
    sys.stdout.write("ERROR=\n")
    sys.stdout.write("TAG=%s\n" % tag)
    sys.stdout.write("NAME=%s\n" % name)
    sys.stdout.write("PRERELEASE=%s\n" % pre)
    sys.stdout.write("USE_AUTH=%s\n" % (1 if use_auth else 0))
    sys.stdout.write("TAR_NAME=%s\n" % (tar_a.get("name") or ""))
    sys.stdout.write("TAR_URL=%s\n" % (tar_a.get("browser_download_url") or ""))
    sys.stdout.write("TAR_ID=%s\n" % tar_id)
    sys.stdout.write("TAR_SIZE=%s\n" % tar_size)
    sys.stdout.write("SHA_NAME=%s\n" % (sha_a.get("name") or ""))
    sys.stdout.write("SHA_URL=%s\n" % (sha_a.get("browser_download_url") or ""))
    sys.stdout.write("SHA_ID=%s\n" % sha_id)
    sys.stdout.write("BODY_FILE=%s\n" % BODY_FILE)
    sys.stdout.write("BODY_STATUS=%s\n" % notes_status(rel))
    target_root = str((extra or {}).get("TARGET_ROOT_SHA256") or "")
    sys.stdout.write(
        "MATCH=%s\n"
        % install_match(
            name,
            tag,
            target_root,
            installed_version_text(),
            installed_root_sha(),
        )
    )
    for key, value in (extra or {}).items():
        sys.stdout.write("%s=%s\n" % (key, value))


def select_release_transport(rel, use_auth, installed_sha=None):
    manifest_asset = asset_named(rel, MANIFEST_NAME)
    if not manifest_asset:
        tar_a, sha_a = find_assets(rel)
        if not tar_a or not sha_a:
            die(
                "No %s full tar in this release" % update_prefix()
                if not tar_a
                else "No sha256 next to that tar"
            )
        return tar_a, sha_a, {}
    dest = os.path.join(STAGEDIR, ".release-manifest.json")
    token = read_one(TOKEN_FILE) if use_auth else ""
    code, _err = http_get(manifest_asset.get("browser_download_url") or "", dest, token)
    if code != "200":
        die("release manifest download failed (%s)" % code)
    try:
        data = load_json(dest)
    except Exception as exc:
        die("release manifest: %s" % exc)
    device = device_value("ZLYME_DEVICE_ID")
    if not manifest_ok(data, device):
        die("release manifest is not valid for this device")
    installed = installed_sha
    if installed is None:
        installed = sha256_file("/boot/zlyme") if os.path.isfile("/boot/zlyme") else ""
    kind, chosen = choose_transport(data, installed)
    tar_a = asset_named(rel, chosen.get("file") or "")
    if not tar_a:
        die("release manifest names missing file %s" % (chosen.get("file") or ""))
    sha_a = asset_named(rel, (tar_a.get("name") or "") + ".sha256")
    if not sha_a:
        die("No sha256 next to %s" % (tar_a.get("name") or ""))
    root = data.get("root") or {}
    extra = {
        "KIND": kind,
        "TARGET_ROOT_SHA256": root.get("sha256") or "",
        "TARGET_ROOT_SIZE": root.get("size") or 0,
        "NEED_BYTES": staging_need(chosen, root),
        "BASE_ROOT_SHA256": (chosen.get("from_sha256") or "") if kind == "delta" else "",
    }
    return tar_a, sha_a, extra


def preview_text(value, max_bytes=128):
    # One physical output record; never allow a remote title to inject fields.
    clean = " ".join("".join(c if c.isprintable() else " " for c in str(value or "")).split())
    return clean.encode("utf-8")[:max_bytes].decode("utf-8", errors="ignore")


def native_preview_records(rel, tar_a, sha_a, extra, channel, installed_ver, installed_sha):
    """Bounded, display-only records. No URL, token or writable pathname crosses the UI."""
    if rel.get("draft") or (channel == "releases" and rel.get("prerelease")):
        raise ValueError("release does not match the selected channel")
    name = preview_text(rel.get("name") or rel.get("tag_name"))
    tar_name = str(tar_a.get("name") or "")
    sha_name = str(sha_a.get("name") or "")
    if (not name or not re.fullmatch(r"[A-Za-z0-9_.-]{1,200}", tar_name)
            or not tar_name.startswith(update_prefix()) or not tar_name.endswith(".tar")
            or sha_name not in (tar_name + ".sha256", tar_name[:-4] + ".sha256")):
        raise ValueError("release asset names do not match")
    size = tar_a.get("size")
    if type(size) is not int or not 0 < size <= 8 * 1024**3:
        raise ValueError("invalid release asset size")
    kind = extra.get("KIND", "full")
    if kind not in ("full", "delta"):
        raise ValueError("unknown release transport")
    match = install_match(name, rel.get("tag_name"), extra.get("TARGET_ROOT_SHA256"),
                          installed_ver, installed_sha)
    records = ["OK=1", "CHANNEL=" + channel, "NAME=" + name, "KIND=" + kind,
               "MATCH=" + match, "TAR_SIZE=" + str(size)]
    # Limit work and output independently of the remote markdown format.
    status = notes_status(rel)
    notes = []
    if status == "present":
        body = str(rel.get("body") or "")
        clipped = len(body) > 32768
        for line in body[:32768].splitlines():
            notes.extend(textwrap.wrap(preview_text(line, 131072), width=28))
            if len(notes) > 120:
                clipped = True
                break
        if clipped:
            status = "truncated"
        elif not notes:
            status = "empty"
    records.append("NOTES_STATUS=" + status)
    records.extend("NOTE=" + line for line in notes[:120])
    return records


def native_check(channel):
    """Explicit native preview. No legacy staging files, token, queue or reboot."""
    global STAGEDIR, _NATIVE_PREVIEW
    repo = read_one(REPO_FILE)
    if not re.fullmatch(r"[A-Za-z0-9_-]+/[A-Za-z0-9_.-]+", repo) or repo.lower() == "owner/repo":
        raise ValueError("invalid release repository")
    old_stage, old_preview = STAGEDIR, _NATIVE_PREVIEW
    try:
        with tempfile.TemporaryDirectory(prefix="zlyme-release-") as directory:
            STAGEDIR = directory
            _NATIVE_PREVIEW = True
            dest = os.path.join(directory, "release.json")
            api = "https://api.github.com/repos/" + repo + "/releases"
            url = api + ("/latest" if channel == "releases" else "?per_page=20")
            code, _ = http_get(url, dest)
            if code == "404" and channel == "releases":
                code, _ = http_get(api + "?per_page=20", dest)
            if code != "200":
                raise ValueError("release check failed (HTTP %s)" % code)
            rel = pick_release(load_json(dest), channel)
            if not rel or rel.get("draft") or (channel == "releases" and rel.get("prerelease")):
                raise ValueError("no release in the selected channel")
            installed = installed_root_sha()
            tar_a, sha_a, extra = select_release_transport(rel, False, installed)
            return native_preview_records(rel, tar_a, sha_a, extra, channel,
                                          installed_version_text(), installed)
    finally:
        STAGEDIR, _NATIVE_PREVIEW = old_stage, old_preview


def main():
    ap = argparse.ArgumentParser(description="Zlyme GitHub OTA metadata")
    ap.add_argument(
        "--channel",
        default="releases",
        choices=("releases", "prereleases"),
    )
    ap.add_argument("--native-check", action="store_true", help="display-only release preview")
    args = ap.parse_args()
    channel = args.channel
    if args.native_check:
        print("\n".join(native_check(channel)))
        return

    repo = read_one(REPO_FILE)
    if not repo or repo.lower() in ("owner/repo",):
        die("Set GitHub repo in /usr/share/zlyme/github-repo")

    tok = read_one(TOKEN_FILE)
    os.makedirs(STAGEDIR, exist_ok=True)

    api_latest = "https://api.github.com/repos/%s/releases/latest" % repo
    api_list = "https://api.github.com/repos/%s/releases?per_page=20" % repo

    use_auth = False
    rel = None

    def fetch(url, auth):
        try:
            os.remove(JSON_TMP)
        except OSError:
            pass
        return http_get(url, JSON_TMP, tok if auth else "")

    if channel == "prereleases":
        urls = [api_list]
    else:
        urls = [api_latest, api_list]

    http = "000"
    for url in urls:
        http, _ = fetch(url, False)
        if http in ("401", "403") and tok:
            http, _ = fetch(url, True)
            use_auth = http == "200"
        if http == "200":
            try:
                data = load_json(JSON_TMP)
            except Exception as e:
                die("json: %s" % e)
            rel = pick_release(data, channel)
            if rel:
                break
        if channel == "releases" and url == api_latest and http == "404":
            continue
        if http in ("401", "403", "404"):
            continue
        if http != "200":
            break

    if not rel:
        if channel == "releases" and http == "200":
            die("No stable release yet. Switch channel to Prereleases")
        scraped = scrape_html(repo)
        if not scraped:
            die("No GitHub release yet. Actions, Build, Run workflow")
        rel = scraped

    tar_a, sha_a, extra = select_release_transport(rel, use_auth)
    emit_rel(rel, use_auth, tar_a, sha_a, extra)
    for p in (JSON_TMP, ATOM_TMP, HTML_TMP):
        try:
            os.remove(p)
        except OSError:
            pass


if __name__ == "__main__":
    try:
        main()
    except Exception as e:
        die(str(e))
