# Mundo "67" — Supervivencia Mineclonia (puerto 30002)

Desde el **2026-12-17** el puerto 30002 sirve "67", un mundo de **supervivencia** sobre el
juego **Mineclonia** (fork de VoxeLibre fiel a Minecraft — **no** es VoxeLibre), generado
desde la semilla **`apple`**. Reemplaza a GAELSIN (VoxeLibre, ver `docs/03-GAELSIN-30002/`),
cuyo mundo quedó archivado en el VPS como `server/worlds/gaelsin_OLD-20261217`.

| Item | Valor |
|---|---|
| Puerto público | **30002/UDP** |
| Container | `luanti-67-server` (+ `luanti-discord-notifier-67`) |
| Config | `server/config/luanti-67.conf` |
| Juego | `server/games/mineclonia/` (compartido con Plano, 30004) |
| Mundo | `server/worlds/67/` (gitignored, solo en el VPS) |
| Mapgen | `v7`, `fixed_map_seed = apple` (congelados en `map_meta.txt` al crear el mundo) |
| Modo | supervivencia normal: daño, hambre, mobs hostiles de noche, PvP, fuego y TNT activos |
| Privilegios nuevos | `default_privs = interact,shout` (en Mineclonia `default_privs` sí funciona) |
| Mods custom | `wetlands_mundos`, `wetlands_mineclonia_fixes`, `wetlands_contact` (`/gabo`), `valdivia_aviso_entrada`, `wetlands_rollback_flush` |
| Rollback | activo: `/rollback_check`, `/rollback` (privilegio `rollback`); `./scripts/check-rollback.sh 67` en el VPS |

## Por qué v7 y no `singlenode`

En Mineclonia, `mg_name = singlenode` activa `mcl_levelgen` (terreno calcado de Minecraft, en
Lua, más pesado). El mundo `world16` que corrió en 30004 usaba `v7` y anduvo bien en el ARM del
VPS, así que se repite. Para terreno Minecraft-fiel habría que recrear el mundo con
`mg_name = singlenode` (los `mg_*` solo cuentan al crear el mundo).

## Crear / recrear el mundo (en el VPS)

```bash
cd <PROJECT_PATH>
sudo CONTACT_FROM=gaelsin_OLD-20261217 ./scripts/setup-mineclonia-world.sh 67
docker compose up -d luanti-67 discord-notifier-67
docker logs --since=3m luanti-67-server 2>&1 | grep -iE 'error|warning|not available'
sudo grep -E '^(mg_name|seed)' server/worlds/67/map_meta.txt
```

El script escribe `world.mt` (sin él, Luanti ignora el bind mount y arranca en su mundo
interno) y copia el `wetlands_contact.conf` (token de `/gabo`) ajustando `world_name`/`world_id`.
Para recrear: `docker compose stop luanti-67`, `sudo mv server/worlds/67 server/worlds/67_OLD-<fecha>`
y repetir.

## Spawn

Sin `static_spawnpoint`: Mineclonia elige un punto seguro. Cuando haya zona de spawn, fijarlo
en `luanti-67.conf` con coordenadas tomadas en el juego.
