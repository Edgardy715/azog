#!/usr/bin/env python3
"""Pure helpers of services/azog_portal.py (the D-Bus paths are checked live, see TESTING.md)."""
import os, sys, unittest
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "services"))
import dbus
import azog_portal as portal

class Helpers(unittest.TestCase):
    def test_uri_path(self):
        self.assertEqual(portal.uri_path("file:///home/a%20b/c"), "/home/a b/c")
        self.assertEqual(portal.uri_path("https://example.com/x"), "")
        self.assertEqual(portal.uri_path(""), "")
    def test_text_of_accepts_every_dbus_shape(self):
        self.assertEqual(portal.text_of(dbus.ByteArray(b"/tmp/x\0")), "/tmp/x")
        self.assertEqual(portal.text_of(dbus.Array([dbus.Byte(c) for c in b"/a\0"], signature="y")), "/a")
        self.assertEqual(portal.text_of(b"/tmp/x"), "/tmp/x")

if __name__ == "__main__":
    unittest.main()
