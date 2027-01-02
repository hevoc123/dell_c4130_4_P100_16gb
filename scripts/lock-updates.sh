#!/usr/bin/env bash
# Запретить автоматическим обновлениям (unattended-upgrades) трогать драйвер NVIDIA и ядро.
# Иначе обновление может подменить библиотеки драйвера без перезагрузки
# ("Driver/library version mismatch") или поставить новое ядро без собранного модуля NVIDIA —
# и после перезагрузки GPU пропадут. Обновлять их — вручную, см. docs/05-problemy.md.
#   sudo ./scripts/lock-updates.sh          — заморозить
#   sudo ./scripts/lock-updates.sh --unlock — разморозить (на время ручного обновления)
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo "Запустите через sudo"; exit 1; }

CONF=/etc/apt/apt.conf.d/51serverroom-no-auto-nvidia-kernel
mapfile -t pkgs < <(dpkg-query -W -f='${Package} ${db:Status-Status}\n' \
  'nvidia-*' 'libnvidia-*' 'xserver-xorg-video-nvidia-*' \
  'linux-generic' 'linux-image-generic' 'linux-headers-generic' 2>/dev/null \
  | awk '$2=="installed"{print $1}')

if [[ ${1:-} == --unlock ]]; then
  apt-mark unhold "${pkgs[@]}" >/dev/null
  echo "✓ Разморожено ${#pkgs[@]} пакетов. После обновления:"
  echo "  dkms status | grep nvidia   — модуль должен быть installed для КАЖДОГО ядра из ls /lib/modules"
  echo "  sudo reboot, nvidia-smi, затем снова: sudo ./scripts/lock-updates.sh"
  exit 0
fi

apt-mark hold "${pkgs[@]}" >/dev/null
cat >"$CONF" <<'CONF'
// ServerRoom: драйвер NVIDIA и ядро обновляются только вручную (scripts/lock-updates.sh)
Unattended-Upgrade::Package-Blacklist {
    "nvidia-";
    "libnvidia-";
    "xserver-xorg-video-nvidia-";
    "linux-generic";
    "linux-image-";
    "linux-headers-";
    "linux-modules-";
};
CONF
echo "✓ Заморожено пакетов: ${#pkgs[@]}; исключения автообновлений: $CONF"
echo "  Остальные обновления безопасности ставятся автоматически, как раньше."
