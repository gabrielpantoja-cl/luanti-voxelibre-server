"""Genera .opencode/agents/ a partir de .claude/agents/ para que opencode vea los agentes.

Claude Code es el motor principal y .claude/agents/ es la fuente. opencode descarta en silencio
los agentes cuyo frontmatter trae `tools` (formato de Claude Code) o `color` con nombre, así que
no puede leerlos por una junction. Este script escribe una copia con solo `description` y
`mode: subagent`; opencode aplica a esos agentes los permisos globales de opencode.json.

La carpeta de salida está en .gitignore. Correr el script tras un clon o tras cambiar un agente:

    python scripts/opencode_agents.py

Solo reescribe o borra archivos que llevan la marca de generado; no toca otros.
"""

from __future__ import annotations

import argparse
import json
import os
import re
import sys
from pathlib import Path

MARCA = "<!-- Generado desde .claude/agents/{nombre} por scripts/opencode_agents.py. No editar aquí. -->"
PREFIJO_MARCA = "<!-- Generado desde .claude/agents/"
FRONTMATTER = re.compile(r"---\r?\n(.*?)\r?\n---\r?\n", re.S)


def leer_descripcion(frontmatter: str) -> str | None:
    try:
        import yaml  # type: ignore

        datos = yaml.safe_load(frontmatter) or {}
        valor = datos.get("description")
        return str(valor).strip() if valor else None
    except ImportError:
        for linea in frontmatter.splitlines():
            if linea.startswith("description:"):
                valor = linea.split(":", 1)[1].strip()
                if len(valor) >= 2 and valor[0] == valor[-1] and valor[0] in "\"'":
                    valor = valor[1:-1]
                return valor or None
    return None


def es_enlace(ruta: Path) -> bool:
    if ruta.is_symlink():
        return True
    es_junction = getattr(os.path, "isjunction", None)
    return bool(es_junction and es_junction(ruta))


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--raiz", default=".", help="raíz del repositorio (por defecto, la actual)")
    args = parser.parse_args()

    raiz = Path(args.raiz).resolve()
    origen = raiz / ".claude" / "agents"
    destino = raiz / ".opencode" / "agents"

    if not origen.is_dir():
        print(f"No existe {origen}", file=sys.stderr)
        return 1
    if destino.exists() and es_enlace(destino):
        print(
            f"{destino} es una junction o un enlace. Quitarla primero (borra solo el enlace, no el "
            "destino): cmd /c rmdir .opencode\\agents",
            file=sys.stderr,
        )
        return 1
    destino.mkdir(parents=True, exist_ok=True)

    generados: set[str] = set()
    for archivo in sorted(origen.glob("*.md")):
        texto = archivo.read_text(encoding="utf-8")
        coincidencia = FRONTMATTER.match(texto)
        if not coincidencia:
            print(f"sin frontmatter, se omite: {archivo.name}")
            continue
        descripcion = leer_descripcion(coincidencia.group(1))
        if not descripcion:
            print(f"sin description, se omite: {archivo.name}")
            continue
        cuerpo = texto[coincidencia.end():]
        salida = (
            "---\n"
            f"description: {json.dumps(descripcion, ensure_ascii=False)}\n"
            "mode: subagent\n"
            "---\n"
            f"{MARCA.format(nombre=archivo.name)}\n"
            f"{cuerpo}"
        )
        objetivo = destino / archivo.name
        previo = objetivo.read_text(encoding="utf-8") if objetivo.exists() else None
        if previo is not None and PREFIJO_MARCA not in previo:
            print(f"existe y no es generado, se respeta: {objetivo.name}")
            continue
        if previo != salida:
            objetivo.write_text(salida, encoding="utf-8", newline="\n")
        generados.add(archivo.name)

    borrados = []
    for viejo in destino.glob("*.md"):
        if viejo.name in generados:
            continue
        if PREFIJO_MARCA in viejo.read_text(encoding="utf-8"):
            viejo.unlink()
            borrados.append(viejo.name)

    print(f"{len(generados)} agentes en {destino}")
    if borrados:
        print("borrados (ya no están en .claude/agents): " + ", ".join(sorted(borrados)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
