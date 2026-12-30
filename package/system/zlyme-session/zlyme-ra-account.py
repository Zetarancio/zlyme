#!/usr/bin/python3
# Neutral RetroAchievements account owner.
# Credentials stay in the policy file. They are not placed in argv, logs,
# or status records. This helper does not generate new offline unlocks.
import argparse
import fcntl
import hashlib
import json
import os
import signal
import struct
import subprocess
import sys
import tempfile
import time

API_URL = "https://retroachievements.org/dorequest.php"
POLICY_FILE = "/storage/.config/zlyme/ra-policy"
LEDGER_FILE = "/storage/.config/nextui/shared/.ra/offline/ledger.bin"
OWNER_FILE = "/storage/.config/zlyme/ra-ledger-owner"
STATUS_FILE = "/run/zlyme/ra-account"
MINUI_SETTINGS = "/storage/.config/nextui/shared/minuisettings.txt"
RA_KEYS = (
    "raEnable", "raUsername", "raPassword", "raToken", "raHardcoreMode",
    "raShowNotifications", "raNotificationDuration",
    "raProgressNotificationDuration", "raChallengeIndicators",
    "notifyManualSave", "notifyLoad", "notifyScreenshot", "notifyDuration",
)
# Packed NextUI ledger record: type, timestamp, game, achievement, hardcore,
# 33-byte hash, previous hash, record hash.
RECORD = struct.Struct("<BIIIB33s32s32s")
HASHABLE = RECORD.size - 32
UNLOCK = 0x02
SYNC_ACK = 0x04
_CANCEL = False


def die(msg, code="failed"):
    write_status(code, msg)
    sys.stdout.write("OK=0\nERROR=%s\n" % msg.replace("\n", " ").strip())
    sys.exit(0)


def write_status(state, detail):
    path = status_path()
    directory = os.path.dirname(path) or "."
    try:
        os.makedirs(directory, exist_ok=True)
        fd, tmp = tempfile.mkstemp(prefix=".ra-account-", dir=directory)
        body = "STATE=%s\nDETAIL=%s\n" % (state, detail.replace("\n", " ")[:160])
        os.write(fd, body.encode("utf-8"))
        os.fchmod(fd, 0o600)
        os.close(fd)
        os.replace(tmp, path)
    except OSError:
        try:
            os.remove(tmp)
        except (OSError, UnboundLocalError):
            pass


def test_mode():
    return os.environ.get("ZLYME_RA_ACCOUNT_TEST") == "1"


def _override(name, default):
    if test_mode():
        value = os.environ.get(name)
        if value:
            return value
    return default


def policy_path():
    return _override("ZLYME_RA_POLICY_FILE", POLICY_FILE)


def ledger_path():
    return _override("ZLYME_RA_LEDGER", LEDGER_FILE)


def owner_path():
    return _override("ZLYME_RA_OWNER", OWNER_FILE)


def api_url():
    return _override("ZLYME_RA_API", API_URL)


def status_path():
    return _override("ZLYME_RA_STATUS", STATUS_FILE)


def minui_settings_path():
    if test_mode():
        override = os.environ.get("ZLYME_RA_MINUI_FILE")
        if override:
            return override
    shared = os.environ.get("SHARED_USERDATA_PATH")
    if shared:
        return os.path.join(shared, "minuisettings.txt")
    return MINUI_SETTINGS


def _regular_file(path):
    try:
        st = os.lstat(path)
    except OSError:
        return False
    return (st.st_mode & 0o170000) == 0o100000


def _read_keys(path, data):
    if not _regular_file(path):
        return False
    try:
        with open(path, "r", encoding="utf-8") as handle:
            for raw in handle:
                line = raw.rstrip("\n")
                if "=" not in line:
                    continue
                key, value = line.split("=", 1)
                if key in data:
                    data[key] = value
    except OSError:
        return False
    return True


def read_policy():
    data = {"raUsername": "", "raPassword": "", "raToken": ""}
    path = policy_path()
    if os.path.lexists(path):
        _read_keys(path, data)
        return data
    # Settings and zlyme-ra-policy still show inherited NextUI credentials
    # when ra-policy is absent. Authenticate and Sync use that same source.
    _read_keys(minui_settings_path(), data)
    return data


