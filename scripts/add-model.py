#!/usr/bin/env python3
"""Интерактивное добавление модели с Hugging Face в коллекцию llama-router.

  ./scripts/add-model.sh                         — спросит репозиторий
  ./scripts/add-model.sh unsloth/gemma-4-26b-a4b-it-GGUF
  ./scripts/add-model.sh https://huggingface.co/unsloth/...

Что делает:
  1. показывает GGUF-кванты репозитория с размерами и отметкой «влезет / нет»;
  2. качает выбранный квант в /srv/models/hot/<имя>/ (с докачкой);
  3. пишет секцию в config/models.local.d/<имя>.ini (контекст подбирается под свободную память);
  4. пересобирает итоговый models.ini и перезапускает llama-router;
  5. по желанию — сразу загружает модель и меряет скорость.
"""
import json
import os
import re
import shutil
import subprocess
import sys
import urllib.error
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MODELS_HOST = Path(os.environ.get("MODELS_HOT", "/srv/models/hot"))


def llama_url():
    """Адрес llama-router из LLAMA_BIND в .env (как scripts/llama-url.sh)."""
    bind = ""
    env = ROOT / ".env"
    if env.exists():
        for ln in env.read_text(encoding="utf-8", errors="replace").splitlines():
            if ln.startswith("LLAMA_BIND="):
                bind = ln.split("=", 1)[1].strip().strip('"')
    if not bind or bind == "0.0.0.0":
        bind = "127.0.0.1"
    return f"http://{bind}:8080"
MODELS_CONT = "/models/hot"
LOCAL_DIR = ROOT / "config" / "models.local.d"

GiB = 1024 ** 3
SKIP_PATTERNS = ("mmproj", "mtp-", "-mtp", "imatrix", "draft")


# ---------- вывод ----------
def c(text, code):
    return f"\033[{code}m{text}\033[0m" if sys.stdout.isatty() else text


def read_line(prompt):
    """Чтение ответа без падений на «битой» кодировке терминала."""
    sys.stdout.write(prompt)
    sys.stdout.flush()
    raw = sys.stdin.buffer.readline()
    if not raw:
        return ""
    for enc in ("utf-8", "cp1251", "koi8-r"):
        try:
            return raw.decode(enc).strip()
        except UnicodeDecodeError:
            continue
    return raw.decode("utf-8", "replace").strip()


def ask(prompt, default=None):
    hint = f" [{default}]" if default not in (None, "") else ""
    ans = read_line(f"{prompt}{hint}: ")
    return ans or (default if default is not None else "")


YES = {"y", "yes", "д", "да", "н"}     # «н» — это y в русской раскладке
NO = {"n", "no", "н", "нет", "т"}      # «т» — это n в русской раскладке
NO.discard("н")


def yes(prompt, default=True):
    d = "Y/n" if default else "y/N"
    while True:
        ans = ask(f"{prompt} ({d})", "").lower()
        if not ans:
            return default
        if ans in YES:
            return True
        if ans in NO:
            return False
        print("  ответьте y (да) или n (нет), Enter — по умолчанию")


def die(msg):
    print(c(f"✗ {msg}", "31"))
    sys.exit(1)


# ---------- Hugging Face ----------
def hf_token():
    if os.environ.get("HF_TOKEN"):
        return os.environ["HF_TOKEN"]
    for p in (Path.home() / ".cache/huggingface/token", Path.home() / ".huggingface/token"):
        if p.exists():
            return p.read_text().strip()
    return None


def hf_files(repo):
    url = f"https://huggingface.co/api/models/{repo}/tree/main?recursive=true"
    req = urllib.request.Request(url)
    tok = hf_token()
    if tok:
        req.add_header("Authorization", f"Bearer {tok}")
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            data = json.load(r)
    except urllib.error.HTTPError as e:
        if e.code == 429:
            die("Hugging Face ограничил запросы (429). Подождите минуту или выполните `hf auth login`.")
        if e.code in (401, 403, 404):
            die(f"Репозиторий {repo} не найден или закрыт (HTTP {e.code}). Проверьте имя.")
        raise
    return [(f["path"], f.get("lfs", {}).get("size") or f.get("size", 0))
            for f in data if f.get("type") == "file"]


def parse_repo(s):
    s = s.strip().rstrip("/")
    s = re.sub(r"^https?://huggingface\.co/", "", s)
    s = re.sub(r"/(tree|blob|resolve)/.*$", "", s)
    if not re.fullmatch(r"[\w.\-]+/[\w.\-]+", s):
        die(f"Не похоже на репозиторий Hugging Face: {s}")
    return s


SHARD = re.compile(r"-(\d{5})-of-(\d{5})\.gguf$")


