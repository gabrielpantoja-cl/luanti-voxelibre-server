-- ============================================================================
-- valdivia_gamer / ranking.lua
-- Tablero de records para la pared de la Sala Gamer. Pasando el mouse muestra
-- los lideres (Claudio, Carrera Claudio y la mejor vuelta de cada pista de
-- autos); click derecho abre la tabla completa de la consola.
-- ============================================================================

local modname = minetest.get_current_modname()
local arcade  = valdivia_gamer.arcade

local REFRESH = 30   -- segundos entre actualizaciones del texto

local function top_line(game_id, n)
    local list = arcade.get_scores(game_id)
    if #list == 0 then return "  (sin jugadas todavia)" end
    local parts = {}
    for i = 1, math.min(n, #list) do
        parts[#parts + 1] = i .. ". " .. list[i].name .. " " .. arcade.fmt(game_id, list[i].score)
    end
    return "  " .. table.concat(parts, "   ")
end

local function build_text()
    local lines = { "RECORDS DE LA SALA GAMER", "" }
    for _, id in ipairs({ "claudio", "claudio_carrera" }) do
        if arcade.games[id] then
            lines[#lines + 1] = arcade.games[id].title
            lines[#lines + 1] = top_line(id, 3)
        end
    end
    -- Carreras de autos (si el modulo esta cargado y hay pistas)
    local car = valdivia_gamer.carreras
    if car then
        for _, pista in ipairs(car.lista_pistas()) do
            local best = car.mejor_tiempo(pista)
            lines[#lines + 1] = "Autos - " .. pista .. ": " ..
                (best and (best.name .. " " .. car.fmt(best.t)) or "sin tiempos")
        end
    end
    lines[#lines + 1] = ""
    lines[#lines + 1] = "(click derecho: tabla completa)"
    return table.concat(lines, "\n")
end

local function refresh(pos)
    minetest.get_meta(pos):set_string("infotext", build_text())
end

minetest.register_node(modname .. ":tablero", {
    description = "Tablero de Records (Sala Gamer)",
    _doc_items_longdesc = "Muestra los records de los juegos de la Sala Gamer.",
    tiles = {
        modname .. "_tablero_side.png", modname .. "_tablero_side.png",
        modname .. "_tablero_side.png", modname .. "_tablero_side.png",
        modname .. "_tablero_side.png", modname .. "_tablero_front.png",
    },
    inventory_image = modname .. "_tablero_front.png",
    drawtype   = "nodebox",
    paramtype  = "light",
    paramtype2 = "facedir",
    light_source = 4,
    node_box = {
        type  = "fixed",
        fixed = { -0.5, -0.5, 0.375, 0.5, 0.5, 0.5 },   -- placa contra la pared
    },
    groups = { handy = 1, cracky = 2, oddly_breakable_by_hand = 1, deco_block = 1 },
    is_ground_content     = false,
    _mcl_blast_resistance = 3,
    _mcl_hardness         = 1,

    on_construct = function(pos)
        refresh(pos)
        minetest.get_node_timer(pos):start(REFRESH)
    end,
    on_timer = function(pos)
        refresh(pos)
        return true
    end,
    on_rightclick = function(pos, node, player, itemstack)
        refresh(pos)
        if player and player:is_player() then
            arcade.show_scores(player:get_player_name())
        end
        return itemstack
    end,
})

-- Los timers se guardan con el mapa, pero un tablero puesto con WorldEdit no
-- corre on_construct: esto lo deja andando la primera vez que carga.
minetest.register_lbm({
    label             = "Arranca el timer de los tableros de records",
    name              = modname .. ":tablero_timer",
    nodenames         = { modname .. ":tablero" },
    run_at_every_load = true,
    action = function(pos)
        local timer = minetest.get_node_timer(pos)
        if not timer:is_started() then timer:start(REFRESH) end
        refresh(pos)
    end,
})

if minetest.get_modpath("mcl_core") then
    minetest.register_craft({
        output = modname .. ":tablero",
        recipe = {
            { "mcl_core:goldblock", "mcl_core:glass", "mcl_core:goldblock" },
            { "group:wood",         "group:wood",     "group:wood"         },
        },
    })
end
