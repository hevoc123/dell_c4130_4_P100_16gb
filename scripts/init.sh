#!/usr/bin/env bash
# Первичная настройка после клонирования: .env с ключами и папки данных.
#   ./scripts/init.sh
# Повторный запуск безопасен: существующий .env и ключи не перезаписываются.
set -euo pipefail
cd "$(dirname "$0")/.."

ok()   { echo "✓ $*"; }
warn() { echo "! $*"; }

# ---- .env ----
if [[ -f .env ]]; then
  ok ".env уже есть — оставляю как есть"
else
  cp env.example .env
  ok ".env создан из env.example"
fi

gen() { openssl rand -hex "$1"; }
fill() {  # заполнить пустой ключ
  local key=$1 len=$2
  if grep -qE "^${key}=$" .env; then
    sed -i "s/^${key}=$/${key}=$(gen "$len")/" .env
    ok "сгенерирован ${key}"
  fi
}
fill LLAMA_API_KEY 24
fill WEBUI_SECRET_KEY 32
fill TERMINAL_API_KEY 24
chmod 600 .env

# ---- папки данных ----
for d in /srv/models/hot /srv/models/cold /srv/open-webui /srv/open-terminal; do
  if [[ ! -d $d ]]; then
    sudo install -d -m 0755 "$d"
    ok "создана $d"
  fi
done
sudo chown "$USER": /srv/models/hot /srv/models/cold

# ---- проверки окружения ----
command -v nvidia-smi >/dev/null && nvidia-smi -L >/dev/null 2>&1 \
  && ok "драйвер NVIDIA: $(nvidia-smi --query-gpu=driver_version --format=csv,noheader | head -1), GPU: $(nvidia-smi -L | wc -l)" \
  || warn "драйвер NVIDIA не найден — сначала sudo ./scripts/install-driver.sh"
command -v docker >/dev/null && docker info >/dev/null 2>&1 \
  && ok "Docker работает" \
  || warn "Docker не установлен или недоступен — sudo ./scripts/setup-docker-nvidia.sh (и перелогиниться)"
docker info 2>/dev/null | grep -q nvidia && ok "NVIDIA runtime подключён к Docker" \
  || warn "NVIDIA runtime в Docker не найден — sudo ./scripts/setup-docker-nvidia.sh"

echo
echo "Ключи лежат в .env (права 600). Ключ для подключения Open Terminal в Open WebUI:"
grep '^TERMINAL_API_KEY=' .env
