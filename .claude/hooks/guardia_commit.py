"""PreToolUse (Bash, git commit): el repo es público; bloquea lo que no puede subirse.

Revisa lo que entraría al commit (lo preparado y lo que el mismo comando prepararía con
`git add` o `commit -a`): archivos prohibidos (.env, wetlands_contact.conf, *.sqlite, datos de
server/worlds/, llaves) y, en las líneas agregadas, secretos, tokens de Telegram, webhooks de
Discord, IPs públicas y rutas privadas. Nunca muestra el valor encontrado.
"""

from __future__ import annotations

import ipaddress
import json
import os
import re
import shlex
import subprocess
import sys
from pathlib import Path, PurePosixPath

PATRONES = [
    ("token de bot de Telegram", re.compile(r"(?<!\d)\d{8,10}:[A-Za-z0-9_\-]{35}(?![A-Za-z0-9_\-])")),
    ("webhook de Discord", re.compile(r"discord(?:app)?\.com/api/webhooks/\d+/[A-Za-z0-9_\-]{20,}")),
    ("ruta privada", re.compile(r"infra[\\/]+(?:kb|privado)[\\/]", re.I)),
    ("token de Supabase", re.compile(r"\bsbp_[A-Za-z0-9]{20,}")),
    ("llave sk- (Anthropic, OpenAI u otra)", re.compile(r"\bsk-(?:ant-|proj-)?[A-Za-z0-9_\-]{20,}")),
    ("secreto OAuth de Google", re.compile(r"\bGOCSPX-[A-Za-z0-9_\-]{10,}")),
    ("llave API de Google", re.compile(r"\bAIza[0-9A-Za-z_\-]{35}")),
    ("llave privada", re.compile(r"-----BEGIN (?:RSA |EC |OPENSSH |DSA |PGP |ENCRYPTED )?PRIVATE KEY-----")),
    ("llave de AWS", re.compile(r"\bAKIA[0-9A-Z]{16}\b")),
    ("token de GitHub", re.compile(r"\b(?:ghp|gho|ghs|ghu)_[A-Za-z0-9]{30,}|\bgithub_pat_[A-Za-z0-9_]{30,}")),
    ("token de Slack", re.compile(r"\bxox[abprs]-[A-Za-z0-9\-]{10,}")),
    ("JWT (posible llave de Supabase)", re.compile(r"\beyJ[A-Za-z0-9_\-]{10,}\.eyJ[A-Za-z0-9_\-]{10,}\.[A-Za-z0-9_\-]{10,}")),
]
URL_POSTGRES = re.compile(r"postgres(?:ql)?://[^\s:/@]+:([^\s@]{3,})@")
CLAVE_DE_EJEMPLO = re.compile(
    r"(<[^>]*>|\[[^\]]*\]|\$\{?\w+\}?|\*+|x+|\.\.\.|password|pass|clave|contraseña|secret|tu_?clave)",
    re.I,
)
IPV4 = re.compile(r"(?<![\w.])(?:\d{1,3}\.){3}\d{1,3}(?![\w.])")
IPS_PUBLICAS_CONOCIDAS = {"1.1.1.1", "1.0.0.1", "8.8.8.8", "8.8.4.4"}
# Dentro de server/worlds/ solo se versiona esto (ver .gitignore).
MUNDO_PERMITIDO = re.compile(
    r"^server/worlds/(?:\.gitkeep|[^/]+/(?:skins\.txt|schematics/[^/]+\.mts|_world_folder_media/textures/[^/]+\.png))$"
)
SEPARADORES = re.compile(r"&&|\|\||;|\||\n")


def correr(raiz: Path, *args: str) -> str:
    r = subprocess.run(
        ["git", "-C", str(raiz), *args],
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
        timeout=20,
    )
    return r.stdout if r.returncode == 0 else ""


def a_ruta_windows(ruta: str) -> str:
    m = re.match(r"^/([a-zA-Z])/(.*)$", ruta)
    if m and os.name == "nt":
        return f"{m.group(1).upper()}:/{m.group(2)}"
    return ruta


