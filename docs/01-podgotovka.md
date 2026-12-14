# 1. Подготовка сервера

## Оборудование

- Dell PowerEdge C4130 (PCIe-вариант), 2× Xeon E5-2680 v4, 256 ГБ RAM
- 4× Tesla P100 PCIe **16 ГБ** (вариант 12 ГБ тоже работает, но крупная модель не поместится —
  см. [Модели](04-modeli.md))
- Диски: системный том от 400 ГБ (модели ~125 ГБ + образы ~10 ГБ + запас)
- Питание: под нагрузкой ~1,2–1,5 кВт; две линии 220 В на два блока питания

## BIOS / iDRAC

Проверьте (обычно уже так на C4130 с GPU):

- **Memory Mapped I/O above 4GB** — Enabled
- **Boot mode** — UEFI
- Профиль питания/охлаждения — производительный; карты P100 пассивные, их охлаждают вентиляторы сервера
- Все 4 GPU видны в iDRAC → Hardware

## Ubuntu Server 24.04 LTS

Обычная установка. Рекомендации:

- RAID 1 (mdadm) из двух SSD под систему — по желанию, на работу стека не влияет
- Включить OpenSSH Server
- Не устанавливать драйвер NVIDIA из установщика — это сделает скрипт

После установки:

```bash
sudo apt update && sudo apt full-upgrade -y && sudo reboot
sudo apt install -y git tmux
lspci | grep -i nvidia          # должно быть 4 строки Tesla P100
```

## Драйвер NVIDIA

Tesla P100 (Pascal) поддерживается драйверами **до ветки 580 включительно** — новее ставить нельзя.
CUDA 13 Pascal не поддерживает, поэтому в контейнерах используется CUDA 12.8.

```bash
git clone https://github.com/hevoc123/dell_c4130_4_P100_16gb.git
cd dell_c4130_4_P100_16gb
sudo ./scripts/install-driver.sh
sudo reboot
```

Скрипт ставит `nvidia-driver-580-server` (подписанные модули, совместимо с Secure Boot),
блокирует драйвер nouveau, включает `nvidia-persistenced` и запрещает случайное обновление ветки.

Проверка после перезагрузки:

```bash
nvidia-smi
nvidia-smi topo -m      # 03:00–04:00 и 82:00–83:00 — PHB, между парами — SYS (QPI): это нормально
```

Дальше — [Установка](02-ustanovka.md).
