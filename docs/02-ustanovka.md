# 2. Установка

Предполагается: Ubuntu 24.04, драйвер NVIDIA работает (`nvidia-smi` показывает 4 карты) —
см. [Подготовка сервера](01-podgotovka.md). Все команды — из папки проекта.

## Шаг 1. Docker и NVIDIA Container Toolkit

```bash
sudo ./scripts/setup-docker-nvidia.sh
```

Ставит Docker Engine (официальный репозиторий Docker), Docker Compose, NVIDIA Container Toolkit,
настраивает ротацию логов и в конце проверяет, что все 4 GPU видны внутри контейнера.

**Выйдите из SSH и зайдите снова** — чтобы работать с Docker без `sudo`.

## Шаг 2. Настройки и ключи

```bash
./scripts/init.sh
```

Создаёт `.env` и генерирует все ключи, создаёт папки в `/srv`, проверяет драйвер и Docker.
`.env` содержит секреты — не публикуйте его и не коммитьте.

## Шаг 3. Сборка llama.cpp под Tesla P100

```bash
docker compose --profile build build
docker builder prune -af          # освободить ~10 ГБ после сборки
docker run --rm --gpus all local/llama.cpp:server-cuda12.8-sm60 --list-devices   # 4 × Tesla P100
```

Сборка из исходников под архитектуру sm_60 занимает 10–20 минут.

## Шаг 4. Модели

Hugging Face CLI и вход (бесплатный токен с правом Read — без него при больших загрузках
бывает ошибка 429):

```bash
sudo apt install -y pipx && pipx install huggingface_hub && pipx ensurepath
exec bash -l
hf auth login
```

Загрузка (~125 ГБ; запускайте в `tmux`, чтобы не прервалась при обрыве SSH):

```bash
tmux new -s dl
./scripts/download-models.sh            # все три модели (~190 ГБ); или: fast / smart / nemo
```

`Ctrl+B`, затем `D` — отключиться, загрузка продолжится; `tmux attach -t dl` — вернуться.
Прерванная загрузка продолжается при повторном запуске скрипта.

## Шаг 5. Запуск

```bash
./scripts/deploy.sh
```

Собирает коллекцию моделей, запускает сервисы и загружает модель по умолчанию.
Проверка:

```bash
./scripts/models.sh                       # qwen4-35b-a3b — loaded
./scripts/bench.sh qwen4-35b-a3b          # ~690 / ~32 ток/с
./scripts/bench.sh qwen3.5-122b-a10b      # ~210 / ~18 ток/с (первый запуск — загрузка модели)
```

## Шаг 6. Открыть чат

`http://<IP-сервера>:3000` → зарегистрируйтесь. **Первый пользователь становится администратором.**

Дальше — [Первые шаги](03-pervye-shagi.md).

## Обновление

```bash
./scripts/deploy.sh
```

Подтягивает изменения из репозитория и применяет их. Данные (пользователи, чаты, модели)
хранятся в `/srv` и при обновлении не затрагиваются.

Не правьте файлы проекта на сервере — следующее обновление на них остановится.
Свои настройки моделей — в `config/models.local.d/` (см. [Модели](04-modeli.md)).

## Резервная копия данных чата

```bash
sudo tar czf ~/open-webui-$(date +%F).tar.gz -C /srv open-webui
```
