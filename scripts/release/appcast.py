"""Sparkle appcast entries for Kaisha releases, signed with EdDSA (ed25519) via OpenSSL.

    python3 -I -B scripts/release/appcast.py item --archive Kaisha-1.2.0.dmg --version 1.2.0 --build 42 \
        --url https://…/Kaisha-1.2.0.dmg [--channel beta] [--notes-url URL] [--ed-key-file KEY] \
        [--appcast appcast.xml] --out appcast.xml
    python3 -I -B scripts/release/appcast.py public-key --ed-key-file KEY
    python3 -I -B scripts/release/appcast.py signature --appcast appcast.xml
    python3 -I -B scripts/release/appcast.py verify --archive FILE --signature SIG --public-key PUB

The key file holds the base64 private key as Sparkle's `generate_keys -x` exports it (a 32-byte
seed, or the legacy 64-byte seed + public key); its first 32 bytes are the ed25519 seed. Signing
uses `openssl pkeyutl -rawin`, so no Sparkle binaries are downloaded and nothing touches the
Keychain. Without a key the item is written unsigned (Sparkle will refuse it): dry runs only.
"""

import argparse
import base64
import email.utils
import os
import re
import subprocess
import sys
import tempfile
import time
import xml.etree.ElementTree as ET

SPARKLE = "http://www.andymatuschak.org/xml-namespaces/sparkle"
PKCS8_ED25519 = bytes.fromhex("302e020100300506032b657004220420")
SPKI_ED25519 = bytes.fromhex("302a300506032b6570032100")
ET.register_namespace("sparkle", SPARKLE)


class AppcastError(ValueError):
    pass


def _pem(kind, der):
    body = base64.encodebytes(der).decode().replace("\n", "")
    lines = [body[i:i + 64] for i in range(0, len(body), 64)]
    return f"-----BEGIN {kind}-----\n" + "\n".join(lines) + f"\n-----END {kind}-----\n"


def _seed(key_file):
    with open(key_file, encoding="utf-8") as handle:
        raw = base64.b64decode(handle.read().strip(), validate=True)
    if len(raw) != 32:
        # Sparkle 2's generate_keys exports a 32-byte seed. Anything else (such as an old 64-byte
        # expanded key) isn't guessed at: signing with a misread key would fail silently later.
        raise AppcastError(f"{key_file}: expected a base64 ed25519 seed (32 bytes), got {len(raw)} bytes")
    return raw


def openssl_path():
    """An OpenSSL (3+) that supports ed25519: $KAISHA_OPENSSL, else openssl on PATH, else Homebrew's."""
    candidates = [os.environ.get("KAISHA_OPENSSL"), "openssl", "/opt/homebrew/opt/openssl@3/bin/openssl",
                  "/usr/local/opt/openssl@3/bin/openssl"]
    for candidate in filter(None, candidates):
        try:
            out = subprocess.run([candidate, "version"], capture_output=True, text=True).stdout
        except OSError:
            continue
        match = re.match(r"OpenSSL (\d+)\.", out)
        if match and int(match.group(1)) >= 3:
            return candidate
    raise AppcastError("OpenSSL 3 or newer is required for ed25519 (brew install openssl@3)")


def _openssl(args, data=None):
    result = subprocess.run([openssl_path(), *args], input=data, capture_output=True)
    if result.returncode != 0:
        raise AppcastError("openssl " + " ".join(args[:2]) + ": " + result.stderr.decode(errors="replace").strip())
    return result.stdout


