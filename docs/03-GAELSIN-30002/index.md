# Proyecto GAELSIN — Mundo de supervivencia VoxeLibre

> **RETIRADO 2026-12-17.** El puerto 30002 ahora sirve el mundo "67" (Mineclonia, semilla `apple`): ver `docs/03-67-30002/`. El mundo GAELSIN quedó archivado en el VPS como `server/worlds/gaelsin_OLD-20261217`, y su config (`luanti-gaelsin.conf`) sigue en el historial de git.

Tercer mundo del servidor (puerto **30002**). Reemplaza al antiguo mundo **Infierno**
(que era una copia destructible de Wetlands con CTF guns). GAELSIN es un **mundo nuevo
generado desde cero** con la semilla `GAELSIN` y mapgen `v7`, en **modo supervivencia
VoxeLibre convencional**. No clona ningún mundo: VoxeLibre genera el mapa al primer
arranque a partir del seed.

Dirección pública: `luanti.gabrielpantoja.cl:30002`.

## Resumen

| Item | Valor |
|------|-------|
| Puerto | 30002/UDP |
| Container | `luanti-gaelsin-server` |
| Config | `server/config/luanti-gaelsin.conf` |
| Mundo | `server/worlds/gaelsin/` (gitignored, vive en el VPS) |
| Modo | Supervivencia pura (`creative_mode = false`) |
| Seed | `GAELSIN` (texto → hash determinista) |
| Mapgen | `v7` (`mg_flags = caves,light,decorations,biomes`) |
| PvP | Activo (`enable_pvp = true`) — sin arena, todo el mundo |
| Daño / mobs | Daño on; mobs hostiles de noche (`only_peaceful_mobs = false`) |
| Creepers | **Bloqueados** (mod `wetlands_no_creeper`) |
| Ayuda de minería | Oretracker — `orehud` + `xray` (opt-in, ambos) — ver [`oretracker.md`](oretracker.md) |
| Protección de áreas | **Protector Redo** (`protector`, radio 20 nodos) — desde 2026-09-20 |
| Fuego / TNT | Activos (supervivencia estándar) |
| Discord label | `GAELSIN ⚔️` |

## Nota sobre el seed

El seed `GAELSIN` es texto. Luanti convierte un `fixed_map_seed` no numérico a un
número determinista por hash, de modo que `fixed_map_seed = GAELSIN` + `mg_name = v7`
reproduce siempre el mismo mundo. El seed efectivo lo fija `luanti-gaelsin.conf` en el
primer arranque (un mundo fresco no tiene `map_meta.txt` previo que lo sobrescriba).

## Mods habilitados (set mínimo + ayuda de minería)

La lista autoritativa es `luanti-gaelsin.conf` y debe coincidir con el `world.mt`
que escribe `scripts/setup-gaelsin-world.sh`:

- `wetlands_gaelsin_newplayer` — otorga **solo `interact, shout`** a nuevos jugadores
  (apropiado para supervivencia; no usa el `wetlands_newplayer` de Wetlands que da
  fly/creative).
- `wetlands_gaelsin_admin_creative` — solo **gabo** recibe inventario creativo y el set
  completo de privilegios admin (`creative`, `fly`, `noclip`, `give`, `worldedit`,
  `ban`, `kick`, etc.). Los demás jugadores no se ven afectados. Ver la whitelist
  `ADMIN_NAMES` en `server/mods/wetlands_gaelsin_admin_creative/init.lua`.
- `wetlands_no_creeper` — bloquea creepers.
- `server_rules`, `wetlands_lastpos`.
- `orehud` de Oretracker v1.11 — muestra marcadores (waypoints en HUD) de los
  minerales situados hasta 8 nodos alrededor del jugador. Se activa con `/orehud`.
- `xray` de Oretracker v1.11 (submod del mismo paquete) — **habilitado desde
  2026-07-26** tras prueba in-game. Reemplaza temporalmente la piedra y similares
  por un nodo `glasslike` con `light_source = 4` en un radio de 6 bloques, lo que
  deja ver cuevas y vetas como "agujeros" luminosos. Se activa con `/xray`. Es
  server-side (afecta al mundo), así que un jugador con xray hace que otros cerca
  vean piedras "transparentes" en esa zona. Decisión consciente de supervivencia
  con asistencia opcional — ver [`oretracker.md`](oretracker.md) para detalles,
  pitfalls y cosas a observar.
- `_world_folder_media`, `mcl_custom_world_skins` — skins. Ver [`skins.md`](skins.md) para el set actual, recetas de alta/baja y pitfalls.
- `worldedit` (+ `_commands` / `_shortcommands`) — herramientas de admin.
- `protector` (Protector Redo, TenPlus1) — protección de áreas. Coloca un bloque
  protector (radio 20 nodos); click derecho muestra el área y permite agregar miembros.
  Reemplazó a `voxelibre_protection` (obsoleto) el 2026-09-16. Requiere privilegio
  `interact` (lo tienen todos los jugadores).
- `wetlands_contact` — `/gabo <mensaje>` envía un mensaje breve al admin por Telegram.
  El archivo `wetlands_contact.conf` del mundo (fuera de git) contiene el token del bot
  y el chat_id. Modo `abierto` por defecto; el admin lo pausa con `/gabo_admin pausa`.
  Ver README.md del mod para detalles del relay y respuestas.

Todo lo demás (NPCs, música, vehículos, CTF guns, arena PvP, decoración,
Halloween) está explícitamente en `= false` como kill-switch en la config.

