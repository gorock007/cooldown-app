#!/bin/bash
# Builds CoolDown.app using swiftc (Command Line Tools — no full Xcode required).
set -euo pipefail

APP="CoolDown"
ROOT="$(cd "$(dirname "$0")" && pwd)"
BUILD="$ROOT/build"
BUNDLE="$BUILD/$APP.app"
CONTENTS="$BUNDLE/Contents"

ARCH="$(uname -m)"
TARGET="$ARCH-apple-macosx14.0"

echo "==> Cleaning"
rm -rf "$BUNDLE"
mkdir -p "$CONTENTS/MacOS" "$CONTENTS/Resources"

echo "==> Compiling ($TARGET)"
# shellcheck disable=SC2046
swiftc -O -target "$TARGET" -parse-as-library \
    $(find "$ROOT/Sources" -name '*.swift') \
    -o "$CONTENTS/MacOS/$APP"

echo "==> Bundling"
cp "$ROOT/Resources/Info.plist" "$CONTENTS/Info.plist"
if [ -d "$ROOT/Resources/Animals" ]; then
    mkdir -p "$CONTENTS/Resources/Animals"
    cp -R "$ROOT/Resources/Animals/." "$CONTENTS/Resources/Animals/"
fi

echo "==> Ad-hoc codesigning"
codesign --force --sign - "$BUNDLE" >/dev/null 2>&1 || echo "   (codesign skipped)"

echo "==> Done: $BUNDLE"
echo "    Run with: open \"$BUNDLE\"   (look for the paw icon in your menu bar)"
