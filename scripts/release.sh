#!/bin/sh
# Packages a Kaisha release: a universal (arm64 + x86_64) Kaisha.app, a DMG and a Sparkle
# appcast entry. PRD §15 (release), ADR 0003.
#
#   scripts/release.sh --unsigned [--version X.Y.Z] [--build N] [--out DIR]
#       Local dry run: unsigned app and DMG. The appcast entry is signed with a throwaway
#       EdDSA key made for this run (a file in a temp dir, never the Keychain) and verified,
#       so the whole signing path is exercised. Nothing is notarized or published.
#
#   scripts/release.sh --local [--version X.Y.Z] [--build N] [--out DIR]
#       For installing on this Mac: like --unsigned, but signed with your Apple Development team
#       from Config/Local.xcconfig (as scripts/rebuild-and-run.sh builds). An unsigned app can't
#       show notifications or share the widget's App Group; this one can. Not notarized.
#
#   scripts/release.sh --version X.Y.Z [--build N] [--out DIR]
#       Signed release (release.yml on CI). Needs, from the environment:
#         DEVELOPER_ID_IDENTITY  e.g. "Developer ID Application: Name (TEAMID)", in the keychain
#         DEVELOPMENT_TEAM       the team ID
#         NOTARY_KEY_PATH, NOTARY_KEY_ID, NOTARY_ISSUER_ID   App Store Connect API key (.p8)
#         SPARKLE_ED_KEY_FILE    base64 EdDSA private key (Sparkle `generate_keys -x` export)
#         KAISHA_SPARKLE_PUBLIC_KEY  the expected public key (must match the private key)
#         KAISHA_APPCAST_URL     the feed URL compiled into the app (Info.plist SUFeedURL)
#         KAISHA_DOWNLOAD_BASE   https URL the DMG will be served from (…/Kaisha-X.Y.Z.dmg)
#       Optional: SPARKLE_CHANNEL=beta, KAISHA_RELEASE_NOTES_URL, KAISHA_APPCAST_IN (existing feed).
#
# Never imports certificates or touches a login keychain: CI provides a temporary keychain.
set -eu
cd "$(dirname "$0")/.."

unsigned=0
local=0
version=""
build=""
out=""
while [ $# -gt 0 ]; do
    case "$1" in
        --unsigned) unsigned=1 ;;
        --local) unsigned=1; local=1 ;;  # a dry run, signed for this Mac
        --version) version="$2"; shift ;;
        --build) build="$2"; shift ;;
        --out) out="$2"; shift ;;
        -h|--help) sed -n '2,26p' "$0"; exit 0 ;;
        *) echo "release.sh: unknown option $1" >&2; exit 2 ;;
    esac
    shift
done

version="${version:-$(awk -F'"' '/MARKETING_VERSION:/ {print $2; exit}' project.yml)}"
build="${build:-$(git rev-list --count HEAD)}"
# Digits and dots only (this also rejects newlines, which grep -x would check line by line).
case "$version" in *[!0-9.]* | "") echo "release.sh: version must be X.Y.Z" >&2; exit 2 ;; esac
printf '%s' "$version" | grep -Eqx '[0-9]+\.[0-9]+\.[0-9]+' || { echo "release.sh: version must be X.Y.Z" >&2; exit 2; }
case "$build" in *[!0-9]* | "") echo "release.sh: build must be a number" >&2; exit 2 ;; esac
# ed25519 needs OpenSSL 3+ (macOS's /usr/bin/openssl is LibreSSL); appcast.py uses the same one.
export KAISHA_OPENSSL="${KAISHA_OPENSSL:-$(python3 -I -B scripts/release/appcast.py openssl-path)}"
out="${out:-build/release/$version}"
mkdir -p "$out"
work="$(mktemp -d "${TMPDIR:-/tmp}/kaisha-release.XXXXXX")"
trap 'rm -r "$work"' EXIT

if [ "$unsigned" = 0 ]; then
    for name in DEVELOPER_ID_IDENTITY DEVELOPMENT_TEAM NOTARY_KEY_PATH NOTARY_KEY_ID NOTARY_ISSUER_ID \
        SPARKLE_ED_KEY_FILE KAISHA_SPARKLE_PUBLIC_KEY KAISHA_APPCAST_URL KAISHA_DOWNLOAD_BASE; do
        [ -n "$(printenv "$name" || true)" ] \
            || { echo "release.sh: $name is not set (use --unsigned for a dry run)" >&2; exit 2; }
    done
