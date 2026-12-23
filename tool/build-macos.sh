#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ "$(uname)" != Darwin ]]; then
  echo '请在装有 Flutter 和 Xcode 的 Mac 上构建。' >&2
  exit 1
fi
flutter pub get
flutter build macos --release
app="build/macos/Build/Products/Release/AirAPK.app"
test -d "$app"
mkdir -p dist
ditto -c -k --keepParent "$app" dist/AirAPK-macOS.zip
echo "已生成 $app 和 dist/AirAPK-macOS.zip"
open -R "$app"
