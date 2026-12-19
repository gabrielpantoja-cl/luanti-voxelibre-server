---
paths:
  - "server/mods/valdivia_*/**"
  - "server/config/luanti-valdivia.conf"
  - "docs/02-VALDIVIA-30001/**"
  - "scripts/*valdivia*"
  - "scripts/remap-*.py"
  - "scripts/fix-*.py"
---

# Valdivia (30001)

- `singlenode` con `map.sqlite` pregenerado (~480 MB, fuera de git). Sin mobs.
- **Nunca mutar `map.sqlite` en vivo**: `docker compose stop luanti-valdivia`, editar con
  `sudo` manteniendo owner `1000:1000`, reiniciar. Primero una pasada de solo lectura para
  confirmar el nombre exacto del nodo; patrón en `scripts/remap-*.py` y `scripts/fix-*.py`.
- Coordenadas reales: ancla Plaza de la República, juego `(3766, -3249)` ↔
  `(-39.81422, -73.24589)`, 1 nodo = 1 m, `+X` este, `+Z` norte (precisión ~5 m). No calibrar
  con las coordenadas marcadas `~` de `current.md` (erradas ~2,8 km).
- No dejar copias `.sqlite` dentro de `server/worlds/` (inflan cada respaldo).
- Skins de NPCs: `server/skins/skins.json` es la fuente única.
- Qué hace cada mod: `docs/00-SHARED/mods/WORLD_SPECIFIC_MODS.md`.
