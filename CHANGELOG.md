# Изменения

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
