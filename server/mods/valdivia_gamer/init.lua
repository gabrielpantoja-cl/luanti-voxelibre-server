-- ============================================================================
-- valdivia_gamer - Todos los videojuegos de Valdivia (30001) en un solo mod
--
-- Reune lo que antes eran mods sueltos (wetlands_snes, valdivia_juegos_muerte,
-- chess, broom_racing) mas Claudio's Game portado desde games.gabrielpantoja.cl.
--
-- Modulos (cada uno se apaga con `valdivia_gamer_<modulo> = false` en el .conf
-- del mundo, en una linea propia, sin comentario al final):
--   arcade         framework + 10 juegos (arcade/), consola, maquinas, records
--   juegos_muerte  laberinto con zombies y premio (/juegos_muerte, admin)
--   ajedrez        tablero grande de ajedrez (chess/, GPL-3 de LissoBone)
--   carreras       carreras de autos con largada, checkpoints y tiempos
--
-- API global: valdivia_gamer.arcade (ver arcade/arcade.lua).
-- ============================================================================

local modname = minetest.get_current_modname()
local modpath = minetest.get_modpath(modname)

valdivia_gamer = { modpath = modpath }

local function enabled(modulo)
    return minetest.settings:get_bool(modname .. "_" .. modulo, true)
end

local cargados = {}

local function cargar(modulo, fn)
    if not enabled(modulo) then return end
    local ok, err = pcall(fn)
    if ok then
        cargados[#cargados + 1] = modulo
    else
        minetest.log("error", "[" .. modname .. "] modulo " .. modulo ..
            " fallo al cargar: " .. tostring(err))
    end
end

-- Arcade: framework, juegos (el orden define el menu), nodos y records.
cargar("arcade", function()
    valdivia_gamer.arcade = dofile(modpath .. "/arcade/arcade.lua")
    valdivia_gamer.claudio_core = dofile(modpath .. "/claudio/core.lua")
    for _, game in ipairs({
        "claudio", "claudio_carrera",
        "snake", "tetris", "breakout", "pong",
        "dosmil", "memoria", "topo", "trivia",
    }) do
        dofile(modpath .. "/arcade/games/" .. game .. ".lua")
    end
    dofile(modpath .. "/consola.lua")
    dofile(modpath .. "/maquinas.lua")
    dofile(modpath .. "/ranking.lua")
end)

cargar("juegos_muerte", function()
    dofile(modpath .. "/juegos_muerte.lua")
end)

cargar("ajedrez", function()
    dofile(modpath .. "/chess/init.lua")
end)

cargar("carreras", function()
    dofile(modpath .. "/carreras.lua")
end)

minetest.log("warning", "[" .. modname .. "] cargado: " ..
    table.concat(cargados, ", ") ..
    (valdivia_gamer.arcade and (" (" .. #valdivia_gamer.arcade.order .. " juegos)") or ""))
