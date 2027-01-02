#!/usr/bin/env bash
# Замер скорости модели: длинный запрос (~1800 токенов), обработка + генерация.
#   ./scripts/bench.sh qwen3.6-35b-a3b [повторов=2] [размер=120]
#   размер: 120 ≈ 1,8k токенов запроса; 4000 ≈ 60k; 8000 ≈ 120k (проверка длинного контекста)
# Первый прогон после переключения модели включает её загрузку — смотрите на второй.
set -euo pipefail
cd "$(dirname "$0")/.."
model=${1:?укажите модель из config/models.ini}
runs=${2:-2}
size=${3:-120}
LLAMA_API_KEY=$(grep -E '^LLAMA_API_KEY=' .env | cut -d= -f2-)
source scripts/llama-url.sh

# ждём, пока роутер поднимется (например, сразу после restart)
for _ in $(seq 60); do curl -sf $LLAMA_URL/health >/dev/null && break; sleep 2; done
curl -sf $LLAMA_URL/health >/dev/null || { echo "Роутер не отвечает ($LLAMA_URL): docker compose logs --tail 40 llama-router"; exit 1; }
echo "Модель $model: первый запрос включает её загрузку (до нескольких минут)..."

for i in $(seq "$runs"); do
  python3 - "$model" "$size" <<'EOF' | curl -s --max-time 900 $LLAMA_URL/v1/chat/completions \
      -H "Authorization: Bearer $LLAMA_API_KEY" -H 'Content-Type: application/json' -d @- \
    | python3 -c "
import sys, json
raw = sys.stdin.read()
try:
    r = json.loads(raw)
except ValueError:
    print('ошибка: пустой или не-JSON ответ сервера:', raw[:300] or '(пусто)')
    print('смотрите: docker compose logs --tail 60 llama-router'); sys.exit(1)
if 'timings' not in r:
    print('ошибка:', r.get('error', r)); print('смотрите: docker compose logs --tail 60 llama-router'); sys.exit(1)
t = r['timings']
print('prompt: %d tok за %.1f c = %.1f t/s | gen: %.1f t/s' % (t['prompt_n'], t['prompt_ms']/1000, t['prompt_per_second'], t['predicted_per_second']))"
import json, random, sys
txt = f"[{random.random()}] " + "Сервер обрабатывает запросы пользователей и хранит данные в базе. " * int(sys.argv[2])
print(json.dumps({"model": sys.argv[1], "messages": [{"role": "user", "content": txt + "\nКратко перескажи текст."}],
                  "max_tokens": 100, "cache_prompt": False}))
EOF
done
