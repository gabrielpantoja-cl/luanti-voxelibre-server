-- Simulador headless del arcade + Claudio's Game (practica + carrera).
-- Imita lo minimo de la API de Luanti y hace jugar a bots, sin servidor.
--
--   cd server/mods/valdivia_gamer && lua tools/sim_carrera.lua
--
-- Escenarios:
--   1. Practica: un bot juega solo, cae, queda record en metros, sigue en la
--      sala y parte de nuevo; S solo avisa por chat que busca rival.
--   2. Carrera de 4: listos con S, cuenta regresiva, carrera, meta, podio sin
--      record, aviso por chat y vuelta a la practica.
--   3. Partida automatica: 2 listos + 1 sin listo -> parte a los 15 s y el
--      tercero sigue practicando.
--   4. Un jugador se desconecta a mitad de carrera: la carrera sigue y termina.
--   5. Sala llena: el septimo no entra.

local STEP = 0.09            -- dedicated_server_step de Valdivia
math.randomseed(tonumber(os.getenv("SIM_SEED") or "") or os.time())
local clock = 0              -- segundos simulados

-- ------------------------------------------------------------
-- mock de minetest
-- ------------------------------------------------------------
local globalsteps, on_leave, chat_log, commands = {}, {}, {}, {}
local players, afters = {}, {}
local storage_data = {}
local ser_cache, ser_n = {}, 0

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
    register_on_leaveplayer = function(f) on_leave[#on_leave + 1] = f end,
    register_on_dieplayer = function() end,
    register_on_shutdown = function() end,
    register_on_player_hpchange = function() end,
    register_on_punchplayer = function() end,
    get_player_window_information = function() return nil end,
    node_dig = function() return true end,
    node_punch = function() end,
    item_place = function(i) return i end,
    register_on_player_receive_fields = function() end,
    register_chatcommand = function(n, d) commands[n] = d end,
    registered_chatcommands = commands,
    chat_send_all = function(m) chat_log[#chat_log + 1] = "ALL: " .. m end,
    chat_send_player = function(p, m) chat_log[#chat_log + 1] = p .. ": " .. m end,
    colorize = function(_, m) return m end,
    formspec_escape = function(t) return t end,
    show_formspec = function() end,
    close_formspec = function() end,
    after = function(t, f, ...) afters[#afters + 1] = { at = clock + t, f = f, args = { ... } } end,
    get_player_by_name = function(n) return players[n] end,
}

local function new_player(name)
    local p = { name = name, ctrl = {}, huds = {}, hud_n = 0 }
    function p:get_player_name() return self.name end
    function p:is_player() return true end
    function p:get_player_control() return self.ctrl end
    function p:hud_add(def) self.hud_n = self.hud_n + 1; self.huds[self.hud_n] = def; return self.hud_n end
    function p:hud_change(id, k, v) assert(self.huds[id], "hud_change sobre id inexistente"); self.huds[id][k] = v end
    function p:hud_remove(id) self.huds[id] = nil end
    function p:get_physics_override() return {} end
    function p:set_physics_override() end
    function p:hud_get_flags() return {} end
    function p:hud_set_flags() end
    function p:get_inventory_formspec() return self.inv_fs or "" end
    function p:set_inventory_formspec(fs) self.inv_fs = fs end
    function p:get_look_vertical() return 0 end
    function p:set_look_vertical() end
    players[name] = p
    return p
end

local function leave(name)
    local p = players[name]
    for _, f in ipairs(on_leave) do f(p) end
    players[name] = nil
end

local function tick()
    clock = clock + STEP
    for i = #afters, 1, -1 do
        local a = afters[i]
        if a.at <= clock then table.remove(afters, i); a.f(table.unpack(a.args)) end
    end
    for _, f in ipairs(globalsteps) do f(STEP) end
    -- SIM_TRACE=<jugador> imprime su runner en cada paso de la carrera.
    local who = os.getenv("SIM_TRACE")
    local ts  = who and valdivia_gamer.arcade.sessions[who]
    if ts and ts.mode == "race" and ts.runner then
        local r = ts.runner
        if r.dead and (ts._traced_plats or 0) < math.floor(r.x) - 5 then
            ts._traced_plats = math.floor(r.x)
            local o = {}
            for _, p in ipairs(ts.race.world.plats) do
                if p.x > r.x - 15 and p.x < r.x + 10 then
                    o[#o + 1] = string.format("[x%d..%d y%d]", p.x, p.x + p.w, p.y)
                end
            end
            print("  plataformas: " .. table.concat(o, " "))
        end
        print(string.format("  t=%.2f x=%.2f y=%.2f vy=%.1f suelo=%s cae=%s salto=%s meta=%s",
            clock, r.x, r.y, r.vy, tostring(r.on_ground), tostring(r.dead),
            tostring(players[who] and players[who].ctrl.jump), tostring(ts.finish_time)))
    end
end

-- ------------------------------------------------------------
-- carga (igual que init.lua, solo lo del arcade)
-- ------------------------------------------------------------
valdivia_gamer = {}
valdivia_gamer.arcade       = dofile("arcade/arcade.lua")
valdivia_gamer.claudio_core = dofile("claudio/core.lua")
dofile("arcade/games/claudio.lua")
dofile("arcade/games/claudio_carrera.lua")
local arcade = valdivia_gamer.arcade
local core   = valdivia_gamer.claudio_core

local function hud_text(name, slot)
    local s = arcade.sessions[name]
    local p = players[name]
    if not (s and s.screen and p) then return "" end
    local id = s.screen.texts[slot]
    return id and p.huds[id] and p.huds[id].text or ""
end

-- ------------------------------------------------------------
-- bot: salta cerca del borde de su plataforma (salto completo)
-- skill < 1 => a veces salta tarde (para que haya caidas)
-- ------------------------------------------------------------
local rng_state = 7
local function rnd()
    rng_state = (rng_state * 16807) % 2147483647
    return rng_state / 2147483647
end

local function bot_control(name, skill)
    local p, s = players[name], arcade.sessions[name]
    p.ctrl = {}
    if not s or s.over then return end
    if s.mode == "practice" and not s.ready and not s._bot_lazy and not s._bot_solo then
        -- S (flanco): una pulsacion cada dos pasos hasta quedar listo
        p.ctrl.down = (math.floor(clock / STEP) % 2 == 0)
    end
    if s.mode == "results" then return end
    local r = s.runner
    local w = (s.race and s.race.world) or s.world
    if not r or not w or r.dead then return end
    if s._hold and s._hold > 0 then
        s._hold = s._hold - STEP
        p.ctrl.jump = true
        return
    end
    if r.on_ground then
        for i, pl in ipairs(w.plats) do
            if r.y == pl.y and r.x <= pl.x + pl.w + core.HITBOX_HALF then
                -- Apunta como una persona: si la siguiente esta cerca y es
                -- corta, toque cortito; si no, salto largo.
                local nx = w.plats[i + 1]
                local near = nx and (nx.x - (pl.x + pl.w)) <= 2 and nx.w <= 5 and nx.y >= pl.y
                local edge = pl.x + pl.w + core.HITBOX_HALF - r.x
                if edge >= 0 and edge < 0.4 + rnd() * 0.5 then
                    if rnd() < skill then
                        p.ctrl.jump = true
                        s._hold = near and (0.05 + rnd() * 0.1) or (0.12 + rnd() * 0.4)
                    end
                end
                break
            end
        end
    end
end

local function run_until(cond, max_s, bots)
    local limit = clock + max_s
    while clock < limit do
        for name, skill in pairs(bots) do
            if players[name] then bot_control(name, skill) end
        end
        tick()
        if cond() then return true end
    end
    return false
end

local fails = 0
local function check(ok, msg)
    print((ok and "ok   " or "MAL  ") .. msg)
    if not ok then fails = fails + 1 end
end

local function press(name, key)
    players[name].ctrl = {}; tick()
    players[name].ctrl = { [key] = true }; tick()
    players[name].ctrl = {}; tick()
end

-- 1 -------------------------------------------------------------
chat_log = {}
new_player("solo")
commands.claudio.func("solo")
local s = arcade.sessions.solo
arcade.sessions.solo._bot_solo = true
check(s and s.mode == "practice", "practica: /claudio entra a practicar")
local ok = run_until(function() return s.dead_at ~= nil end, 120, { solo = 0.97 })
local died_at = s.score
check(ok, "practica: cae (" .. tostring(died_at) .. " m)")
local best = arcade.best_score("claudio")
check(best and best.name == "solo" and best.score == died_at, "practica: record guardado en metros")
check(arcade.fmt("claudio", best.score) == died_at .. " m", "practica: record se muestra en metros")
check(arcade.sessions.solo == s and not s.over, "practica: al caer sigue en el juego (no hay GAME OVER)")
ok = run_until(function() return s.dead_at == nil end, 3, {})
check(ok and s.mode == "practice" and not s.runner.dead, "practica: parte de nuevo sola")
press("solo", "down")
check(s.ready, "practica: S = listo")
local asked = false
for _, m in ipairs(chat_log) do if m:find("busca rival") then asked = true end end
check(asked, "practica: solo en la sala, S avisa por chat que busca rival")
press("solo", "down")
check(not s.ready, "practica: S de nuevo = cancelar")
local cells = 0
for _ in pairs(players.solo.huds) do cells = cells + 1 end
-- 30x15 celdas + 6x15 del panel + 4 textos + 1 fondo opaco del modo inmersivo
check(cells <= 30 * 15 + 6 * 15 + 5, "practica: " .. cells .. " elementos HUD")
arcade.stop("solo", true)
local left = 0
for _ in pairs(players.solo.huds) do left = left + 1 end
check(left == 0, "practica: al salir no quedan HUD colgando")

-- 2 -------------------------------------------------------------
chat_log = {}
local racers = { ana = 0.99, beto = 0.9, cata = 0.8, dani = 0.97 }
for name in pairs(racers) do new_player(name); commands.claudio.func(name) end
local colors = {}
for name in pairs(racers) do colors[arcade.sessions[name].color] = true end
local ncol = 0
for _ in pairs(colors) do ncol = ncol + 1 end
check(ncol == 4, "carrera: 4 jugadores con 4 colores distintos")
local spam = 0
for _, m in ipairs(chat_log) do if m:find("^ALL:") then spam = spam + 1 end end
check(spam == 0, "carrera: entrar a practicar no avisa a todo el servidor")

ok = run_until(function() return arcade.sessions.ana.mode == "race" end, 5, racers)
check(ok, "carrera: todos listos con S -> parte")
check(hud_text("ana", "big"):match("^%d$") ~= nil, "carrera: cuenta regresiva (" .. hud_text("ana", "big") .. ")")
local race = arcade.sessions.ana.race
for name in pairs(racers) do
    check(arcade.sessions[name].race == race, "carrera: " .. name .. " en la misma carrera")
end

ok = run_until(function()
    for name in pairs(racers) do
        if arcade.sessions[name].mode ~= "results" then return false end
    end
    return true
end, 400, racers)
check(ok, "carrera: termina")
local finished, falls = 0, 0
for name in pairs(racers) do
    local x = arcade.sessions[name]
    if x.finish_time then finished = finished + 1 end
    falls = falls + (x.falls or 0)
    print(string.format("       %-5s lugar %d  %s  caidas %d", name, x.place,
        x.finish_time and string.format("%.1f s", x.finish_time) or (core.meters(x.runner) .. " m"), x.falls))
end
check(finished >= 1, "carrera: " .. finished .. "/4 llegaron a la meta")
check(falls > 0, "carrera: hubo caidas y reapariciones (" .. falls .. ")")
local places = {}
for name in pairs(racers) do places[arcade.sessions[name].place] = name end
check(places[1] and places[2] and places[3] and places[4], "carrera: lugares 1 a 4 sin repetir")
check(hud_text(places[1], "big"):find("^GANASTE LA CARRERA!") ~= nil, "carrera: el 1o ve GANASTE")
check(#arcade.get_scores("claudio_carrera") == 0, "carrera: no guarda record de tiempo")
local announced = false
for _, m in ipairs(chat_log) do if m:find("Carrera Claudio: gano") then announced = true end end
check(announced, "carrera: aviso del ganador por chat")

-- ESPACIO justo al terminar no salta el podio; al rato vuelve a practicar solo
press("ana", "jump")
check(arcade.sessions.ana.mode == "results", "podio: ESPACIO justo al terminar no lo salta")
ok = run_until(function()
    for name in pairs(racers) do
        if arcade.sessions[name].mode ~= "practice" then return false end
    end
    return true
end, 6, {})
check(ok, "podio: todos vuelven a practicar")
check(not arcade.sessions.ana.ready, "podio: vuelven sin estar listos")
for name in pairs(racers) do arcade.stop(name, true) end
tick()

-- 3 -------------------------------------------------------------
for _, n in ipairs({ "e1", "e2", "e3" }) do new_player(n); commands.claudio.func(n) end
arcade.sessions.e3._bot_lazy = true
local bots3 = { e1 = 0.95, e2 = 0.95, e3 = 0.95 }
run_until(function() return arcade.sessions.e1.ready and arcade.sessions.e2.ready end, 3, bots3)
local t0 = clock
ok = run_until(function() return arcade.sessions.e1.mode == "race" end, 20, bots3)
check(ok and clock - t0 >= 14, string.format("auto: parte sola a los %.1f s con 2 listos", clock - t0))
check(arcade.sessions.e3.mode == "practice", "auto: el que no estaba listo sigue practicando")

-- 4 -------------------------------------------------------------
run_until(function() return arcade.sessions.e1.go end, 5, bots3)
run_until(function() return false end, 3, bots3)
leave("e2")
ok = run_until(function() return arcade.sessions.e1.mode == "results" end, 400, { e1 = 0.95, e3 = 0.95 })
check(ok, "abandono: la carrera sigue y termina sin el que se fue")
for _, n in ipairs({ "e1", "e3" }) do arcade.stop(n, true) end
tick()

-- 5 -------------------------------------------------------------
for i = 1, 7 do new_player("f" .. i); commands.claudio.func("f" .. i) end
tick()
local inside = 0
for i = 1, 7 do
    local x = arcade.sessions["f" .. i]
    if x and x.mode == "practice" then inside = inside + 1 end
end
check(inside == 6, "sala llena: entran 6 de 7")

print(fails == 0 and "TODO OK" or (fails .. " FALLAS"))
os.exit(fails == 0 and 0 or 1)
