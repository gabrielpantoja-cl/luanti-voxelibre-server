---
name: new-mod
description: "Crear un mod nuevo o adoptar uno de terceros (mod.conf, init.lua, .conf del mundo y world.mt). Usar cuando Gabriel diga \"hazme un mod de...\" o \"instala este mod de ContentDB\"."
argument-hint: "<nombre_mod | url> [mundo]"
---

# Mod nuevo: $ARGUMENTS

Preguntar el mundo si no está dicho; define el juego (VoxeLibre en original y valdivia,
Mineclonia en 67 y plano) y el archivo `server/config/luanti-<mundo>.conf`.

## Desde cero

`server/mods/<nombre>/mod.conf`:

```ini
name = <nombre>
title = <Título>
description = <qué hace>
optional_depends = mcl_core
```

`init.lua`:

```lua
local modname = minetest.get_current_modname()

-- lógica

minetest.log("warning", "[" .. modname .. "] Loaded successfully")
```

## De terceros

1. Verificar licencia redistribuible, sin `depends` a `default` o `mcl_sounds`, prefijos únicos.
2. `git clone --depth 1 <url> server/mods/<nombre>` y quitar su `.git`
   (`find server/mods/<nombre>/.git -delete`).
3. Auditar `init.lua`, `mod.conf` y `textures/`. Grupos de Minetest Game (`choppy`) no calzan
   con las herramientas de supervivencia (`handy`, `pickaxey`).

## Después

1. `load_mod_<nombre> = true` en el `.conf` del mundo, con comentario en línea aparte
   (qué agrega, origen, licencia).
2. Skill `validar-mod`.
3. Commit; el despliegue y el `world.mt` del VPS (`server/worlds/<mundo>/world.mt`) los hace
   Gabriel con `/deploy` y `/activar-mod`.
