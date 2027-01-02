# Изменения

## Не выпущено

- Замеры: Qwen4 на свежей llama.cpp ~736 / ~40 t/s; `split-mode = tensor` проверен — на этом
  сервере медленнее `layer` (выводы в `docs/04-modeli.md`)
- Скрипты (`bench`, `models`, `deploy`, `add-model`) обращаются к роутеру по адресу из `LLAMA_BIND`
  (раньше — только localhost; при открытии в локальной сети писали «Роутер не отвечает»)
- `scripts/lock-updates.sh`: драйвер NVIDIA и ядро исключены из автообновлений (unattended-upgrades
  обновил драйвер и ядро без сборки модуля — GPU пропали); вызывается из `install-driver.sh`;
  раздел в `docs/05-problemy.md` о восстановлении и ручном обновлении
- README: единая таблица всех проверенных моделей (стандартные и дополнительные);
  в каталог возвращена Qwen3.8-27B UD-Q4_K_M как вариант к Q8
- NemoChonk-Nano-95B-A7B (Mistral) добавлена в стандартную коллекцию как вторая умная модель;
  `download-models.sh nemo`; модуль изображений на CPU
- `disabled = true` в `config/models.local.d/<имя>.ini` отключает стандартную модель на сервере
- Рассуждения выключаются параметром `reasoning = off` в `[*]` вместо устаревшего
  `chat-template-kwargs {"enable_thinking": false}` (у Qwen4 старый способ переставал работать в API)
- `n-predict = 32768` в `[*]`: ограничение длины ответа для клиентов без `max_tokens`
  (8192 обрывало длинные рассуждения и запись файлов через инструменты)
- Qwen4-35B-A3B: контекст 524288 (по 256k на запрос) вместо 131072
- `models.extra.example.ini`: Qwen3.8-27B в Q8_0 (вместо Q4_K_M), добавлена NemoChonk-Nano-95B-A7B
  (Mistral 5 Nano Preview): flash-attn, один слот на 262144, ~248 / ~35 t/s; таблица замеров в `docs/04-modeli.md`
- Шлюз `api-gateway` для внешнего доступа к API (zrok, n8n) с ограничением частоты запросов

## v1.0 — 2026-12-15

Первая версия для поставки клиентам.

- Стек: llama.cpp (router mode, сборка под sm_60, CUDA 12.8) + Open WebUI + Open Terminal
- Стандартная коллекция: Qwen4-35B-A3B (быстрая, UD-Q8_K_XL, изображения)
  и Qwen3.5-122B-A10B (умная, UD-IQ4_XS)
- Скрипты: `install-driver.sh`, `setup-docker-nvidia.sh`, `init.sh`, `download-models.sh`,
  `deploy.sh` (с загрузкой модели по умолчанию), `add-model.sh`, `doctor.sh`
- Личные API-ключи сотрудников через Open WebUI
- Кнопка «Размышления», навык создания офисных документов
- Документация на русском

Проверено на: Dell PowerEdge C4130, 2× E5-2680 v4, 256 ГБ, 4× Tesla P100 16 ГБ,
Ubuntu 24.04, ядро 6.8, драйвер 580.196.07.