fi

if [ "$local" = 1 ]; then
    grep -Eq '^[[:space:]]*DEVELOPMENT_TEAM[[:space:]]*=[[:space:]]*[A-Z0-9]{10}' Config/Local.xcconfig 2>/dev/null \
        || { echo "release.sh: --local needs DEVELOPMENT_TEAM in Config/Local.xcconfig (see Local.example.xcconfig)" >&2; exit 2; }
    mode="local build, signed with your development team"
elif [ "$unsigned" = 1 ]; then
    mode="unsigned dry run"
else
    mode="signed release"
fi
echo "==> Kaisha $version ($build): $mode"
xcodegen generate --quiet

# 1. Archive a universal Release build.
if [ "$unsigned" = 1 ]; then
    sparkle_key="$work/sparkle-test.key"
    "$KAISHA_OPENSSL" genpkey -algorithm ed25519 -outform DER | tail -c 32 | base64 > "$sparkle_key"
    chmod 600 "$sparkle_key"
    feed_url="${KAISHA_APPCAST_URL:-https://example.invalid/kaisha/appcast.xml}"
    download_base="${KAISHA_DOWNLOAD_BASE:-https://example.invalid/kaisha}"
    if [ "$local" = 1 ]; then
        set --  # Config/Local.xcconfig signs it (Base.xcconfig includes it)
    else
        set -- CODE_SIGNING_ALLOWED=NO
    fi
else
    sparkle_key="$SPARKLE_ED_KEY_FILE"
    feed_url="$KAISHA_APPCAST_URL"
    download_base="$KAISHA_DOWNLOAD_BASE"
    set -- CODE_SIGN_STYLE=Manual "CODE_SIGN_IDENTITY=$DEVELOPER_ID_IDENTITY" "DEVELOPMENT_TEAM=$DEVELOPMENT_TEAM" \
        "OTHER_CODE_SIGN_FLAGS=--timestamp"
fi
public_key="$(python3 -I -B scripts/release/appcast.py public-key --ed-key-file "$sparkle_key")"
if [ "$unsigned" = 0 ] && [ "$public_key" != "$KAISHA_SPARKLE_PUBLIC_KEY" ]; then
    echo "release.sh: SPARKLE_ED_KEY_FILE doesn't match KAISHA_SPARKLE_PUBLIC_KEY" >&2; exit 1
fi
for url in "$feed_url" "$download_base"; do
    case "$url" in https://?*) ;; *) echo "release.sh: '$url' must be an https:// URL" >&2; exit 2 ;; esac
done
xcodebuild -project Kaisha.xcodeproj -scheme Kaisha -configuration Release -destination 'generic/platform=macOS' \
    -archivePath "$work/Kaisha.xcarchive" -quiet -onlyUsePackageVersionsFromResolvedFile archive \
    "MARKETING_VERSION=$version" "CURRENT_PROJECT_VERSION=$build" "ARCHS=arm64 x86_64" ONLY_ACTIVE_ARCH=NO \
    "KAISHA_APPCAST_URL=$feed_url" "KAISHA_SPARKLE_PUBLIC_KEY=$public_key" "$@"
app="$work/Kaisha.xcarchive/Products/Applications/Kaisha.app"
[ -d "$app" ] || { echo "release.sh: archive has no Kaisha.app" >&2; exit 1; }

# 2. Check what we built.
archs="$(lipo -archs "$app/Contents/MacOS/Kaisha")"
case "$archs" in *arm64*x86_64*|*x86_64*arm64*) ;; *) echo "release.sh: not universal ($archs)" >&2; exit 1 ;; esac
for helper in "$app/Contents/Helpers/kaisha-bridge" "$app/Contents/PlugIns/KaishaWidget.appex/Contents/MacOS/KaishaWidget"; do
    helper_archs="$(lipo -archs "$helper")"
    case "$helper_archs" in *arm64*x86_64*|*x86_64*arm64*) ;; *) echo "release.sh: $helper not universal" >&2; exit 1 ;; esac
done
plist="$app/Contents/Info.plist"
[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$plist")" = "$version" ] \
    || { echo "release.sh: Info.plist version mismatch" >&2; exit 1; }
