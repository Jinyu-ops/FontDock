#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

mkdir -p build/modulecache build/tmp

BUNDLE_ID="${BUNDLE_ID:-com.jinyu.fontdock}"

# 版本号优先级：显式环境变量（CI 从 tag 传入）> 仓库 VERSION 文件 > 最近 git tag > 警告后回退。
# VERSION 文件让「下载源码 ZIP（没有 .git）」的安装也能拿到正确版本，
# 不再静默落回 0.1.0——那正是用户在公司装到旧版的原因。
VERSION="${FONTDOCK_VERSION:-}"
VERSION="${VERSION#v}"
if [ -z "$VERSION" ] && [ -f "$PWD/../VERSION" ]; then
  VERSION="$(tr -d ' \t\r\n' < "$PWD/../VERSION")"
fi
if [ -z "$VERSION" ]; then
  VERSION="$(git describe --tags --abbrev=0 2>/dev/null | sed 's/^v//' || true)"
fi
if [ -z "$VERSION" ]; then
  echo "warning: 找不到 VERSION 文件或 git tag，版本号回退为 0.1.0（安装后会显示旧版本）" >&2
  VERSION="0.1.0"
fi
BUILD_NUMBER="${FONTDOCK_BUILD:-$(git rev-list --count HEAD 2>/dev/null || echo 1)}"

# 把仓库根的 SKILL.md 内嵌成 Swift 常量：App 自带的 skill 与文档同源，改文档即改 App。
python3 - "$PWD/../SKILL.md" "$PWD/src/SkillText.generated.swift" <<'PY'
import base64
import sys

src, dst = sys.argv[1], sys.argv[2]
data = open(src, "rb").read()
b64 = base64.b64encode(data).decode()
out = (
    "import Foundation\n\n"
    "/// 由 build.sh 从 SKILL.md 生成，请勿手改。\n"
    'let fontdockSkillBase64 = "' + b64 + '"\n\n'
    "func fontdockSkillText() -> String {\n"
    "    guard let data = Data(base64Encoded: fontdockSkillBase64) else { return \"\" }\n"
    "    return String(data: data, encoding: .utf8) ?? \"\"\n"
    "}\n"
)
open(dst, "w").write(out)
PY

TMPDIR="$PWD/build/tmp" swiftc -O \
  -module-cache-path "$PWD/build/modulecache" \
  -Xcc -fmodules-cache-path="$PWD/build/modulecache" \
  src/*.swift -o build/FontDock

APP="FontDock.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp build/FontDock "$APP/Contents/MacOS/FontDock"
if [ -f assets/FontDock.icns ]; then
  cp assets/FontDock.icns "$APP/Contents/Resources/FontDock.icns"
fi

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key><string>FontDock</string>
  <key>CFBundleIconFile</key><string>FontDock</string>
  <key>CFBundleDevelopmentRegion</key><string>zh-Hans</string>
  <key>CFBundleLocalizations</key>
  <array>
    <string>zh-Hans</string>
    <string>en</string>
  </array>
  <key>CFBundleIdentifier</key><string>${BUNDLE_ID}</string>
  <key>CFBundleName</key><string>FontDock</string>
  <key>CFBundleDisplayName</key><string>FontDock</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>${VERSION}</string>
  <key>CFBundleVersion</key><string>${BUILD_NUMBER}</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSPrincipalClass</key><string>NSApplication</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
</dict>
</plist>
PLIST

codesign --force --deep --sign - "$APP" >/dev/null 2>&1 || true

echo "built $PWD/$APP"
