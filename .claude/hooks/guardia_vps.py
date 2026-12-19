"""PreToolUse (Bash|PowerShell): frena en comandos `ssh` lo que ya rompió el VPS.

Deniega: chown sobre server/worlds o server/config hacia un dueño que no sea 1000 (o chown -R
del repo completo), `git reset --hard`, `git clean -f` y `rm -rf`. Pide confirmación para
`sqlite3` sobre un mundo sin `docker compose stop` en el mismo comando.
"""

from __future__ import annotations

import json
import re
import sys

CHOWN = re.compile(r"\bchown\b(?P<args>[^;&|\n]*(?:\\\n[^;&|\n]*)*)")
RAIZ_REPO = re.compile(r"(?:^|\s)(?:\S*/)?luanti-voxelibre-server/?(?=\s|[\"']|$)|(?:^|\s)\.(?=\s|[\"']|$)")


def decision(tipo: str, razon: str) -> None:
    print(json.dumps({"hookSpecificOutput": {
        "hookEventName": "PreToolUse",
        "permissionDecision": tipo,
        "permissionDecisionReason": f"guardia_vps: {razon}",
    }}, ensure_ascii=False))


HEREDOC = re.compile(
    r"^(?P<cabeza>[^\n]*?<<-?\s*(?P<c>['\"]?)(?P<fin>\w+)(?P=c)[^\n]*)\n.*?^\s*(?P=fin)\s*$",
    re.S | re.M,
)


def sin_texto(comando: str) -> str:
    """Quita el cuerpo de los heredocs que no alimentan a ssh: es texto, no comandos."""
    return HEREDOC.sub(
        lambda m: m.group(0) if re.search(r"\bssh\b", m.group("cabeza")) else m.group("cabeza"),
        comando,
    )


def revisar(comando: str) -> tuple[str, str] | None:
    comando = sin_texto(comando)
    ifnot re.search(r"(?:^|[;&|\n(]\s*)ssh\s", comando):
        return None
    plano = comando.replace("\\\n", " ")
    for m in CHOWN.finditer(plano):
        args = m.group("args")
        a_contenedor = re.search(r"(?:^|\s)1000(?::1000)?(?=\s)", args)
        if a_contenedor:
            continue
        if re.search(r"server/(?:worlds|config)\b", args):
            return ("deny", "chown sobre server/worlds o server/config a un dueño distinto de 1000:1000 "
                            "rompe el servidor (\"Couldn't save env meta\"). Ver VPS_GIT_PULL.md.")
        if re.search(r"(?:^|\s)-\w*R", args) and RAIZ_REPO.search(args):
            return ("deny", "nunca chown -R del repo completo; solo el subdirectorio afectado.")
    if re.search(r"\bgit\b[^;&|\n]*\breset\b[^;&|\n]*--hard", plano):
        return ("deny", "git reset --hard en el VPS puede borrar mundos o hotfixes. Ver VPS_GIT_PULL.md.")
    if re.search(r"\bgit\b[^;&|\n]*\bclean\b[^;&|\n]*\s-\w*f", plano):
        return ("deny", "git clean -f en el VPS puede borrar mundos vivos.")
    if re.search(r"\brm\s+(?:-\w*r\w*f\w*|-\w*f\w*r\w*|-r\s+-f|-f\s+-r)\b", plano):
        return ("deny", "rm -rf en el VPS no se usa: mover a <dir>.bak-<fecha>.")
    if re.search(r"\bsqlite3\b", plano) and re.search(r"worlds/|\.sqlite", plano) \
            and not re.search(r"docker[ -]compose\s+stop", plano):
        return ("ask", "sqlite3 sobre un mundo sin `docker compose stop` previo en el mismo comando. "
                       "Confirmar que el contenedor está detenido o que es solo lectura.")
    return None


def main() -> int:
    try:
        entrada = json.load(sys.stdin)
    except Exception:
        return 0
    resultado = revisar((entrada.get("tool_input") or {}).get("command") or "")
    if resultado:
        decision(*resultado)
    return 0


if __name__ == "__main__":
    sys.exit(main())
