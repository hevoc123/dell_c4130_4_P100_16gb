#!/usr/bin/env bash
# Диагностика: драйвер, Docker, контейнеры, модели, память, порты.
# Вывод можно целиком отправить в поддержку.
#   ./scripts/doctor.sh
cd "$(dirname "$0")/.." || exit 1
hr() { printf '\n== %s\n' "$*"; }

hr "Система"
. /etc/os-release && echo "$PRETTY_NAME, ядро $(uname -r)"
echo "Проект: $(git rev-parse --short HEAD 2>/dev/null) ($(git log -1 --format=%cd --date=short 2>/dev/null))"
git status --short 2>/dev/null | sed 's/^/  изменено локально: /'

hr "GPU"
nvidia-smi --query-gpu=index,pci.bus_id,name,memory.used,memory.total,temperature.gpu,driver_version --format=csv 2>&1

hr "Docker"
docker version --format 'Docker {{.Server.Version}}' 2>&1
docker info 2>/dev/null | grep -E 'Runtimes|Storage Driver'
docker compose ps --format 'table {{.Name}}\t{{.Status}}' 2>&1

hr "Образ llama.cpp"
img=$(grep -E '^LLAMA_IMAGE=' .env 2>/dev/null | cut -d= -f2-); img=${img:-local/llama.cpp:server-cuda12.8-sm60}
docker run --rm --entrypoint /app/llama-server "$img" --version 2>&1 | tail -2

hr "Модели"
./scripts/models.sh 2>&1 || true
grep -E '^(model|mmproj) = /models/hot/' config/.generated/models.ini 2>/dev/null | sed 's/^[a-z]* = //' | while read -r p; do
  f="/srv/models/hot/${p#/models/hot/}"; [[ -f $f ]] && echo "✓ $p" || echo "✗ нет файла $p"
done

hr "Диск"
df -h / /srv/models/hot 2>/dev/null | uniq

hr "Порты"
ss -ltnp 2>/dev/null | grep -E ':(3000|8080)\s' || echo "порты 3000/8080 не слушаются"

hr "Последние ошибки"
docker compose logs --since 30m llama-router 2>&1 | grep -iE " E |error|failed|out of memory" | tail -8
docker compose logs --since 30m webui 2>&1 | grep -iE "error|exception" | tail -5
