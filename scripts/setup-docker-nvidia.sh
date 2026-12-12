#!/usr/bin/env bash
# Docker Engine (CE) + compose v2 + NVIDIA Container Toolkit для Ubuntu 24.04 (noble).
# НЕ трогает: mdadm, fstab, загрузчик, драйвер NVIDIA (пакеты драйвера не ставятся и не обновляются).
# Запуск: sudo bash setup-docker-nvidia.sh
set -euo pipefail

[[ $EUID -eq 0 ]] || { echo "Запустите через sudo"; exit 1; }

# 0. Контроль: драйвер уже работает
nvidia-smi --query-gpu=index,pci.bus_id,name,memory.total,driver_version --format=csv

# 1. Убрать возможные конфликтующие пакеты (если ставились из Ubuntu)
for p in docker.io docker-doc docker-compose docker-compose-v2 podman-docker containerd runc; do
  apt-get remove -y "$p" 2>/dev/null || true
done

apt-get update
apt-get install -y --no-install-recommends ca-certificates curl gnupg

# 2. Репозиторий Docker CE
install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
chmod a+r /etc/apt/keyrings/docker.asc
tee /etc/apt/sources.list.d/docker.sources >/dev/null <<EOF
Types: deb
URIs: https://download.docker.com/linux/ubuntu
Suites: $(. /etc/os-release && echo "${UBUNTU_CODENAME:-$VERSION_CODENAME}")
Components: stable
Signed-By: /etc/apt/keyrings/docker.asc
EOF

# 3. Репозиторий NVIDIA Container Toolkit
curl -fsSL https://nvidia.github.io/libnvidia-container/gpgkey \
  | gpg --dearmor --yes -o /usr/share/keyrings/nvidia-container-toolkit-keyring.gpg
curl -fsSL https://nvidia.github.io/libnvidia-container/stable/deb/nvidia-container-toolkit.list \
  | sed 's#deb https://#deb [signed-by=/usr/share/keyrings/nvidia-container-toolkit-keyring.gpg] https://#g' \
  | tee /etc/apt/sources.list.d/nvidia-container-toolkit.list >/dev/null

apt-get update

# 4. Пакеты. Версию toolkit можно закрепить: NCT_VER=1.20.2-1 sudo -E bash setup-docker-nvidia.sh
apt-get install -y --no-install-recommends \
  docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

if [[ -n "${NCT_VER:-}" ]]; then
  apt-get install -y --no-install-recommends \
    nvidia-container-toolkit="$NCT_VER" nvidia-container-toolkit-base="$NCT_VER" \
    libnvidia-container-tools="$NCT_VER" libnvidia-container1="$NCT_VER"
else
  apt-get install -y --no-install-recommends nvidia-container-toolkit
fi

# 5. daemon.json: ротация логов. Пишем ДО nvidia-ctk: он сам добавит секцию "runtimes".
mkdir -p /etc/docker
if [[ ! -s /etc/docker/daemon.json ]]; then
  cat >/etc/docker/daemon.json <<'EOF'
{
  "log-driver": "json-file",
  "log-opts": { "max-size": "20m", "max-file": "3" }
}
EOF
fi
nvidia-ctk runtime configure --runtime=docker

# После замены docker.io на docker-ce сокет-юнит может остаться выключенным
# ("no sockets found via socket activation") — явно включаем.
systemctl unmask docker.socket docker.service || true
systemctl daemon-reload
systemctl reset-failed docker.service docker.socket || true
systemctl enable --now containerd docker.socket
systemctl restart docker

# Пользователь из sudo — в группу docker (перелогиниться после)
[[ -n "${SUDO_USER:-}" ]] && usermod -aG docker "$SUDO_USER" || true

# 6. Модели
install -d -m 0755 /srv/models/hot /srv/models/cold

# 7. Проверка проброса GPU (base-образ ~0.1 ГБ; CUDA 12.8 — последняя ветка 12.x с sm_60 в llama.cpp upstream)
echo "=== nvidia-smi в контейнере ==="
docker run --rm --gpus all nvidia/cuda:12.8.1-base-ubuntu24.04 \
  nvidia-smi --query-gpu=index,pci.bus_id,name,memory.total,compute_cap --format=csv
echo "=== топология (ожидается PHB внутри пар, SYS между ними) ==="
docker run --rm --gpus all nvidia/cuda:12.8.1-base-ubuntu24.04 nvidia-smi topo -m
echo "=== только GPU0,1 ==="
docker run --rm --gpus '"device=0,1"' nvidia/cuda:12.8.1-base-ubuntu24.04 nvidia-smi -L

docker image rm nvidia/cuda:12.8.1-base-ubuntu24.04 >/dev/null || true
docker version --format 'Docker {{.Server.Version}}'
docker compose version
nvidia-ctk --version | head -1
df -h /
