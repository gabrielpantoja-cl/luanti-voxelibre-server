---
paths:
  - "server/mods/**/mod.conf"
  - "server/config/*.conf"
---

# Estructura de mods

- Cada mod en `server/mods/<nombre>/` tiene `mod.conf` (`name`, `description`,
  `optional_depends`) e `init.lua`.
- Activar o desactivar exige `.conf` (git) **y** `world.mt` en el VPS (skill `activar-mod`).
- Texturas con prefijo propio (`wetlands_npc_*.png`); nunca nombres base de VoxeLibre.
- No tocar los volúmenes de mods en `docker-compose.yml` (reordena IDs de textura y corrompe
  chunks existentes).
- No instalar mods con texturas pesadas (motorboat, biofuel, mobkit) sin probar en local.
- Skin de jugador 64×32, villager 64×64: no son intercambiables. Nunca
  `mobs_mc_zombie.b3d` para humanoides. Skins 64×64 descargadas: `scripts/convert-skin.py`,
  nunca `crop`. Detalle: `docs/00-SHARED/mods/TEXTURES_AND_SKINS.md`.
