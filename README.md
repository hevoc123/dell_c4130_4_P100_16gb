# ServerRoom AI — Dell C4130, 4× Tesla P100

Локальные LLM для команды: **llama.cpp** (router mode) + **Open WebUI** + **Open Terminal**
на Dell PowerEdge C4130 с 4× Tesla P100 (Pascal, sm_60).

## Стенд

| | |
|---|---|
| Сервер | Dell PowerEdge C4130, 2× Xeon E5-2680 v4, 256 ГБ RAM |
| GPU | 4× Tesla P100 16 ГБ (03:00, 04:00, 82:00, 83:00) — 64 ГБ (GPU2 12 ГБ заменена на 16 ГБ 2026-12-12) |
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
config/models.ini         основная коллекция моделей (в git)
config/models.local.d/    модели, добавленные на сервере через add-model.sh (не в git)
skills/<имя>/SKILL.md     навыки для Open WebUI
openwebui/functions/      функции Open WebUI (кнопка «Размышления»)
scripts/deploy.sh         git pull + применить изменения
scripts/add-model.sh      интерактивно скачать и добавить модель с Hugging Face
scripts/remove-model.sh   убрать модель из коллекции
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

### Добавить модель (интерактивно)
```bash
./scripts/add-model.sh unsloth/gemma-4-26b-a4b-it-GGUF
```
Скрипт покажет кванты с размерами и отметкой «влезет / нет», скачает выбранный в
`/srv/models/hot/<имя>/`, подберёт контекст, добавит модель в коллекцию, перезапустит роутер
и по желанию замерит скорость. Обновите страницу Open WebUI — модель появится в списке.

Убрать: `./scripts/remove-model.sh <имя> [--delete-files]`.

Модели, добавленные так, живут в `config/models.local.d/` только на сервере (не в git).
Постоянные модели коллекции — в `config/models.ini` (правятся через репозиторий).
Итоговый файл для роутера собирает `scripts/gen-models.sh` в `config/.generated/models.ini`.

### Кнопка «Размышления» (thinking) в чате
`openwebui/functions/think_toggle.py` — фильтр Open WebUI. Установка: Функции → «+» → вставить код →
сохранить → включить → сделать глобальным (или привязать к моделям).
В чате: меню **«+»** в поле ввода → переключатель «Размышления». Включён — модель рассуждает
перед ответом (блок «Думает…»), выключен — отвечает сразу. Выбор хранится для каждого чата
и сбрасывается при смене модели. Включить по умолчанию для модели:
Рабочее пространство → Модели → модель → «Фильтры по умолчанию».
Для этого у моделей в INI рассуждения по умолчанию выключены:
`chat-template-kwargs = {"enable_thinking": false}`.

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
| qwen3.5-122b-a10b (UD-IQ4_XS, `n-gpu-layers = 48`, ctx 32768) | ~210 t/s | ~19 t/s |
| qwen2.5-32b (Q5_K_M, 2 GPU) | ~153 t/s | ~8–10 t/s |

## Заметки
- Модели, занимающие почти всю видеопамять (веса > ~55 GiB): в их INI задать число слоёв на GPU
  меньше полного (`n-gpu-layers = 48` для Qwen3.5-122B: все 48 слоёв на GPU, на CPU только выходной слой).
  Подбирать: начать с «всего минус 2–3» и `ubatch-size = 256`, прибавлять по слою, пока грузится;
  затем вернуть `ubatch-size = 512` (+35% к обработке запроса), если влезает. Для Qwen3.5-122B
  предел — ctx 32768: на 65536 уже не хватает памяти.
  `n-gpu-layers = auto` наша сборка не приняла; ручной `tensor-split` не помогает —
  слои по ~1,2 ГБ не раскладываются точно.
- Flash attention на Pascal выключен — без него быстрее.
- Аргументы командной строки роутера наследуются всеми моделями и перекрывают `models.ini`:
  параметры моделей задавать только в INI.
- Open WebUI берёт `ENABLE_*` из окружения только при первом запуске — дальше настройки в UI
  (Настройки → Система).
- Порт 8080 по умолчанию только на localhost; для n8n из сети — `LLAMA_BIND=0.0.0.0` в `.env`.
