#!/bin/bash
# =============================================
# SETUP MUNDO MINECLONIA - "67" (30002) o "plano" (30004)
# =============================================
# Crea server/worlds/<mundo>/ con un world.mt fresco ANTES del primer arranque.
# Sin world.mt, Luanti loguea "World '<mundo>' not available" e ignora el bind
# mount (arranca en su mundo interno), aunque CLI_ARGS traiga --worldname.
#
# El mapa NO se crea aqui: Luanti lo genera al primer arranque y congela los
# mg_* de server/config/luanti-<mundo>.conf en map_meta.txt.
#
# Uso (EN EL VPS, con sudo):
#   sudo ./scripts/setup-mineclonia-world.sh 67
#   sudo ./scripts/setup-mineclonia-world.sh plano
#
# Opcional: copia wetlands_contact.conf (token de /gabo, fuera de git) desde
# otro mundo, ajustando world_name/world_id:
#   sudo CONTACT_FROM=mineclonia_OLD-20261217 ./scripts/setup-mineclonia-world.sh plano
#
# Idempotente: si el mundo ya existe, aborta sin tocar nada.

set -euo pipefail

WORLD="${1:-}"
REPO_ROOT="${PROJECT_PATH:-$(cd "$(dirname "$0")/.." && pwd)}"
CONTAINER_UID=1000

case "$WORLD" in
    67)    LABEL="67";    ENABLE_DAMAGE=true;  CREATIVE=false; PVP=true ;;
    plano) LABEL="Plano"; ENABLE_DAMAGE=false; CREATIVE=true;  PVP=false ;;
    *) echo "Uso: sudo $0 {67|plano}" >&2; exit 1 ;;
esac

DST_WORLD="${REPO_ROOT}/server/worlds/${WORLD}"

if [ "$EUID" -ne 0 ]; then
    echo "ERROR: requiere sudo (escribe en server/worlds/)." >&2
    exit 1
fi
if [ -e "${DST_WORLD}" ]; then
    echo "ERROR: ${DST_WORLD} ya existe. Archivalo con mv antes de recrearlo." >&2
    exit 1
fi

mkdir -p "${DST_WORLD}"

# Mods: mismo set que los load_mod_* de luanti-<mundo>.conf (world.mt es el gate real).
cat > "${DST_WORLD}/world.mt" <<EOF
gameid = mineclonia
world_name = ${WORLD}
backend = sqlite3
player_backend = sqlite3
auth_backend = sqlite3
mod_storage_backend = sqlite3
enable_damage = ${ENABLE_DAMAGE}
enable_pvp = ${PVP}
enable_fire = ${PVP}
enable_tnt = ${PVP}
creative_mode = ${CREATIVE}
server_announce = false
load_mod_wetlands_mundos = true
load_mod_wetlands_mineclonia_fixes = true
load_mod_wetlands_contact = true
load_mod_valdivia_aviso_entrada = true
EOF

if [ -n "${CONTACT_FROM:-}" ]; then
    SRC="${REPO_ROOT}/server/worlds/${CONTACT_FROM}/wetlands_contact.conf"
    if [ -f "$SRC" ]; then
        install -m 600 /dev/null "${DST_WORLD}/wetlands_contact.conf"
        sed -e "s/^world_name = .*/world_name = ${LABEL}/" \
            -e "s/^world_id = .*/world_id = ${WORLD}/" \
            "$SRC" > "${DST_WORLD}/wetlands_contact.conf"
        echo ">>> wetlands_contact.conf copiado desde ${CONTACT_FROM}"
    else
        echo "AVISO: no existe ${SRC}; /gabo quedara 'no disponible'." >&2
    fi
fi

chown -R ${CONTAINER_UID}:${CONTAINER_UID} "${DST_WORLD}"

echo "Mundo ${WORLD} listo en ${DST_WORLD}"
echo "Siguiente: docker compose up -d luanti-${WORLD} discord-notifier-${WORLD}"