def directorio_del_comando(comando: str, cwd: Path) -> Path:
    m = re.match(r"""^\s*cd\s+("[^"]+"|'[^']+'|\S+)\s*&&""", comando)
    if m:
        destino = Path(a_ruta_windows(m.group(1).strip("\"'")))
        return destino if destino.is_absolute() else cwd / destino
    m = re.search(r"""\bgit\s+-C\s+("[^"]+"|'[^']+'|\S+)\s+commit\b""", comando)
    if m:
        destino = Path(a_ruta_windows(m.group(1).strip("\"'")))
        return destino if destino.is_absolute() else cwd / destino
    return cwd


def pathspecs_de_add(comando: str) -> tuple[bool, list[str]]:
    """Devuelve (todo, rutas) de los `git add` del comando."""
    todo, rutas = False, []
    for parte in SEPARADORES.split(comando):
        try:
            tokens = shlex.split(parte, posix=True)
        except ValueError:
            tokens = parte.split()
        for i in range(len(tokens) - 1):
            if tokens[i] == "git" and tokens[i + 1] == "add":
                for t in tokens[i + 2:]:
                    if t in (".", ":/", "-A", "--all", "-u", "--update", "*"):
                        todo = True
                    elif not t.startswith("-"):
                        rutas.append(t.replace("\\", "/").removeprefix("./").rstrip("/"))
            if tokens[i] == "git" and tokens[i + 1] == "commit":
                if any(t in ("-a", "--all") or re.fullmatch(r"-[a-zA-Z]*a[a-zA-Z]*", t) for t in tokens[i + 2:] if t.startswith("-") and not t.startswith("--m")):
                    todo = True
    return todo, rutas


def archivo_prohibido(ruta: str) -> bool:
    nombre = PurePosixPath(ruta).name.lower()
    if nombre.endswith(".example") or nombre.endswith(".sample") or nombre.endswith(".template"):
        return False
    return (
        nombre in (".credentials.env", ".env", "id_rsa", "id_ed25519", "credentials.json")
        or nombre.startswith(".env.")
        or nombre.endswith((".pem", ".key", ".p12", ".pfx"))
    )


def motivo_prohibido(ruta: str) -> str | None:
    if archivo_prohibido(ruta):
        return "archivo de credenciales"
    nombre = PurePosixPath(ruta).name.lower()
    if nombre == "wetlands_contact.conf":
        return "configuración con secretos"
    if re.search(r"\.sqlite(?:-\w+)?$", nombre):
        return "base de datos"
    if ruta.startswith("server/worlds/") and not MUNDO_PERMITIDO.match(ruta):
        return "datos de un mundo"
    return None


def ip_publica(texto: str) -> bool:
    try:
        ip = ipaddress.ip_address(texto)
    except ValueError:
        return False
    return ip.is_global and not ip.is_multicast and texto not in IPS_PUBLICAS_CONOCIDAS


def lineas_agregadas(diff: str) -> dict[str, list[tuple[int, str]]]:
    salida: dict[str, list[tuple[int, str]]] = {}
    actual, numero = None, 0
    for linea in diff.splitlines():
        if linea.startswith("+++ "):
            actual = linea[6:] if linea.startswith("+++ b/") else None
            continue
        m = re.match(r"^@@ -\d+(?:,\d+)? \+(\d+)(?:,\d+)? @@", linea)
        if m:
            numero = int(m.group(1))
            continue
        if actual and linea.startswith("+") and not linea.startswith("+++"):
            salida.setdefault(actual, []).append((numero, linea[1:]))
            numero += 1
    return salida


