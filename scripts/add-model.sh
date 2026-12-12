#!/usr/bin/env bash
# Интерактивно добавить модель с Hugging Face: ./scripts/add-model.sh [репозиторий]
exec python3 "$(dirname "$0")/add-model.py" "$@"
