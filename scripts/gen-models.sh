#!/usr/bin/env bash
# Собрать итоговый config/.generated/models.ini = config/models.ini (из git)
#                                                + config/models.local.d/*.ini (добавленные на сервере)
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p config/.generated
out=config/.generated/models.ini
tmp=$(mktemp)
{
  echo "; СГЕНЕРИРОВАНО scripts/gen-models.sh — не редактировать."
  echo "; Правьте config/models.ini или добавляйте модели через scripts/add-model.sh"
  cat config/models.ini
  for f in config/models.local.d/*.ini; do
    [[ -f "$f" ]] || continue
    printf '\n; ---- %s ----\n' "$f"
    cat "$f"
  done
} > "$tmp"

# повторяющиеся имена моделей ломают роутер — проверяем заранее
dups=$(grep -oE '^\[[^]]+\]' "$tmp" | sort | uniq -d || true)
if [[ -n "$dups" ]]; then
  echo "✗ Повторяются имена моделей: $dups"; rm -f "$tmp"; exit 1
fi
mv "$tmp" "$out"
chmod 644 "$out"
echo "$out: $(grep -cE '^\[[^*]' "$out") моделей"
