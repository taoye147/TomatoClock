#!/bin/zsh
# 不需要 Xcode：使用 macOS 命令行工具自带的 swiftc 编译，打包 .app 并做本机签名。
# 用法：
#   ./build.sh            → 生成 build/番茄钟.app
#   ./build.sh install    → 生成后安装到 /Applications/番茄钟.app 并启动（旧版备份到 build/backup/）
#   ./build.sh release    → 生成 dist/TomatoClock-v<版本>-macOS-<架构>.zip 与 SHA256
set -euo pipefail
cd "${0:A:h}"

ARCH="${TOMATO_ARCH:-$(uname -m)}"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' TomatoClock/Info.plist 2>/dev/null || echo '2.0.0')"
APP="build/番茄钟.app"
SDK="$(xcrun --show-sdk-path)"

rm -rf "$APP" build/AppIcon.iconset
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" build/AppIcon.iconset

swiftc -O -swift-version 5 -parse-as-library \
  -target "${ARCH}-apple-macos13.0" -sdk "$SDK" \
  -module-name TomatoClock \
  TomatoClock/Sources/*.swift \
  -o "$APP/Contents/MacOS/TomatoClock"

cp TomatoClock/Info.plist "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"
cp TomatoClock/Resources/Assets.xcassets/AppIcon.appiconset/icon_*.png build/AppIcon.iconset/
iconutil -c icns build/AppIcon.iconset -o "$APP/Contents/Resources/AppIcon.icns"
codesign --force --sign - --timestamp=none "$APP"
echo "已生成 $APP (${ARCH}, v${VERSION})"

case "${1:-}" in
  install)
    BACKUP_DIR="build/backup"
    mkdir -p "$BACKUP_DIR"
    # 先发送 TERM 让正在运行的实例安全落盘再退出，最多等 10 秒
    pkill -TERM -x TomatoClock 2>/dev/null || true
    for i in {1..20}; do pgrep -x TomatoClock >/dev/null || break; sleep 0.5; done
    pkill -KILL -x TomatoClock 2>/dev/null || true
    if [[ -d "/Applications/番茄钟.app" ]]; then
      STAMP="$(date +%Y%m%d-%H%M%S)"
      mv "/Applications/番茄钟.app" "$BACKUP_DIR/番茄钟-$STAMP.app"
    fi
    ditto "$APP" "/Applications/番茄钟.app"
    open "/Applications/番茄钟.app"
    echo "已安装到 /Applications/番茄钟.app 并启动"
    ;;
  release)
    mkdir -p dist
    ZIP="dist/TomatoClock-v${VERSION}-macOS-${ARCH}.zip"
    rm -f "$ZIP" "${ZIP}.sha256"
    ditto -c -k --sequesterRsrc --keepParent "$APP" "$ZIP"
    shasum -a 256 "$ZIP" > "${ZIP}.sha256"
    echo "已打包发布文件：$ZIP"
    cat "${ZIP}.sha256"
    ;;
  "")
    ;;
  *)
    echo "未知参数：$1（支持：不带参数 / install / release）" >&2
    exit 1
    ;;
esac
