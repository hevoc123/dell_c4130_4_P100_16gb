# 5. Решение проблем

Начните с диагностики — её вывод можно целиком отправить в поддержку:

```bash
./scripts/doctor.sh
```

## Docker не запускается: `no sockets found via socket activation`

Бывает после замены пакета `docker.io` на `docker-ce`.

```bash
sudo systemctl unmask docker.socket docker.service
sudo systemctl daemon-reload
sudo systemctl reset-failed docker.service docker.socket
sudo systemctl enable --now containerd docker.socket
sudo systemctl restart docker
```

## GPU пропали: `Driver/library version mismatch`, `nvidia-persistenced/socket: no such file`

Автоматическое обновление поменяло пакеты драйвера (в памяти — старый модуль) и, возможно, ядро.
Контейнер llama-router не стартует, `nvidia-smi` пишет `Driver/library version mismatch`.

**Не перезагружайтесь сразу** — сначала проверьте, что модуль NVIDIA собран для нового ядра:

```bash
ls /lib/modules/              # установленные ядра
dkms status | grep nvidia     # для КАЖДОГО ядра должно быть installed
sudo dkms autoinstall -k <новое ядро>   # если для нового ядра строки нет
```

Затем `sudo reboot`, `nvidia-smi`, `docker compose up -d`.
Чтобы не повторилось: `sudo ./scripts/lock-updates.sh` (делает и `install-driver.sh`) — драйвер
и ядро перестают обновляться автоматически.

### Ручное обновление драйвера и ядра

```bash
sudo ./scripts/lock-updates.sh --unlock
sudo apt update && sudo apt upgrade
dkms status | grep nvidia     # installed для каждого ядра из ls /lib/modules
sudo reboot
nvidia-smi
sudo ./scripts/lock-updates.sh
```
Ветка драйвера — только 580 (последняя с поддержкой Pascal).

## `permission denied` при работе с Docker

`sudo usermod -aG docker $USER`, затем выйти и зайти снова.

## Модель не загружается: `cudaMalloc failed: out of memory`

Видеопамяти не хватает под веса + контекст + рабочие буферы. По порядку:
уменьшить `ctx-size` → `flash-attn = on` → `ubatch-size = 256` → `n-gpu-layers` на 1–2 меньше.
Подробно — [Модели](04-modeli.md#крупные-модели-занимающие-почти-всю-память).
Строка `failed to fit params ... n_gpu_layers already set by user` — не ошибка, а пояснение.

## В чате: `request (N tokens) exceeds the available context size`

Запрос длиннее окна модели (`ctx-size / parallel`). Причины:
- длинный чат — Open WebUI каждый раз отправляет всю историю: начните **новый чат**;
- большой документ — используйте модель с бо́льшим контекстом или увеличьте `ctx-size`.

## Ответ обрывается после первых строк

То же самое: контекст закончился. В логе роутера — `truncated = 1`:

```bash
docker compose logs --since 5m llama-router | grep -E "prompt eval|stop processing"
```

## Долгое ожидание первого слова

- **Длинная история чата или документ** — обработка ~200–700 токенов/с: 8 000 токенов — от 10 с до минуты.
- **Переключение модели** — загрузка 30 с – 2 мин.
- **Фоновые задачи Open WebUI** (заголовки, теги, веб-поиск) — проверьте, что выключены.

## У пользователя или в API пустой список моделей (`{"data":[]}`)

Моделям не открыт доступ: **Рабочее пространство → Модели → модель → Доступ → «Публичный»**
(или доступ для группы пользователя). Администратор видит модели всегда, поэтому проблема
заметна только у обычных пользователей.

## Веб-интерфейс не открывается

```bash
docker compose up -d webui && docker compose ps
```

Данные хранятся в `/srv/open-webui` и при пересоздании контейнера не теряются.

## `deploy.sh` останавливается на `git pull`

Файлы проекта изменены вручную:

```bash
git status --short
git diff                       # что изменено
git checkout -- <файл>         # отменить (или git stash — отложить)
./scripts/deploy.sh
```

Свои настройки моделей держите в `config/models.local.d/`.

## Hugging Face: ошибка 429

Ограничение частоты запросов. `hf auth login` с бесплатным токеном, загрузки — по одной.

## Ввод в `add-model.sh` по-русски

Поддерживается (UTF-8, CP1251, KOI8-R; «н/т» в русской раскладке = y/n).
