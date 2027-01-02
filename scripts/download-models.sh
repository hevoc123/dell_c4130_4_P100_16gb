#!/usr/bin/env bash
# Скачать стандартную коллекцию моделей (config/models.ini) в /srv/models/hot.
#   ./scripts/download-models.sh            — все три модели (~190 ГБ)
#   ./scripts/download-models.sh fast       — быструю (Qwen4-35B-A3B, ~63 ГБ)
#   ./scripts/download-models.sh smart      — умную Qwen3.5-122B-A10B (~60 ГБ)
#   ./scripts/download-models.sh nemo       — умную NemoChonk-Nano-95B-A7B (~62 ГБ)
#   можно несколько: ./scripts/download-models.sh fast nemo
# Прерванная загрузка продолжается при повторном запуске.
# Большие загрузки лучше запускать в tmux: tmux new -s dl
set -euo pipefail
cd "$(dirname "$0")/.."
HOT=${MODELS_HOT:-/srv/models/hot}

HF=$(command -v hf || echo "$HOME/.local/bin/hf")
if [[ ! -x $HF ]]; then
  echo "Нужен Hugging Face CLI:"
  echo "  sudo apt install -y pipx && pipx install huggingface_hub && pipx ensurepath   # затем перелогиниться"
  exit 1
fi
"$HF" auth whoami >/dev/null 2>&1 || echo "! Совет: выполните 'hf auth login' (бесплатный токен Read) — иначе возможна ошибка 429"

declare -A size=([fast]=65 [smart]=62 [nemo]=64)
args=("$@"); (( ${#args[@]} )) || args=(all)
want=(); need_gb=0
for a in "${args[@]}"; do
  case $a in
    all) want+=(fast smart nemo) ;;
    fast|smart|nemo) want+=("$a") ;;
    *) echo "usage: $0 [all | fast smart nemo ...]"; exit 1 ;;
  esac
done
for m in "${want[@]}"; do need_gb=$(( need_gb + size[$m] )); done

free_gb=$(df -BG --output=avail "$HOT" | tail -1 | tr -dc 0-9)
echo "Свободно в $HOT: ${free_gb} ГБ, нужно до ~${need_gb} ГБ"
(( free_gb >= need_gb )) || echo "! Места может не хватить (уже скачанные файлы не считаются повторно)"

for m in "${want[@]}"; do
  case $m in
    fast)
      echo "== Qwen4-35B-A3B UD-Q8_K_XL + модуль изображений"
      "$HF" download unsloth/Qwen4-35B-A3B-GGUF \
        --include "UD-Q8_K_XL/*" --include "mmproj-F16.gguf" \
        --local-dir "$HOT/qwen4-35b-a3b" ;;
    smart)
      echo "== Qwen3.5-122B-A10B UD-IQ4_XS"
      "$HF" download unsloth/Qwen3.5-122B-A10B-GGUF \
        --include "UD-IQ4_XS/*" \
        --local-dir "$HOT/qwen3.5-122b-a10b-ud-iq4-xs" ;;
    nemo)
      echo "== NemoChonk-Nano-95B-A7B UD-Q8_K_XL + модуль изображений"
      "$HF" download unsloth/NemoChonk-Nano-95B-A7B-Preview-GGUF \
        --include "UD-Q8_K_XL/*" --include "mmproj-F16.gguf" \
        --local-dir "$HOT/nemochonk-95b-a7b" ;;
  esac
done

echo
echo "== Проверка путей из config/models.ini"
missing=0
while read -r p; do
  host_path="${p/#\/models\/hot/$HOT}"
  if [[ -f $host_path ]]; then echo "✓ $host_path"; else echo "✗ нет $host_path"; missing=1; fi
done < <(grep -E '^(model|mmproj) = /models/hot/' config/models.ini | sed 's/^[a-z]* = //')
(( missing == 0 )) && echo "Готово. Дальше: ./scripts/deploy.sh" || echo "Часть файлов не найдена — запустите скрипт ещё раз"