def _import_minui_lines():
    lines = []
    path = minui_settings_path()
    if not _regular_file(path):
        return lines
    try:
        with open(path, "r", encoding="utf-8") as handle:
            for raw in handle:
                line = raw.rstrip("\n")
                if "=" not in line:
                    continue
                key = line.split("=", 1)[0]
                if key in RA_KEYS:
                    lines.append(line)
    except OSError:
        return []
    return lines


def write_policy_token(token):
    path = policy_path()
    directory = os.path.dirname(path) or "."
    os.makedirs(directory, exist_ok=True)
    lock_path = path + ".lock"
    lock = os.open(lock_path, os.O_RDWR | os.O_CREAT, 0o600)
    tmp = None
    try:
        fcntl.flock(lock, fcntl.LOCK_EX)
        lines = []
        seen = False
        if os.path.lexists(path):
            if not _regular_file(path):
                raise ValueError("Account policy is unreadable")
            try:
                with open(path, "r", encoding="utf-8") as handle:
                    for raw in handle:
                        line = raw.rstrip("\n")
                        if line.startswith("raToken="):
                            lines.append("raToken=" + token)
                            seen = True
                        else:
                            lines.append(line)
            except OSError as exc:
                raise ValueError("Account policy is unreadable") from exc
        else:
            lines = _import_minui_lines()
            rewritten = []
            for line in lines:
                if line.startswith("raToken="):
                    rewritten.append("raToken=" + token)
                    seen = True
                else:
                    rewritten.append(line)
            lines = rewritten
        if not seen:
            lines.append("raToken=" + token)
        body = "\n".join(lines) + "\n"
        fd, tmp = tempfile.mkstemp(prefix=".ra-policy-", dir=directory)
        os.write(fd, body.encode("utf-8"))
        os.fchmod(fd, 0o600)
        os.close(fd)
        os.replace(tmp, path)
        tmp = None
    finally:
        if tmp is not None:
            try:
                os.remove(tmp)
            except OSError:
                pass
        fcntl.flock(lock, fcntl.LOCK_UN)
        os.close(lock)


def https_ok(url):
    if url.startswith("https://"):
        host = url[8:].split("/", 1)[0]
        return bool(host) and "@" not in host
    if os.environ.get("ZLYME_RA_ACCOUNT_TEST") == "1" and url.startswith("http://127.0.0.1"):
        return True
    return False


def _curl_wrapper(cmd):
    # Settings may SIGKILL this helper. The wrapper asks the kernel to
    # SIGTERM curl if the helper dies, then execs curl in a new session.
    return [sys.executable, "-c",
            "import ctypes, os, signal, sys\n"
            "ctypes.CDLL(None, use_errno=True).prctl(1, signal.SIGTERM)\n"
            "os.execvp(sys.argv[1], sys.argv[1:])\n"] + cmd


def _stop_curl(proc):
    if proc.poll() is not None:
        return
    try:
        os.killpg(proc.pid, signal.SIGTERM)
    except OSError:
        proc.terminate()
    try:
        proc.wait(timeout=2)
    except subprocess.TimeoutExpired:
        try:
            os.killpg(proc.pid, signal.SIGKILL)
        except OSError:
            proc.kill()
        proc.wait()


def curl_post(fields):
    url = api_url()
    if not https_ok(url):
        raise ValueError("account request is not verified HTTPS")
    config = ["url = \"%s\"" % url.replace("\"", "")]
    for key, value in fields:
        config.append("data-urlencode = \"%s=%s\"" % (key, value.replace("\\", "\\\\").replace("\"", "\\\"")))
    cmd = ["curl", "--disable", "--fail", "-sS", "--connect-timeout", "15",
           "--max-time", "30", "-A", "zlyme-ra-account"]
    if url.startswith("https://"):
        cmd += ["--proto", "=https", "--proto-redir", "=https"]
    cmd += ["--config", "-"]
    try:
        proc = subprocess.Popen(_curl_wrapper(cmd), stdin=subprocess.PIPE,
                                stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                                text=True, start_new_session=True)
    except OSError as exc:
        raise ValueError("network error") from exc
    payload = "\n".join(config) + "\n"
    try:
        proc.stdin.write(payload)
        proc.stdin.close()
    except OSError as exc:
        _stop_curl(proc)
        raise ValueError("network error") from exc
    deadline = time.time() + 35
    try:
        while proc.poll() is None:
            if _CANCEL:
                _stop_curl(proc)
                raise ValueError("cancelled")
            if time.time() >= deadline:
                _stop_curl(proc)
                raise ValueError("network error")
            time.sleep(0.05)
        stdout = proc.stdout.read() if proc.stdout else ""
    except ValueError:
        raise
    except OSError as exc:
        raise ValueError("network error") from exc
    finally:
        for pipe in (proc.stdin, proc.stdout):
            if pipe is not None:
                try:
                    pipe.close()
                except OSError:
                    pass
    if proc.returncode != 0:
        raise ValueError("network error")
    return stdout or ""