def group_quants(files):
    """Сгруппировать GGUF по квантам (split-файлы — в одну запись)."""
    groups = {}
    for path, size in files:
        name = path.rsplit("/", 1)[-1].lower()
        if not path.endswith(".gguf") or any(p in name for p in SKIP_PATTERNS):
            continue
        m = SHARD.search(path)
        key = SHARD.sub("", path) if m else path[:-5]
        g = groups.setdefault(key, {"files": [], "size": 0})
        g["files"].append(path)
        g["size"] += size
    out = []
    for key, g in groups.items():
        g["files"].sort()
        g["first"] = g["files"][0]
        g["label"] = key.rsplit("/", 1)[-1]
        # шаблон для hf download --include
        g["include"] = (key + "*") if len(g["files"]) > 1 else g["first"]
        out.append(g)
    return sorted(out, key=lambda g: g["size"])


def engram_sizes(files):
    """Размеры файлов таблицы n-грамм (engram/PLE) — такие шарды остаются в RAM, не в VRAM."""
    return {s for p, s in files if "engram" in p.lower() or "/ple" in p.lower()}


def mmproj_files(files):
    return [(p, s) for p, s in files if p.endswith(".gguf") and "mmproj" in p.lower()]


# ---------- железо ----------
def vram_gpus():
    """(сумма GiB, число GPU)"""
    try:
        out = subprocess.run(["nvidia-smi", "--query-gpu=memory.total", "--format=csv,noheader,nounits"],
                             capture_output=True, text=True, check=True).stdout.split()
        return sum(int(x) for x in out) / 1024, len(out)
    except Exception:
        return 64.0, 4


def disk_free_gib(path):
    p = path
    while not p.exists():
        p = p.parent
    return shutil.disk_usage(p).free / GiB


def suggest_ctx(free_gib):
    # грубо: современным MoE/гибридным моделям хватает 2–6 ГБ на 32k, плотным старым — больше
    for need, ctx in ((12, 65536), (6, 32768), (3, 16384)):
        if free_gib >= need:
            return ctx
    return 8192


# ---------- models.ini ----------
def existing_names():
    names = set()
    for f in [ROOT / "config" / "models.ini", *sorted(LOCAL_DIR.glob("*.ini"))]:
        if f.exists():
            names |= set(re.findall(r"^\[([^\]*][^\]]*)\]", f.read_text(), re.M))
    return names


def slug(s):
    s = s.lower()
    s = re.sub(r"[-_.]?gguf$", "", s)
    s = re.sub(r"[^a-z0-9.\-]+", "-", s).strip("-")
    return s


QUANT = re.compile(r"((?:UD-)?(?:I?Q\d[A-Z0-9_]*|BF16|F16|F32|MXFP4[A-Z0-9_]*))$", re.I)


def default_name(repo, label):
    base = slug(repo.split("/")[1])
    m = QUANT.search(label)
    return f"{base}-{slug(m.group(1))}" if m else base


def run(cmd, **kw):
    print(c("$ " + " ".join(cmd), "90"))
    return subprocess.run(cmd, cwd=ROOT, **kw)


