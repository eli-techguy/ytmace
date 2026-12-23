#!/usr/bin/env bash
set -euo pipefail

if [[ $# -ne 1 ]]; then
  echo "usage: sign-bundle.sh YouTube.app" >&2
  exit 2
fi

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP="$(cd "$1" && pwd)"
LDID="${LDID:-ldid}"

if ! command -v "$LDID" >/dev/null 2>&1; then
  for candidate in \
    "${THEOS:-$HOME/theos}/toolchain/linux/iphone/bin/ldid" \
    "$HOME/theos/toolchain/linux/iphone/bin/ldid"; do
    if [[ -x "$candidate" ]]; then
      LDID="$candidate"
      break
    fi
  done
fi

test -d "$APP"
command -v "$LDID" >/dev/null 2>&1

# Remove Apple Watch companion app before signing
echo "========================================"
echo "REMOVING APPLE WATCH APP"
echo "========================================"

if [[ -d "$APP/Watch" ]]; then
  echo "Removing: $APP/Watch"
  rm -rf "$APP/Watch"
  echo "SUCCESS: Apple Watch app removed."
else
  echo "No Apple Watch app found. Skipping."
fi

echo "========================================"
echo "SIGNING DEBUG INFORMATION"
echo "========================================"
echo "Application: $APP"
echo "LDID: $LDID"
echo "Architecture: $(uname -m)"
echo "Operating system: $(uname -s)"
echo "========================================"

EXECUTABLE="$(
  python3 - "$APP/Info.plist" <<'PY'
import plistlib
import sys
with open(sys.argv[1], "rb") as handle:
    print(plistlib.load(handle)["CFBundleExecutable"])
PY
)"

MAIN="$APP/$EXECUTABLE"
ENTITLEMENTS="$(mktemp)"
trap 'rm -f "$ENTITLEMENTS"' EXIT

echo "Main executable: $MAIN"
echo "Extracting entitlements..."

"$LDID" -e "$MAIN" >"$ENTITLEMENTS" 2>/dev/null || true

COUNT=0

while IFS= read -r binary; do
  if [[ "$binary" != "$MAIN" ]]; then
    COUNT=$((COUNT + 1))

    echo ""
    echo "========================================"
    echo "Signing binary #$COUNT"
    echo "Path: $binary"
    echo "File type:"
    file "$binary"
    echo "File size:"
    ls -lh "$binary"
    echo "Running LDID..."

    "$LDID" -S "$binary"

    echo "SUCCESS: $binary"
    echo "========================================"
  fi
done < <(python3 "$ROOT/Tools/list_macho.py" "$APP")

echo ""
echo "========================================"
echo "SIGNING MAIN EXECUTABLE"
echo "Path: $MAIN"
file "$MAIN"
ls -lh "$MAIN"

if [[ -s "$ENTITLEMENTS" ]]; then
  echo "Signing with extracted entitlements..."
  "$LDID" "-S$ENTITLEMENTS" "$MAIN"
else
  echo "Signing without extracted entitlements..."
  "$LDID" -S "$MAIN"
fi

echo "SUCCESS: Main executable signed"
echo "========================================"
echo "All binaries signed successfully."
echo "Additional binaries signed: $COUNT"
echo "========================================"
