-- ============================================================================
-- valdivia_gamer / consola.lua  (antes el init.lua de wetlands_snes)
--
-- La consola retro: un nodo que al hacer click derecho abre el menu de juegos
-- del framework arcade (arcade/arcade.lua), mas el control de mano y los
-- comandos /arcade y /snes. Los juegos se cargan en init.lua.
-- ============================================================================

local modname = minetest.get_current_modname()
local arcade  = valdivia_gamer.arcade

-- Las consolas y controles ya colocados en Valdivia se llamaban wetlands_snes:*.
-- El alias solo actua porque wetlands_snes ya no se carga.
minetest.register_alias("wetlands_snes:console",    modname .. ":console")
minetest.register_alias("wetlands_snes:controller", modname .. ":controller")

-- ============================================================
-- NODO: Consola retro
-- ============================================================

minetest.register_node(modname .. ":console", {
    description = "Consola Retro (10 juegos)",
    _doc_items_longdesc = "Una consola de los anios 90. Click derecho para " ..
        "jugar Claudio, la Carrera Claudio, Snake, Tetris, Breakout, Pong, 2048, " ..
        "Memoria, Atrapa al Topo y la Trivia de Valdivia.",
    tiles = {
        "wetlands_snes_top.png",
        "wetlands_snes_bottom.png",
        "wetlands_snes_side.png",
        "wetlands_snes_side.png",
        "wetlands_snes_back.png",
        "wetlands_snes_front.png",
    },
    drawtype   = "nodebox",
    paramtype  = "light",
    paramtype2 = "facedir",
    node_box = {
        type  = "fixed",
        fixed = {
            { -0.5, -0.5, -0.25, 0.5, -0.08, 0.38 },   -- cuerpo plano
            { -0.13, -0.08, 0.05, 0.13, 0.22, 0.20 },  -- ranura cartucho
        },
    },
    selection_box = {
        type  = "fixed",
        fixed = { -0.5, -0.5, -0.25, 0.5, 0.22, 0.38 },
    },
    groups = {
        cracky                  = 2,
        oddly_breakable_by_hand = 1,
        handy                   = 1,
    },
    light_source          = 2,
    _mcl_blast_resistance = 3,
    _mcl_hardness         = 2,
    on_rightclick = function(pos, node, player, itemstack)
        if player and player:is_player() then
            arcade.show_menu(player:get_player_name())
        end
        return itemstack
    end,
})

-- ============================================================
-- ITEM: Control (abre el menu desde cualquier parte)
-- ============================================================

minetest.register_craftitem(modname .. ":controller", {
    description     = "Control Retro (usalo para abrir el menu)",
    inventory_image = "wetlands_snes_controller.png",
    on_use = function(itemstack, user)
        if user and user:is_player() then
            arcade.show_menu(user:get_player_name())
        end
        return itemstack
    end,
    on_place = function(itemstack, user)
        if user and user:is_player() then
            arcade.show_menu(user:get_player_name())
        end
        return itemstack
    end,
})

-- ============================================================
-- COMANDOS
-- ============================================================

minetest.register_chatcommand("arcade", {
    params      = "[salir]",
    description = "Abre la consola retro (o sale del juego actual)",
    func = function(name, param)
        if not minetest.get_player_by_name(name) then
            return false, "No estas conectado."
        end
        if param == "salir" then
            arcade.power_off(name)
            return true, "Consola apagada."
        end
        local s = arcade.session(name)
        if s and s.locked then
            -- En pleno juego: /arcade lleva al menu (sale del juego).
            arcade.stop(name)
            return true
        end
        arcade.show_menu(name)
        return true
    end,
})

minetest.register_chatcommand("snes", {
    description = "Alias de /arcade",
    func = function(name, param)
        return minetest.registered_chatcommands["arcade"].func(name, param)
    end,
})

-- ============================================================
-- RECETAS
-- ============================================================

if minetest.get_modpath("mcl_core") then
    minetest.register_craft({
        output = modname .. ":console",
        recipe = {
            { "mcl_core:iron_ingot", "mcl_core:stone",      "mcl_core:iron_ingot" },
            { "mcl_core:stone",      "mcl_core:stone",      "mcl_core:stone"      },
            { "mcl_core:iron_ingot", "mcl_core:iron_ingot", "mcl_core:iron_ingot" },
        },
    })
    minetest.register_craft({
        output = modname .. ":controller 2",
        recipe = {
            { "mcl_core:iron_ingot", "mcl_core:stone", "mcl_core:iron_ingot" },
            { "mcl_core:iron_ingot", "",               "mcl_core:iron_ingot" },
        },
    })
end
