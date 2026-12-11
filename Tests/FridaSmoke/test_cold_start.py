"""Checks that successful fixture hooks cannot hide other Android native crashes."""
import importlib.util
from pathlib import Path
import unittest

spec = importlib.util.spec_from_file_location("cold_start", Path(__file__).resolve().parents[2] / "scripts/test-frida-cold-start.py")
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)


class ColdStartResultTests(unittest.TestCase):
    def test_background_native_crash_fails_a_successful_fixture(self):
        line = "12-11 01:31:37.288 2396 2399 F libc : Fatal signal 11 (SIGSEGV), fault addr 0xd, pid 2396 (providers.calendar)"
        self.assertEqual(module.native_crashes(line), [line])
        self.assertFalse(module.stability_passed({"passed": True}, line))

    def test_java_messages_are_not_counted_as_native_signals(self):
        self.assertEqual(module.native_crashes("I Fixture: original:token\nW ART: Signal Catcher started"), [])
        self.assertTrue(module.stability_passed({"passed": True}, ""))

    def test_missing_or_failed_client_is_never_success(self):
        self.assertFalse(module.stability_passed({}, ""))
        self.assertFalse(module.stability_passed({"passed": False}, ""))


if __name__ == "__main__":
    unittest.main()
