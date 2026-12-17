# Plano — Mundo plano creativo Mineclonia (puerto 30004)

Desde el **2026-12-17** el puerto 30004 sirve **Plano**: un mundo Mineclonia **totalmente
plano**, en **modo creativo sin daño**, pensado para construir. Reemplaza al mundo Mineclonia de
supervivencia (`world16`, ver `docs/05-MINECLONIA-30004/`), archivado en el VPS como
`server/worlds/mineclonia_OLD-20261217`.

Es la misma receta del Plano que corrió en el 30003 entre 2026-09-13 y 2026-11-15
(`docs/04-PLANO-30003/index.md` explica cada ajuste del mapgen), con una corrección:
**sin aldeas**.

| Item | Valor |
|---|---|
| Puerto público | **30004/UDP** |
| Container | `luanti-plano-server` (+ `luanti-discord-notifier-plano`) |
| Config | `server/config/luanti-plano.conf` |
| Juego | `server/games/mineclonia/` (compartido con 67, 30002) |
| Mundo | `server/worlds/plano/` (gitignored, solo en el VPS; mundo nuevo, vacío) |
| Mapgen | `flat`, suelo en `y = 8`, bioma único `Plains`, sin cuevas/decoraciones/minerales, ersatz off |
| Spawn | `0,10,0` |
| Modo | creativo, sin daño, sin mobs, sin fuego ni TNT; `default_privs = interact,shout,teleport,fly,fast` |
| Mods custom | `wetlands_mundos`, `wetlands_mineclonia_fixes`, `wetlands_contact` (`/gabo`), `valdivia_aviso_entrada` |

## Las mini aldeas del Plano anterior (y cómo se evitan)

El Plano del 30003 salió con pequeñas aldeas sobre el pasto. Causa: con
`mcl_levelgen_enable_ersatz = false`, `mcl_villages` registra su generador clásico
(`server/games/mineclonia/mods/MAPGEN/mcl_villages/init.lua`, vía
`mcl_mapgen_core.register_generator`). Ese generador **no** es una decoración del motor, así que
`nodecorations` no lo frena. Se apaga con:

```conf
mcl_villages_village_chance = 0
```

Este ajuste se lee en cada arranque (no se congela en `map_meta.txt`), así que debe quedarse en
el `.conf`. Las demás estructuras de `mcl_structures` (cabañas, templos, pozos, etc.) se
registran como decoraciones y ya quedan fuera por `nodecorations`.

## Crear / recrear el mundo (en el VPS)

```bash
cd <PROJECT_PATH>
sudo CONTACT_FROM=mineclonia_OLD-20261217 ./scripts/setup-mineclonia-world.sh plano
docker compose up -d luanti-plano discord-notifier-plano
docker logs --since=3m luanti-plano-server 2>&1 | grep -iE 'error|warning|not available'
sudo grep -E 'mg_name|mgflat|mg_flags|np_heat|np_humidity' server/worlds/plano/map_meta.txt
```

Los `mg_*` solo cuentan al crear el mundo. Para cambiarlos: `docker compose stop luanti-plano`,
`sudo mv server/worlds/plano server/worlds/plano_OLD-<fecha>`, repetir el setup.

Troubleshooting del mapgen plano: tabla al final de `docs/04-PLANO-30003/index.md`.