[ "$(/usr/libexec/PlistBuddy -c 'Print :SUPublicEDKey' "$plist")" = "$public_key" ] \
    || { echo "release.sh: SUPublicEDKey wasn't compiled in" >&2; exit 1; }
[ "$(/usr/libexec/PlistBuddy -c 'Print :SUFeedURL' "$plist")" = "$feed_url" ] \
    || { echo "release.sh: SUFeedURL wasn't compiled in" >&2; exit 1; }

notarize() { # $1 = file to notarize (a zip or the DMG)
    xcrun notarytool submit "$1" --key "$NOTARY_KEY_PATH" --key-id "$NOTARY_KEY_ID" --issuer "$NOTARY_ISSUER_ID" \
        --wait --timeout 30m
}

if [ "$local" = 1 ]; then
    # macOS takes the app's identity from its signature: it must name the bundle ID, or
    # notifications are refused (2026-12-02).
    codesign --verify --deep --strict "$app"
    bundle_id="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$plist")"
    codesign -dv "$app" 2>&1 | grep -qx "Identifier=$bundle_id" \
        || { echo "release.sh: the app isn't signed as $bundle_id" >&2; exit 1; }
fi
if [ "$unsigned" = 0 ]; then
    codesign --verify --deep --strict --verbose=2 "$app"
    ditto -c -k --keepParent "$app" "$work/Kaisha-notarize.zip"
    notarize "$work/Kaisha-notarize.zip"
    xcrun stapler staple "$app"
fi

# 3. DMG (create-dmg 1.3.0; plain hdiutil if it isn't installed).
dmg="$out/Kaisha-$version.dmg"
[ -e "$dmg" ] && rm "$dmg"
mkdir -p "$work/dmg"
ditto "$app" "$work/dmg/Kaisha.app"
if command -v create-dmg >/dev/null 2>&1; then
    # --skip-jenkins: no AppleScript to Finder (no automation prompt; works headless on CI).
    create-dmg --volname "Kaisha $version" --window-size 540 360 --icon-size 96 --icon "Kaisha.app" 140 170 \
        --app-drop-link 400 170 --no-internet-enable --skip-jenkins "$dmg" "$work/dmg" >/dev/null
else
    hdiutil create -volname "Kaisha $version" -srcfolder "$work/dmg" -ov -format UDZO "$dmg" >/dev/null
fi
if [ "$unsigned" = 0 ]; then
    codesign --sign "$DEVELOPER_ID_IDENTITY" --timestamp "$dmg"
    notarize "$dmg"
    xcrun stapler staple "$dmg"
    spctl --assess --type open --context context:primary-signature --verbose=2 "$dmg"
fi

# 4. Appcast entry (EdDSA-signed), then verify the signature against the compiled-in key.
set -- --archive "$dmg" --version "$version" --build "$build" --url "$download_base/Kaisha-$version.dmg" \
    --ed-key-file "$sparkle_key" --out "$out/appcast.xml"
[ -n "${SPARKLE_CHANNEL:-}" ] && set -- "$@" --channel "$SPARKLE_CHANNEL"
[ -n "${KAISHA_RELEASE_NOTES_URL:-}" ] && set -- "$@" --notes-url "$KAISHA_RELEASE_NOTES_URL"
[ -n "${KAISHA_APPCAST_IN:-}" ] && set -- "$@" --appcast "$KAISHA_APPCAST_IN"
python3 -I -B scripts/release/appcast.py item "$@"
signature="$(python3 -I -B scripts/release/appcast.py signature --appcast "$out/appcast.xml")"
python3 -I -B scripts/release/appcast.py verify --archive "$dmg" --signature "$signature" --public-key "$public_key"

# Keep the app next to the DMG for inspection.
[ -d "$out/Kaisha.app" ] && rm -r "$out/Kaisha.app"
ditto "$app" "$out/Kaisha.app"
echo "==> $out: Kaisha.app ($archs), $(basename "$dmg") ($(du -h "$dmg" | cut -f1 | tr -d ' ')), appcast.xml"
if [ "$local" = 1 ]; then
    echo "    Signed for this Mac only: not notarized; the appcast key was a throwaway — install it here, don't publish it."
elif [ "$unsigned" = 1 ]; then
    echo "    Unsigned dry run: not notarized; the appcast key was a throwaway — don't publish these."
fi
exit 0
