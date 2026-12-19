---
paths:
  - "server/mods/**/*.lua"
  - "server/mods/**/mod.conf"
---

# Compatibilidad VoxeLibre

Antes de escribir código de mobs, VoxelManip, daño o formspecs, leer
`docs/00-SHARED/mods/VOXELIBRE_PITFALLS.md`.

## Nombres

`default:stick` → `mcl_core:stick`, `default:book` → `mcl_books:book`, `farming:wheat` →
`mcl_farming:wheat_item`. La grafía de VoxeLibre no se adivina (`mcl_core:stonebrick`,
`xpanes:bar_flat`, `mcl_signs:wall_sign_oak`, `mobs_mc:zombie`): buscar en
`server/games/mineclone2/` antes de escribir cualquier nombre.

## mod.conf

`optional_depends`, nunca `depends`. Nunca `mcl_sounds`.

## mcl_mobs

- `hp_min`/`hp_max` dentro de `initial_properties`; `do_punch`, no `on_punch`.
- Inmortal: `self.object:set_armor_groups({immortal = 1})` en `on_activate`.
- Movimiento propio (`walk_chance = 0` + `do_custom`): `jump = false`, `return false` en
  `do_custom`, memoizar rangos de `set_animation`.

## Tumban el servidor (`AsyncErr`)

- Vectores incompletos (Luanti 5.18): dar siempre `x`, `y`[, `z`].
- `player:set_hp(hp, {type = "punch"})` sin `object`: usar `{type = "set_hp", from = "<mod>"}`.
- `minetest.get_content_id()` de un nodo desconocido: resolver en `register_on_mods_loaded`
  con fallback y `pcall`.

## Otras trampas

- VoxelManip no corre `on_construct`: cofres y carteles con `set_node` tras `write_to_map`.
  Los respaldos de regiones guardan nombres de nodo y `param2`, nunca content IDs.
- `diggable = false` se ignora: indestructible = `groups = {unbreakable = 1,
  indestructible = 1, unmovable_by_piston = 1}` + `can_dig = false` + `on_blast` vacío.
- Mods renombrados dejan entidades huérfanas: registrar `":mod_viejo:entidad"` que se reemplace.
- `default_privs` se ignora: editar `PRIVS` en `wetlands_newplayer`.
