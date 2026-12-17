import hashlib
import unittest
from unittest.mock import Mock, patch
import release


class InternalTrack(unittest.TestCase):
    def setUp(self):
        self.file = Mock()
        self.file.read_bytes.return_value = b"bundle"
        self.responses = [{"id": "1"}, {}, {
            "versionCode": 42, "sha256": hashlib.sha256(b"bundle").hexdigest()
        }, {}, {}, {}]

    def run_release(self, validate):
        with patch("builtins.print"), patch.object(release, "request", side_effect=self.responses) as req:
            self.requests = req
            release.release(self.file, 42, validate)

    def test_validate_does_not_commit(self):
        self.run_release(True)
        calls = self.requests.call_args_list
        self.assertTrue(calls[-2].args[1].endswith(":validate"))
        self.assertEqual(calls[-1].args[0], "DELETE")
        self.assertFalse(any(":commit" in c.args[1] for c in calls))

    def test_internal_only(self):
        self.run_release(False)
        calls = self.requests.call_args_list
        self.assertEqual([c.args[0] for c in calls], ["POST","GET","POST","PUT","POST","POST"])
        self.assertTrue(calls[3].args[1].endswith("/tracks/internal"))
        self.assertEqual(calls[3].args[2]["track"], "internal")
        self.assertTrue(calls[-1].args[1].endswith(":commit"))

    def test_failed_validation_discards_edit(self):
        self.responses[4] = RuntimeError("invalid")
        with self.assertRaisesRegex(RuntimeError, "invalid"):
            self.run_release(False)
        self.assertEqual(self.requests.call_args.args[0], "DELETE")

    def test_wrong_hash_stops_before_track_change(self):
        self.responses[2]["sha256"] = "wrong"
        with self.assertRaisesRegex(RuntimeError, "SHA-256"):
            self.run_release(False)
        self.assertEqual(self.requests.call_args.args[0], "DELETE")

    def test_reject_rollback(self):
        self.responses[1] = {"tracks": [{"releases": [{"versionCodes": ["43"]}]}]}
        with self.assertRaisesRegex(RuntimeError, "superseded"):
            self.run_release(False)
        self.file.read_bytes.assert_not_called()