def server_username(data, fallback):
    url = str(data.get("AvatarUrl") or "")
    name = url.rsplit("/", 1)[-1]
    if name.lower().endswith(".png"):
        name = name[:-4]
    if name and "/" not in name and "\\" not in name:
        return name
    return fallback


def parse_login(body):
    try:
        data = json.loads(body)
    except json.JSONDecodeError as exc:
        raise ValueError("invalid response") from exc
    if not isinstance(data, dict):
        raise ValueError("invalid response")
    if data.get("Success") is True:
        token = str(data.get("Token") or "")
        user = str(data.get("User") or "")
        if not token or not user:
            raise ValueError("invalid response")
        return user, token, server_username(data, user)
    if data.get("Success") is False:
        raise ValueError(str(data.get("Error") or "invalid credentials"))
    raise ValueError("invalid response")


def login_account(user, password, token):
    last = None
    if token:
        try:
            return parse_login(curl_post((("r", "login2"), ("u", user), ("t", token))))
        except ValueError as exc:
            last = exc
            if str(exc) in ("network error", "cancelled", "invalid response"):
                raise
            if not password:
                raise
    if password:
        return parse_login(curl_post((("r", "login2"), ("u", user), ("p", password))))
    if last:
        raise last
    raise ValueError("Password is not set")


def authenticate():
    if _CANCEL:
        die("Authentication cancelled", "cancelled")
    policy = read_policy()
    user = policy["raUsername"]
    password = policy["raPassword"]
    token = policy["raToken"]
    if not user:
        die("User name is not set", "invalid")
    try:
        _got_user, got_token, _server = login_account(user, password, token)
    except ValueError as exc:
        msg = str(exc)
        if msg == "cancelled":
            die("Authentication cancelled", "cancelled")
        if msg == "network error":
            die("Network unavailable", "network")
        if msg == "invalid response":
            die("Authentication response was invalid", "parse")
        die(msg, "invalid")
    if _CANCEL:
        die("Authentication cancelled", "cancelled")
    # A changed account may authenticate. The inherited ledger stays bound
    # to the previous owner, and Sync fails closed for that mismatch.
    if owner_matches_or_unbound(user):
        try:
            bind_owner(user)
        except ValueError as exc:
            die(str(exc), "invalid")
    try:
        write_policy_token(got_token)
    except ValueError as exc:
        die(str(exc), "invalid")
    write_status("authenticated", "Account verified")
    sys.stdout.write("OK=1\nAUTH=ok\nUSER=%s\n" % user.replace("\n", " "))
    return 0


def bind_owner(user):
    path = owner_path()
    directory = os.path.dirname(path) or "."
    os.makedirs(directory, exist_ok=True)
    existing = ""
    try:
        with open(path, "r", encoding="utf-8") as handle:
            existing = handle.read().strip()
    except OSError:
        existing = ""
    if existing and existing != user:
        raise ValueError("Ledger belongs to another account")
    fd, tmp = tempfile.mkstemp(prefix=".ra-owner-", dir=directory)
    os.write(fd, (user + "\n").encode("utf-8"))
    os.fchmod(fd, 0o600)
    os.close(fd)
    os.replace(tmp, path)


def read_owner():
    try:
        with open(owner_path(), "r", encoding="utf-8") as handle:
            return handle.read().strip()
    except OSError:
        return ""