### Arquitectura del relay (wetlands_contact)

GAELSIN comparte el bot de Telegram `@wetlands_contact_bot` con Wetlands y Valdivia.
El sidecar `wetlands-contact-relay` (Python, Docker) enruta mensajes bidireccionales:

```
Jugador GAELSIN ──/gabo msg──▶ relay ──POST──▶ Telegram API ──▶ Admin (gabo)
                                    │
                                    ▼
                            reply_queue (SQLite)
                                    │
Jugador GAELSIN ◀──polling── relay ◀──getUpdates── Telegram API ◀── Admin responde
```

- **Cola por mundo**: cada mundo tiene su `world_id` (`original`, `valdivia`, `gaelsin`);
  el relay aísla colas dentro de la misma base de datos SQLite.
- **Autenticación**: relay key = `SHA256(contexto + token + world_id)` — validada en
  cada request HTTP del contenedor Luanti al relay.
- **Config del mundo**: `server/worlds/gaelsin/wetlands_contact.conf` (fuera de git)
  contiene `world_id = gaelsin`, el token del bot y el chat_id del admin.
- **Migración de schema**: al agregar GAELSIN al relay (2026-09-20), se migró el
  `CHECK` constraint de `reply_queue` de `('original', 'valdivia')` a
  `('original', 'valdivia', 'gaelsin')`.

## Privilegios de nuevos jugadores

VoxeLibre ignora `default_privs`. Los privilegios los otorga el mod
`server/mods/wetlands_gaelsin_newplayer/init.lua` vía `minetest.register_on_newplayer`.
La tabla `PRIVS` da únicamente `interact` y `shout`. Editar esa tabla para cambiar el
set por defecto.

### Privilegios de ayuda minera

Tanto `orehud` como `xray` son opt-in y no se entregan automáticamente a nuevos
jugadores. Un administrador los habilita por jugador, sin reiniciar:

```text
/grant <jugador> orehud
/grant <jugador> xray
```

Luego el jugador alterna cada ayuda con su comando:

```text
/orehud    -- toggle waypoints de minerales cercanos (8 nodos)
/xray      -- toggle piedra/granito/andesita/diorita/areniscas/blackstone/
              basalto/netherrack/deepslate invisibles en 6 nodos a la redonda
```

Para retirar: `/revoke <jugador> orehud` / `/revoke <jugador> xray`.

Ver [`oretracker.md`](oretracker.md) para entender cómo funciona cada uno por dentro,
los pitfalls conocidos (xray es server-side, nodos pueden quedar "fantasma" si
logout con xray prendido, etc.) y los parámetros de tuning.

## Operaciones

Ambos scripts se ejecutan **en el VPS, como el usuario SSH (`<VPS_USER>`) con `sudo`**.

### Crear el mundo (primera vez)

```bash
cd <PROJECT_PATH>
sudo ./scripts/setup-gaelsin-world.sh
docker compose up -d luanti-gaelsin discord-notifier-gaelsin
```

`setup-gaelsin-world.sh` crea `server/worlds/gaelsin/` con un `world.mt` fresco y hace
`chown 1000:1000`. El mapa se genera desde el seed al arrancar. Aborta si el directorio
ya existe.

### Reset (regenerar desde cero)

```bash
sudo ./scripts/reset-gaelsin.sh
```

Detiene los containers, mueve el mundo actual a `gaelsin_DESTROYED_<timestamp>` como
backup, recrea el `world.mt` fresco y reinicia. El mapa se regenera desde el seed.

### Firewall

El puerto **30002/UDP** ya estaba abierto del antiguo Infierno (Oracle Cloud security
list + iptables host). Si no lo estuviera:

```bash
sudo iptables -I INPUT -p udp --dport 30002 -j ACCEPT
sudo netfilter-persistent save
```

## Verificación post-deploy

```bash
docker logs --since=2m luanti-gaelsin-server 2>&1 | grep -iE 'error|listening|seed|orehud|xray|protector|wetlands_contact'
```

En el juego (`luanti.gabrielpantoja.cl:30002`):
- Mundo nuevo (no es el viejo Infierno).
- Supervivencia: sin vuelo, sin inventario creativo.
- Jugador nuevo: solo `interact, shout` (`/privs`).
- Tras recibir el privilegio `orehud`, `/orehud` muestra los minerales cercanos.
- Tras recibir el privilegio `xray`, `/xray` vuelve invisible la piedra y similares
  en un radio de 6 nodos.
- PvP activo; creepers ausentes; mobs hostiles de noche.
- `/gabo <mensaje>` envía un mensaje al admin por Telegram (si `wetlands_contact.conf`
  está configurado con token real).
- Protección de áreas: colocar bloque protector con `/protector place` (requiere
  `interact`). Click derecho sobre el bloque muestra el área y permite agregar miembros.
- Notificación Discord con label `GAELSIN ⚔️`.

## Coordenadas importantes

| Lugar | Coordenadas | Estado |
|-------|-------------|--------|
| Spawn actual | `293.6, 21.5, 71.8` | Activo (desde 2026-07-08) |
| Casa del admin (spawn histórico) | `313, 23, 86` | Archivado |
| Spawn original del mundo | `0, 15, 0` | Archivado |

> Para arquitectura, pitfalls de VoxeLibre, texturas y comandos, la fuente única de
> verdad es **[`AGENTS.md`](../../AGENTS.md)** en la raíz del repo.
