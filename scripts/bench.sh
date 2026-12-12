#!/usr/bin/env bash
# Замер скорости модели: длинный запрос (~1800 токенов), обработка + генерация.
#   ./scripts/bench.sh qwen3.6-35b-a3b [повторов=2]
# Первый прогон после переключения модели включает её загрузку — смотрите на второй.
set -euo pipefail
cd "$(dirname "$0")/.."
model=${1:?укажите модель из config/models.ini}
runs=${2:-2}
LLAMA_API_KEY=$(grep -E '^LLAMA_API_KEY=' .env | cut -d= -f2-)

for i in $(seq "$runs"); do
  python3 - "$model" <<'EOF' | curl -s --max-time 900 localhost:8080/v1/chat/completions \
      -H "Authorization: Bearer $LLAMA_API_KEY" -H 'Content-Type: application/json' -d @- \
    | python3 -c "
import sys, json
r = json.load(sys.stdin)
if 'timings' not in r: print('ошибка:', r); sys.exit(1)
t = r['timings']
print('prompt: %d tok за %.1f c = %.1f t/s | gen: %.1f t/s' % (t['prompt_n'], t['prompt_ms']/1000, t['prompt_per_second'], t['predicted_per_second']))"
import json, random, sys
txt = f"[{random.random()}] " + "Сервер обрабатывает запросы пользователей и хранит данные в базе. " * 120
print(json.dumps({"model": sys.argv[1], "messages": [{"role": "user", "content": txt + "\nКратко перескажи текст."}],
                  "max_tokens": 100, "cache_prompt": False}))
EOF
done
