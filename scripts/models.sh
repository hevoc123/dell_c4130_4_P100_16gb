#!/usr/bin/env bash
# Список моделей роутера и их статус; загрузка/выгрузка вручную.
#   ./scripts/models.sh                 — список
#   ./scripts/models.sh load  <модель>
#   ./scripts/models.sh unload <модель>
set -euo pipefail
cd "$(dirname "$0")/.."
KEY=$(grep -E '^LLAMA_API_KEY=' .env | cut -d= -f2-)
api() { curl -s -H "Authorization: Bearer $KEY" -H 'Content-Type: application/json' "$@"; }

case "${1:-list}" in
  list)
    api localhost:8080/models | python3 -c "
import sys, json
d = json.load(sys.stdin)
for m in d.get('data', d if isinstance(d, list) else []):
    st = m.get('status', {})
    print(f\"{m.get('id'):<28} {st.get('value', st) if isinstance(st, dict) else st}\")" ;;
  load|unload)
    api -X POST "localhost:8080/models/$1" -d "{\"model\": \"${2:?укажите модель}\"}"; echo ;;
  *) echo "usage: $0 [list|load <model>|unload <model>]"; exit 1 ;;
esac
