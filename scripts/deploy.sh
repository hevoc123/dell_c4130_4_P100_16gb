#!/usr/bin/env bash
# Обновить проект из git и применить изменения на сервере.
#   ./scripts/deploy.sh            — git pull + применить
#   ./scripts/deploy.sh --no-pull  — только применить локальные файлы
set -euo pipefail
cd "$(dirname "$0")/.."

[[ -f .env ]] || { echo "Нет .env: cp env.example .env и заполните ключи"; exit 1; }

hash_of() { sha256sum "$@" 2>/dev/null | sha256sum | cut -c1-16; }
before_ini=$(hash_of config/.generated/models.ini)
before_rev=$(git rev-parse --short HEAD)

if [[ "${1:-}" != "--no-pull" ]]; then
  git pull --ff-only
fi
after_rev=$(git rev-parse --short HEAD)
[[ "$before_rev" != "$after_rev" ]] && git --no-pager log --oneline "$before_rev..$after_rev"

echo "== сборка коллекции моделей"
./scripts/gen-models.sh

echo "== проверка конфигурации"
docker compose config -q

echo "== запуск/обновление сервисов"
# --remove-orphans убирает контейнеры сервисов, которых больше нет в compose (старые llama-32b/70b)
docker compose up -d --remove-orphans

# models.ini монтируется файлом — compose не видит его изменений, перезапускаем роутер сами
if [[ "$before_ini" != "$(hash_of config/.generated/models.ini)" ]]; then
  echo "== models.ini изменился — перезапуск llama-router"
  docker compose restart llama-router
fi

# архивы навыков для импорта в Open WebUI
./scripts/pack-skills.sh >/dev/null

# модель по умолчанию — сразу в память, чтобы первый запрос не ждал загрузки
default=$(grep -E '^DEFAULT_MODEL=' .env | cut -d= -f2- || true)
if [[ -n "$default" ]]; then
  source scripts/llama-url.sh
  for _ in $(seq 60); do curl -sf $LLAMA_URL/health >/dev/null && break; sleep 2; done
  echo "== загрузка модели по умолчанию: $default"
  ./scripts/models.sh load "$default" >/dev/null || echo "! не удалось загрузить $default"
fi

echo "== состояние"
docker compose ps --format 'table {{.Name}}\t{{.Status}}'