def main():
    print(c("== Добавление модели в коллекцию", "1"))
    repo = parse_repo(sys.argv[1] if len(sys.argv) > 1 else
                      ask("Репозиторий Hugging Face (например unsloth/gemma-4-26b-a4b-it-GGUF)"))

    print(f"Читаю список файлов {repo} ...")
    files = hf_files(repo)
    quants = group_quants(files)
    eng = engram_sizes(files)
    for q in quants:
        # шард размером с таблицу n-грамм — это она; в видеопамять не идёт
        q["ram_only"] = sum(s for p, s in files if p in q["files"] and s in eng) if eng else 0
        q["vram"] = q["size"] - q["ram_only"]
    if not quants:
        die("В репозитории нет GGUF-файлов (нужен репозиторий с суффиксом -GGUF).")

    vram, ngpu = vram_gpus()
    # служебная память CUDA (~0.35 GiB на карту) + рабочие буферы llama.cpp (~1.5 GiB)
    usable = vram - 0.35 * ngpu - 1.5
    disk = disk_free_gib(MODELS_HOST)
    print(f"\nВидеопамять: {vram:.0f} GiB (под модель+контекст ~{usable:.0f}) · свободно на диске: {disk:.0f} GiB\n")

    for i, q in enumerate(quants, 1):
        gib = q["vram"] / GiB
        free = usable - gib
        if free >= 6:
            mark = c("✓ влезет", "32")
        elif free >= 2:
            mark = c("~ впритык, малый контекст", "33")
        else:
            mark = c("✗ не влезет", "31")
        parts = f" ({len(q['files'])} частей)" if len(q["files"]) > 1 else ""
        if q["ram_only"]:
            parts += f" + {q['ram_only'] / GiB:.1f} GiB таблица n-грамм в RAM"
        print(f"  {i:>2}. {q['label']:<55} {gib:6.1f} GiB  {mark}{parts}")

    fits = [i for i, q in enumerate(quants, 1) if usable - q["vram"] / GiB >= 6]
    default = str(fits[-1]) if fits else ""
    choice = ask("\nНомер кванта", default)
    if not choice.isdigit() or not 1 <= int(choice) <= len(quants):
        die("Неверный номер.")
    q = quants[int(choice) - 1]
    if q["size"] / GiB > disk - 5:
        die(f"Не хватит места на диске: нужно {q['size'] / GiB:.0f} GiB, свободно {disk:.0f} GiB.")
    gib = q["vram"] / GiB
    if usable - gib < 2 and not yes(c("Модель почти не оставит места под контекст. Всё равно добавить?", "33"), False):
        sys.exit(0)

    names = existing_names()
    name = slug(ask("Имя модели в списке Open WebUI", default_name(repo, q["label"])))
    while name in names:
        name = slug(ask(c(f"Имя «{name}» уже занято, другое", "33")))

    ctx = int(ask("Контекст (ctx-size, делится на 2 слота)", str(suggest_ctx(usable - gib))))
    no_think = yes("Выключить режим рассуждений по умолчанию (быстрее в чате)?", True)

    mmproj = None
    mm = mmproj_files(files)
    if mm:
        # F16/BF16 — тот же результат, что F32, но вдвое меньше видеопамяти
        # на Pascal нет аппаратного bf16, поэтому F16 впереди BF16
        rank = lambda p: next((i for i, t in enumerate((r"(?<!b)f16", r"bf16", r"q8", r"f32"))
                               if re.search(t, p.lower())), 9)
        best = sorted(mm, key=lambda x: (rank(x[0]), x[1]))[0]
        if yes(f"Есть файл для картинок (vision, {best[0]}, {best[1] / GiB:.1f} GiB). Скачать и включить?", False):
            mmproj = best[0]

    # ---- загрузка ----
    target = MODELS_HOST / name
    target.mkdir(parents=True, exist_ok=True)
    hf = shutil.which("hf") or str(Path.home() / ".local/bin/hf")
    if not Path(hf).exists():
        die("Не найден hf CLI: sudo apt install -y pipx && pipx install huggingface_hub")
    includes = ["--include", q["include"]] + (["--include", mmproj] if mmproj else [])
    print(c(f"\n== Загрузка {q['size'] / GiB:.1f} GiB в {target} (прерванная загрузка продолжится при повторном запуске)", "1"))
    r = run([hf, "download", repo, *includes, "--local-dir", str(target)])
    if r.returncode != 0:
        die("Загрузка не удалась. Запустите скрипт ещё раз — скачанное не потеряется.")

    # ---- секция INI ----
    LOCAL_DIR.mkdir(parents=True, exist_ok=True)
    lines = [f"; добавлено scripts/add-model.sh из {repo}",
             f"[{name}]",
             f"model = {MODELS_CONT}/{name}/{q['first']}",
             f"ctx-size = {ctx}"]
    # по умолчанию (секция [*]) рассуждения выключены; включаем, если попросили
    if not no_think:
        lines.append("reasoning = auto")
    if mmproj:
        lines.append(f"mmproj = {MODELS_CONT}/{name}/{mmproj}")
    ini = LOCAL_DIR / f"{name}.ini"
    ini.write_text("\n".join(lines) + "\n")
    print(c(f"\n✓ Записано {ini.relative_to(ROOT)}:", "32"))
    print(ini.read_text())

    # ---- применить ----
    run([str(ROOT / "scripts/gen-models.sh")], check=True)
    run(["docker", "compose", "up", "-d", "llama-router"], check=True)
    run(["docker", "compose", "restart", "llama-router"], check=True)
    print("Жду готовности роутера ...")
    for _ in range(60):
        if subprocess.run(["curl", "-sf", f"{llama_url()}/health"], capture_output=True).returncode == 0:
            break
        subprocess.run(["sleep", "2"])
    print(c(f"✓ Модель «{name}» в коллекции. Обновите страницу Open WebUI — она появится в списке.", "32"))

    if yes("Загрузить её сейчас и замерить скорость?", True):
        run([str(ROOT / "scripts/bench.sh"), name, "2"])
        print(c("Если модель не загрузилась: docker compose logs --tail 60 llama-router", "90"))


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        print("\nОтменено.")
