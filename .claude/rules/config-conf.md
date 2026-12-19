---
paths:
  - "server/config/**"
---

# Configuración de mundos

- **`world.mt` es el gate**: un mod carga solo si `server/worlds/<mundo>/world.mt` (VPS,
  gitignored) dice `load_mod_X = true`. El `.conf` solo documenta la intención, y una línea
  explícita en `world.mt` gana: `.conf = false` no apaga nada. Editar siempre ambos.
- **Sin comentarios inline**: en `clave = 15  # nota` el valor es toda la cadena y el mod cae
  a su valor por defecto. El comentario va en su propia línea, arriba.
- `server/config/world-mt/<mundo>.world.mt` es un espejo de solo lectura. No se edita: se
  cambia en el VPS y se corre `set -a; source .env; set +a; ./scripts/sync-world-mt.sh <mundo>`.
- Los `.conf` no se editan en el VPS (el próximo pull los pisa).
- Los `mg_*` quedan congelados en `map_meta.txt` al crear el mundo.
- Detalle: `docs/00-SHARED/config/01-CONFIGURATION_HIERARCHY.md`.
