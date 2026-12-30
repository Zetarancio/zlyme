#!/usr/bin/env python3
import hashlib
import importlib.util
import io
import json
import os
import signal
import struct
import subprocess
import sys
import tempfile
import threading
import time
import unittest
from http.server import BaseHTTPRequestHandler, HTTPServer
from urllib.parse import parse_qs

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
RECORD = struct.Struct("<BIIIB33s32s32s")
HASHABLE = RECORD.size - 32


def load_helper():
    path = os.path.join(ROOT, "package", "system", "zlyme-session", "zlyme-ra-account.py")
    spec = importlib.util.spec_from_file_location("zlyme_ra_account", path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def pack_record(kind, timestamp, game, ach, hardcore, game_hash, prev):
    raw_hash = game_hash.encode("ascii")[:32] + b"\0"
    raw_hash = raw_hash.ljust(33, b"\0")
    body = RECORD.pack(kind, timestamp, game, ach, hardcore, raw_hash, prev, b"\0" * 32)
    digest = hashlib.sha256(body[:HASHABLE]).digest()
    return body[:HASHABLE] + digest


class Handler(BaseHTTPRequestHandler):
    replies = {}

    def do_POST(self):
        length = int(self.headers.get("Content-Length", "0"))
        body = self.rfile.read(length).decode("utf-8")
        fields = {key: values[0] for key, values in parse_qs(body).items()}
        key = fields.get("r", "")
        reply = self.replies.get(key, {"Success": False, "Error": "unknown"})
        if callable(reply):
            reply = reply(fields)
        payload = json.dumps(reply).encode("utf-8")
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(payload)))
        self.end_headers()
        self.wfile.write(payload)

    def log_message(self, _format, *_args):
        return


