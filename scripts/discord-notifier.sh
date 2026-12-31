#!/bin/sh
# ============================================================================
# Discord Notifier - entradas y salidas de jugadores, un sidecar por mundo
# ============================================================================
# Sigue el debug.txt del mundo, montado de solo lectura en /logs. No usa Docker:
# hasta 2026-12-30 leía `docker logs` con docker.sock, que equivale a ser root
# en el host.
#
# El mundo debe correr con `--logfile /config/logs/debug.txt` (CLI_ARGS) y
# `debug_log_level = action`; con `warning` las entradas no quedan en el archivo.
#
# Al conectar, geolocaliza la IP y la publica ENMASCARADA: la IP completa jamás
# sale hacia Discord ni queda en el log de este contenedor.
#
# Corre con el sh de BusyBox (imagen curlimages/curl), sin bash.
# Pruebas: scripts/test-discord-notifier.sh
# ============================================================================
set -eu
export LC_ALL=C.UTF-8

LOG="${LUANTI_LOG:-/logs/debug.txt}"
SESIONES="${SESIONES_DIR:-/tmp/sesiones}"   # hora de entrada de cada jugador
SERVER_LABEL="${SERVER_LABEL:-Wetlands 🌱}"
SERVER_PORT="${SERVER_PORT:-}"
: "${DISCORD_WEBHOOK_URL:?falta DISCORD_WEBHOOK_URL (ver .env)}"
mkdir -p "$SESIONES"

log() { echo "[$(date +'%Y-%m-%d %H:%M:%S')] $*"; }

# --- Formato del mensaje (pensado para celular) ----------------------------
#   🟢 **henry** entró
#   -# 📍 Barcelona, Spain · `83.51.*.*`
#   -# 🌱 Wetlands · :30000
# `-# ` es el "subtext" de Discord: letra más chica y gris.

# "Wetlands 🌱" -> "-# 🌱 Wetlands · :30000". Sin emoji usa 🌍.
WORLD_EMOJI="${SERVER_LABEL##* }"
WORLD_NAME="${SERVER_LABEL% *}"
if [ "$WORLD_EMOJI" = "$SERVER_LABEL" ]; then
    WORLD_EMOJI="🌍"
fi
WORLD_ROW="-# ${WORLD_EMOJI} ${WORLD_NAME}${SERVER_PORT:+ · :$SERVER_PORT}"

# Escapa el markdown de Discord ("mr_cool_guy" saldría en cursiva).
md_escape() { printf '%s' "$1" | sed 's/[][\\*_~`|>]/\\&/g'; }

# Texto de varias líneas -> string JSON.
json_escape() {
    printf '%s' "$1" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g' -e 's/\t/ /g' \
        | awk 'NR > 1 { printf "\\n" } { printf "%s", $0 }'
}

# $1 = filas del mensaje; la fila del mundo va siempre al final.
# allowed_mentions vacío: un nombre como "everyone" no notifica a nadie.
send() {
    content=$(json_escape "$1
${WORLD_ROW}")
    code=$(curl -s -m 10 -o /dev/null -w '%{http_code}' -H 'Content-Type: application/json' \
        -d "{\"content\":\"${content}\",\"allowed_mentions\":{\"parse\":[]}}" \
        "$DISCORD_WEBHOOK_URL") || code=000
    case "$code" in
        200|204) log "Enviado a Discord" ;;
        *) log "ERROR al enviar a Discord (HTTP $code)" ;;
    esac
}

# --- IP: geolocalización y enmascaramiento ---------------------------------
# 203.0.113.250 -> 203.0.*.* · 2001:db8::1 -> 2001:db8:*:*
mask_ip() {
    case "$1" in
        *:*) echo "$1" | awk -F: '{ print $1 ":" $2 ":*:*" }' ;;
        *) echo "$1" | awk -F. '{ print $1 "." $2 ".*.*" }' ;;
    esac
}

# Los rangos privados no se consultan: la API los rechaza igual.
is_public_ip() {
    case "$1" in
        10.*|127.*|192.168.*|169.254.*|0.*) return 1 ;;
        172.1[6-9].*|172.2[0-9].*|172.3[01].*) return 1 ;;
        ::1|fc*|fd*|fe80:*) return 1 ;;
        *) return 0 ;;
    esac
}