def buscar_secretos(lineas: dict[str, list[tuple[int, str]]]) -> list[str]:
    hallazgos = []
    for archivo, filas in lineas.items():
        for numero, texto in filas:
            for tipo, patron in PATRONES:
                if patron.search(texto):
                    hallazgos.append(f"{archivo}:{numero} ({tipo})")
            if any(ip_publica(m.group(0)) for m in IPV4.finditer(texto)):
                hallazgos.append(f"{archivo}:{numero} (IP pública)")
            for m in URL_POSTGRES.finditer(texto):
                if not CLAVE_DE_EJEMPLO.fullmatch(m.group(1)):
                    hallazgos.append(f"{archivo}:{numero} (URL de Postgres con clave)")
    return hallazgos


def main() -> int:
    try:
        entrada = json.load(sys.stdin)
    except Exception:
        return 0
    comando = (entrada.get("tool_input") or {}).get("command") or ""
    if not re.search(r"\bgit\b[^\n;&|]*\bcommit\b", comando):
        return 0
    cwd = Path(entrada.get("cwd") or os.environ.get("CLAUDE_PROJECT_DIR") or ".")
    base = directorio_del_comando(comando, cwd)
    raiz_txt = correr(base, "rev-parse", "--show-toplevel").strip()
    if not raiz_txt:
        return 0
    raiz = Path(raiz_txt)

    preparados = [l for l in correr(raiz, "diff", "--cached", "--name-only").splitlines() if l]
    todo, rutas = pathspecs_de_add(comando)
    candidatos = set(preparados)
    sin_seguimiento: list[str] = []
    if todo or rutas:
        prefijo = ""
        try:
            prefijo = base.resolve().relative_to(raiz.resolve()).as_posix()
        except ValueError:
            pass
        if prefijo == ".":
            prefijo = ""
        rutas_rel = [f"{prefijo}/{r}".lstrip("/") if prefijo and not r.startswith("/") else r for r in rutas]
        modificados = [l for l in correr(raiz, "diff", "HEAD", "--name-only").splitlines() if l]
        nuevos = [l for l in correr(raiz, "ls-files", "--others", "--exclude-standard").splitlines() if l]

        def entra(ruta: str) -> bool:
            return todo or any(ruta == r or ruta.startswith(r + "/") for r in rutas_rel)

        candidatos |= {m for m in modificados if entra(m)}
        sin_seguimiento = [n for n in nuevos if entra(n)]
        candidatos |= set(sin_seguimiento)

    # Borrar o sacar del índice un archivo prohibido no publica nada.
    quitados = set(correr(raiz, "diff", "HEAD", "--name-only", "--diff-filter=D").splitlines())
    hallazgos = [
        f"{c} ({motivo_prohibido(c)})" for c in sorted(candidatos - quitados) if motivo_prohibido(c)
    ]

    seguidos = sorted(c for c in candidatos if c not in sin_seguimiento)
    if seguidos:
        diff = correr(raiz, "diff", "HEAD", "-U0", "--no-color", "--no-ext-diff", "--", *seguidos)
        if not diff:
            diff = correr(raiz, "diff", "--cached", "-U0", "--no-color", "--no-ext-diff", "--", *seguidos)
        hallazgos += buscar_secretos(lineas_agregadas(diff))
    for nuevo in sin_seguimiento:
        ruta = raiz / nuevo
        try:
            if ruta.stat().st_size > 2_000_000:
                continue
            texto = ruta.read_text(encoding="utf-8")
        except (OSError, UnicodeDecodeError):
            continue
        hallazgos += buscar_secretos({nuevo: list(enumerate(texto.splitlines(), 1))})

    if not hallazgos:
        return 0
    lista = "; ".join(hallazgos[:12]) + (f"; y {len(hallazgos) - 12} más" if len(hallazgos) > 12 else "")
    razon = (
        "Commit bloqueado por guardia_commit: entraría algo que no puede ir a un repo público: "
        f"{lista}. No muestres el valor. Sácalo del commit (git restore --staged <archivo> o "
        "edita la línea) y avisa a Gabriel. Si es un falso positivo, lo decide Gabriel."
    )
    print(json.dumps({
        "hookSpecificOutput": {
            "hookEventName": "PreToolUse",
            "permissionDecision": "deny",
            "permissionDecisionReason": razon,
        }
    }, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    sys.exit(main())
