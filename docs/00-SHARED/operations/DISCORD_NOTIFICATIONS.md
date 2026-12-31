# Notificaciones Discord — conexiones de jugadores

## Resumen

Cada vez que un jugador se conecta o desconecta de cualquier mundo Luanti del
servidor Wetlands (puertos 30000 a 30005), llega un mensaje al canal
de Discord configurado. El sistema se implementa con un **sidecar de Docker**
por mundo, no es un mod del juego.

## Arquitectura

```
mundo (luanti-*) ──escribe──> volumen luanti-logs-<mundo> ──solo lectura──> discord-notifier* ──> Discord
                              debug.txt
```

- El mundo corre con `--logfile /config/logs/debug.txt` y `debug_log_level = action`. Con `warning`, las
  entradas y salidas no quedan en el archivo y **el notificador se queda mudo sin dar error**.
- Cada sidecar ejecuta `scripts/discord-notifier.sh` (sh de BusyBox, imagen `curlimages/curl`), que sigue
  ese archivo con `tail -F` y publica un `POST` al webhook por cada entrada o salida.
- Solo acepta líneas completas del servidor: escribir "joins game" en el chat no genera un aviso.

**Seguridad:** el sidecar no es root, no tiene capacidades, su disco es de solo lectura y solo ve el log de su
mundo. Hasta 2026-12-30 montaba `/var/run/docker.sock` para leer `docker logs`, lo que equivale a ser root
en el host, e instalaba paquetes de internet en cada arranque. **No volver a montar `docker.sock`.**

## Sidecars (`docker-compose.yml`)

| Sidecar | Volumen que lee | `SERVER_LABEL` | Puerto |
|---|---|---|---|
| `discord-notifier` | `luanti-logs-original` | `Wetlands 🌱` | 30000 |
| `discord-notifier-valdivia` | `luanti-logs-valdivia` | `Valdivia 🏙️` | 30001 |
| `discord-notifier-67` | `luanti-logs-67` | `67 🍎` | 30002 |
| `discord-notifier-ctf` | `luanti-logs-ctf` | `CTF ⚔️` | 30003 |
| `discord-notifier-plano` | `luanti-logs-plano` | `Plano 🟩` | 30004 |
| `discord-notifier-mundo6` | `luanti-logs-mundo6` | `Mundo6 🧱` | 30005 |

Lo común está en el bloque `x-discord-notifier` del compose. Los 6 comparten `DISCORD_WEBHOOK_URL` (`.env`):
**un único canal de Discord**, y el mundo se distingue por `SERVER_LABEL`.

## Formato del mensaje

Pensado para leerse en el celular (rediseño 2026-10-04): **tres filas cortas**,
una por categoría, con un emoji como viñeta. Las filas 2 y 3 usan el *subtext*
de Discord (`-# `): letra más chica y gris, así el jugador destaca y el resto
ocupa menos ancho.

```
🟢 **henry** entró
-# 📍 Barcelona, Spain · `83.51.*.*`
-# 🌱 Wetlands · :30000
```

| Evento | Fila 1 | Fila 2 | Fila 3 |
|---|---|---|---|
| Jugador conecta | `🟢 **<nombre>** entró` | `📍 <ciudad>, <país> · <ip-enmascarada>` | `<emoji> <mundo> · :<puerto>` |
| Jugador desconecta o se le corta la conexión (`times out`) | `🔴 **<nombre>** salió` | `⏱️ <duración> jugando` | igual |
| Inicio del notifier | `🤖 **Monitor activo**` | `✅ Aviso cada entrada y salida` | igual |

- **Fila del mundo**: sale de `SERVER_LABEL`; el último token (el emoji) pasa a
  ser la viñeta (`Wetlands 🌱` → `🌱 Wetlands`). Sin emoji, usa `🌍`.
- **Truncado**: Discord no permite truncar por CSS, así que el notifier acorta
  la ubicación a ~26 caracteres, recortando la ciudad y nunca el país
  (`Falkenstein an d…, Germany`).
- **Duración de la sesión**: el notifier guarda en memoria la hora de entrada de
  cada jugador. Si el monitor se reinició mientras el jugador estaba conectado,
  la fila dice `Duración desconocida`.
- **Escapes**: el nombre se escapa para markdown (`mr_cool_guy` no sale en
  cursiva), la IP va en `código` (antes Discord se comía los `*` y mostraba
  `83.51..`), y el JSON se arma escapando comillas y saltos de línea.
- **Sin pings**: se envía `allowed_mentions: {parse: []}`, así un nombre como
  `everyone` no notifica a nadie. Sin avatar personalizado ni embed (el embed
  agrega relleno y en el celular ocupa más alto que tres líneas de texto).

## Geolocalización y privacidad de la IP

Al conectar, el notifier extrae la IP del evento de log
(`ACTION[Server]: NOMBRE [IP] joins game`), la geolocaliza y la publica
**enmascarada**:

- **Proveedor**: [ip-api.com](http://ip-api.com) — API gratuita, sin clave,
  plan free en HTTP con **45 consultas/min** por IP de origen. No hay caché:
  cada conexión nueva hace una consulta (una reconexión inmediata repite la
  consulta, dentro del límite del proveedor).
- **Enmascaramiento**: se conserva solo la **primera mitad** de la dirección.
  Ejemplo: `104.28.154.250` → `104.28.*.*` (IPv6: primeros 2 grupos, ej.
  `2001:db8:*:*`). **La IP completa jamás viaja hacia Discord** — el JSON que
  sale del sidecar solo contiene la versión enmascarada.
- **IPs privadas** (`10.*`, `192.168.*`, `172.16-31.*`, `127.*`, IPv6 ULA/
  link-local): no se consultan; el mensaje va sin ubicación y con la IP
  enmascarada de todas formas.
- **Fallbacks**: si la API falla o no retorna ciudad/país, el mensaje degrada
  gracefully:
  - con geo: `📍 Ciudad, País · a.b.*.*`
  - sin geo: `📍 Ubicación desconocida · a.b.*.*`
  - sin IP: `📍 Ubicación desconocida`
- **IPv4 vía IPv6**: Luanti loguea las IPv4 como `::ffff:a.b.c.d`; el notifier
  quita ese prefijo antes de enmascarar (antes salía `::*:*`, visto como `:::`).
- Las desconexiones no llevan IP ni geolocalización (solo importa el origen
  del ingreso).

## Configuración

### Webhook URL

Definida en `.env` (gitignored, vive en la raíz del repo y en el VPS):

```
DISCORD_WEBHOOK_URL=https://discord.com/api/webhooks/...
```

Para crear/regenerar el webhook:

1. Discord → `Server settings` → `Integrations` → `Webhooks` → `New webhook`
2. Elegir el canal destino
3. Copiar URL al `.env`

### Variables del sidecar

En `docker-compose.yml`, cada sidecar toma:

```yaml
environment:
  - SERVER_LABEL=<Label mostrado>
  - SERVER_PORT=<Puerto público>
  - DISCORD_WEBHOOK_URL=${DISCORD_WEBHOOK_URL}
```

`SERVER_PORT` es opcional; si falta, la fila del mundo va sin puerto.

### Agregar un mundo

1. En el mundo: volumen `luanti-logs-<mundo>:/config/logs`, `--logfile /config/logs/debug.txt` en `CLI_ARGS`
   y `debug_log_level = action` en su `.conf`.
2. En el sidecar: `<<: *discord-notifier` y el mismo volumen en `/logs:ro`.
3. Declarar el volumen al final del compose.

### Pasar del notificador antiguo al nuevo

Recrea los 6 mundos, así que **desconecta a quienes estén jugando**. Hacerlo de a un mundo y sin nadie conectado:

```bash
docker compose config --quiet
./scripts/build-conf.sh
docker compose up -d --no-deps luanti-67 discord-notifier-67
docker exec luanti-67-server tail -n 3 /config/logs/debug.txt   # el mundo escribe su log
docker logs --tail 5 luanti-discord-notifier-67                 # "Siguiendo /logs/debug.txt", sin AVISO
```

Entrar y salir del mundo, confirmar los dos avisos en Discord y seguir con el próximo. Si el sidecar muestra
`AVISO` solo porque partió antes que el mundo, es normal: toma el archivo apenas aparece.
Para volver atrás: `git revert` del cambio, `build-conf.sh` y el mismo `up -d`.

## Pruebas

Sin red ni Discord, tras tocar el script (unos 10 s):

```bash
docker run --rm --network none -v "$PWD/scripts:/s:ro" --entrypoint sh \
  curlimages/curl:8.10.1 /s/test-discord-notifier.sh
```

Contra el webhook real hay dos scripts auxiliares:

```bash
# Mensaje fijo de prueba (lee .env)
./scripts/test-discord-notification.sh

# Mensaje custom pasado como argumento
./scripts/send-discord-test.sh "Hola desde Wetlands"
```

Ambos hacen `curl -X POST` al mismo webhook y devuelven el código HTTP.

## Cambiar el nombre del mundo en el mensaje

El label se controla con `SERVER_LABEL` en `docker-compose.yml`. Para cambiarlo:

1. Editar la línea `- SERVER_LABEL=...` del sidecar correspondiente
2. `docker compose up -d <sidecar>` para recargar

## Limitaciones y notas

- **IP siempre enmascarada**: la IP del log se usa para geolocalizar y se
  publica truncada (ver "Geolocalización y privacidad de la IP"). No hay forma
  de que el mensaje muestre la IP completa — es intencional (privacidad).
- **Sin rate limiting**: un reconnect inmediato genera dos mensajes. Si el
  spam es problema, habría que meter un debounce (no implementado).
- **Si el sidecar muere**: tiene `restart: unless-stopped` pero no hay alerta externa. Su log se ve con
  `docker logs` y no incluye la IP del jugador.
- **Tamaño de `debug.txt`**: Luanti lo rota a `debug.txt.1` al pasar los 50 MB, pero **solo al arrancar el
  mundo**. Mundo6, el que más escribe, sumaba cerca de 1,2 MB al día en diciembre de 2026.
- **Datos personales**: con nivel `action`, `debug.txt` guarda nombres, chat e IP completas. No sale del VPS y
  no entra en los respaldos de mundos.
- **No distingue bots /mods**: cualquier entrada al juego genera notificación,
  incluida reconexión rápida del mismo jugador.
- **No funciona el `core.open_url()` desde el lado servidor** (limitación de
  Luanti): si quieres linkear al perfil de un jugador, tienes que poner el
  nombre en el mensaje y dejar que el usuario lo copie.

## Archivos relevantes

| Archivo | Rol |
|---|---|
| `scripts/discord-notifier.sh` | Script del sidecar (sh de BusyBox) |
| `scripts/test-discord-notifier.sh` | Prueba del sidecar, sin red |
| `scripts/test-discord-notification.sh` | Test con mensaje fijo |
| `scripts/send-discord-test.sh` | Test con mensaje custom |
| `docker-compose.yml` | 6 servicios `discord-notifier*` y volúmenes `luanti-logs-*` |
| `.env` | `DISCORD_WEBHOOK_URL` (gitignored) |
| `docs/02-VALDIVIA-30001/operations/VALDIVIA_REMAP_Y_VEHICULOS_2026-03-22.md` | Historial (anotó el alta del sidecar de Valdivia) |