def owner_matches_or_unbound(user):
    owner = read_owner()
    return (not owner) or owner == user


def owner_ok(user):
    ledger = ledger_path()
    present = os.path.isfile(ledger) and not os.path.islink(ledger)
    owner = read_owner()
    if not present:
        return True
    if not owner:
        return False
    return owner == user


def record_hash(blob):
    return hashlib.sha256(blob[:HASHABLE]).digest()


def whole_hash(blob):
    return hashlib.sha256(blob).digest()


def read_ledger():
    path = ledger_path()
    if not os.path.isfile(path) or os.path.islink(path):
        return []
    with open(path, "rb") as handle:
        data = handle.read()
    if len(data) % RECORD.size != 0:
        raise ValueError("ledger is malformed")
    records = []
    prev = b"\0" * 32
    for offset in range(0, len(data), RECORD.size):
        blob = data[offset:offset + RECORD.size]
        fields = RECORD.unpack(blob)
        if fields[6] != prev or fields[7] != record_hash(blob):
            raise ValueError("ledger hash chain is invalid")
        records.append((blob, fields))
        prev = whole_hash(blob)
    return records


def pending_unlocks(records):
    # NextUI cancels the earliest unmatched UNLOCK with the same achievement
    # ID. One SYNC_ACK does not retire a later duplicate of that ID.
    cancelled = [False] * len(records)
    for index, (_blob, fields) in enumerate(records):
        kind, _ts, _game, ach, _hardcore, _game_hash, _prev, _rec = fields
        if kind != SYNC_ACK:
            continue
        for earlier in range(index):
            prev = records[earlier][1]
            if prev[0] == UNLOCK and prev[3] == ach and not cancelled[earlier]:
                cancelled[earlier] = True
                break
    pending = []
    for index, (_blob, fields) in enumerate(records):
        kind, timestamp, game, ach, hardcore, game_hash, _prev, _rec = fields
        if kind == UNLOCK and hardcore == 0 and not cancelled[index]:
            pending.append((game, ach, hardcore,
                            game_hash.split(b"\0", 1)[0].decode("ascii", "ignore"),
                            timestamp))
    return pending


def append_ack(game, ach, hardcore):
    path = ledger_path()
    records = read_ledger()
    prev = whole_hash(records[-1][0]) if records else b"\0" * 32
    body = RECORD.pack(SYNC_ACK, int(time.time()), game, ach, hardcore, b"\0" * 33, prev, b"\0" * 32)
    digest = record_hash(body)
    body = body[:HASHABLE] + digest
    directory = os.path.dirname(path) or "."
    os.makedirs(directory, exist_ok=True)
    lock = os.open(path + ".lock", os.O_RDWR | os.O_CREAT, 0o600)
    try:
        fcntl.flock(lock, fcntl.LOCK_EX)
        current = read_ledger()
        if current:
            prev = whole_hash(current[-1][0])
            body = RECORD.pack(SYNC_ACK, int(time.time()), game, ach, hardcore, b"\0" * 33, prev, b"\0" * 32)
            body = body[:HASHABLE] + record_hash(body)
        fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_APPEND, 0o600)
        try:
            os.write(fd, body)
            os.fsync(fd)
        finally:
            os.close(fd)
    finally:
        fcntl.flock(lock, fcntl.LOCK_UN)
        os.close(lock)


def award_signature(achievement_id, username, hardcore, seconds_since):
    raw = "%u%s%u" % (achievement_id, username, 1 if hardcore else 0)
    if seconds_since:
        raw += "%u%u" % (achievement_id, seconds_since)
    return hashlib.md5(raw.encode("utf-8")).hexdigest()


