---
paths:
  - "server/mods/**/*.lua"
---

# Estilo Lua de los mods

- Empezar con `local modname = minetest.get_current_modname()`; variables `local`.
- Cerrar con un log de carga a nivel `"warning"` (con `"action"` no aparece en `docker logs`,
  porque los mundos corren con `debug_log_level = warning`).
- Directorios y funciones en `snake_case`, constantes en `UPPER_SNAKE_CASE`, globales con el
  prefijo del mod.
- Contenido para niños de 7+: sin violencia ni nada explícito; textos al jugador en español
  (excepción: `wetlands_contact`, en inglés con `locale/*.es.tr`).
- Validar sintaxis con `luac -p` (local es 5.5, Luanti usa LuaJIT/5.1: no valida APIs).
