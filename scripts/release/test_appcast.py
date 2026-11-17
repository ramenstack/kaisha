"""Tests for the appcast tool: python3 -I -B scripts/release/test_appcast.py (needs OpenSSL 3+)."""

import base64
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import appcast  # noqa: E402

SIGNATURE = f"{{{appcast.SPARKLE}}}edSignature"


class AppcastTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.mkdtemp(prefix="kaisha-appcast-")
        self.addCleanup(shutil.rmtree, self.temp)
        self.key = os.path.join(self.temp, "key.b64")
        der = subprocess.run([appcast.openssl_path(), "genpkey", "-algorithm", "ed25519", "-outform", "DER"],
                             capture_output=True, check=True).stdout
        with open(self.key, "w", encoding="utf-8") as handle:
            handle.write(base64.b64encode(der[-32:]).decode())
        self.archive = os.path.join(self.temp, "Kaisha-1.2.0.dmg")
        with open(self.archive, "wb") as handle:
            handle.write(os.urandom(4096))

    def make(self, **extra):
        return appcast.item(self.archive, "1.2.0", "42", "https://example.invalid/Kaisha-1.2.0.dmg",
                            key_file=self.key, published=0, **extra)

    def test_signature_verifies_and_tampering_fails(self):
        signature = self.make().find("enclosure").get(SIGNATURE)
        public = appcast.public_key(self.key)
        self.assertEqual(len(base64.b64decode(public)), 32)
        self.assertTrue(appcast.verify(self.archive, signature, public))
        with open(self.archive, "ab") as handle:
            handle.write(b"x")
        self.assertFalse(appcast.verify(self.archive, signature, public))

    def test_item_fields_and_channel(self):
        entry = self.make(channel="beta", notes_url="https://example.invalid/notes")
        self.assertEqual(entry.findtext(f"{{{appcast.SPARKLE}}}version"), "42")
        self.assertEqual(entry.findtext(f"{{{appcast.SPARKLE}}}shortVersionString"), "1.2.0")
        self.assertEqual(entry.findtext(f"{{{appcast.SPARKLE}}}minimumSystemVersion"), "15.0")
        self.assertEqual(entry.findtext(f"{{{appcast.SPARKLE}}}channel"), "beta")
        enclosure = entry.find("enclosure")
        self.assertEqual(enclosure.get("length"), "4096")
        self.assertEqual(enclosure.get("url"), "https://example.invalid/Kaisha-1.2.0.dmg")
        self.assertEqual(entry.findtext("pubDate"), "Thu, 01 Jan 1970 00:00:00 GMT")

    def test_feed_keeps_other_versions_and_replaces_the_same_one(self):
        path = os.path.join(self.temp, "appcast.xml")
        older = appcast.item(self.archive, "1.1.0", "41", "https://example.invalid/Kaisha-1.1.0.dmg", key_file=self.key)
        with open(path, "w", encoding="utf-8") as handle:
            handle.write(appcast.feed(older))
        for _ in range(2):  # re-running a release replaces its own item
            text = appcast.feed(self.make(), path)
            with open(path, "w", encoding="utf-8") as handle:
                handle.write(text)
        with open(path, encoding="utf-8") as handle:
            text = handle.read()
        self.assertEqual([appcast._version(item) for item in appcast._items(text)], ["1.2.0", "1.1.0"])
        self.assertEqual(appcast.signature(path), self.make().find("enclosure").get(SIGNATURE))

    def test_rejects_bad_input(self):
        with self.assertRaises(appcast.AppcastError):
            appcast.item(self.archive, "1.2.0", "42", "http://insecure.invalid/k.dmg", key_file=self.key)
        bad = os.path.join(self.temp, "bad.key")
        with open(bad, "w", encoding="utf-8") as handle:
            handle.write(base64.b64encode(b"short").decode())
        with self.assertRaises(appcast.AppcastError):
            appcast.public_key(bad)

    def test_only_32_byte_seeds_and_https_notes(self):
        legacy = os.path.join(self.temp, "legacy.key")
        with open(legacy, "w", encoding="utf-8") as handle:
            handle.write(base64.b64encode(os.urandom(64)).decode())
        with self.assertRaises(appcast.AppcastError):
            appcast.public_key(legacy)
        with self.assertRaises(appcast.AppcastError):
            self.make(notes_url="http://example.invalid/notes")

    def test_refuses_unsigned_old_items(self):
        path = os.path.join(self.temp, "old.xml")
        unsigned = appcast.item(self.archive, "1.0.0", "40", "https://example.invalid/Kaisha-1.0.0.dmg")
        with open(path, "w", encoding="utf-8") as handle:
            handle.write(appcast.feed(unsigned))
        with self.assertRaises(appcast.AppcastError):
            appcast.feed(self.make(), path)

    def test_refuses_entities(self):
        path = os.path.join(self.temp, "evil.xml")
        with open(path, "w", encoding="utf-8") as handle:
            handle.write('<?xml version="1.0"?><!DOCTYPE x [<!ENTITY e SYSTEM "file:///etc/passwd">]><rss><channel>&e;</channel></rss>')
        with self.assertRaises(appcast.AppcastError):
            appcast.feed(self.make(), path)

    def test_unsigned_items_have_no_signature(self):
        entry = appcast.item(self.archive, "1.2.0", "42", "https://example.invalid/k.dmg")
        self.assertIsNone(entry.find("enclosure").get(SIGNATURE))


if __name__ == "__main__":
    unittest.main(verbosity=1)
