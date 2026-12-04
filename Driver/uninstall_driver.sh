#!/bin/bash
set -euo pipefail

TARGET="/Library/Audio/Plug-Ins/HAL/SonoraVirtualAudio.driver"

if [ ! -d "$TARGET" ]; then
    echo "Драйвер SONORA Virtual Audio не установлен."
    exit 0
fi

echo "Удаление $TARGET..."
sudo rm -rf "$TARGET"

echo "Перезапуск аудиослужбы macOS (coreaudiod)..."
sudo launchctl kickstart -kp system/com.apple.audio.coreaudiod || sudo killall coreaudiod

echo "Драйвер SONORA Virtual Audio успешно удалён."
