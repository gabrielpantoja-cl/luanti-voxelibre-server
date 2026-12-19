---
name: validar-mod
description: "Validar un mod antes de commitear o desplegar: sintaxis, nombres de items y nodos, dependencias, texturas y log de carga. Usar tras crear o modificar un mod, o cuando Gabriel pida \"revisa el mod\" o aparezca \"unknown item\"."
argument-hint: "<mod> [mundo]"
---

# Validar: $ARGUMENTS

No hay tests: esto es lo verificable sin servidor.

1. Sintaxis: `for f in $(find server/mods/<mod> -name '*.lua'); do luac -p "$f"; done`
2. Juego según el mundo: `server/games/mineclone2/` (original, valdivia),
   `server/games/mineclonia/` (67, plano); CTF usa un juego que no está en git.
3. Nombres: extraer cada `"mod:nombre"` del código y buscar su registro en ese juego o en
   `server/mods/`. Ningún `default:*` ni `farming:*`.
4. `mod.conf`: sin `depends` ni `mcl_sounds`.
5. Texturas: prefijo del mod, ningún nombre base del juego.
6. Trampas que tumban el servidor: vectores incompletos, `set_hp` con `punch`,
   `get_content_id` sin fallback (`docs/00-SHARED/mods/VOXELIBRE_PITFALLS.md`).
7. Log de carga con `minetest.log("warning", ...)`.
8. Si hay Docker local: `docker compose up -d luanti-server` y
   `docker compose logs --since 2m luanti-server`.

Informar qué se verificó y qué queda por probar en el juego.