class AccountTests(unittest.TestCase):
    def setUp(self):
        self.mod = load_helper()
        self.work = tempfile.mkdtemp()
        self.policy = os.path.join(self.work, "ra-policy")
        self.ledger = os.path.join(self.work, "ledger.bin")
        self.owner = os.path.join(self.work, "owner")
        self.status = os.path.join(self.work, "status")
        with open(self.policy, "w", encoding="utf-8") as handle:
            handle.write("raUsername=alice\nraPassword=secret\nraToken=\n")
        os.environ["ZLYME_RA_ACCOUNT_TEST"] = "1"
        self.mod.POLICY_FILE = self.policy
        self.mod.LEDGER_FILE = self.ledger
        self.mod.OWNER_FILE = self.owner
        self.mod.STATUS_FILE = self.status
        Handler.replies = {
            "login2": {"Success": True, "User": "alice", "Token": "tok-1"},
            "awardachievement": {"Success": True},
        }
        self.server = HTTPServer(("127.0.0.1", 0), Handler)
        self.thread = threading.Thread(target=self.server.serve_forever, daemon=True)
        self.thread.start()
        self.mod.API_URL = "http://127.0.0.1:%d/dorequest.php" % self.server.server_address[1]

    def tearDown(self):
        self.server.shutdown()
        self.server.server_close()
        os.environ.pop("ZLYME_RA_ACCOUNT_TEST", None)

    def write_ledger(self, unlocks):
        prev = b"\0" * 32
        blobs = []
        for game, ach, hardcore, game_hash, timestamp in unlocks:
            blob = pack_record(0x02, timestamp, game, ach, hardcore, game_hash, prev)
            blobs.append(blob)
            prev = hashlib.sha256(blob).digest()
        with open(self.ledger, "wb") as handle:
            handle.write(b"".join(blobs))

    def test_authenticate_stores_token_without_printing_secret(self):
        self.mod.authenticate()
        with open(self.policy, encoding="utf-8") as handle:
            body = handle.read()
        self.assertIn("raToken=tok-1", body)
        with open(self.status, encoding="utf-8") as handle:
            status = handle.read()
        self.assertNotIn("secret", status)
        self.assertNotIn("tok-1", status)

    def test_invalid_credentials_fail_closed(self):
        Handler.replies["login2"] = {"Success": False, "Error": "Invalid user/password"}
        with self.assertRaises(SystemExit):
            self.mod.authenticate()
        with open(self.policy, encoding="utf-8") as handle:
            self.assertIn("raToken=\n", handle.read())

    def test_sync_acks_owned_softcore_unlock(self):
        self.mod.authenticate()
        self.write_ledger([(7, 11, 0, "abcd", 100)])
        self.mod.sync_unlocks()
        records = self.mod.read_ledger()
        self.assertEqual(records[-1][1][0], 0x04)
        self.assertEqual(self.mod.pending_unlocks(records), [])

    def test_ambiguous_owner_does_not_sync(self):
        self.write_ledger([(7, 11, 0, "abcd", 100)])
        with open(self.policy, "w", encoding="utf-8") as handle:
            handle.write("raUsername=alice\nraPassword=secret\nraToken=tok-1\n")
        with self.assertRaises(SystemExit):
            self.mod.sync_unlocks()
        records = self.mod.read_ledger()
        self.assertEqual(len(records), 1)

    def test_other_account_does_not_sync(self):
        self.mod.authenticate()
        self.write_ledger([(7, 11, 0, "abcd", 100)])
        with open(self.owner, "w", encoding="utf-8") as handle:
            handle.write("bob\n")
        with self.assertRaises(SystemExit):
            self.mod.sync_unlocks()
        self.assertEqual(len(self.mod.read_ledger()), 1)

    def test_hardcore_unlock_is_preserved(self):
        self.mod.authenticate()
        self.write_ledger([(7, 11, 1, "abcd", 100)])
        self.mod.sync_unlocks()
        records = self.mod.read_ledger()
        self.assertEqual(len(records), 1)
        self.assertEqual(records[0][1][0], 0x02)

    def test_malformed_ledger_is_kept(self):
        self.mod.authenticate()
        with open(self.ledger, "wb") as handle:
            handle.write(b"nope")
        with self.assertRaises(SystemExit):
            self.mod.sync_unlocks()
        with open(self.ledger, "rb") as handle:
            self.assertEqual(handle.read(), b"nope")

    def test_stale_token_falls_back_to_password(self):
        with open(self.policy, "w", encoding="utf-8") as handle:
            handle.write("raUsername=alice\nraPassword=secret\nraToken=stale\n")

        def login(fields):
            if fields.get("t"):
                return {"Success": False, "Error": "invalid token"}
            return {"Success": True, "User": "Alice", "Token": "tok-2",
                    "AvatarUrl": "/UserPic/alice.png"}

        Handler.replies["login2"] = login
        self.mod.authenticate()
        with open(self.policy, encoding="utf-8") as handle:
            self.assertIn("raToken=tok-2", handle.read())

    def test_other_owner_does_not_rebind_or_sync(self):
        with open(self.owner, "w", encoding="utf-8") as handle:
            handle.write("bob\n")
        self.write_ledger([(7, 11, 0, "abcd", 100)])
        self.mod.authenticate()
        with open(self.policy, encoding="utf-8") as handle:
            self.assertIn("raToken=tok-1", handle.read())
        with open(self.owner, encoding="utf-8") as handle:
            self.assertEqual(handle.read().strip(), "bob")
        with self.assertRaises(SystemExit):
            self.mod.sync_unlocks()
        self.assertEqual(len(self.mod.read_ledger()), 1)

    def test_changed_username_can_authenticate(self):
        self.mod.authenticate()
        with open(self.policy, "w", encoding="utf-8") as handle:
            handle.write("raUsername=carol\nraPassword=secret\nraToken=\n")
        Handler.replies["login2"] = {
            "Success": True, "User": "carol", "Token": "tok-carol",
            "AvatarUrl": "/UserPic/carol.png",
        }
        self.mod.authenticate()
        with open(self.policy, encoding="utf-8") as handle:
            self.assertIn("raToken=tok-carol", handle.read())
        with open(self.owner, encoding="utf-8") as handle:
            self.assertEqual(handle.read().strip(), "alice")

    def test_already_unlocked_is_acked(self):
        self.mod.authenticate()
        self.write_ledger([(7, 11, 0, "abcd", 100)])
        Handler.replies["awardachievement"] = {
            "Success": False, "Error": "User already has this achievement"
        }
        self.mod.sync_unlocks()
        records = self.mod.read_ledger()
        self.assertEqual(records[-1][1][0], 0x04)
        self.assertEqual(self.mod.pending_unlocks(records), [])

    def test_award_uses_avatar_username(self):
        seen = []

        def award(fields):
            seen.append(fields.get("u"))
            return {"Success": True}

        Handler.replies["login2"] = {
            "Success": True, "User": "Alice Display", "Token": "tok-1",
            "AvatarUrl": "/UserPic/alice.png",
        }
        Handler.replies["awardachievement"] = award
        self.mod.authenticate()
        self.write_ledger([(7, 11, 0, "abcd", 100)])
        self.mod.sync_unlocks()
        self.assertEqual(seen, ["alice"])

    def test_stale_token_sync_uses_refreshed_token(self):
        with open(self.policy, "w", encoding="utf-8") as handle:
            handle.write("raUsername=alice\nraPassword=secret\nraToken=stale\n")
        with open(self.owner, "w", encoding="utf-8") as handle:
            handle.write("alice\n")
        seen = []

        def login(fields):
            if fields.get("t") == "stale":
                return {"Success": False, "Error": "invalid token"}
            return {"Success": True, "User": "alice", "Token": "tok-2",
                    "AvatarUrl": "/UserPic/alice.png"}

        def award(fields):
            seen.append(fields.get("t"))
            if fields.get("t") != "tok-2":
                return {"Success": False, "Error": "invalid token"}
            return {"Success": True}

        Handler.replies["login2"] = login
        Handler.replies["awardachievement"] = award
        self.write_ledger([(7, 11, 0, "abcd", 100)])
        self.mod.sync_unlocks()
        self.assertEqual(seen, ["tok-2"])
        with open(self.policy, encoding="utf-8") as handle:
            self.assertIn("raToken=tok-2", handle.read())
        self.assertEqual(self.mod.pending_unlocks(self.mod.read_ledger()), [])

    def test_one_ack_leaves_later_duplicate_pending(self):
        self.write_ledger([(7, 11, 0, "abcd", 100), (7, 11, 0, "abcd", 101)])
        records = self.mod.read_ledger()
        self.mod.append_ack(7, 11, 0)
        pending = self.mod.pending_unlocks(self.mod.read_ledger())
        self.assertEqual(len(records), 2)
        self.assertEqual(len(pending), 1)
        self.assertEqual(pending[0][1], 11)

    def test_sync_submits_later_duplicate(self):
        self.mod.authenticate()
        self.write_ledger([(7, 11, 0, "abcd", 100), (7, 11, 0, "abcd", 101)])
        awards = []

        def award(fields):
            awards.append(fields.get("a"))
            if len(awards) == 1:
                return {"Success": True}
            return {"Success": False, "Error": "User already has this achievement"}

        Handler.replies["awardachievement"] = award
        self.mod.sync_unlocks()
        self.assertEqual(awards, ["11", "11"])
        self.assertEqual(self.mod.pending_unlocks(self.mod.read_ledger()), [])

    def test_rejected_award_is_not_success(self):
        self.mod.authenticate()
        self.write_ledger([(7, 11, 0, "abcd", 100)])
        Handler.replies["awardachievement"] = {"Success": False, "Error": "rejected"}
        captured = io.StringIO()
        old = sys.stdout
        sys.stdout = captured
        try:
            self.mod.sync_unlocks()
        finally:
            sys.stdout = old
        self.assertIn("OK=0", captured.getvalue())
        self.assertEqual(len(self.mod.pending_unlocks(self.mod.read_ledger())), 1)

    def test_cancel_during_login_does_not_store_token(self):
        started = threading.Event()

        def slow(_fields):
            started.set()
            time.sleep(2)
            return {"Success": True, "User": "alice", "Token": "tok-1"}

        Handler.replies["login2"] = slow
        error = []

        def run():
            try:
                self.mod.authenticate()
            except SystemExit:
                error.append("exit")

        worker = threading.Thread(target=run)
        worker.start()
        self.assertTrue(started.wait(2))
        self.mod._CANCEL = True
        worker.join(5)
        self.assertFalse(worker.is_alive())
        self.assertEqual(error, ["exit"])
        with open(self.policy, encoding="utf-8") as handle:
            self.assertIn("raToken=\n", handle.read())

    def test_inherited_minui_credentials_authenticate(self):
        os.remove(self.policy)
        minui = os.path.join(self.work, "minuisettings.txt")
        with open(minui, "w", encoding="utf-8") as handle:
            handle.write("raUsername=alice\nraPassword=secret\nraToken=\n")
        self.mod.MINUI_SETTINGS = minui
        self.mod.authenticate()
        with open(self.policy, encoding="utf-8") as handle:
            body = handle.read()
        self.assertIn("raUsername=alice", body)
        self.assertIn("raPassword=secret", body)
        self.assertIn("raToken=tok-1", body)

    def test_production_paths_ignore_environment(self):
        fresh = load_helper()
        os.environ["ZLYME_RA_ACCOUNT_TEST"] = "1"
        os.environ["ZLYME_RA_POLICY_FILE"] = self.policy
        os.environ["ZLYME_RA_API"] = self.mod.API_URL
        self.assertEqual(fresh.policy_path(), "/storage/.config/zlyme/ra-policy")
        self.assertEqual(fresh.ledger_path(),
                         "/storage/.config/nextui/shared/.ra/offline/ledger.bin")
        self.assertEqual(fresh.api_url(), "https://retroachievements.org/dorequest.php")
        os.environ.pop("ZLYME_RA_POLICY_FILE", None)
        os.environ.pop("ZLYME_RA_API", None)

    def test_sigkill_helper_does_not_leave_curl(self):
        started = threading.Event()

        def slow(_fields):
            started.set()
            time.sleep(6)
            return {"Success": True, "User": "alice", "Token": "tok-1"}

        Handler.replies["login2"] = slow
        helper = os.path.join(ROOT, "package", "system", "zlyme-session", "zlyme-ra-account.py")
        runner = (
            "import importlib.util, sys\n"
            "spec = importlib.util.spec_from_file_location('zlyme_ra_account', sys.argv[1])\n"
            "mod = importlib.util.module_from_spec(spec)\n"
            "spec.loader.exec_module(mod)\n"
            "mod.POLICY_FILE = sys.argv[2]\n"
            "mod.LEDGER_FILE = sys.argv[3]\n"
            "mod.OWNER_FILE = sys.argv[4]\n"
            "mod.STATUS_FILE = sys.argv[5]\n"
            "mod.API_URL = sys.argv[6]\n"
            "sys.argv = [sys.argv[1], 'authenticate']\n"
            "raise SystemExit(mod.main() or 0)\n"
        )
        env = os.environ.copy()
        proc = subprocess.Popen(
            [sys.executable, "-c", runner, helper, self.policy, self.ledger,
             self.owner, self.status, self.mod.API_URL],
            env=env, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
        self.assertTrue(started.wait(3))
        os.kill(proc.pid, signal.SIGKILL)
        proc.wait(timeout=2)
        if proc.stdout:
            proc.stdout.close()
        if proc.stderr:
            proc.stderr.close()
        deadline = time.time() + 3
        leftover = ["pending"]
        while time.time() < deadline:
            listing = subprocess.check_output(["ps", "-eo", "pid,cmd"], text=True)
            leftover = [line for line in listing.splitlines()
                        if "curl" in line and "zlyme-ra-account" in line]
            if not leftover:
                break
            time.sleep(0.1)
        self.assertEqual(leftover, [])


if __name__ == "__main__":
    unittest.main()
