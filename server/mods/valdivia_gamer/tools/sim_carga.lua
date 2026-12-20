-- Carga el mod completo (init.lua con sus 4 modulos) sobre un mock de la API
-- de Luanti y prueba lo que no cubre sim_carrera.lua:
--   * que todo cargue sin errores y el log de carga liste los modulos
--   * nodos, aliases de wetlands_snes, recetas con nombres validos
--   * maquina arcade de 2 nodos (colocar / romper)
--   * tablero de records
--   * carreras de autos: armar una pista con postes, manejar un circuito,
--     tiempo guardado, cancelar al bajarse, postes solo para admin
--
--   cd server/mods/valdivia_gamer && lua tools/sim_carga.lua

local clock = 0
local logs, chat = {}, {}
local reg = { nodes = {}, items = {}, aliases = {}, crafts = {}, lbms = {}, commands = {} }
local steps, fields_cbs, mods_loaded = {}, {}, {}
local map, metas, storage_data = {}, {}, {}
local players = {}
local ser_cache, ser_n = {}, 0

local function key(p) return p.x .. "," .. p.y .. "," .. p.z end
local function copy(t)
    if type(t) ~= "table" then return t end
    local r = {}
    for k, v in pairs(t) do r[k] = copy(v) end
    return r
end

DIR_DELIM = "/"
local tmp = (os.getenv("TEMP") or os.getenv("TMP") or "."):gsub("\\", "/")

