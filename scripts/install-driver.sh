#!/usr/bin/env bash
# Установка драйвера NVIDIA для Tesla P100 (Pascal) на Ubuntu 24.04.
# Ветка 580 — последняя с поддержкой Pascal; выше обновляться нельзя.
#   sudo ./scripts/install-driver.sh
# Если драйвер уже работает — скрипт ничего не меняет.
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo "Запустите через sudo"; exit 1; }

BRANCH=580-server

if nvidia-smi -L >/dev/null 2>&1; then
  echo "✓ Драйвер уже работает:"
  nvidia-smi --query-gpu=index,pci.bus_id,name,memory.total,driver_version --format=csv
  exit 0
fi

echo "== Найденные карты NVIDIA:"
lspci -nn | grep -i nvidia || { echo "✗ Карты NVIDIA не видны в lspci — проверьте установку и BIOS"; exit 1; }

apt-get update
apt-get install -y ubuntu-drivers-common

# nouveau мешает проприетарному драйверу
cat >/etc/modprobe.d/blacklist-nouveau.conf <<'EOF'
blacklist nouveau
options nouveau modeset=0
EOF

# серверная ветка с подписанными модулями ядра (работает и с Secure Boot)
ubuntu-drivers install --gpgpu "nvidia:${BRANCH}"
apt-get install -y "nvidia-utils-${BRANCH}"

# держать драйвер загруженным между задачами (быстрее старт, стабильнее)
systemctl enable nvidia-persistenced 2>/dev/null || true

# не обновлять ветку драйвера случайно
apt-mark hold "nvidia-driver-${BRANCH}" "nvidia-utils-${BRANCH}" 2>/dev/null || true

update-initramfs -u
echo
echo "✓ Драйвер установлен. Перезагрузите сервер: sudo reboot"
echo "  После перезагрузки проверьте: nvidia-smi"
