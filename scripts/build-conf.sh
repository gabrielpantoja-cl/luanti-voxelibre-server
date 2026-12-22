#!/bin/bash
# Genera la config efectiva de cada mundo:
#   server/config/generated/luanti-<mundo>.conf
#     = server/config/luanti-<mundo>.conf (versionado)
#       sin las claves que redefine el override privado
#     + server/config/private/<mundo>.conf (gitignored, solo en el VPS)
#
# docker-compose.yml monta los generados. Correr SIEMPRE antes de
# `docker compose up`: si el archivo generado no existe, Docker crea un
# DIRECTORIO en su lugar y el servidor no arranca.
#
# Sin override, el generado es una copia exacta del versionado (clones
# ajenos y pruebas locales funcionan igual). Plantilla del override en
# server/config/private.example/.
#
# Uso: scripts/build-conf.sh [mundo ...]   (por defecto los 6)

set -euo pipefail

cd "$(dirname "$0")/.."

CONFIG_DIR="server/config"
PRIVATE_DIR="$CONFIG_DIR/private"
OUT_DIR="$CONFIG_DIR/generated"
ALL_WORLDS="original valdivia 67 ctf plano mundo6"

worlds="${*:-$ALL_WORLDS}"

mkdir -p "$OUT_DIR"

for world in $worlds; do
    base="$CONFIG_DIR/luanti-$world.conf"
    override="$PRIVATE_DIR/$world.conf"
    out="$OUT_DIR/luanti-$world.conf"

    if [ ! -f "$base" ]; then
        echo "ERROR: no existe $base" >&2
        exit 1
    fi
    if [ -d "$out" ]; then
        echo "ERROR: $out es un directorio (lo creo Docker al montar un archivo inexistente)." >&2
        echo "       Detener el contenedor y moverlo a $out.bak-<fecha> antes de seguir." >&2
        exit 1
    fi

    tmp="$(mktemp)"
    if [ -f "$override" ]; then
        # Luanti solo trata como comentario la linea que EMPIEZA con '#':
        # "clave = valor  # nota" deja la nota dentro del valor.
        if grep -nE '^[[:space:]]*[A-Za-z0-9_.]+[[:space:]]*=.*[[:space:]]#' "$override" >&2; then
            echo "ERROR: comentario inline en $override (ponerlo en su propia linea)." >&2
            rm -f "$tmp"
            exit 1
        fi
        awk '
            function key(line) {
                if (line ~ /^[[:space:]]*#/) return ""
                if (line !~ /=/) return ""
                sub(/=.*/, "", line)
                gsub(/[[:space:]]/, "", line)
                return line
            }
            FNR == NR { k = key($0); if (k != "") override[k] = 1; next }
            { k = key($0); if (k != "" && (k in override)) next; print }
        ' "$override" "$base" > "$tmp"
        {
            echo ""
            echo "# ---- override privado ($override) ----"
            cat "$override"
        } >> "$tmp"
        echo "$world: $base + $override -> $out"
    else
        cat "$base" > "$tmp"
        echo "$world: $base (sin override) -> $out"
    fi

    # cat > destino conserva el inodo: un bind mount de archivo ya montado
    # ve el contenido nuevo (igual hace falta reiniciar el mundo).
    # Al arrancar, el contenedor hace `lsiown -R abc:abc /config` y el archivo
    # montado queda de UID 1000 (opc en el VPS): si no se puede escribir, se
    # escribe con sudo tee (mismo inodo, mismo dueno).
    if [ ! -e "$out" ] || [ -w "$out" ]; then
        cat "$tmp" > "$out"
        chmod 644 "$out"
    else
        sudo tee "$out" < "$tmp" > /dev/null
        sudo chmod 644 "$out"
    fi
    rm -f "$tmp"
done
