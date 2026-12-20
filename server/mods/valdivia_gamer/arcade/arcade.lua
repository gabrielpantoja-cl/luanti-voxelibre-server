-- ============================================================================
-- valdivia_gamer / arcade/arcade.lua (antes wetlands_snes)
-- Framework compartido de la consola retro.
--
-- Dos tipos de juego:
--   * realtime = true  -> la "pantalla" es una rejilla de elementos HUD tipo
--     image (un elemento por celda, estilo matriz LED). El jugador entra en
--     MODO INMERSIVO: el mundo queda tapado por un fondo opaco, el HUD del
--     mundo se apaga, no puede picar ni colocar, y sus controles (WASD o el
--     joystick tactil, saltar, tocar la pantalla) solo mueven el juego.
--   * realtime = false -> el juego vive en un formspec (turnos, sin prisa).
--
-- Salir: en el PC, E. En cualquier dispositivo, el boton de INVENTARIO abre
-- el menu de la consola (volver, reiniciar, otro juego, apagar). Se usa el
-- inventario porque es el unico boton que el control tactil de Android
-- siempre muestra.
--
-- La rejilla y los textos se dimensionan con get_player_window_information:
-- llenan la pantalla del PC y caben en un celular de 6".
--
-- IMPORTANTE: nunca se generan texturas dinamicas ([combine: o [png:) por
-- frame. El cliente cachea las texturas generadas de forma indefinida y la
-- memoria crece sin limite. En su lugar se intercambian texturas fijas
-- wetlands_snes_px_*.png celda por celda, y solo las que cambiaron.
-- ============================================================================

local modname = minetest.get_current_modname()

local arcade = {
    games    = {},   -- id -> def
    order    = {},   -- ids en orden de menu
    sessions = {},   -- player_name -> session
}

local storage       = minetest.get_mod_storage()
local CELL_TEX      = 16     -- pixeles de las texturas de celda
local MAX_SCORES    = 5      -- entradas guardadas por juego
local DEFAULT_SCALE = 1.4
local MAX_CELL      = 56     -- tope del lado de una celda (unidades HUD)
local Z_BG, Z_CELL, Z_TEXT = 100, 101, 102   -- por encima de los HUD del mundo

-- Paleta de celdas disponibles (ver tools/generate_textures.py)
arcade.PX = {}
for _, c in ipairs({
    "off", "frame", "white", "gray", "red", "orange", "yellow",
    "green", "lime", "cyan", "blue", "purple", "pink", "brown",
}) do
    arcade.PX[c] = "wetlands_snes_px_" .. c .. ".png"
end

-- ============================================================
-- PANTALLA DEL JUGADOR (PC / celular)
-- ============================================================

-- Datos de la ventana del jugador. Sin datos (cliente viejo o recien
-- conectado) se asume un PC 1600x900.
function arcade.view(pname)
    local w = minetest.get_player_window_information and
        minetest.get_player_window_information(pname)
    if not w or not w.size then
        return { known = false, touch = false, hud = 1, g = 1,
                 sw = 1600, sh = 900, fs = { x = 20, y = 11.25 } }
    end
    local hud = (w.real_hud_scaling and w.real_hud_scaling > 0) and w.real_hud_scaling or 1
    local gui = (w.real_gui_scaling and w.real_gui_scaling > 0) and w.real_gui_scaling or hud
    return {
        known = true,
        touch = w.touch_controls == true,
        hud   = hud,
        g     = gui / hud,              -- cuanto mas grande se ve la fuente que el HUD
        sw    = w.size.x / hud,         -- pantalla en unidades HUD
        sh    = w.size.y / hud,
        fs    = w.max_formspec_size or { x = 20, y = 11.25 },
    }
end

-- Textos de controles segun dispositivo. ctl = { pc = "...", touch = "..." }
-- o un string (igual para los dos).
local EXIT_TXT = {
    pc    = "E = salir   I = menu",
    touch = "INVENTARIO = menu / salir",
}

local function pick(s, ctl)
    if type(ctl) == "table" then
        return (s.touch and ctl.touch or ctl.pc) or ""
    end
    return ctl or ""
end

-- Linea de ayuda: controles del juego + como salir.
function arcade.hint_text(s, ctl)
    local txt = pick(s, ctl)
    local exit = s.touch and EXIT_TXT.touch or EXIT_TXT.pc
    return txt ~= "" and (txt .. "   |   " .. exit) or exit
end

-- Fija la linea de ayuda. Llamar solo cuando cambia (no en cada paso).
function arcade.hint(s, ctl)
    if not s.screen then return end
    s.screen:line("hint", arcade.hint_text(s, ctl))
end

-- Palabra para "saltar / accion" segun dispositivo (para textos de juegos).
function arcade.key_jump(s)
    return s.touch and "SALTO" or "ESPACIO"
end

-- ============================================================
-- PUNTAJES ALTOS (mod_storage, compartidos por todo el mundo)
-- ============================================================

function arcade.get_scores(game_id)
    local raw = storage:get_string("hs_" .. game_id)
    if raw == "" then return {} end
    return minetest.deserialize(raw) or {}
end

-- Devuelve la posicion (1..MAX_SCORES) si el puntaje entro al top, o nil.
function arcade.add_score(game_id, pname, score)
    if type(score) ~= "number" or score <= 0 then return nil end
    local list = arcade.get_scores(game_id)
    table.insert(list, { name = pname, score = score })
    local def = arcade.games[game_id]
    if def and def.lower_is_better then
        table.sort(list, function(a, b) return a.score < b.score end)
    else
        table.sort(list, function(a, b) return a.score > b.score end)
    end
    while #list > MAX_SCORES do table.remove(list) end
    storage:set_string("hs_" .. game_id, minetest.serialize(list))
    for i, e in ipairs(list) do
        if e.name == pname and e.score == score then return i end
    end
    return nil
end

-- Puntaje como texto: un juego puede definir format_score (ej. tiempos).
function arcade.fmt(game_id, score)
    local def = arcade.games[game_id]
    if def and def.format_score then return def.format_score(score) end
    return tostring(score)
end

function arcade.best_score(game_id)
    local list = arcade.get_scores(game_id)
    return list[1]
end

-- ============================================================
-- PANTALLA HUD (rejilla de celdas)
-- ============================================================

local Screen = {}
Screen.__index = Screen

local function add_cell(player, scale, x, y)
    return player:hud_add({
        type      = "image",
        position  = { x = 0.5, y = 0.5 },
        alignment = { x = 0,   y = 0   },   -- centrado en position + offset
        offset    = { x = math.floor(x + 0.5), y = math.floor(y + 0.5) },
        scale     = { x = scale, y = scale },
        text      = arcade.PX.off,
        z_index   = Z_CELL,
    })
end

-- size: multiplicador de la fuente del jugador (NO pixeles: 1 = normal).
local function add_text(player, y, color, size)
    return player:hud_add({
        type      = "text",
        position  = { x = 0.5, y = 0.5 },
        alignment = { x = 0,   y = 0   },
        offset    = { x = 0,   y = math.floor(y + 0.5) },
        text      = "",
        number    = color,
        style     = 5,   -- 1 negrita + 4 monoespaciada (look retro)
        -- Luanti 5.18 exige vectores completos (sin y = AsyncErr, se cae el server)
        size      = { x = size or 1, y = 0 },
        z_index   = Z_TEXT,
    })
end

-- Tamanos de texto: en pantallas chicas o tactiles van mas contenidos para
-- dejarle alto a la rejilla, pero nunca bajo 1 (la fuente normal).
local function text_sizes(v)
    if v.touch or v.sh < 520 then
        return { title = 1.3, big = 1.8, status = 1.1, hint = 1 }
    end
    return { title = 1.8, big = 2.4, status = 1.35, hint = 1.1 }
end

-- w, h: celdas de la pantalla principal.
-- opts.panel_w / opts.panel_h: rejilla extra a la derecha (ej. "siguiente
-- pieza" de Tetris), separada por una celda de aire.
-- opts.view: resultado de arcade.view (si no, se calcula).
function arcade.new_screen(player, w, h, opts)
    opts = opts or {}
    local pname = player:get_player_name()
    local v     = opts.view or arcade.view(pname)
    local pw    = opts.panel_w or 0
    local ph    = opts.panel_h or 0
    local ts    = text_sizes(v)

    -- Alto aproximado de una linea de texto en unidades HUD.
    local function lh(size) return math.ceil(16 * size * v.g * 1.3) end
    local top_res = lh(ts.title) + 10
    local bot_res = lh(ts.status) + lh(ts.hint) + 18

    -- Ancho total (principal + aire + panel) para centrar el conjunto.
    local total_w = w + (pw > 0 and (pw + 1) or 0)
    local cell
    if v.known then
        cell = math.min(
            v.sw * 0.94 / total_w,
            (v.sh * 0.92 - top_res - bot_res) / h)
        cell = math.max(4, math.min(MAX_CELL, math.floor(cell)))
    else
        cell = CELL_TEX * (opts.scale or DEFAULT_SCALE)
    end
    local scale = cell / CELL_TEX

    local left = -(total_w * cell) / 2 + cell / 2   -- centro de la columna 1
    local top  = -(h * cell) / 2 + cell / 2         -- centro de la fila 1

    local self = setmetatable({
        player = player,
        pname  = pname,
        w = w, h = h, panel_w = pw, panel_h = ph,
        cell = cell, scale = scale,
        buf = {}, cur = {}, ids = {},
        pbuf = {}, pcur = {}, pids = {},
        texts = {},
    }, Screen)

    for row = 1, h do
        for col = 1, w do
            local i = (row - 1) * w + col
            self.ids[i] = add_cell(player, scale,
                left + (col - 1) * cell, top + (row - 1) * cell)
            self.cur[i] = "off"
            self.buf[i] = "off"
        end
    end

    if pw > 0 and ph > 0 then
        local pleft = left + (w + 1) * cell
        for row = 1, ph do
            for col = 1, pw do
                local i = (row - 1) * pw + col
                self.pids[i] = add_cell(player, scale,
                    pleft + (col - 1) * cell, top + (row - 1) * cell)
                self.pcur[i] = "off"
                self.pbuf[i] = "off"
            end
        end
    end

    local half = (h * cell) / 2
    self.texts.title  = add_text(player, -half - top_res / 2, 0xFFE066, ts.title)
    self.texts.status = add_text(player,  half + 6 + lh(ts.status) / 2, 0xFFFFFF, ts.status)
    self.texts.hint   = add_text(player,  half + 12 + lh(ts.status) + lh(ts.hint) / 2,
        0x99AACC, ts.hint)
    self.texts.big    = add_text(player, 0, 0xFF6666, ts.big)

    return self
end

function Screen:set(x, y, color)
    if x < 1 or x > self.w or y < 1 or y > self.h then return end
    self.buf[(y - 1) * self.w + x] = color or "off"
end

function Screen:pset(x, y, color)
    if self.panel_w == 0 then return end
    if x < 1 or x > self.panel_w or y < 1 or y > self.panel_h then return end
    self.pbuf[(y - 1) * self.panel_w + x] = color or "off"
end

function Screen:clear(color)
    color = color or "off"
    for i = 1, self.w * self.h do self.buf[i] = color end
    for i = 1, self.panel_w * self.panel_h do self.pbuf[i] = color end
end

-- Dibuja un marco de una celda de grosor en el borde de la pantalla.
function Screen:border(color)
    color = color or "frame"
    for x = 1, self.w do
        self:set(x, 1, color)
        self:set(x, self.h, color)
    end
    for y = 1, self.h do
        self:set(1, y, color)
        self:set(self.w, y, color)
    end
end

-- Solo manda al cliente las celdas que cambiaron.
function Screen:flush()
    local player = self.player
    if not player then return end
    for i = 1, self.w * self.h do
        local want = self.buf[i] or "off"
        if want ~= self.cur[i] then
            player:hud_change(self.ids[i], "text", arcade.PX[want] or arcade.PX.off)
            self.cur[i] = want
        end
    end
    for i = 1, self.panel_w * self.panel_h do
        local want = self.pbuf[i] or "off"
        if want ~= self.pcur[i] then
            player:hud_change(self.pids[i], "text", arcade.PX[want] or arcade.PX.off)
            self.pcur[i] = want
        end
    end
end

function Screen:line(slot, text, color)
    local id = self.texts[slot]
    if not id or not self.player then return end
    self.player:hud_change(id, "text", text or "")
    if color then self.player:hud_change(id, "number", color) end
end

function Screen:destroy()
    local player = self.player
    if not player then return end
    for _, id in ipairs(self.ids)  do player:hud_remove(id) end
    for _, id in ipairs(self.pids) do player:hud_remove(id) end
    for _, id in pairs(self.texts) do player:hud_remove(id) end
    self.ids, self.pids, self.texts = {}, {}, {}
    self.player = nil
end

-- ============================================================
-- MODO INMERSIVO: separar el juego del mundo
-- ============================================================

local esc = minetest.formspec_escape

-- Menu de la consola que aparece en el boton de INVENTARIO mientras se juega.
-- Es un button_exit en todo: los campos llegan con formname "".
local function pause_formspec(s)
    local title = s.def.title
    return table.concat({
        "formspec_version[4]",
        "size[9,7.4]",
        "bgcolor[#120024F0;true]",
        "style_type[label;font=bold;font_size=*1.3]",
        "label[0.6,0.7;", esc(title), "]",
        "style_type[label;font=normal;font_size=*1]",
        "label[0.6,1.35;El juego sigue corriendo mientras ves este menu.]",
        "style_type[button_exit;font_size=*1.2]",
        "button_exit[0.6,1.9;7.8,1.1;vg_back;Volver al juego]",
        "button_exit[0.6,3.2;7.8,1.1;vg_restart;Empezar de nuevo]",
        "button_exit[0.6,4.5;7.8,1.1;vg_menu;Elegir otro juego]",
        "style[vg_off;bgcolor=#B0283F;textcolor=#FFFFFF]",
        "button_exit[0.6,5.8;7.8,1.1;vg_off;Apagar consola]",
    })
end

local LOOK_UP = -1.45   -- mirar al cielo: lo que toque no apunta a un nodo

local function enter_immersive(player, s)
    s.saved_physics = player:get_physics_override()
    s.saved_flags   = player:hud_get_flags()
    s.saved_inv     = player:get_inventory_formspec()
    s.saved_pitch   = player:get_look_vertical()
    player:set_physics_override({ speed = 0, jump = 0, sneak = false })
    player:hud_set_flags({
        hotbar = false, healthbar = false, crosshair = false,
        wielditem = false, breathbar = false, minimap = false,
        minimap_radar = false, chat = false,
    })
    player:set_look_vertical(LOOK_UP)
    s.bg_id = player:hud_add({
        type      = "image",
        position  = { x = 0.5, y = 0.5 },
        alignment = { x = 0, y = 0 },
        offset    = { x = 0, y = 0 },
        scale     = { x = -100, y = -100 },   -- 100 % de la pantalla
        text      = arcade.PX.off .. "^[colorize:#07000f:200",
        z_index   = Z_BG,
    })
    s.pause_fs = pause_formspec(s)
    player:set_inventory_formspec(s.pause_fs)
    s.inv_check = 0
end

local function leave_immersive(player, s)
    if not player then return end
    if s.bg_id then player:hud_remove(s.bg_id) end
    if s.saved_physics then player:set_physics_override(s.saved_physics) end
    if s.saved_flags   then player:hud_set_flags(s.saved_flags) end
    if s.saved_pitch   then player:set_look_vertical(s.saved_pitch) end
    -- Si el juego base cambio el inventario mientras jugaba, el globalstep ya
    -- guardo su version mas nueva en saved_inv.
    if s.saved_inv and player:get_inventory_formspec() == s.pause_fs then
        player:set_inventory_formspec(s.saved_inv)
    end
end

-- ============================================================
-- SESIONES
-- ============================================================

function arcade.register_game(def)
    assert(def.id and def.title, "valdivia_gamer: juego sin id/title")
    arcade.games[def.id] = def
    table.insert(arcade.order, def.id)
end

function arcade.session(pname)
    return arcade.sessions[pname]
end

-- Cierra la sesion. silent = true evita reabrir el menu.
function arcade.stop(pname, silent)
    local s = arcade.sessions[pname]
    if not s then return end
    arcade.sessions[pname] = nil
    local player = minetest.get_player_by_name(pname)
    if s.def.on_stop then
        local ok, err = pcall(s.def.on_stop, s)
        if not ok then
            minetest.log("error", "[" .. modname .. "] on_stop: " .. tostring(err))
        end
    end
    if s.screen then s.screen:destroy() end
    if s.locked and player then leave_immersive(player, s) end
    if not silent and player then
        minetest.close_formspec(pname, "")
        minetest.after(0.1, function()
            if minetest.get_player_by_name(pname) and not arcade.sessions[pname] then
                arcade.show_menu(pname)
            end
        end)
    end
end

-- Apaga la consola: sin menu y sin ningun formspec abierto.
function arcade.power_off(pname)
    arcade.stop(pname, true)
    minetest.close_formspec(pname, "")
end

function arcade.start(pname, game_id)
    local def = arcade.games[game_id]
    if not def then return false end
    local player = minetest.get_player_by_name(pname)
    if not player then return false end

    arcade.stop(pname, true)

    local v = arcade.view(pname)
    local s = {
        pname  = pname,
        player = player,
        def    = def,
        game   = game_id,
        score  = 0,
        over   = false,
        t      = 0,
        prev   = {},
        view   = v,
        touch  = v.touch,
    }
    arcade.sessions[pname] = s

    if def.realtime then
        minetest.close_formspec(pname, "")
        enter_immersive(player, s)
        s.locked = true
        s.screen = arcade.new_screen(player, def.w, def.h, {
            scale = def.scale, panel_w = def.panel_w, panel_h = def.panel_h,
            view = v,
        })
        s.screen:line("title", def.title)
        arcade.hint(s, def.controls or def.hint)
    end

    local ok, err = pcall(def.on_start, s)
    if not ok then
        minetest.log("error", "[" .. modname .. "] on_start " .. game_id ..
            ": " .. tostring(err))
        arcade.stop(pname, true)
        minetest.chat_send_player(pname, "La consola se trabo. Avisale al admin con /admin")
        return false
    end
    return true
end

-- Fin de partida: guarda el puntaje y deja la pantalla en modo "PRESS START".
-- Devuelve la posicion en la tabla de records, o nil.
function arcade.game_over(s, title)
    if s.over then return s.rank end
    s.over = true
    s.over_us = minetest.get_us_time()
    local rank = arcade.add_score(s.game, s.pname, s.score)
    s.rank = rank
    if s.screen then
        s.screen:line("big", title or "GAME OVER")
        local best = arcade.best_score(s.game)
        local txt  = "Puntos: " .. arcade.fmt(s.game, s.score)
        if rank then
            txt = txt .. "   NUEVO RECORD #" .. rank .. "!"
        elseif best then
            txt = txt .. "   Record: " .. arcade.fmt(s.game, best.score) .. " (" .. best.name .. ")"
        end
        s.screen:line("status", txt)
        arcade.hint(s, { pc = "ESPACIO = otra vez", touch = "SALTO = otra vez" })
    end
    return rank
end

-- Texto listo para pegar en el final de un juego de formspec.
function arcade.record_text(s)
    local best = arcade.best_score(s.game)
    if s.rank then
        return "NUEVO RECORD! Quedaste #" .. s.rank .. " de la tabla."
    elseif best then
        return "Record actual: " .. arcade.fmt(s.game, best.score) .. " (" .. best.name .. ")"
    end
    return ""
end

-- ============================================================
-- ENTRADA (D-pad) + LOOP DE JUEGO
-- ============================================================

local KEYS = { "up", "down", "left", "right", "jump", "sneak", "aux1" }
local STICK = 0.5   -- umbral del joystick tactil

-- Une teclado, joystick tactil y toques en un solo control:
--   direccion  <- WASD o joystick (movement_x / movement_y)
--   jump       <- ESPACIO, boton SALTO, clic o toque en la pantalla
local function read_controls(player)
    local raw = player:get_player_control()
    local mx, my = raw.movement_x or 0, raw.movement_y or 0
    return {
        up    = raw.up    or my >  STICK,
        down  = raw.down  or my < -STICK,
        left  = raw.left  or mx < -STICK,
        right = raw.right or mx >  STICK,
        jump  = raw.jump  or raw.dig or raw.place,
        sneak = raw.sneak,
        aux1  = raw.aux1,
    }
end

minetest.register_globalstep(function(dtime)
    for pname, s in pairs(arcade.sessions) do
        local player = minetest.get_player_by_name(pname)
        if not player then
            arcade.sessions[pname] = nil
        elseif s.def.realtime then
            -- El juego base puede reescribir el inventario (armadura, modo
            -- creativo...): se guarda su version y se vuelve a poner el menu.
            s.inv_check = (s.inv_check or 0) + dtime
            if s.locked and s.inv_check >= 1 then
                s.inv_check = 0
                local cur = player:get_inventory_formspec()
                if cur ~= s.pause_fs then
                    s.saved_inv = cur
                    player:set_inventory_formspec(s.pause_fs)
                end
            end

            local ctrl    = read_controls(player)
            local pressed = {}
            for _, k in ipairs(KEYS) do
                local now = ctrl[k] and true or false
                if now and not s.prev[k] then pressed[k] = true end
                s.prev[k] = now
            end

            if pressed.aux1 then
                arcade.stop(pname)
            elseif s.over then
                -- restart_delay: segundos en que ESPACIO no reinicia (para que
                -- quien venia apretando saltar alcance a ver el resultado).
                local wait = s.def.restart_delay or 0.6
                local since = (minetest.get_us_time() - (s.over_us or 0)) / 1e6
                if pressed.jump and since >= wait then arcade.start(pname, s.game) end
            else
                s.t = s.t + dtime
                local ok, err = pcall(s.def.on_step, s, dtime, pressed, ctrl)
                if not ok then
                    minetest.log("error", "[" .. modname .. "] on_step " ..
                        s.game .. ": " .. tostring(err))
                    arcade.stop(pname, true)
                    minetest.chat_send_player(pname,
                        "La consola se trabo. Avisale al admin con /admin")
                elseif s.screen then
                    s.screen:flush()
                end
            end
        elseif s.def.on_step and not s.over then
            -- Juegos de formspec que igual necesitan reloj (ej. el topo).
            s.t = s.t + dtime
            local ok, err = pcall(s.def.on_step, s, dtime)
            if not ok then
                minetest.log("error", "[" .. modname .. "] on_step " ..
                    s.game .. ": " .. tostring(err))
                arcade.stop(pname, true)
            end
        end
    end
end)

-- Mientras juega, el jugador esta inmovil: no puede recibir dano.
minetest.register_on_player_hpchange(function(player, hp_change, reason)
    if hp_change < 0 and arcade.sessions[player:get_player_name()] then
        return 0
    end
    return hp_change
end, true)

-- Quien esta en un juego de tiempo real no toca el mundo: ni pica, ni
-- coloca, ni golpea nodos. OJO: NO se usa minetest.is_protected, porque cada
-- negativa dispara register_on_protection_violation y eso manda al carabinero
-- de valdivia_policia y da vuelta la camara (protector) a un nino que solo
-- estaba tocando la pantalla para saltar. Los nodos usan estas funciones del
-- core a traves de redef_wrapper, asi que envolverlas alcanza.
local function playing(name)
    local s = name and arcade.sessions[name]
    return s and s.locked
end

local function player_name(obj)
    return obj and obj.is_player and obj:is_player() and obj:get_player_name() or nil
end

local old_node_dig = minetest.node_dig
function minetest.node_dig(pos, node, digger)
    if playing(player_name(digger)) then return false end
    return old_node_dig(pos, node, digger)
end

local old_node_punch = minetest.node_punch
function minetest.node_punch(pos, node, puncher, pointed_thing)
    if playing(player_name(puncher)) then return end
    return old_node_punch(pos, node, puncher, pointed_thing)
end

local old_item_place = minetest.item_place
function minetest.item_place(itemstack, placer, pointed_thing, param2)
    if playing(player_name(placer)) then return itemstack, nil end
    return old_item_place(itemstack, placer, pointed_thing, param2)
end

-- Ni pega ni le pegan mientras juega.
minetest.register_on_punchplayer(function(player, hitter)
    if playing(player:get_player_name()) then return true end
    if hitter and hitter:is_player() and playing(hitter:get_player_name()) then
        return true
    end
end)

-- Al desconectarse, el objeto del jugador desaparece con su fisica, sus
-- banderas de HUD y su formspec de inventario: al volver, el juego base los
-- arma de cero. Basta con olvidar la sesion (y avisarle al juego).
minetest.register_on_leaveplayer(function(player)
    local pname = player:get_player_name()
    local s = arcade.sessions[pname]
    arcade.sessions[pname] = nil
    if s and s.def.on_stop then pcall(s.def.on_stop, s) end
end)

minetest.register_on_dieplayer(function(player)
    arcade.stop(player:get_player_name(), true)
end)

minetest.register_on_shutdown(function()
    for pname in pairs(arcade.sessions) do
        arcade.stop(pname, true)
    end
end)

-- ============================================================
-- MENU PRINCIPAL Y TABLA DE RECORDS (se adaptan al ancho de pantalla)
-- ============================================================

-- Tamano del formspec: lo mas grande que cabe sin que Luanti lo achique,
-- con tope para que en el PC no quede gigante.
local function fs_size(pname, max_w, want_h)
    local v  = arcade.view(pname)
    local fw = math.max(8, math.min(max_w, v.fs.x - 0.4))
    local fh = math.max(5, math.min(want_h, v.fs.y - 0.3))
    return fw, fh, v
end

-- Contenido con scroll: si no cabe en el alto disponible.
local function scroll_wrap(fs, x, y, w, h, content_h, name, body)
    if content_h <= h + 0.05 then
        fs[#fs + 1] = "container[" .. x .. "," .. y .. "]"
        for _, e in ipairs(body) do fs[#fs + 1] = e end
        fs[#fs + 1] = "container_end[]"
        return
    end
    fs[#fs + 1] = "scroll_container[" .. x .. "," .. y .. ";" .. (w - 0.6) .. "," ..
        h .. ";" .. name .. ";vertical;0.1]"
    for _, e in ipairs(body) do fs[#fs + 1] = e end
    fs[#fs + 1] = "scroll_container_end[]"
    fs[#fs + 1] = "scrollbaroptions[max=" .. math.ceil((content_h - h) * 10) ..
        ";thumbsize=" .. math.floor(h * 10) .. "]"
    fs[#fs + 1] = "scrollbar[" .. (x + w - 0.5) .. "," .. y .. ";0.45," .. h ..
        ";vertical;" .. name .. ";0]"
end

local OFF_STYLE = "style[quit;bgcolor=#B0283F;textcolor=#FFFFFF]"

function arcade.show_menu(pname)
    -- Con un juego de tiempo real en curso, el menu sale por el inventario:
    -- asi un toque sobre la consola no abre el menu en medio del juego.
    if playing(pname) then return end

    local n = #arcade.order
    local fw, fh, v = fs_size(pname, 13, 99)
    local cols = fw >= 11.5 and 2 or 1
    local rows = math.ceil(n / cols)
    -- Pantalla baja (celular acostado): sin la linea de descripcion, para
    -- que quepan mas juegos sin hacer scroll.
    local compact = v.fs.y < 8 or v.touch
    local row_h = compact and 1.2 or 1.85
    local content_h = rows * row_h
    -- Alto total ideal: cabecera 1.7 + contenido + pie 1.5
    fw, fh = fs_size(pname, 13, 1.7 + content_h + 1.5)
    local body_h = fh - 1.7 - 1.5
    local avail  = fw - 1.2 - (content_h > body_h + 0.05 and 0.6 or 0)   -- scrollbar
    local col_w  = (avail - (cols - 1) * 0.4) / cols

    local how = v.touch and "Para salir de un juego: INVENTARIO." or
        "Dentro del juego: E = salir, I = menu."

    local fs = {
        "formspec_version[4]",
        "size[", fw, ",", fh, "]",
        "bgcolor[#120024;true]",
        "style_type[label;font=bold;font_size=*1.3]",
        "label[0.6,0.6;CONSOLA RETRO]",
        "style_type[label;font=normal;font_size=*1]",
        "label[0.6,1.25;", esc(how), "]",
        "style_type[button;font_size=*1.1]",
    }

    local body = {}
    for i, id in ipairs(arcade.order) do
        local def  = arcade.games[id]
        local col  = (i - 1) % cols
        local row  = math.floor((i - 1) / cols)
        local x    = col * (col_w + 0.4)
        local y    = row * row_h
        local best = arcade.best_score(id)
        body[#body + 1] = "button[" .. x .. "," .. y .. ";" .. col_w .. ",1;play_" ..
            id .. ";" .. esc(def.title) .. "]"
        local sub = def.desc or ""
        if best then
            sub = "Record: " .. arcade.fmt(id, best.score) .. " (" .. best.name .. ")"
        end
        if not compact then
            body[#body + 1] = "label[" .. (x + 0.1) .. "," .. (y + 1.3) .. ";" .. esc(sub) .. "]"
        end
    end
    scroll_wrap(fs, 0.6, 1.7, fw - 1.2, body_h, content_h, "menuscroll", body)

    local by = fh - 1.25
    local bw = (fw - 1.6) / 2
    fs[#fs + 1] = "button[0.6," .. by .. ";" .. bw .. ",1;scores;Tabla de records]"
    fs[#fs + 1] = OFF_STYLE
    fs[#fs + 1] = "button_exit[" .. (1.0 + bw) .. "," .. by .. ";" .. bw ..
        ",1;quit;Apagar consola]"

    minetest.show_formspec(pname, modname .. ":menu", table.concat(fs))
end

function arcade.show_scores(pname)
    if playing(pname) then return end
    local n = #arcade.order
    local fw, fh, v = fs_size(pname, 21, 99)
    local cols  = fw >= 17 and 2 or 1
    local rows  = math.ceil(n / cols)
    local col_w0 = (math.min(fw, cols == 2 and 21 or 13) - 1.2) / cols
    -- Cuantos records por linea: con poca anchura o letra grande, 2.
    local per = (col_w0 >= 9.5 and not v.touch) and 3 or 2
    local nlines = math.ceil(MAX_SCORES / per)
    local blk_h = 0.9 + nlines * 0.45
    local content_h = rows * blk_h
    fw, fh = fs_size(pname, cols == 2 and 21 or 13, 1.5 + content_h + 1.5)
    local col_w = (fw - 1.2) / cols

    local fs = {
        "formspec_version[4]",
        "size[", fw, ",", fh, "]",
        "bgcolor[#120024;true]",
        "style_type[label;font=bold;font_size=*1.3]",
        "label[0.6,0.6;TABLA DE RECORDS]",
        "style_type[label;font=normal;font_size=*1]",
    }
    local body = {}
    for i, id in ipairs(arcade.order) do
        local x    = ((i - 1) % cols) * col_w
        local y    = math.floor((i - 1) / cols) * blk_h
        local list = arcade.get_scores(id)
        -- "per" records por linea, para que no se salga de la columna.
        local lines = {}
        for k, e in ipairs(list) do
            local li = math.floor((k - 1) / per) + 1
            lines[li] = lines[li] or {}
            table.insert(lines[li], k .. ". " .. e.name .. " " .. arcade.fmt(id, e.score))
        end
        if #lines == 0 then lines[1] = { "(sin jugadas todavia)" } end
        body[#body + 1] = "style_type[label;font=bold]"
        body[#body + 1] = "label[" .. x .. "," .. (y + 0.3) .. ";" .. esc(arcade.games[id].title) .. "]"
        body[#body + 1] = "style_type[label;font=normal]"
        for li, l in ipairs(lines) do
            body[#body + 1] = "label[" .. x .. "," .. (y + 0.35 + li * 0.45) .. ";" ..
                esc(table.concat(l, "   ")) .. "]"
        end
    end
    scroll_wrap(fs, 0.6, 1.1, fw - 1.2, fh - 1.1 - 1.5, content_h, "scorescroll", body)

    local by = fh - 1.25
    local bw = (fw - 1.6) / 2
    fs[#fs + 1] = "button[0.6," .. by .. ";" .. bw .. ",1;back;Volver]"
    fs[#fs + 1] = OFF_STYLE
    fs[#fs + 1] = "button_exit[" .. (1.0 + bw) .. "," .. by .. ";" .. bw ..
        ",1;quit;Apagar consola]"
    minetest.show_formspec(pname, modname .. ":scores", table.concat(fs))
end

-- ============================================================
-- BOTONES COMUNES DE LOS JUEGOS DE FORMSPEC
-- ============================================================

-- Formspec del tamano pedido, achicado si no cabe (Luanti igual lo escala,
-- pero asi se sabe cuanto espacio hay de verdad). Devuelve el encabezado.
function arcade.fs_head(w, h, bg)
    return "formspec_version[4]size[" .. w .. "," .. h .. "]bgcolor[" ..
        (bg or "#120024") .. ";true]"
end

-- Botones "Menu" y "Apagar" en una fila (x, y, ancho total). Los maneja el
-- framework: los juegos solo los dibujan.
function arcade.fs_nav(x, y, w, h)
    h = h or 1
    local bw = (w - 0.2) / 2
    return "button[" .. x .. "," .. y .. ";" .. bw .. "," .. h .. ";vg_menu;Menu]" ..
        "style[vg_off;bgcolor=#B0283F;textcolor=#FFFFFF]" ..
        "button_exit[" .. (x + bw + 0.2) .. "," .. y .. ";" .. bw .. "," .. h ..
        ";vg_off;Apagar]"
end

-- Texto que se ajusta solo al ancho (label no corta lineas).
function arcade.fs_text(x, y, w, h, text)
    return "textarea[" .. x .. "," .. y .. ";" .. w .. "," .. h .. ";;;" .. esc(text or "") .. "]"
end

-- ============================================================
-- RUTEO DE FORMSPECS
-- ============================================================

-- Botones de navegacion comunes (menu de pausa del inventario y juegos de
-- formspec). Devuelve true si atendio algo.
local function handle_nav(pname, fields)
    local s = arcade.sessions[pname]
    if fields.vg_off then
        arcade.power_off(pname)
        return true
    elseif fields.vg_menu then
        arcade.stop(pname)
        if not s then arcade.show_menu(pname) end
        return true
    elseif fields.vg_restart then
        if s then arcade.start(pname, s.game) end
        return true
    elseif fields.vg_back then
        return true
    end
    return false
end

minetest.register_on_player_receive_fields(function(player, formname, fields)
    local pname = player:get_player_name()

    -- Menu de pausa (formspec de inventario: formname vacio).
    if formname == "" then
        if (fields.vg_off or fields.vg_menu or fields.vg_restart or fields.vg_back)
                and arcade.sessions[pname] then
            return handle_nav(pname, fields)
        end
        return false
    end

    if formname == modname .. ":menu" then
        if fields.scores then
            arcade.show_scores(pname)
            return true
        end
        for id in pairs(arcade.games) do
            if fields["play_" .. id] then
                arcade.start(pname, id)
                return true
            end
        end
        return true
    end

    if formname == modname .. ":scores" then
        if fields.back then arcade.show_menu(pname) end
        return true
    end

    -- Juegos de formspec: el formname es "<mod>:<game>:<pagina>"
    local game_id, page = formname:match("^" .. modname .. ":([%w_]+):(.*)$")
    if not game_id then return false end
    local s = arcade.sessions[pname]
    if not s or s.game ~= game_id then return true end
    if handle_nav(pname, fields) then return true end
    if not s.def.on_fields then return true end
    local ok, err = pcall(s.def.on_fields, s, page, fields)
    if not ok then
        minetest.log("error", "[" .. modname .. "] on_fields " .. game_id ..
            ": " .. tostring(err))
        arcade.stop(pname, true)
    end
    return true
end)

-- Helper para juegos de formspec.
function arcade.show(s, page, fs)
    minetest.show_formspec(s.pname, modname .. ":" .. s.game .. ":" .. page, fs)
end

arcade.modname = modname
return arcade