class _PrivateKey:
    """The seed as a PEM file in a private temp dir, removed afterwards."""

    def __init__(self, key_file):
        self.seed = _seed(key_file)

    def __enter__(self):
        self.dir = tempfile.mkdtemp(prefix="kaisha-sign.")
        self.path = os.path.join(self.dir, "key.pem")
        try:
            descriptor = os.open(self.path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
            with os.fdopen(descriptor, "w") as handle:
                # PEM label + the constant DER prefix; the key itself is read from a file at runtime.
                handle.write(_pem("PRIVATE KEY", PKCS8_ED25519 + self.seed))  # gitleaks:allow
        except BaseException:
            self.__exit__()
            raise
        return self.path

    def __exit__(self, *exc):
        if os.path.exists(self.path):
            os.remove(self.path)
        os.rmdir(self.dir)


def public_key(key_file):
    """The base64 public key for Info.plist's SUPublicEDKey."""
    with _PrivateKey(key_file) as pem:
        der = _openssl(["pkey", "-in", pem, "-pubout", "-outform", "DER"])
    return base64.b64encode(der[-32:]).decode()


def sign(archive, key_file):
    with _PrivateKey(key_file) as pem:
        signature = _openssl(["pkeyutl", "-sign", "-inkey", pem, "-rawin", "-in", archive])
    return base64.b64encode(signature).decode()


def verify(archive, signature, public):
    with tempfile.TemporaryDirectory(prefix="kaisha-verify.") as temp:
        pub = os.path.join(temp, "pub.pem")
        sig = os.path.join(temp, "sig.bin")
        with open(pub, "w", encoding="utf-8") as handle:
            handle.write(_pem("PUBLIC KEY", SPKI_ED25519 + base64.b64decode(public)))
        with open(sig, "wb") as handle:
            handle.write(base64.b64decode(signature))
        result = subprocess.run([openssl_path(), "pkeyutl", "-verify", "-pubin", "-inkey", pub, "-rawin", "-in", archive,
                                 "-sigfile", sig], capture_output=True)
        return result.returncode == 0


def item(archive, version, build, url, channel=None, notes_url=None, key_file=None, minimum_system="15.0",
         published=None):
    """One <item> element for `archive`."""
    if not version or not build or not url.startswith("https://"):
        raise AppcastError("an item needs a version, a build number and an https:// URL")
    if notes_url and not notes_url.startswith("https://"):
        raise AppcastError("the release notes URL must be https:// (Sparkle shows it in a web view)")
    entry = ET.Element("item")
    ET.SubElement(entry, "title").text = f"Version {version}"
    ET.SubElement(entry, "pubDate").text = email.utils.formatdate(time.time() if published is None else published, usegmt=True)
    ET.SubElement(entry, f"{{{SPARKLE}}}version").text = str(build)
    ET.SubElement(entry, f"{{{SPARKLE}}}shortVersionString").text = version
    ET.SubElement(entry, f"{{{SPARKLE}}}minimumSystemVersion").text = minimum_system
    if channel:
        ET.SubElement(entry, f"{{{SPARKLE}}}channel").text = channel
    if notes_url:
        ET.SubElement(entry, f"{{{SPARKLE}}}releaseNotesLink").text = notes_url
    enclosure = ET.SubElement(entry, "enclosure")
    enclosure.set("url", url)
    enclosure.set("length", str(os.path.getsize(archive)))
    enclosure.set("type", "application/octet-stream")
    if key_file:
        enclosure.set(f"{{{SPARKLE}}}edSignature", sign(archive, key_file))
    return entry


def _items(text):
    """The <item> blocks of an appcast we wrote, as text. No XML parser touches the old feed (it
    may come back from a web host): DOCTYPEs and entities are refused outright."""
    if re.search(r"<!DOCTYPE|<!ENTITY", text, flags=re.IGNORECASE):
        raise AppcastError("refusing an appcast that declares a DOCTYPE or entities")
    if "<channel>" not in text:
        raise AppcastError("existing appcast has no <channel>")
    return re.findall(r"<item>.*?</item>", text, flags=re.DOTALL)


def _version(item_text):
    match = re.search(r"<sparkle:shortVersionString>([^<]*)</sparkle:shortVersionString>", item_text)
    return match.group(1) if match else None


def feed(entry, existing=None, title="Kaisha"):
    """An appcast with `entry` first, keeping the items of `existing` (other versions only)."""
    old = []
    if existing and os.path.exists(existing):
        with open(existing, encoding="utf-8") as handle:
            old = _items(handle.read())
    version = entry.find(f"{{{SPARKLE}}}shortVersionString").text
    old = [item_text for item_text in old if _version(item_text) != version]
    for item_text in old:
        if "sparkle:edSignature=" not in item_text or not re.search(r'<enclosure url="https://', item_text):
            raise AppcastError(f"existing item {_version(item_text)!r} isn't signed or isn't https — not merging it")
    root = ET.Element("rss", {"version": "2.0"})
    channel = ET.SubElement(root, "channel")
    ET.SubElement(channel, "title").text = title
    channel.append(entry)
    ET.indent(root)
    text = ET.tostring(root, encoding="unicode", xml_declaration=True)
    if old:
        text = text.replace("</channel>", "\n    " + "\n    ".join(old) + "\n  </channel>", 1)
    return text + "\n"


def signature(appcast_path):
    """The EdDSA signature of the first (newest) item."""
    with open(appcast_path, encoding="utf-8") as handle:
        items = _items(handle.read())
    match = re.search(r'sparkle:edSignature="([^"]+)"', items[0]) if items else None
    if not match:
        raise AppcastError(f"{appcast_path}: the first item has no sparkle:edSignature")
    return match.group(1)


def main(argv):
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    sub = parser.add_subparsers(dest="command", required=True)
    make = sub.add_parser("item")
    make.add_argument("--archive", required=True)
    make.add_argument("--version", required=True)
    make.add_argument("--build", required=True)
    make.add_argument("--url", required=True)
    make.add_argument("--channel")
    make.add_argument("--notes-url")
    make.add_argument("--ed-key-file")
    make.add_argument("--appcast", help="existing appcast to add to")
    make.add_argument("--out", required=True)
    key = sub.add_parser("public-key")
    key.add_argument("--ed-key-file", required=True)
    sub.add_parser("openssl-path")
    signed = sub.add_parser("signature")
    signed.add_argument("--appcast", required=True)
    check = sub.add_parser("verify")
    check.add_argument("--archive", required=True)
    check.add_argument("--signature", required=True)
    check.add_argument("--public-key", required=True)
    args = parser.parse_args(argv)
    try:
        if args.command == "openssl-path":
            print(openssl_path())
        elif args.command == "public-key":
            print(public_key(args.ed_key_file))
        elif args.command == "signature":
            print(signature(args.appcast))
        elif args.command == "verify":
            ok = verify(args.archive, args.signature, args.public_key)
            print("signature OK" if ok else "signature INVALID")
            return 0 if ok else 1
        else:
            entry = item(args.archive, args.version, args.build, args.url, args.channel, args.notes_url,
                         args.ed_key_file)
            text = feed(entry, args.appcast)  # read the old feed before --out (maybe the same file) is truncated
            with open(args.out, "w", encoding="utf-8") as handle:
                handle.write(text)
            if not args.ed_key_file:
                print("warning: unsigned appcast item — Sparkle will refuse it (dry run only)", file=sys.stderr)
    except (AppcastError, OSError) as error:
        print(f"appcast: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
