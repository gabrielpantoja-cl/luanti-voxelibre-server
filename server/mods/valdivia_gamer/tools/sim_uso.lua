-- Prueba de USO de la consola retro, como la viviria un jugador desde un PC
-- y desde celulares/tablet Android. Sin servidor: imita la API de Luanti,
-- incluida get_player_window_information, y mide si lo que se dibuja cabe.
--
--   cd server/mods/valdivia_gamer && lua tools/sim_uso.lua
--   python tools/run_luajit.py sim_uso.lua
--
-- Por cada dispositivo:
--   1. Click derecho a la consola -> menu. Cabe? textos y botones legibles?
--   2. Los 6 juegos de tiempo real: modo inmersivo completo, los controles
--      del dispositivo (teclado o joystick + SALTO + toque) mueven el juego,
--      el mundo no se toca, la pantalla cabe, menu del INVENTARIO.
--   3. Los 4 juegos de formspec se juegan hasta el final con botones.
--   4. Tabla de records.
-- Y al final una carrera de Claudio's Game PC + tablet hasta el podio.
--
-- Las medidas de pantalla son ESTIMACIONES (ver PERFILES): Luanti no expone
-- la formula exacta del formspec. Sirven para detectar desbordes gruesos, no
-- reemplazan probar en el telefono.

local STEP = 0.09
local unpack = table.unpack or unpack
math.randomseed(tonumber(os.getenv("SIM_SEED") or "") or 1234)
local clock = 0

-- ------------------------------------------------------------
-- dispositivos
-- ------------------------------------------------------------
-- w, h: pixeles fisicos. dens: escala de GUI/HUD (Android = densidad).
-- dpi: para pasar a milimetros. font: tamano de fuente del jugador (x).
-- Unidad de formspec estimada: desktop 0.5555 * 96 * dens; tactil
-- min(dim_menor / 10, lo de desktop).
local PERFILES = {
    { id = "pc",      nombre = "PC 1920x1080",                 w = 1920, h = 1080, dens = 1,    dpi = 96,  touch = false },
    { id = "a40",     nombre = "Samsung A40 2340x1080",        w = 2340, h = 1080, dens = 2.75, dpi = 432, touch = true },
    { id = "honor",   nombre = "Honor Magic 6 Lite 2652x1220", w = 2652, h = 1220, dens = 3,    dpi = 437, touch = true },
    { id = "doogee",  nombre = "Doogee S86 1440x720",          w = 1440, h = 720,  dens = 2,    dpi = 268, touch = true },
    { id = "tablet",  nombre = "Tablet 1920x1200",             w = 1920, h = 1200, dens = 1.5,  dpi = 224, touch = true },
    { id = "a40big",  nombre = "Samsung A40 + letra grande",   w = 2340, h = 1080, dens = 2.75, dpi = 432, touch = true, font = 1.3 },
}

local function window_info(pf)
    local desk = 0.5555 * 96 * pf.dens
    local unit = pf.touch and math.min(math.min(pf.w, pf.h) * 0.95 / 10, desk) or desk
    pf.unit = unit
    return {
        size = { x = pf.w, y = pf.h },
        max_formspec_size = { x = pf.w * 0.95 / unit, y = pf.h * 0.95 / unit },
        real_gui_scaling = pf.dens * (pf.font or 1),
        real_hud_scaling = pf.dens,
        touch_controls = pf.touch,
    }
end

-- ------------------------------------------------------------
-- mock de minetest
-- ------------------------------------------------------------
local globalsteps, fields_cbs, nodes, commands = {}, {}, {}, {}
local players, afters, storage_data = {}, {}, {}
local ser_cache, ser_n = {}, 0
local violations, real_digs, real_places = 0, 0, 0
local formspecs = {}     -- pname -> { name, fs }

local function copy(t)
    if type(t) ~= "table" then return t end
    local r = {}
    for k, v in pairs(t) do r[k] = copy(v) end
    return r
