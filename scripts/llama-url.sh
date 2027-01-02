# Адрес llama-router для скриптов: берётся из LLAMA_BIND в .env
# (127.0.0.1 по умолчанию; если роутер открыт в локальной сети — её адрес).
#   source scripts/llama-url.sh  →  $LLAMA_URL, например http://127.0.0.1:8080
_bind=$(grep -E '^LLAMA_BIND=' .env 2>/dev/null | cut -d= -f2- | tr -d '"' || true)
[[ -z $_bind || $_bind == 0.0.0.0 ]] && _bind=127.0.0.1
LLAMA_URL="http://${_bind}:8080"
unset _bind