minetest = {
    settings = { get_bool = function(_, _, d) return d end, get = function() return nil end },
    get_current_modname = function() return "valdivia_gamer" end,
    get_modpath = function(m)
        if m == "valdivia_gamer" then return "." end
        if m == "mcl_core" or m == "mcl_dye" or m == "mcl_chests" then return "/x" end
        return nil
    end,
    get_worldpath = function() return tmp end,
    get_us_time = function() return math.floor(clock * 1e6) end,
    log = function(level, msg) logs[#logs + 1] = { level = level or "none", msg = msg or level } end,
    get_mod_storage = function()
        return {
            get_string = function(_, k) return storage_data[k] or "" end,
            set_string = function(_, k, v) storage_data[k] = v end,
        }
    end,
    serialize = function(t) ser_n = ser_n + 1; ser_cache["S" .. ser_n] = copy(t); return "S" .. ser_n end,
    deserialize = function(s) return copy(ser_cache[s]) end,
    parse_json = function() return nil end,
    write_json = function() return "{}" end,
    safe_file_write = function() return true end,
    register_node = function(n, d) reg.nodes[n:gsub("^:", "")] = d end,
    register_craftitem = function(n, d) reg.items[n:gsub("^:", "")] = d end,
    register_alias = function(a, b) reg.aliases[a] = b end,
    register_craft = function(d) reg.crafts[#reg.crafts + 1] = d end,
    register_lbm = function(d) reg.lbms[#reg.lbms + 1] = d end,
    register_chatcommand = function(n, d) reg.commands[n] = d end,
    register_globalstep = function(f) steps[#steps + 1] = f end,
    register_on_player_receive_fields = function(f) fields_cbs[#fields_cbs + 1] = f end,
    register_on_mods_loaded = function(f) mods_loaded[#mods_loaded + 1] = f end,
    register_on_leaveplayer = function() end,
    register_on_dieplayer = function() end,
    register_on_shutdown = function() end,
    register_on_player_hpchange = function() end,
    register_on_punchplayer = function() end,
    get_player_window_information = function() return nil end,
    node_dig = function() return true end,
    node_punch = function() end,
    item_place = function(i) return i end,
    registered_chatcommands = reg.commands,
    registered_nodes = setmetatable({}, { __index = function(_, n)
        if n == "air" then return { buildable_to = true } end
        return reg.nodes[n]
    end }),
    registered_entities = {},
    chat_send_all = function(m) chat[#chat + 1] = "ALL: " .. m end,
    chat_send_player = function(p, m) chat[#chat + 1] = p .. ": " .. m end,
    colorize = function(_, m) return m end,
    formspec_escape = function(t) return t end,
    show_formspec = function(p, name, fs) players[p].last_form = name end,
    close_formspec = function() end,
    after = function() end,
    get_player_by_name = function(n) return players[n] end,
    get_connected_players = function()
        local l = {}
        for _, p in pairs(players) do l[#l + 1] = p end
        return l
    end,
    check_player_privs = function(n) return n == "gabo" end,
    is_protected = function() return false end,
    get_node = function(p) return map[key(p)] or { name = "air", param2 = 0 } end,
    set_node = function(p, n)
        map[key(p)] = { name = n.name, param2 = n.param2 or 0 }
        local d = reg.nodes[n.name]
        if d and d.on_construct then d.on_construct(p) end
    end,
    remove_node = function(p)
        local old = map[key(p)]
        map[key(p)] = nil
        metas[key(p)] = nil
        local d = old and reg.nodes[old.name]
        if d and d.after_destruct then d.after_destruct(p, old) end
    end,
    get_meta = function(p)
        local k = key(p)
        metas[k] = metas[k] or {}
        local m = metas[k]
        return {
            get_string = function(_, f) return m[f] or "" end,
            set_string = function(_, f, v) m[f] = v end,
            get_int = function(_, f) return tonumber(m[f]) or 0 end,
            set_int = function(_, f, v) m[f] = v end,
        }
    end,
    get_node_timer = function()
        return { start = function() end, is_started = function() return true end }
    end,
}

-- ------------------------------------------------------------
local fails = 0
local function check(ok, msg)
    print((ok and "ok   " or "MAL  ") .. msg)
    if not ok then fails = fails + 1 end
end

-- Nodos de VoxeLibre que juegos_muerte resuelve al cargar (en el VPS existen).
for _, n in ipairs({ "mcl_core:stonebrick", "mcl_core:stone", "xpanes:bar_flat",
        "mcl_core:bedrock", "mcl_core:goldblock", "mcl_chests:chest" }) do
    reg.nodes[n] = { description = n }
end

local ok, err = pcall(dofile, "init.lua")
check(ok, "init.lua carga" .. (ok and "" or (": " .. tostring(err))))
for _, f in ipairs(mods_loaded) do pcall(f) end

local errors, loaded_msg = {}, nil
for _, l in ipairs(logs) do
    if l.level == "error" then errors[#errors + 1] = l.msg end
    if l.level == "warning" and l.msg:find("cargado:") then loaded_msg = l.msg end
end
check(#errors == 0, "sin logs de error" .. (#errors > 0 and (": " .. errors[1]) or ""))
check(loaded_msg and loaded_msg:find("arcade, juegos_muerte, ajedrez, carreras") ~= nil,
    "log warning de carga: " .. tostring(loaded_msg))
check(#valdivia_gamer.arcade.order == 9, "9 juegos en el menu (Claudio y la carrera son uno) (" .. #valdivia_gamer.arcade.order .. ")")

for _, n in ipairs({ "valdivia_gamer:console", "valdivia_gamer:maquina_claudio",
        "valdivia_gamer:maquina_azul_arriba", "valdivia_gamer:tablero",
        "valdivia_gamer:carrera_largada", "valdivia_gamer:carrera_checkpoint",
        "valdivia_gamer:carrera_meta", "chess:spawn", "chess:king_white" }) do
    check(reg.nodes[n] ~= nil, "nodo " .. n)
end
check(reg.aliases["wetlands_snes:console"] == "valdivia_gamer:console" and
      reg.aliases["wetlands_snes:controller"] == "valdivia_gamer:controller",
      "aliases wetlands_snes:* -> valdivia_gamer:*")
for _, c in ipairs({ "arcade", "snes", "claudio", "carreras", "juegos_muerte" }) do
    check(reg.commands[c] ~= nil, "comando /" .. c)
end

-- Toda textura nombrada en un nodo existe en textures/
local missing = {}
local function tex_ok(t)
    if type(t) ~= "string" or t:find("[%^%[]") then return end
    local f = io.open("textures/" .. t, "rb")
    if f then f:close() else missing[t] = true end
end
for _, d in pairs(reg.nodes) do
    for _, t in ipairs(d.tiles or {}) do tex_ok(t) end
    tex_ok(d.inventory_image)
end
for _, d in pairs(reg.items) do tex_ok(d.inventory_image) end
local mlist = {}
for t in pairs(missing) do mlist[#mlist + 1] = t end
check(#mlist == 0, "todas las texturas existen" .. (#mlist > 0 and (": " .. table.concat(mlist, ", ")) or ""))

-- Recetas: solo items conocidos (VoxeLibre verificados en el VPS o propios)
local known_mcl = { ["mcl_core:iron_ingot"] = 1, ["mcl_core:stone"] = 1, ["mcl_core:glass"] = 1,
    ["mcl_core:goldblock"] = 1, ["mcl_core:tree"] = 1, ["mcl_dye:orange"] = 1,
    ["mcl_dye:blue"] = 1, ["mcl_dye:pink"] = 1 }
local bad = {}
for _, c in ipairs(reg.crafts) do
    for _, row in ipairs(c.recipe or {}) do
        for _, it in ipairs(row) do
            if it ~= "" and not it:find("^group:") and not known_mcl[it]
                    and not reg.nodes[it] and not reg.items[it] then
                bad[#bad + 1] = it
            end
        end
    end
end
check(#bad == 0, "recetas sin items desconocidos" .. (#bad > 0 and (": " .. table.concat(bad, ", ")) or ""))

-- ------------------------------------------------------------
-- jugadores falsos
-- ------------------------------------------------------------
local function new_player(name)
    local p = { name = name, pos = { x = 0, y = 10, z = 0 }, huds = {}, n = 0, attach = nil }
    function p:get_player_name() return self.name end
    function p:is_player() return true end
    function p:get_pos() return { x = self.pos.x, y = self.pos.y, z = self.pos.z } end
    function p:get_attach() return self.attach end
    function p:hud_add(d) self.n = self.n + 1; self.huds[self.n] = d; return self.n end
    function p:hud_change(id, k, v) self.huds[id][k] = v end
    function p:hud_remove(id) self.huds[id] = nil end
    function p:get_inventory_formspec() return self.inv_fs or "" end
    function p:set_inventory_formspec(fs) self.inv_fs = fs end
    function p:get_look_vertical() return 0 end
    function p:set_look_vertical() end
    function p:get_physics_override() return {} end
    function p:set_physics_override() end
    function p:hud_get_flags() return {} end
    function p:hud_set_flags() end
    function p:get_player_control() return {} end
    players[name] = p
    return p
end

local function sit_in_car(p)
    local car  = { ent = { name = "automobiles_beetle:beetle", driver_name = p.name } }
    function car:get_luaentity() return self.ent end
    function car:get_attach() return nil end
    local seat = { ent = { name = "automobiles_lib:pivot_mesh" } }
    function seat:get_luaentity() return self.ent end
    function seat:get_attach() return car end
    p.attach = seat
end

local function tick(dt)
    clock = clock + dt
    for _, f in ipairs(steps) do f(dt) end
end

local function place(name, pos, placer)
    map[key(pos)] = { name = name, param2 = 0 }
    local d = reg.nodes[name]
    if d.on_construct then d.on_construct(pos) end
    if d.after_place_node then return d.after_place_node(pos, placer, nil) end
end

local function send_fields(p, formname, fields)
    for _, f in ipairs(fields_cbs) do
        if f(p, formname, fields) then return end
    end
end

-- maquina de 2 nodos
local gabo = new_player("gabo")
local m = { x = 100, y = 0, z = 100 }
place("valdivia_gamer:maquina_claudio", m, gabo)
check(minetest.get_node({ x = 100, y = 1, z = 100 }).name == "valdivia_gamer:maquina_claudio_arriba",
    "maquina: al colocarla aparece la pantalla arriba")
minetest.remove_node({ x = 100, y = 1, z = 100 })
check(minetest.get_node(m).name == "air", "maquina: romper la pantalla quita la maquina entera")
map[key({ x = 200, y = 1, z = 200 })] = { name = "valdivia_gamer:tablero" }
place("valdivia_gamer:maquina_azul", { x = 200, y = 0, z = 200 }, gabo)
check(minetest.get_node({ x = 200, y = 0, z = 200 }).name == "air", "maquina: sin espacio arriba no se coloca")

-- tablero
place("valdivia_gamer:tablero", { x = 0, y = 50, z = 0 }, gabo)
local info = minetest.get_meta({ x = 0, y = 50, z = 0 }):get_string("infotext")
check(info:find("RECORDS DE LA SALA GAMER") and info:find("Claudio's Game"), "tablero: infotext con records")

-- pista: largada (0,10,0), CP1 (60,10,0), CP2 (60,10,60); circuito vuelve a la largada
local function poste(tipo, pos, fields)
    place("valdivia_gamer:carrera_" .. tipo, pos, gabo)
    reg.nodes["valdivia_gamer:carrera_" .. tipo].on_rightclick(pos, nil, gabo, nil)
    fields.guardar = "Guardar"
    send_fields(gabo, gabo.last_form, fields)
end
poste("largada", { x = 0, y = 10, z = -3 }, { pista = "Costanera" })
poste("checkpoint", { x = 60, y = 10, z = -3 }, { pista = "Costanera", numero = "1" })
poste("checkpoint", { x = 63, y = 10, z = 60 }, { pista = "Costanera", numero = "2" })
local car = valdivia_gamer.carreras
check(#car.lista_pistas() == 1 and car.lista_pistas()[1] == "Costanera", "pista registrada con 3 postes")

-- un no-admin no puede poner postes
local luci = new_player("luci")
place("valdivia_gamer:carrera_largada", { x = 500, y = 10, z = 500 }, luci)
check(minetest.get_node({ x = 500, y = 10, z = 500 }).name == "air", "postes: solo un admin los coloca")

-- a pie no parte
gabo.pos = { x = 0, y = 10, z = 0 }
tick(0.11)
check(not gabo.huds[1], "a pie no parte la carrera")

-- maneja el circuito: (lejos) -> largada -> CP1 -> CP2 -> largada, ~30 nodos/s
sit_in_car(gabo)
gabo.pos = { x = -40, y = 10, z = 0 }
tick(0.11)
local function drive_to(tx, tz)
    for _ = 1, 400 do
        local dx, dz = tx - gabo.pos.x, tz - gabo.pos.z
        local d = math.sqrt(dx * dx + dz * dz)
        if d < 0.5 then return end
        local stepl = math.min(d, 3)
        gabo.pos = { x = gabo.pos.x + dx / d * stepl, y = 10, z = gabo.pos.z + dz / d * stepl }
        tick(0.1)
    end
end
drive_to(0, 0)
local hud_txt
for _, h in pairs(gabo.huds) do hud_txt = h.text end
check(hud_txt and hud_txt:find("Costanera") and hud_txt:find("CP 1/2"), "carrera parte en la largada: HUD '" .. tostring(hud_txt) .. "'")
drive_to(60, 0); drive_to(60, 60); drive_to(0, 60); drive_to(0, 0)
local best = car.mejor_tiempo("Costanera")
check(best and best.name == "gabo" and best.t > 5 and best.t < 15,
    "circuito completo: tiempo guardado " .. (best and car.fmt(best.t) or "nil"))
local left = 0
for _ in pairs(gabo.huds) do left = left + 1 end
check(left == 0, "al llegar se quita el HUD")
local rec_chat = false
for _, c in ipairs(chat) do if c:find("Nuevo record en la pista 'Costanera'") then rec_chat = true end end
check(rec_chat, "aviso por chat del record")

-- no reparte de inmediato estando en la largada; si sale y vuelve, si
tick(0.1); tick(0.1)
check(next(gabo.huds) == nil, "despues de llegar no reinicia sin salir de la largada")
drive_to(-30, 0); drive_to(0, 0)
check(next(gabo.huds) ~= nil, "saliendo y volviendo parte otra carrera")

-- bajarse del auto cancela
gabo.attach = nil
tick(0.11)
check(next(gabo.huds) == nil, "bajarse del auto cancela la carrera")

-- /carreras
local okc, out = reg.commands.carreras.func("luci", "")
check(okc and out:find("Costanera") and out:find("record gabo"), "/carreras lista la pista y su record")
okc, out = reg.commands.carreras.func("luci", "borrar Costanera")
check(not okc, "/carreras borrar: solo admin")

-- romper un checkpoint lo saca de la pista
minetest.remove_node({ x = 63, y = 10, z = 60 })
okc, out = reg.commands.carreras.func("gabo", "")
check(out:find("1 checkpoints"), "romper un poste lo quita del registro")

-- formspec del arcade: el patron del arcade no se come los formularios de carreras
check(gabo.last_form == "valdivia_gamer:carrera_checkpoint", "formspecs de carreras con nombre propio")

print(fails == 0 and "TODO OK" or (fails .. " FALLAS"))
os.exit(fails == 0 and 0 or 1)
