#!/bin/bash
# 改版本号：写 VERSION 文件，并打印下一步命令（打 tag 才会触发发布）。
# 用法：./scripts/bump-version.sh 0.1.4
set -euo pipefail
cd "$(dirname "$0")/.."

if [ $# -ne 1 ]; then
  echo "用法: $0 <版本号>   例如: $0 0.1.4" >&2
  exit 1
fi

VERSION="${1#v}"
if ! [[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "版本号格式应为 x.y.z：$VERSION" >&2
  exit 1
fi

printf '%s\n' "$VERSION" > VERSION
echo "VERSION -> $VERSION"
echo
echo "下一步："
echo "  git add VERSION && git commit -m \"chore: 版本号 $VERSION\""
echo "  git tag v$VERSION && git push --follow-tags"