end

minetest = {
    settings = { get_bool = function(_, _, def) return def end, get = function() return nil end },
    get_current_modname = function() return "valdivia_gamer" end,
    get_modpath = function() return "." end,
    get_worldpath = function() return "." end,
    get_us_time = function() return math.floor(clock * 1e6) end,
    log = function(level, msg)
        if level == "error" then error("LOG ERROR: " .. msg) end
    end,
    get_mod_storage = function()
        return {
            get_string = function(_, k) return storage_data[k] or "" end,
            set_string = function(_, k, v) storage_data[k] = v end,
        }
    end,
    serialize = function(t) ser_n = ser_n + 1; ser_cache["S" .. ser_n] = copy(t); return "S" .. ser_n end,
    deserialize = function(s) return copy(ser_cache[s]) end,
    register_globalstep = function(f) globalsteps[#globalsteps + 1] = f end,
    register_on_leaveplayer = function() end,
    register_on_dieplayer = function() end,
    register_on_shutdown = function() end,
    register_on_player_hpchange = function() end,
    register_on_punchplayer = function() end,
    register_on_protection_violation = function() end,
    record_protection_violation = function() violations = violations + 1 end,
    is_protected = function() return false end,
    node_dig = function() real_digs = real_digs + 1; return true end,
    node_punch = function() end,
    item_place = function(i) real_places = real_places + 1; return i end,
    register_on_player_receive_fields = function(f) fields_cbs[#fields_cbs + 1] = f end,
    register_node = function(n, d) nodes[n] = d end,
    register_craftitem = function(n, d) nodes[n] = d end,
    register_alias = function() end,
    register_craft = function() end,
    get_modpath_mcl = nil,
    register_chatcommand = function(n, d) commands[n] = d end,
    registered_chatcommands = commands,
    chat_send_all = function() end,
    chat_send_player = function() end,
    colorize = function(_, m) return m end,
    formspec_escape = function(t) return t end,
    show_formspec = function(p, name, fs) formspecs[p] = { name = name, fs = fs } end,
    close_formspec = function(p) formspecs[p] = nil end,
    after = function(t, f, ...) afters[#afters + 1] = { at = clock + t, f = f, args = { ... } } end,
    get_player_by_name = function(n) return players[n] end,
    get_player_window_information = function(n)
        local p = players[n]
        return p and p.win
    end,
}
minetest.get_modpath = function(m) if m == "valdivia_gamer" then return "." end end

local function new_player(name, pf)
    local p = { name = name, pf = pf, win = window_info(pf), ctrl = {}, huds = {}, n = 0,
                inv_fs = "VOXELIBRE_INV", flags = { hotbar = true, chat = true },
                phys = { speed = 1, jump = 1 }, pitch = 0.3 }
    function p:get_player_name() return self.name end
    function p:is_player() return true end
    function p:get_player_control() return self.ctrl end
    function p:hud_add(d)
        -- Luanti 5.18 rechaza vectores incompletos con AsyncErr (tumba el server)
        for _, k in ipairs({ "position", "offset", "scale", "alignment", "size" }) do
            local v = d[k]
            if v ~= nil then
                assert(type(v) == "table" and type(v.x) == "number" and type(v.y) == "number",
                    "hud_add: vector incompleto en '" .. k .. "'")
            end
        end
        self.n = self.n + 1; self.huds[self.n] = copy(d); return self.n
    end
    function p:hud_change(id, k, v) assert(self.huds[id], "hud_change sobre id inexistente"); self.huds[id][k] = v end
    function p:hud_remove(id) self.huds[id] = nil end
    function p:get_physics_override() return copy(self.phys) end
    function p:set_physics_override(t) for k, v in pairs(t) do self.phys[k] = v end end
    function p:hud_get_flags() return copy(self.flags) end
    function p:hud_set_flags(t) for k, v in pairs(t) do self.flags[k] = v end end
    function p:get_inventory_formspec() return self.inv_fs end
    function p:set_inventory_formspec(fs) self.inv_fs = fs end
    function p:get_look_vertical() return self.pitch end
    function p:set_look_vertical(v) self.pitch = v end
    players[name] = p
    return p
end

local function tick(n)
    for _ = 1, n or 1 do
        clock = clock + STEP
        for i = #afters, 1, -1 do
            local a = afters[i]
            if a.at <= clock then table.remove(afters, i); a.f(unpack(a.args)) end
        end
        for _, f in ipairs(globalsteps) do f(STEP) end
    end
end

local function send(pname, formname, fields)
    for _, f in ipairs(fields_cbs) do
        if f(players[pname], formname, fields) then return true end
    end
end

-- ------------------------------------------------------------
-- carga
-- ------------------------------------------------------------
valdivia_gamer = {}
valdivia_gamer.arcade       = dofile("arcade/arcade.lua")
valdivia_gamer.claudio_core = dofile("claudio/core.lua")
for _, g in ipairs({ "claudio", "claudio_carrera", "snake", "tetris", "breakout",
                     "pong", "dosmil", "memoria", "topo", "trivia" }) do
    dofile("arcade/games/" .. g .. ".lua")
end
dofile("consola.lua")
local arcade = valdivia_gamer.arcade
local core   = valdivia_gamer.claudio_core

-- ------------------------------------------------------------
-- reporte
-- ------------------------------------------------------------
local fails, warns = 0, 0
local function check(ok, msg)
    if not ok then fails = fails + 1; print("  MAL   " .. msg) end
    return ok
end
local function warn(msg) warns = warns + 1; print("  OJO   " .. msg) end
local function info(msg) print("  ok    " .. msg) end

local function mm(px, pf) return px / (pf.dpi / 25.4) end

-- ------------------------------------------------------------
-- medicion de formspecs
-- ------------------------------------------------------------
-- Ancho de un caracter en unidades de formspec (fuente proporcional ~0.5 em).
local function char_w(pf, mul, bold)
    local font_px = 16 * pf.dens * (pf.font or 1) * (mul or 1)
    return font_px * (bold and 0.56 or 0.5) / pf.unit
end

local function audit_fs(pf, label, fs)
    local W, H = fs:match("size%[([%d%.]+),([%d%.]+)%]")
    W, H = tonumber(W), tonumber(H)
    local win = window_info(pf)
    local mx, my = win.max_formspec_size.x, win.max_formspec_size.y
    local shrink = math.min(1, mx / W, my / H)
    local problems = {}
    if shrink < 0.999 then
        problems[#problems + 1] = string.format("no cabe (%.1fx%.1f en %.1fx%.1f): Luanti lo achica al %d%%",
            W, H, mx, my, math.floor(shrink * 100))
    end
    local unit_mm = mm(pf.unit * shrink, pf)

    -- recorre elementos con offset de containers y estilo de label vigente
    local ox, oy, stack = 0, 0, {}
    local lmul, lbold, bmul = 1, false, 1
    local min_btn_mm, worst_over = 99, 0
    for el in fs:gmatch("([%w_]+%[[^%]]*%])") do
        local kind, body = el:match("^([%w_]+)%[(.*)%]$")
        if kind == "container" or kind == "scroll_container" then
            local x, y = body:match("^([%-%d%.]+),([%-%d%.]+)")
            stack[#stack + 1] = { ox, oy }
            ox, oy = ox + tonumber(x), oy + tonumber(y)
        elseif kind == "container_end" or kind == "scroll_container_end" then
            local t = table.remove(stack)
            ox, oy = t[1], t[2]
        elseif kind == "style_type" then
            local who = body:match("^([%w_,]+);")
            local fsz = body:match("font_size=%*([%d%.]+)")
            local fb  = body:match("font=(%a+)")
            if who and who:find("label") then
                if fsz then lmul = tonumber(fsz) end
                if fb then lbold = (fb == "bold") end
            elseif who and who:find("button") then
                if fsz then bmul = tonumber(fsz) end
            end
        elseif kind == "label" then
            local x, y, txt = body:match("^([%-%d%.]+),([%-%d%.]+);(.*)$")
            if x then
                local right = ox + tonumber(x) + #txt * char_w(pf, lmul, lbold)
                if right > W + 0.05 then
                    worst_over = math.max(worst_over, right - W)
                    problems[#problems + 1] = string.format("texto se sale %.1f u: \"%s\"",
                        right - W, txt:sub(1, 50))
                end
            end
        elseif kind == "button" or kind == "button_exit" then
            local x, y, w, h, _, txt = body:match("^([%-%d%.]+),([%-%d%.]+);([%d%.]+),([%d%.]+);([^;]*);(.*)$")
            if w then
                w, h = tonumber(w), tonumber(h)
                min_btn_mm = math.min(min_btn_mm, h * unit_mm)
                local tw = #txt * char_w(pf, bmul, false)
                if tw > w - 0.1 then
                    problems[#problems + 1] = string.format("boton angosto (%.1f u para %.1f u): \"%s\"", w, tw, txt)
                end
            end
        end
    end
    if pf.touch and min_btn_mm < 5.5 then
        problems[#problems + 1] = string.format("boton mas bajo: %.1f mm (dedo pide ~7 mm)", min_btn_mm)
    end
    if #problems == 0 then
        info(string.format("%s: cabe (%.1fx%.1f de %.1fx%.1f), boton min %.1f mm", label, W, H, mx, my, min_btn_mm))
    else
        for _, p in ipairs(problems) do warn(label .. ": " .. p) end
    end
end

-- ------------------------------------------------------------
-- medicion del HUD (pantalla de juego)
-- ------------------------------------------------------------
local function audit_hud(pf, pname, label)
    local p   = players[pname]
    local win = p.win
    local hud = win.real_hud_scaling
    local g   = win.real_gui_scaling / hud
    local sw, sh = pf.w / hud, pf.h / hud
    local minx, maxx, miny, maxy = 1e9, -1e9, 1e9, -1e9
    local cell
    local problems = {}
    local bg = false
    for _, h in pairs(p.huds) do
        if h.type == "image" and h.scale.x < 0 then
            bg = true
        elseif h.type == "image" then
            cell = h.scale.x * 16
            minx = math.min(minx, h.offset.x - cell / 2); maxx = math.max(maxx, h.offset.x + cell / 2)
            miny = math.min(miny, h.offset.y - cell / 2); maxy = math.max(maxy, h.offset.y + cell / 2)
        end
    end
    if minx < -sw / 2 or maxx > sw / 2 or miny < -sh / 2 or maxy > sh / 2 then
        problems[#problems + 1] = "la rejilla se sale de la pantalla"
    end
    for _, h in pairs(p.huds) do
        if h.type == "text" and h.text ~= "" then
            local size = h.size.x
            local lines = {}
            for l in (h.text .. "\n"):gmatch("(.-)\n") do lines[#lines + 1] = l end
            local lh = 16 * size * g * 1.25
            local widest = 0
            for _, l in ipairs(lines) do widest = math.max(widest, #l * 16 * size * g * 0.6) end
            local top = h.offset.y - #lines * lh / 2
            local bot = h.offset.y + #lines * lh / 2
            if widest > sw then
                problems[#problems + 1] = string.format("texto mas ancho que la pantalla (%d de %d): \"%s\"",
                    math.floor(widest), math.floor(sw), h.text:sub(1, 60))
            end
            if top < -sh / 2 or bot > sh / 2 then
                problems[#problems + 1] = string.format("texto fuera por arriba/abajo: \"%s\"", h.text:sub(1, 40))
            end
            -- tamano fisico de la letra
            local letra = mm(16 * size * g * hud, pf)
            if letra < 2.2 then
                problems[#problems + 1] = string.format("letra de %.1f mm: \"%s\"", letra, h.text:sub(1, 30))
            end
        end
    end
    if not bg then problems[#problems + 1] = "sin fondo opaco" end
    local cell_mm = mm((cell or 0) * hud, pf)
    if #problems == 0 then
        info(string.format("%s: pantalla %dx%d mm, celda %.1f mm, textos dentro",
            label, math.floor(mm((maxx - minx) * hud, pf)), math.floor(mm((maxy - miny) * hud, pf)), cell_mm))
    else
        for _, q in ipairs(problems) do warn(label .. ": " .. q) end
    end
end

-- ------------------------------------------------------------
-- controles segun dispositivo
-- ------------------------------------------------------------
-- dir: "up" | "down" | "left" | "right" | nil ; jump: true/false
-- PC usa teclas; tactil usa joystick (movement_x/y, sin booleanos) y alterna
-- boton SALTO y toque en la pantalla (place).
local function set_input(pname, dir, jump)
    local p = players[pname]
    local c = {}
    if p.pf.touch then
        c.movement_x = (dir == "left" and -1) or (dir == "right" and 1) or 0
        c.movement_y = (dir == "up" and 1) or (dir == "down" and -1) or 0
        if jump then
            if (p.tap_alt or 0) % 2 == 0 then c.place = true else c.jump = true end
        end
    else
        if dir then c[dir] = true end
        c.jump = jump or nil
    end
    p.ctrl = c
end

local function press(pname, dir, jump)
    local p = players[pname]
    set_input(pname, dir, jump); tick()
    set_input(pname, nil, false); tick()
    p.tap_alt = (p.tap_alt or 0) + 1
end

-- ------------------------------------------------------------
-- pruebas por juego de tiempo real: un input y su efecto esperado
-- ------------------------------------------------------------
local REACT = {
    claudio = function(n, s)
        tick(16)   -- pasa el LISTO?
        local before = s.runner.vy
        press(n, nil, true)
        return s.runner.vy < 0 or not s.runner.on_ground, "saltar despega a Claudio"
    end,
    snake = function(n, s)
        press(n, "down")
        return s.next.dy == 1, "abajo gira la serpiente"
    end,
    tetris = function(n, s)
        local px, rot = s.px, s.rot
        press(n, "left")
        press(n, nil, true)
        -- la pieza O (2) tiene una sola rotacion
        return s.px < px and (s.rot ~= rot or s.piece == 2), "izquierda mueve y SALTO gira la pieza"
    end,
    breakout = function(n, s)
        local pad = s.paddle
        set_input(n, "left"); tick(4); set_input(n); tick()
        press(n, nil, true)
        return s.paddle < pad and not s.held_ball, "izquierda mueve la paleta y SALTO lanza"
    end,
    pong = function(n, s)
        local py = s.py
        set_input(n, "up"); tick(4); set_input(n); tick()
        return s.py < py, "arriba sube la paleta"
    end,
}

-- bot sencillo de Claudio (salta al borde) con el input del dispositivo
local function claudio_bot(n, s)
    local r = s.runner
    local w = (s.race and s.race.world) or s.world
    if not r or not w or r.dead or not r.on_ground then set_input(n); return end
    for _, pl in ipairs(w.plats) do
        if r.y == pl.y and r.x <= pl.x + pl.w + core.HITBOX_HALF then
            local edge = pl.x + pl.w + core.HITBOX_HALF - r.x
            set_input(n, nil, edge >= 0 and edge < 0.7)
            return
        end
    end
    set_input(n)
end

local function realtime_journey(pf, n, id)
    local p = players[n]
    send(n, "valdivia_gamer:menu", { ["play_" .. id] = "x" })
    local s = arcade.sessions[n]
    if not check(s and s.game == id, id .. ": arranca desde el menu") then return end
    check(p.phys.speed == 0 and p.flags.hotbar == false and p.flags.chat == false and
        p.pitch < -1, id .. ": modo inmersivo (quieto, sin HUD ni chat, mirando al cielo)")
    check(p.inv_fs:find("vg_off") ~= nil, id .. ": INVENTARIO abre el menu de la consola")
    check(not formspecs[n], id .. ": no queda un formspec tapando el juego")

    -- el mundo no se toca: picar, colocar y tocar la consola
    local d0, pl0 = real_digs, real_places
    minetest.node_dig({ x = 0, y = 0, z = 0 }, { name = "x" }, p)
    minetest.item_place({}, p, { type = "node" })
    nodes["valdivia_gamer:console"].on_rightclick({ x = 0, y = 0, z = 0 }, {}, p, {})
    check(real_digs == d0 and real_places == pl0 and violations == 0 and not formspecs[n],
        id .. ": picar/colocar/tocar la consola no hace nada (ni carabinero)")

    if REACT[id] then
        local ok, msg = REACT[id](n, s)
        check(ok, id .. ": " .. msg .. " [" .. (pf.touch and "tactil" or "teclado") .. "]")
    end

    -- juega un rato con input al azar (o el bot en Claudio)
    local dirs = { "up", "down", "left", "right" }
    for i = 1, 160 do
        if id == "claudio" then claudio_bot(n, s)
        else set_input(n, (i % 7 == 0) and dirs[math.random(4)] or nil, i % 11 == 0) end
        tick()
        if arcade.sessions[n] ~= s then break end
    end
    audit_hud(pf, n, id)

    -- menu del inventario: empezar de nuevo, luego apagar
    send(n, "", { vg_restart = "x" })
    local s2 = arcade.sessions[n]
    check(s2 and s2 ~= s and s2.game == id, id .. ": INVENTARIO > Empezar de nuevo")
    if pf.touch then
        send(n, "", { vg_off = "x" })
        local nh = 0
        for _ in pairs(p.huds) do nh = nh + 1 end
        check(not arcade.sessions[n] and nh == 0 and p.phys.speed == 1 and p.flags.hotbar == true
            and p.inv_fs == "VOXELIBRE_INV" and p.pitch == 0.3 and not formspecs[n],
            id .. ": INVENTARIO > Apagar consola deja todo como antes")
    else
        p.ctrl = { aux1 = true }; tick(); p.ctrl = {}; tick(3)
        check(not arcade.sessions[n] and p.flags.hotbar == true and formspecs[n] and
            formspecs[n].name == "valdivia_gamer:menu", id .. ": E sale al menu y devuelve el HUD")
    end
    nodes["valdivia_gamer:console"].on_rightclick({ x = 0, y = 0, z = 0 }, {}, p, {})
end

-- ------------------------------------------------------------
-- juegos de formspec, jugados con botones
-- ------------------------------------------------------------
local function fs_journey(pf, n, id)
    send(n, "valdivia_gamer:menu", { ["play_" .. id] = "x" })
    local s = arcade.sessions[n]
    if not check(s and s.game == id and formspecs[n], id .. ": abre") then return end
    audit_fs(pf, id, formspecs[n].fs)
    local guard = 0
    while not s.over and guard < 400 do
        guard = guard + 1
        local f = formspecs[n]
        local page = f.name:match(":" .. id .. ":(.*)$")
        local fields = {}
        if id == "dosmil" then
            fields[({ "left", "down", "right", "up" })[guard % 4 + 1]] = "x"
        elseif id == "memoria" then
            if s.busy then tick(12) end
            fields["c" .. math.random(16)] = "x"
        elseif id == "topo" then
            for i = 1, 9 do if s.holes[i] then fields["t" .. i] = "x" end end
            tick(3)
        elseif id == "trivia" then
            if page == "fb" then fields.next = "x"
            else fields["a" .. s.qs[s.qi].a] = "x" end
        end
        send(n, f.name, fields)
    end
    check(s.over, id .. ": se juega hasta el final con botones (" .. s.score .. " pts)")
    if formspecs[n] then audit_fs(pf, id .. " (final)", formspecs[n].fs) end
    if id == "trivia" then
        -- la pagina de respuesta tambien se mide
        send(n, formspecs[n].name, { new = "x" })
        send(n, formspecs[n].name, { a1 = "x" })
        audit_fs(pf, "trivia (respuesta)", formspecs[n].fs)
    end
    send(n, formspecs[n].name, { vg_menu = "x" })
    tick(3)
    check(not arcade.sessions[n] and formspecs[n] and formspecs[n].name == "valdivia_gamer:menu",
        id .. ": boton Otro juego vuelve al menu")
end

-- ------------------------------------------------------------
-- recorrido por dispositivo
-- ------------------------------------------------------------
for _, pf in ipairs(PERFILES) do
    print("\n== " .. pf.nombre .. (pf.touch and "  (tactil)" or "  (teclado)"))
    local n = "j_" .. pf.id
    local p = new_player(n, pf)
    nodes["valdivia_gamer:console"].on_rightclick({ x = 0, y = 0, z = 0 }, {}, p, {})
    check(formspecs[n] and formspecs[n].name == "valdivia_gamer:menu", "la consola abre el menu")
    audit_fs(pf, "menu", formspecs[n].fs)
    for _, id in ipairs({ "claudio", "snake", "tetris", "breakout", "pong" }) do
        realtime_journey(pf, n, id)
    end
    for _, id in ipairs({ "dosmil", "memoria", "topo", "trivia" }) do
        fs_journey(pf, n, id)
    end
    send(n, "valdivia_gamer:menu", { scores = "x" })
    audit_fs(pf, "records", formspecs[n].fs)
    send(n, "valdivia_gamer:scores", { quit = "x" })
    send(n, "valdivia_gamer:menu", { quit = "x" })
end

-- ------------------------------------------------------------
-- Claudio's Game: carrera PC + tablet
-- ------------------------------------------------------------
print("\n== Claudio's Game: carrera PC + tablet")
local pc, tab = "j_pc", "j_tablet"
commands.claudio.func(pc)
commands.claudio.func(tab)
local spc, stab = arcade.sessions[pc], arcade.sessions[tab]
check(spc and stab and spc.mode == "practice" and stab.mode == "practice", "los dos entran a practicar con /claudio")
press(pc, "down")           -- S
press(tab, "down")          -- joystick abajo
tick(2)
check(spc.mode == "race" and stab.mode == "race", "listos con S (PC) y joystick abajo (tablet): parte la carrera")
audit_hud(PERFILES[1], pc, "carrera PC")
audit_hud(PERFILES[5], tab, "carrera tablet")
local limit = clock + 320
while clock < limit and not (spc.mode == "results" and stab.mode == "results") do
    for _, n in ipairs({ pc, tab }) do
        local s = arcade.sessions[n]
        if s and s.mode == "race" then claudio_bot(n, s) end
    end
    tick()
end
check(spc.mode == "results" and stab.mode == "results", string.format("la carrera termina (PC %s, tablet %s)",
    spc.finish_time and string.format("%.1f s", spc.finish_time) or "no llego",
    stab.finish_time and string.format("%.1f s", stab.finish_time) or "no llego"))
audit_hud(PERFILES[1], pc, "podio PC")
audit_hud(PERFILES[5], tab, "podio tablet")

print(string.format("\n%s  (%d errores, %d avisos de diseno)",
    fails == 0 and "USO OK" or "USO CON ERRORES", fails, warns))
if fails > 0 then os.exit(1) end
