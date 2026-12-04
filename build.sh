#!/bin/bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
BUILD_DIR="$ROOT_DIR/build"
APP_BUNDLE="$BUILD_DIR/SONORA.app"
DRIVER_BUNDLE="$BUILD_DIR/SonoraVirtualAudio.driver"

echo "=== [1/5] Сборка Core Audio HAL драйвера SonoraVirtualAudio.driver ==="
rm -rf "$DRIVER_BUNDLE"
mkdir -p "$DRIVER_BUNDLE/Contents/MacOS"
clang -bundle -O2 -Wall -Wextra \
    -framework CoreFoundation \
    -framework CoreAudio \
    "$ROOT_DIR/Driver/SonoraVirtualAudio.c" \
    -o "$DRIVER_BUNDLE/Contents/MacOS/SonoraVirtualAudio"
cp "$ROOT_DIR/Driver/Info.plist" "$DRIVER_BUNDLE/Contents/Info.plist"
codesign --force --sign - "$DRIVER_BUNDLE"

echo "=== [2/5] Сборка SONORA (Swift + CSonoraDSP, Release) ==="
cd "$ROOT_DIR"
swift build -c release
BIN_PATH="$(swift build -c release --show-bin-path)/SONORA"

echo "=== [3/5] Генерация нативной иконки AppIcon.icns ==="
mkdir -p "$BUILD_DIR"
swift "$ROOT_DIR/Scripts/generate_icon.swift" "$BUILD_DIR/AppIcon.icns"

echo "=== [4/5] Упаковка SONORA.app ==="
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS"
mkdir -p "$APP_BUNDLE/Contents/Resources/Driver"

cp "$BIN_PATH" "$APP_BUNDLE/Contents/MacOS/SONORA"
cp "$ROOT_DIR/Sources/SonoraApp/Info.plist" "$APP_BUNDLE/Contents/Info.plist"
cp "$BUILD_DIR/AppIcon.icns" "$APP_BUNDLE/Contents/Resources/AppIcon.icns"
cp -R "$DRIVER_BUNDLE" "$APP_BUNDLE/Contents/Resources/Driver/SonoraVirtualAudio.driver"
cp "$ROOT_DIR/Driver/install_driver.sh" "$APP_BUNDLE/Contents/Resources/Driver/install_driver.sh"
cp "$ROOT_DIR/Driver/uninstall_driver.sh" "$APP_BUNDLE/Contents/Resources/Driver/uninstall_driver.sh"
chmod +x "$APP_BUNDLE/Contents/Resources/Driver/install_driver.sh" "$APP_BUNDLE/Contents/Resources/Driver/uninstall_driver.sh"

printf "APPL????" > "$APP_BUNDLE/Contents/PkgInfo"

echo "=== [5/5] Подпись SONORA.app (ad-hoc) ==="
codesign --force --deep --sign - "$APP_BUNDLE"

echo ""
echo "Сборка завершена успешно!"
echo "Приложение: $APP_BUNDLE"
echo "HAL-драйвер: $DRIVER_BUNDLE"
echo "Запуск: open \"$APP_BUNDLE\""
