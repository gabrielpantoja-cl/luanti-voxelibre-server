---
paths:
  - "server/mods/wetlands_mineclonia_*/**"
  - "server/games/mineclonia/**"
  - "server/config/luanti-67.conf"
  - "server/config/luanti-plano.conf"
  - "server/config/luanti-mundo6.conf"
---

# Mineclonia (mundos 67 y Plano)

- **No es VoxeLibre.** Aunque comparte el prefijo `mcl_`, nombres de nodos y APIs difieren:
  buscar en `server/games/mineclonia/`, nunca en `mineclone2/`.
- 67 (30002): supervivencia, `singlenode` + `mcl_levelgen`, semilla `apple`, PvP, TNT y fuego.
- Plano (30004): flat creativo sin daño, sin aldeas (`mcl_villages_village_chance = 0`).
- Ambos cargan `wetlands_mundos`, `wetlands_mineclonia_fixes`, `wetlands_contact` y
  `valdivia_aviso_entrada`. Parches al juego van en `wetlands_mineclonia_fixes`, no editando
  `server/games/mineclonia/`.
- Un mundo nuevo necesita `world.mt` antes del primer arranque:
  `scripts/setup-mineclonia-world.sh <67|plano>`.
- Detalle: `docs/03-67-30002/README.md`, `docs/05-PLANO-30004/README.md`.
