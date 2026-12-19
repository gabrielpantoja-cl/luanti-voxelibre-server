"""PostToolUse (Edit|Write): valida la sintaxis de los .lua con `luac -p`.

Si falla, sale con código 2 y el error vuelve al modelo. Ojo: el luac local puede ser 5.5 y
Luanti corre LuaJIT/5.1; esto solo detecta errores de sintaxis, no de API.
"""

from __future__ import annotations

import json
import shutil
import subprocess
import sys


def main() -> int:
    try:
        entrada = json.load(sys.stdin)
    except Exception:
        return 0
    ruta = (entrada.get("tool_input") or {}).get("file_path") or ""
    if not ruta.lower().endswith(".lua"):
        return 0
    luac = shutil.which("luac") or shutil.which("luac5.1") or shutil.which("luajit")
    if not luac:
        return 0
    args = [luac, "-bl", ruta] if "luajit" in luac else [luac, "-p", ruta]
    try:
        r = subprocess.run(args, capture_output=True, text=True, errors="replace", timeout=15)
    except (OSError, subprocess.SubprocessError):
        return 0
    if r.returncode == 0:
        return 0
    print(f"Error de sintaxis Lua en {ruta}:\n{r.stderr.strip()[:800]}", file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main())
