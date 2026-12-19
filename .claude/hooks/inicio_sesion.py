"""SessionStart: fecha y hora de Chile, estado de Git y avisos de configuración, en pocas líneas.

Lo que imprime en stdout entra al contexto de Claude. Nunca falla la sesión: ante cualquier
error, calla.
"""

from __future__ import annotations

import datetime as dt
import json
import os
import subprocess
import sys
from pathlib import Path

DIAS = ["lunes", "martes", "miércoles", "jueves", "viernes", "sábado", "domingo"]
MESES = ["ene", "feb", "mar", "abr", "may", "jun", "jul", "ago", "sep", "oct", "nov", "dic"]


def git(raiz: Path, *args: str, timeout: float = 5) -> str | None:
    try:
        r = subprocess.run(
            ["git", "-C", str(raiz), *args],
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=timeout,
            env={**os.environ, "GIT_TERMINAL_PROMPT": "0"},
        )
    except (OSError, subprocess.SubprocessError):
        return None
    return r.stdout if r.returncode == 0 else None


def ahora_chile() -> str:
    try:
        from zoneinfo import ZoneInfo

        t = dt.datetime.now(ZoneInfo("America/Santiago"))
        sufijo = "hora de Chile"
    except Exception:
        t = dt.datetime.now()
        sufijo = "hora local del equipo"
    return f"{DIAS[t.weekday()]} {t.day:02d}-{MESES[t.month - 1]}-{t.year}, {t:%H:%M} ({sufijo})"


def estado_git(raiz: Path) -> str | None:
    rama = git(raiz, "rev-parse", "--abbrev-ref", "HEAD")
    if rama is None:
        return None
    partes = [f"rama {rama.strip()}"]
    status = git(raiz, "status", "--porcelain")
    if status is not None:
        n = len([l for l in status.splitlines() if l.strip()])
        partes.append(f"{n} cambio(s) sin commit" if n else "sin cambios pendientes")
    fetch_ok = git(raiz, "fetch", "--quiet", "--no-tags", "origin", timeout=5) is not None
    cuenta = git(raiz, "rev-list", "--left-right", "--count", "HEAD...@{u}")
    if cuenta:
        adelante, atras = (int(x) for x in cuenta.split())
        if adelante:
            partes.append(f"{adelante} commit(s) sin push")
        if atras:
            partes.append(f"{atras} commit(s) nuevos en origin: hacer pull antes de editar")
        if not adelante and not atras:
            partes.append("al día con origin")
    if not fetch_ok:
        partes.append("(sin fetch: comparación con la última copia local de origin)")
    return "Git: " + ", ".join(partes) + "."


def aviso_junctions(raiz: Path) -> str | None:
    es_junction = getattr(os.path, "isjunction", lambda _: False)
    rotas = [
        d for d in ("agents", "skills", "rules", "hooks")
        if (raiz / ".claude" / d).is_symlink() or es_junction(raiz / ".claude" / d)
    ]
    if rotas:
        return (
            "Aviso: .claude/" + ", .claude/".join(rotas) + " son junctions o enlaces; desde "
            "dic-2026 son carpetas reales. Quitar solo el enlace (cmd /c rmdir) y git restore .claude."
        )
    return None


def agentes_opencode(raiz: Path) -> str | None:
    origen = raiz / ".claude" / "agents"
    destino = raiz / ".opencode" / "agents"
    script = raiz / "scripts" / "opencode_agents.py"
    if not origen.is_dir() or not script.is_file():
        return None
    fuentes = {p.name: p.stat().st_mtime for p in origen.glob("*.md")}
    copias = {p.name: p.stat().st_mtime for p in destino.glob("*.md")} if destino.is_dir() else {}
    desfasado = set(fuentes) != set(copias) or any(
        fuentes[n] > copias.get(n, 0) for n in fuentes
    )
    if not desfasado:
        return None
    try:
        r = subprocess.run(
            [sys.executable, str(script), "--raiz", str(raiz)],
            capture_output=True,
            text=True,
            timeout=30,
        )
    except (OSError, subprocess.SubprocessError):
        return None
    if r.returncode == 0:
        return "Agentes de opencode regenerados desde .claude/agents."
    return "Aviso: no se pudieron regenerar los agentes de opencode: " + (r.stderr or "").strip()[:200]


def main() -> int:
    try:
        entrada = json.load(sys.stdin)
    except Exception:
        entrada = {}
    raiz = Path(os.environ.get("CLAUDE_PROJECT_DIR") or entrada.get("cwd") or ".")
    lineas = [f"Hoy es {ahora_chile()}."]
    for fn in (estado_git, aviso_junctions, agentes_opencode):
        try:
            linea = fn(raiz)
        except Exception:
            linea = None
        if linea:
            lineas.append(linea)
    print("\n".join(lineas))
    return 0


if __name__ == "__main__":
    sys.exit(main())
