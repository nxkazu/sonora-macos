#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
DRIVER_SRC="${1:-$SCRIPT_DIR/SonoraVirtualAudio.driver}"
HAL_DIR="/Library/Audio/Plug-Ins/HAL"
TARGET="$HAL_DIR/SonoraVirtualAudio.driver"

if [ ! -d "$DRIVER_SRC" ]; then
    echo "Ошибка: драйвер не найден по пути $DRIVER_SRC"
    echo "Сначала выполните ./build.sh для сборки драйвера."
    exit 1
fi

echo "Установка SONORA Virtual Audio в $HAL_DIR..."
sudo rm -rf "$TARGET"
sudo cp -R "$DRIVER_SRC" "$TARGET"
sudo chown -R root:wheel "$TARGET"
sudo chmod -R 755 "$TARGET"

echo "Перезапуск аудиослужбы macOS (coreaudiod)..."
sudo launchctl kickstart -kp system/com.apple.audio.coreaudiod || sudo killall coreaudiod

echo "Готово! Устройство «SONORA Virtual Audio» теперь доступно в Системных настройках -> Звук."
