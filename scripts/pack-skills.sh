#!/usr/bin/env bash
# Упаковать каждую папку skills/<имя>/ в dist/skills/<имя>.zip для импорта в Open WebUI
# (Рабочее пространство → Навыки → Импорт).
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p dist/skills
for d in skills/*/; do
  name=$(basename "$d")
  [[ -f "$d/SKILL.md" ]] || continue
  rm -f "dist/skills/$name.zip"
  (cd skills && python3 -c "
import sys, zipfile, os
name = sys.argv[1]
with zipfile.ZipFile(f'../dist/skills/{name}.zip', 'w', zipfile.ZIP_DEFLATED) as z:
    for root, _, files in os.walk(name):
        for f in files:
            z.write(os.path.join(root, f))
" "$name")
  echo "dist/skills/$name.zip"
done
