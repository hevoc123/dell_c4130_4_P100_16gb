# ServerRoom AI — Dell C4130, 4× Tesla P100

Локальные LLM для команды: **llama.cpp** (router mode) + **Open WebUI** + **Open Terminal**
на Dell PowerEdge C4130 с 4× Tesla P100 (Pascal, sm_60).

## Стенд

| | |
|---|---|
| Сервер | Dell PowerEdge C4130, 2× Xeon E5-2680 v4, 256 ГБ RAM |
| GPU | 03:00 P100 16 ГБ · 04:00 P100 16 ГБ · 82:00 P100 12 ГБ · 83:00 P100 16 ГБ |
| ОС / драйвер | Ubuntu 24.04, nvidia-driver-580-server (последняя ветка с Pascal) |
| CUDA в контейнерах | 12.8 (CUDA 13 не поддерживает sm_60) |
| Модели | `/srv/models/hot` (рабочие), `/srv/models/cold` (архив) |
| Данные | `/srv/open-webui` (чат), `/srv/open-terminal` (файлы пользователей) |

## Состав

| Сервис | Порт | Назначение |
|---|---|---|
| `llama-router` | 127.0.0.1:8080 | OpenAI-совместимый API, модели из `config/models.ini`, одна в видеопамяти |
| `webui` | 0.0.0.0:3000 | веб-чат для команды |
| `open-terminal` | только внутри | Python-песочница для создания docx/pptx/xlsx/pdf |
| `llama-build` | — | сборка образа llama.cpp под sm_60 (профиль `build`) |

## Структура

```
docker-compose.yml        все сервисы
env.example               шаблон .env (сам .env с ключами в git не хранится)
config/models.ini         коллекция моделей: что видно в выборе моделей Open WebUI
skills/<имя>/SKILL.md     навыки для Open WebUI
scripts/deploy.sh         git pull + применить изменения
scripts/models.sh         список моделей, загрузка/выгрузка
scripts/bench.sh          замер скорости модели
scripts/pack-skills.sh    упаковать навыки в dist/skills/*.zip
scripts/setup-docker-nvidia.sh   первичная установка Docker + NVIDIA toolkit
```

## Ежедневная работа

```bash
cd ~/dell_c4130_4_p100_16gb
./scripts/deploy.sh              # подтянуть изменения из репозитория и применить
./scripts/models.sh              # какие модели есть и какая загружена
./scripts/bench.sh qwen3.6-35b-a3b
docker compose logs -f llama-router
```

### Добавить модель
1. Скачать GGUF в `/srv/models/hot/<папка>/` (для Qwen3.8 — UD-кванты Unsloth).
2. Добавить секцию в `config/models.ini`, закоммитить, запушить.
3. На сервере: `./scripts/deploy.sh` — роутер перезапустится сам.

### Навыки (skills)
Исходники — в `skills/`. `deploy.sh` пакует их в `dist/skills/*.zip`;
импорт: Open WebUI → Рабочее пространство → Навыки → Импорт.

### Обновить llama.cpp
```bash
# в .env: LLAMA_REF=bNNNN (или master)
docker compose --profile build build && docker builder prune -af
docker compose up -d llama-router
```

## Замеры (2026-12-12)

| Модель | Обработка запроса | Генерация |
|---|---|---|
| qwen3.6-35b-a3b (Q4_K_M) | ~850 t/s | ~53 t/s |
| qwen2.5-32b (Q5_K_M, 2 GPU) | ~153 t/s | ~8–10 t/s |

## Заметки
- Flash attention на Pascal выключен — без него быстрее.
- Аргументы командной строки роутера наследуются всеми моделями и перекрывают `models.ini`:
  параметры моделей задавать только в INI.
- Open WebUI берёт `ENABLE_*` из окружения только при первом запуске — дальше настройки в UI
  (Настройки → Система).
- Порт 8080 по умолчанию только на localhost; для n8n из сети — `LLAMA_BIND=0.0.0.0` в `.env`.