def sync_unlocks():
    global _CANCEL
    policy = read_policy()
    user = policy["raUsername"]
    token = policy["raToken"]
    if not user or not token:
        die("Authenticate first", "invalid")
    try:
        _got_user, got_token, signer = login_account(user, policy["raPassword"], token)
    except ValueError as exc:
        if str(exc) == "cancelled":
            die("Sync cancelled", "cancelled")
        if str(exc) == "network error":
            die("Network unavailable", "network")
        die("Stored token is not valid", "invalid")
    if got_token and got_token != token:
        try:
            write_policy_token(got_token)
        except ValueError as exc:
            die(str(exc), "invalid")
        token = got_token
    if not owner_ok(user):
        die("Ledger ownership is ambiguous", "invalid")
    bind_owner(user)
    user = signer or user
    try:
        pending = pending_unlocks(read_ledger())
    except ValueError as exc:
        die(str(exc), "invalid")
    synced = 0
    skipped = 0
    failed = 0
    total = len(pending)
    for index, (game, ach, hardcore, game_hash, timestamp) in enumerate(pending, 1):
        if _CANCEL:
            write_status("cancelled", "Synced %d of %d" % (synced, total))
            sys.stdout.write("OK=0\nERROR=Sync cancelled\nSYNCED=%d\nTOTAL=%d\n" % (synced, total))
            return 0
        seconds = max(0, int(time.time()) - int(timestamp))
        signature = award_signature(ach, user, hardcore, seconds)
        fields = [("r", "awardachievement"), ("u", user), ("t", token),
                  ("a", str(ach)), ("h", "1" if hardcore else "0"), ("v", signature)]
        if game_hash:
            fields.append(("m", game_hash))
        if seconds:
            fields.append(("o", str(seconds)))
        try:
            body = curl_post(fields)
            data = json.loads(body)
        except ValueError as exc:
            if str(exc) == "cancelled":
                write_status("cancelled", "Synced %d of %d" % (synced, total))
                sys.stdout.write("OK=0\nERROR=Sync cancelled\nSYNCED=%d\nTOTAL=%d\n" % (synced, total))
                return 0
            failed += 1
            break
        except json.JSONDecodeError:
            failed += 1
            break
        error = str(data.get("Error") or "")
        if data.get("Success") is True or "User already has" in error or "User already has" in body:
            append_ack(game, ach, hardcore)
            synced += 1
        else:
            skipped += 1
        write_status("syncing", "%d/%d" % (index, total))
        time.sleep(0.2)
    if failed:
        die("Network unavailable", "network")
    try:
        remaining = pending_unlocks(read_ledger())
    except ValueError as exc:
        die(str(exc), "invalid")
    if skipped or remaining:
        write_status("pending", "Synced %d, kept %d" % (synced, skipped + len(remaining)))
        sys.stdout.write("OK=0\nERROR=Some offline unlocks are still pending\nSYNCED=%d\nSKIPPED=%d\nTOTAL=%d\n" % (
            synced, skipped, total))
        return 0
    write_status("synced", "Synced %d" % synced)
    sys.stdout.write("OK=1\nSYNCED=%d\nSKIPPED=0\nTOTAL=%d\n" % (synced, total))
    return 0


def status():
    policy = read_policy()
    user = policy["raUsername"]
    token = policy["raToken"]
    ledger = "absent"
    pending = 0
    try:
        if os.path.isfile(ledger_path()) and not os.path.islink(ledger_path()):
            ledger = "present"
            pending = len(pending_unlocks(read_ledger()))
    except ValueError:
        ledger = "malformed"
    owner = "unbound"
    try:
        with open(owner_path(), "r", encoding="utf-8") as handle:
            owner = handle.read().strip() or "unbound"
    except OSError:
        owner = "unbound"
    sys.stdout.write("OK=1\nUSER=%s\nTOKEN=%s\nLEDGER=%s\nPENDING=%d\nOWNER=%s\n" % (
        user.replace("\n", " "), "present" if token else "absent", ledger, pending,
        "bound" if owner not in ("", "unbound") else "unbound"))
    return 0


def _cancel(_signum, _frame):
    global _CANCEL
    _CANCEL = True


def main():
    signal.signal(signal.SIGTERM, _cancel)
    parser = argparse.ArgumentParser(description="Zlyme RetroAchievements account")
    parser.add_argument("verb", choices=("authenticate", "sync", "status"))
    args = parser.parse_args()
    if args.verb == "authenticate":
        return authenticate()
    if args.verb == "sync":
        return sync_unlocks()
    return status()


if __name__ == "__main__":
    try:
        sys.exit(main() or 0)
    except Exception as exc:
        die(str(exc))
