#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
BIN="$ROOT/FontDock.app/Contents/MacOS/FontDock"
TARGET="${1:-/usr/local/bin/fontdock}"

if [ ! -x "$BIN" ]; then
  echo "missing binary: $BIN"
  exit 1
fi

ln -sf "$BIN" "$TARGET"
echo "linked: $TARGET -> $BIN"
echo "try: fontdock --cli list --json"
