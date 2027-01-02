#!/usr/bin/env bash
# Собрать итоговый config/.generated/models.ini для llama-router:
#   config/models.ini          — основная коллекция (в git)
#   config/models.local.d/*.ini — модели, добавленные на этом сервере (add-model.sh), не в git
# Секция из models.local.d с тем же именем, что в models.ini, ЗАМЕНЯЕТ её целиком
# (так можно на сервере переопределить настройки модели, не трогая файл из git).
# Секция с единственной настройкой "disabled = true" убирает модель из коллекции на этом сервере.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p config/.generated
python3 - <<'PY'
import glob, os, re, sys

SECTION = re.compile(r"^\[([^\]]+)\]\s*$")

def parse(path):
    """-> (преамбула до первой секции, [(имя, текст секции вместе с комментариями над ней)])"""
    lines = open(path, encoding="utf-8").read().splitlines()
    preamble, sections, pending, cur = [], [], [], None
    for ln in lines:
        m = SECTION.match(ln)
        if m:
            if cur is None:
                # комментарии сразу над первой секцией относятся к ней, остальное — преамбула
                preamble, pending = _split_tail_comments(preamble)
            cur = [m.group(1), pending + [ln]]
            sections.append(cur)
            pending = []
        elif cur is None:
            preamble.append(ln)
        elif ln.strip().startswith(";") or not ln.strip():
            pending.append(ln)          # комментарий/пустая строка: может относиться к следующей секции
        else:
            cur[1].extend(pending + [ln]); pending = []
    if cur is not None:
        cur[1].extend(pending)
    return preamble, [(n, "\n".join(t).rstrip() + "\n") for n, t in sections]

def _split_tail_comments(lines):
    i = len(lines)
    while i > 0 and lines[i - 1].strip().startswith(";"):
        i -= 1
    return lines[:i], lines[i:]

base_pre, base = parse("config/models.ini")
order = [n for n, _ in base]
text = dict(base)
if len(order) != len(set(order)):
    dups = sorted({n for n in order if order.count(n) > 1})
    sys.exit(f"✗ В config/models.ini повторяются имена: {', '.join(dups)}")

for f in sorted(glob.glob("config/models.local.d/*.ini")):
    _, secs = parse(f)
    for name, body in secs:
        if name == "*":
            print(f"  ! {f}: секция [*] в локальных файлах игнорируется")
            continue
        if re.search(r"^\s*disabled\s*=\s*(true|1|yes)\s*$", body, re.M | re.I):
            if name in text:
                order.remove(name); del text[name]
                print(f"  − {name}: отключена в {f}")
            continue
        if name in text:
            print(f"  ↻ {name}: настройки из {f} заменяют config/models.ini")
        else:
            order.append(name)
        text[name] = f"; ---- {f} ----\n" + body

out = ["; СГЕНЕРИРОВАНО scripts/gen-models.sh — не редактировать.",
       "; Правьте config/models.ini (git) или config/models.local.d/*.ini (этот сервер).", ""]
out += base_pre
for name in order:
    out += ["", text[name].rstrip()]
path = "config/.generated/models.ini"
open(path, "w", encoding="utf-8").write("\n".join(out) + "\n")
os.chmod(path, 0o644)
print(f"{path}: {sum(1 for n in order if n != '*')} моделей")
PY
