-- ============================================================================
-- valdivia_gamer / maquinas.lua
-- Maquinas arcade de pie (2 nodos de alto) para la Sala Gamer del Hotel Dreams.
-- Se coloca la parte de abajo y la de arriba aparece sola; romper cualquiera
-- de las dos quita la maquina entera. Click derecho = menu de la consola.
-- ============================================================================

local modname = minetest.get_current_modname()
local arcade  = valdivia_gamer.arcade

local VARIANTES = {
    { id = "claudio", nombre = "Claudio",  dye = "mcl_dye:orange" },
    { id = "azul",    nombre = "Azul",     dye = "mcl_dye:blue"   },
    { id = "rosa",    nombre = "Rosada",   dye = "mcl_dye:pink"   },
}

local function tex(v, parte)
    return modname .. "_maq_" .. v.id .. "_" .. parte .. ".png"
end

local function abrir(pos, node, player, itemstack)
    if player and player:is_player() then
        arcade.show_menu(player:get_player_name())
    end
    return itemstack
end

local GROUPS = {
    handy = 1, cracky = 2, oddly_breakable_by_hand = 1,
    deco_block = 1,
}

for _, v in ipairs(VARIANTES) do
    local base = modname .. ":maquina_" .. v.id
    local top  = base .. "_arriba"

    minetest.register_node(base, {
        description = "Maquina Arcade " .. v.nombre .. " (10 juegos)",
        _doc_items_longdesc = "Maquina arcade de la Sala Gamer. Click derecho para jugar.",
        tiles = {
            tex(v, "side"), tex(v, "side"), tex(v, "side"),
            tex(v, "side"), modname .. "_maq_back.png", tex(v, "panel"),
        },
        inventory_image = tex(v, "inv"),
        wield_image     = tex(v, "inv"),
        drawtype   = "nodebox",
        paramtype  = "light",
        paramtype2 = "facedir",
        node_box = {
            type  = "fixed",
            fixed = {
                { -0.45, -0.5,  -0.30, 0.45, 0.5,  0.45 },   -- mueble
                { -0.45,  0.15, -0.50, 0.45, 0.35, -0.30 },  -- panel de botones
            },
        },
        groups = GROUPS,
        is_ground_content     = false,
        _mcl_blast_resistance = 3,
        _mcl_hardness         = 1.5,
        on_rightclick = abrir,

        after_place_node = function(pos, placer, itemstack)
            local above = { x = pos.x, y = pos.y + 1, z = pos.z }
            local name  = placer and placer:get_player_name() or ""
            local an    = minetest.get_node(above)
            local adef  = minetest.registered_nodes[an.name]
            if not (adef and adef.buildable_to) or minetest.is_protected(above, name) then
                minetest.remove_node(pos)
                minetest.chat_send_player(name, "La maquina necesita 2 bloques libres de alto.")
                return true   -- no consume el item
            end
            minetest.set_node(above, { name = top, param2 = minetest.get_node(pos).param2 })
        end,

        after_destruct = function(pos)
            local above = { x = pos.x, y = pos.y + 1, z = pos.z }
            if minetest.get_node(above).name == top then
                minetest.remove_node(above)
            end
        end,
    })

    minetest.register_node(top, {
        description = "Maquina Arcade " .. v.nombre .. " (pantalla)",
        tiles = {
            tex(v, "top"), tex(v, "side"), tex(v, "side"),
            tex(v, "side"), modname .. "_maq_back.png", tex(v, "screen"),
        },
        drawtype   = "nodebox",
        paramtype  = "light",
        paramtype2 = "facedir",
        light_source = 5,
        node_box = {
            type  = "fixed",
            fixed = {
                { -0.45, -0.5, -0.20, 0.45, 0.30, 0.45 },   -- pantalla
                { -0.45,  0.30, -0.40, 0.45, 0.5,  0.45 },  -- marquesina
            },
        },
        groups = { handy = 1, cracky = 2, not_in_creative_inventory = 1 },
        drop   = base,
        is_ground_content     = false,
        _mcl_blast_resistance = 3,
        _mcl_hardness         = 1.5,
        on_rightclick = abrir,

        after_destruct = function(pos)
            local below = { x = pos.x, y = pos.y - 1, z = pos.z }
            if minetest.get_node(below).name == base then
                minetest.remove_node(below)
            end
        end,
    })

    if minetest.get_modpath("mcl_core") and minetest.get_modpath("mcl_dye") then
        minetest.register_craft({
            output = base,
            recipe = {
                { "mcl_core:iron_ingot", "mcl_core:glass",      "mcl_core:iron_ingot" },
                { "mcl_core:iron_ingot", modname .. ":console", "mcl_core:iron_ingot" },
                { "mcl_core:iron_ingot", v.dye,                 "mcl_core:iron_ingot" },
            },
        })
    end
end
