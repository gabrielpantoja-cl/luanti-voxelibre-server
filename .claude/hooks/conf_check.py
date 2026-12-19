"""PostToolUse (Edit|Write) sobre *.conf y world.mt: comentarios inline y `default_privs`.

Luanti solo trata como comentario una línea que EMPIEZA con `#`. En `clave = 15  # nota` el
valor es toda la cadena y el mod cae en silencio a su valor por defecto. `mod.conf` se revisa
igual porque usa el mismo parser.
"""

from __future__ import annotations

import json
import re
import sys
from pathlib import Path

INLINE = re.compile(r"^\s*[^#\s][^=]*=.*\s#")
DEFAULT_PRIVS = re.compile(r"^\s*default_privs\s*=")


def main() -> int:
    try:
        entrada = json.load(sys.stdin)
    except Exception:
        return 0
    ruta = Path((entrada.get("tool_input") or {}).get("file_path") or "")
    nombre = ruta.name.lower()
    if not (nombre.endswith(".conf") or nombre == "world.mt" or nombre.endswith(".world.mt")):
        return 0
    partes = {p.lower() for p in ruta.parts}
    # Solo configuración de Luanti (los .conf de nginx u otros no aplican).
    if not partes & {"server", "config", "mods", "worlds"}:
        return 0
    try:
        lineas = ruta.read_text(encoding="utf-8", errors="replace").splitlines()
    except OSError:
        return 0
    avisos = []
    for n, linea in enumerate(lineas, 1):
        if INLINE.match(linea):
            avisos.append(f"línea {n}: comentario inline (pasarlo a su propia línea): {linea.strip()[:80]}")
        if DEFAULT_PRIVS.match(linea):
            avisos.append(f"línea {n}: VoxeLibre ignora default_privs; usar PRIVS de wetlands_newplayer")
    if not avisos:
        return 0
    print(f"{ruta.name}:\n" + "\n".join(avisos[:10]), file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main())
