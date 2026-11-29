# Proyecto CTF — Capture The Flag (rubenwardy)

> **Historia:** CTF corrió en el 30003 hasta 2026-09-13, fue reemplazado por "Plano"
> (Mineclonia flat) y **volvió el 2026-11-15** con Luanti 5.18.0, juego en commit
> `a6c61f7` (2026-11-05), clonado con
> `git clone --recursive --depth 1 --shallow-submodules` (~164 MB).
> `server/games` es de UID 1000 en el VPS: clonar en `/tmp` y mover con `sudo mv`.
> `docker-compose.yml` pasa `--gameid capturetheflag` en `CLI_ARGS`.
>
> Para actualizar el juego: `cd server/games/capturetheflag && sudo git pull --recurse-submodules`
> (con el dueño que corresponda) y reiniciar `luanti-ctf`.

Cuarto mundo del servidor Wetlands: el juego **Capture The Flag** de rubenwardy
(`MT-CTF/capturetheflag`). **No usa VoxeLibre** — es un juego independiente de Luanti con
su propio mapa, armas, mecánicas de banderas y rondas. Swords, guns, grenades,_capture the flag.

## Resumen

| Item | Valor |
|---|---|
| Puerto público | **30003/UDP** |
| Container | `luanti-ctf-server` |
| Config | `server/config/luanti-ctf.conf` |
| Juego | `server/games/capturetheflag/` (clonado desde GitHub con `--recursive`) |
| Mundo | `server/worlds/ctf/` (gitignored, se crea en el VPS) |
| Mapgen | `singlenode` + `backend = dummy` (recomendado para servidores públicos) |
| Fuente | https://github.com/MT-CTF/capturetheflag |
| Notifier Discord | `discord-notifier-ctf` (label `CTF ⚔️`) |

## Instalación del juego

El juego se clona desde GitHub con submodules:

```bash
git clone --recursive https://github.com/MT-CTF/capturetheflag.git server/games/capturetheflag
```

> ⚠️ El `--recursive` es obligatorio: el juego usa submodules. Sin eso faltan mods internos.

También se puede descargar desde ContentDB (`content.luanti.org/packages/rubenwardy/capturetheflag`),
pero la versión git siempre está más actualizada.

## Copia local para pruebas

El juego vive en `server/games/capturetheflag/` (ignorado por git). Para traer la misma
versión que corre en producción:

```bash
ssh <VPS_USER>@<VPS_IP> "cd <PROJECT_PATH>/server/games && sudo tar --exclude=.git -cz capturetheflag" \
    | tar -xz -C server/games
```

## Cómo funciona

- Mapa generado con `singlenode` (sin terreno por defecto); el juego genera su propio terreno.
- `backend = dummy` — no escribe mapa a disco (recomendado para servidores públicos, más rápido).
- `enable_damage = true`, `creative_mode = false`.
- Rondas automáticas: cuando todos los jugadores entran, empieza una ronda.
- Armas incluidas: swords, guns, grenades, y más.
- Dos equipos capturan la bandera del otro.

## Configuración del mundo

### `world.mt`

```
gameid = capturetheflag
backend = dummy
```

### `luanti-ctf.conf`

```conf
gameid = capturetheflag
mg_name = singlenode
enable_damage = true
creative_mode = false
```

## Deploy (primera vez)

### 1. Clonar el juego en el VPS

```bash
ssh <VPS_USER>@<VPS_IP> "cd <PROJECT_PATH> && \
    git clone --recursive https://github.com/MT-CTF/capturetheflag.git \
    server/games/capturetheflag"
```

### 2. Crear el mundo

```bash
ssh <VPS_USER>@<VPS_IP> "mkdir -p <PROJECT_PATH>/server/worlds/ctf && \
cat > <PROJECT_PATH>/server/worlds/ctf/world.mt <<'EOF'
gameid = capturetheflag
backend = dummy
EOF"

ssh <VPS_USER>@<VPS_IP> "sudo chown -R 1000:1000 <PROJECT_PATH>/server/worlds/ctf"
```

### 3. Puerto 30003/UDP

**a) Oracle Cloud Security List** (consola web):
- Source CIDR: `0.0.0.0/0`
- IP Protocol: `UDP`
- Destination Port Range: `30003`
- Description: `Luanti CTF`

**b) Firewall del host:**
```bash
ssh <VPS_USER>@<VPS_IP> "sudo ufw allow 30003/udp"
```

### 4. Levantar containers

```bash
ssh <VPS_USER>@<VPS_IP> "cd <PROJECT_PATH> && \
    docker compose up -d luanti-ctf discord-notifier-ctf"
```

### 5. Verificar

```bash
ssh <VPS_USER>@<VPS_IP> "docker logs --since=2m luanti-ctf-server 2>&1 | \
    grep -iE 'error|warning|listening|capturetheflag'"
```

Conectarse a `luanti.gabrielpantoja.cl:30003`. Debería empezar una ronda automáticamente.

## Bots para jugar solo (`wetlands_ctf_bots`, 2026-11-15)

Con uno o dos jugadores el CTF queda vacío, así que hay bots: al entrar aparece un
menú para elegir rivales y compañeros (0–10), dificultad y si usan pistola; `/bots` lo
reabre y `/bots off` los apaga. Con bots activos la rotación usa solo mapas abiertos.
Detalle en `server/mods/wetlands_ctf_bots/README.md`; pendientes en
[`ROADMAP.md`](ROADMAP.md).

Activación: `load_mod_wetlands_ctf_bots = true` en `luanti-ctf.conf` **y** en
`server/worlds/ctf/world.mt` del VPS.

## Archivos del proyecto

| Archivo | Rol |
|---|---|
| `server/games/capturetheflag/` | Juego CTF de rubenwardy (clonado con `--recursive`) |
| `server/config/luanti-ctf.conf` | Config del mundo |
| `docker-compose.yml` | Servicios `luanti-ctf` + `discord-notifier-ctf` |
| `server/worlds/ctf/world.mt` | Compuerta del mundo (se crea en el VPS) |
| `server/mods/wetlands_ctf_bots/` | Bots rivales/compañeros (menú al entrar, `/bots`) |