# Corta un texto a N caracteres agregando "…".
truncate_text() {
    text="$1"
    if [ "${#text}" -gt "$2" ]; then
        while [ "${#text}" -ge "$2" ]; do text="${text%?}"; done
        text="${text}…"
    fi
    echo "$text"
}

# "Ciudad, País" en unos 26 caracteres (se recorta la ciudad, nunca el país) o
# nada si falla. ip-api.com: gratis, sin clave, 45 consultas/min, solo HTTP.
geo_lookup() {
    resp=$(curl -s -m 5 "http://ip-api.com/json/$1?fields=status,country,city") || return 0
    case "$resp" in *'"status":"success"'*) ;; *) return 0 ;; esac
    country=$(echo "$resp" | sed -n 's/.*"country":"\([^"]*\)".*/\1/p')
    city=$(echo "$resp" | sed -n 's/.*"city":"\([^"]*\)".*/\1/p')
    if [ -n "$city" ] && [ -n "$country" ]; then
        room=$((26 - ${#country} - 2))
        [ "$room" -lt 8 ] && room=8
        echo "$(truncate_text "$city" "$room"), ${country}"
    else
        truncate_text "$country" 26
    fi
}

# 3725 -> "1 h 2 min" · 125 -> "2 min" · 40 -> "menos de 1 min"
format_duration() {
    h=$(($1 / 3600)) m=$((($1 % 3600) / 60))
    if [ "$h" -gt 0 ]; then echo "${h} h ${m} min"
    elif [ "$m" -gt 0 ]; then echo "${m} min"
    else echo "menos de 1 min"; fi
}

on_join() {
    name="$1" ip="${2#::ffff:}"   # Luanti loguea las IPv4 como ::ffff:a.b.c.d
    where=""
    if is_public_ip "$ip"; then where=$(geo_lookup "$ip"); fi
    date +%s > "$SESIONES/$name"
    log "Conectado: $name"
    send "🟢 **$(md_escape "$name")** entró
-# 📍 ${where:-Ubicación desconocida} · \`$(mask_ip "$ip")\`"
}

on_leave() {
    name="$1"
    row="Duración desconocida"
    if [ -s "$SESIONES/$name" ]; then
        row="$(format_duration $(($(date +%s) - $(cat "$SESIONES/$name")))) jugando"
        rm -f "$SESIONES/$name"
    fi
    log "Desconectado: $name"
    send "🔴 **$(md_escape "$name")** salió
-# ⏱️ ${row}"
}

# --- Lectura del log --------------------------------------------------------
# Se exige la línea completa desde el inicio. Un jugador no puede falsificar un
# aviso escribiendo "joins game" en el chat: esa línea empieza con "CHAT: <".
# El nombre solo admite [A-Za-z0-9_-] (regla de Luanti), así que sirve de archivo.
PRE='^[0-9-]{10} [0-9:]{8}: ACTION\[Server\]: ([A-Za-z0-9_-]{1,20})'

log "Siguiendo $LOG"
[ -r "$LOG" ] || log "AVISO: $LOG no existe o no se puede leer; se espera a que aparezca"
send "🤖 **Monitor activo**
-# ✅ Aviso cada entrada y salida"

# -F: al reiniciar, Luanti puede rotar debug.txt a debug.txt.1 y crear otro.
tail -F -n 0 "$LOG" 2>/dev/null | while IFS= read -r line; do
    case "$line" in
        *" joins game. List of players: "*)
            datos=$(printf '%s\n' "$line" \
                | sed -nE "s/$PRE \[([0-9A-Fa-f:.]+)\] joins game\. List of players: .*/\1 \2/p")
            if [ -n "$datos" ]; then on_join "${datos% *}" "${datos#* }"; fi
            ;;
        *" leaves game. List of players: "*|*" times out. List of players: "*)
            datos=$(printf '%s\n' "$line" \
                | sed -nE "s/$PRE (leaves game|times out)\. List of players: .*/\1/p")
            if [ -n "$datos" ]; then on_leave "$datos"; fi
            ;;
    esac
done
