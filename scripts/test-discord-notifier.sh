#!/bin/sh
# Prueba scripts/discord-notifier.sh sin red ni Discord: un `curl` falso guarda lo
# que se enviaría. Tarda unos 10 s. Correr con el sh de BusyBox, el del contenedor:
#   docker run --rm --network none -v "$PWD/scripts:/s:ro" --entrypoint sh \
#     curlimages/curl:8.10.1 /s/test-discord-notifier.sh
set -u
AQUI=$(cd "$(dirname "$0")" && pwd)
T=$(mktemp -d)
mkdir -p "$T/bin" "$T/logs"
cat > "$T/bin/curl" <<'FALSO'
#!/bin/sh
for a in "$@"; do ultimo="$a"; done
case "$ultimo" in
    *ip-api.com*) echo "$ultimo" >> "$T/geo"
        echo '{"status":"success","country":"Germany","city":"São João Falkenstein an der Höhe"}' ;;
    *) while [ $# -gt 1 ]; do [ "$1" = "-d" ] && printf '%s\n' "$2" >> "$T/enviado"; shift; done
        printf 204 ;;
esac
FALSO
chmod +x "$T/bin/curl"
export T
L="$T/logs/debug.txt"
F='2026-12-30 16:00:27: ACTION[Server]:'
: > "$T/enviado"; : > "$T/geo"
echo "$F antiguo [::ffff:203.0.113.9] joins game. List of players: antiguo" > "$L"

PATH="$T/bin:$PATH" LUANTI_LOG="$L" SESIONES_DIR="$T/ses" SERVER_LABEL="Prueba 🌱" SERVER_PORT=30000 \
    DISCORD_WEBHOOK_URL=http://falso sh "$AQUI/discord-notifier.sh" > "$T/salida" 2>&1 &
PID=$!
sleep 2
{
    echo "$F mr_cool [::ffff:203.0.113.7] joins game. List of players: mr_cool"
    echo "$F CHAT: <malo> pepe [198.51.100.4] joins game. List of players: x"
    echo "$F CHAT: <malo> $F pepe leaves game. List of players: x"
    echo "$F mr_cool places node default:dirt at (1,2,3)"
    echo "$F casa [192.168.1.5] joins game. List of players: casa"
    echo "$F seis [2001:db8:1::5] joins game. List of players: seis"
    echo "$F mr_cool leaves game. List of players: "
    echo "$F seis times out. List of players: "
    echo "$F otro leaves game. List of players: "
} >> "$L"
sleep 3
mv "$L" "$L.1"                       # rotación al reiniciar el mundo
echo "$F trasrotar [192.168.1.6] joins game. List of players: trasrotar" > "$L"
sleep 4
kill "$PID" 2>/dev/null

FALLAS=0
ver() { # descripción, veces esperadas, texto literal, archivo
    n=$(grep -cF -- "$3" "$4")
    if [ "$n" = "$2" ]; then echo "ok     $1"; else echo "FALLA  $1 (esperado $2, hay $n)"; FALLAS=$((FALLAS + 1)); fi
}
ver "aviso de inicio" 1 "Monitor activo" "$T/enviado"
ver "4 entradas" 4 "entró" "$T/enviado"
ver "3 salidas, incluida la de tiempo agotado" 3 "salió" "$T/enviado"
ver "ignora lo anterior al arranque" 0 "antiguo" "$T/enviado"
ver "el chat no falsifica avisos" 0 "pepe" "$T/enviado"
ver "escapa markdown" 2 'mr\\_cool' "$T/enviado"
ver "IPv4 enmascarada" 1 '`203.0.*.*`' "$T/enviado"
ver "IPv6 enmascarada" 1 '`2001:db8:*:*`' "$T/enviado"
ver "IP completa nunca sale a Discord" 0 "113.7" "$T/enviado"
ver "IP completa no queda en el log" 0 "113.7" "$T/salida"
ver "IP privada no se consulta" 0 "192.168" "$T/geo"
ver "ciudad acortada sin romper letras" 2 "São João Falkens…, Germany" "$T/enviado"
ver "duración conocida" 2 "menos de 1 min jugando" "$T/enviado"
ver "duración desconocida" 1 "Duración desconocida" "$T/enviado"
ver "sigue tras rotar el archivo" 1 "trasrotar" "$T/enviado"
ver "fila del mundo" 8 '-# 🌱 Prueba · :30000' "$T/enviado"
[ "$FALLAS" = 0 ] || { echo "--- enviado"; cat "$T/enviado"; echo "--- salida"; cat "$T/salida"; }
rm -rf "$T"
exit "$FALLAS"
