#!/usr/bin/env bash
# Убрать модель, добавленную через add-model.sh: ./scripts/remove-model.sh <имя> [--delete-files]
# Модели из основного config/models.ini убираются правкой этого файла в репозитории.
set -euo pipefail
cd "$(dirname "$0")/.."
name=${1:?укажите имя модели (см. ./scripts/models.sh)}
ini="config/models.local.d/$name.ini"
[[ -f "$ini" ]] || { echo "Нет $ini — модель не из add-model.sh (смотрите config/models.ini)"; exit 1; }

rm -f "$ini"
echo "✓ убрана из коллекции: $name"
if [[ "${2:-}" == "--delete-files" ]]; then
  dir="${MODELS_HOT:-/srv/models/hot}/$name"
  if [[ -d "$dir" ]]; then
    du -sh "$dir"
    read -rp "Удалить файлы модели в $dir безвозвратно? (y/N): " a
    [[ "$a" =~ ^[yYдД] ]] && rm -rf "$dir" && echo "✓ файлы удалены"
  fi
fi
./scripts/gen-models.sh
docker compose restart llama-router
