-- ============================================================
-- Carrera Claudio - Claudio's Game multijugador 2.0 (2 a 6 jugadores)
--
-- La version web enfrenta a 2 por WebRTC. Aqui todos estan en el mismo
-- servidor, asi que la carrera vive entera en el server: mismo mapa, misma
-- cuenta regresiva y nada de latencia que compensar.
--
--   SALA     El primero abre la sala (aviso por chat, /claudio para unirse).
--            Cada uno recibe un color. ESPACIO = listo; los listos saltan.
--            Parte cuando todos estan listos, o 15 s despues de haber 2
--            listos (los que no, esperan la proxima).
--   CARRERA  Meta a 500 m (linea a cuadros). Si caes, reapareces al inicio de
--            tu ultima plataforma: todos llegan, el tiempo decide. A la
--            derecha, una barra de progreso por color. Rivales fuera de vista
--            = flecha de su color en el borde.
--   FINAL    Cuando todos llegan (o 45 s despues del primero): podio, record
--            de mejor tiempo y aviso por chat. ESPACIO = volver a la sala.
-- ============================================================

local arcade  = valdivia_gamer.arcade
local core    = valdivia_gamer.claudio_core
local claudio = valdivia_gamer.claudio

local GAME_ID      = "claudio_carrera"
local W, H         = claudio.W, claudio.H
local MAX_PLAYERS  = 6
local FINISH_M     = 500
local FINISH_X     = core.x_for_meters(FINISH_M)
local COUNTDOWN    = 3
local AUTO_START   = 15     -- s desde que hay 2 listos hasta partir igual
local RESPAWN      = 1.2    -- s de castigo al caer
local FREEZE       = 0.6    -- s quieto (parpadeando) al reaparecer, para prepararse
local AFTER_FIRST  = 45     -- s que tienen los demas tras la llegada del primero
local MAX_RACE     = 300    -- tope duro de una carrera
local ANNOUNCE_GAP = 60

local COLORS = {
    { px = "orange", name = "NARANJO",  hex = 0xE8833A, chat = "#E8833A" },
    { px = "purple", name = "LAVANDA",  hex = 0xB48CF0, chat = "#B48CF0" },
    { px = "cyan",   name = "CELESTE",  hex = 0x4FD6F0, chat = "#4FD6F0" },
    { px = "lime",   name = "VERDE",    hex = 0x9BE05A, chat = "#9BE05A" },
    { px = "pink",   name = "ROSADO",   hex = 0xF28CC8, chat = "#F28CC8" },
    { px = "yellow", name = "AMARILLO", hex = 0xF0D84A, chat = "#F0D84A" },
}

local lobby         = nil   -- { members = {s...}, world, ready_since }
local races         = {}    -- carreras en curso (set)
local last_announce = {}

-- ------------------------------------------------------------
-- utilidades
-- ------------------------------------------------------------

local function now()
    return minetest.get_us_time() / 1e6
end

local function valid(s)
    return arcade.sessions[s.pname] == s
end

-- Solo manda al cliente las lineas de texto que cambiaron.
local function line(s, slot, text, color)
    s._lines = s._lines or {}
    local key = text .. "|" .. tostring(color)
    if s._lines[slot] == key then return end
    s._lines[slot] = key
    s.screen:line(slot, text, color)
end

local function fmt_time(t)
    return string.format("%.1f s", t)
end

local function chat_all(color_hex, msg)
    minetest.chat_send_all(minetest.colorize(color_hex, msg))
end

local function new_lobby()
    return { members = {}, world = core.new_world(claudio.new_seed()) }
end

local function free_color(members)
    local used = {}
    for _, m in ipairs(members) do used[m.color] = true end
    for i = 1, #COLORS do
        if not used[i] then return i end
    end
    return 1
end

local function prune(list)
    for i = #list, 1, -1 do
        if not valid(list[i]) then table.remove(list, i) end
    end
end

-- Barra lateral: una columna por color, llena segun el progreso (0..1).
local function draw_bars(sc, entries)
    for c = 1, #COLORS do
        for row = 1, H do sc:pset(c, row, "off") end
    end
    for _, e in ipairs(entries) do
        local n = math.max(1, math.min(H, math.floor(e.frac * H + 0.5)))
        for row = H - n + 1, H do
            sc:pset(e.color, row, COLORS[e.color].px)
        end
        if e.done then sc:pset(e.color, 1, "white") end
    end
end

-- ------------------------------------------------------------
-- SALA
-- ------------------------------------------------------------

local function join_lobby(s)
    if not lobby then lobby = new_lobby() end
    prune(lobby.members)
    if #lobby.members >= MAX_PLAYERS then
        minetest.chat_send_player(s.pname,
            "La sala de la Carrera Claudio esta llena (6). Prueba en un ratito.")
        return false
    end
    s.mode   = "lobby"
    s.color  = free_color(lobby.members)
    s.ready  = false
    s.race   = nil
    s._lines = nil
    table.insert(lobby.members, s)

    local t = now()
    if #lobby.members == 1 and (last_announce[s.pname] or -1e9) + ANNOUNCE_GAP < t then
        last_announce[s.pname] = t
        chat_all("#E8833A", s.pname .. " abrio una Carrera Claudio! Unete con /claudio" ..
            " o desde la consola (hasta 6 jugadores)")
    else
        for _, m in ipairs(lobby.members) do
            if m ~= s then
                minetest.chat_send_player(m.pname, minetest.colorize(
                    COLORS[s.color].chat, s.pname .. " entro a la sala (" ..
                    COLORS[s.color].name .. ")"))
            end
        end
    end
    return true
end

local function draw_lobby(s)
    local sc  = s.screen
    local cam = -6
    claudio.draw_world(sc, lobby.world, cam)

    local bars = {}
    local mine
    for i, m in ipairs(lobby.members) do
        local hop = m.ready and (math.floor((s.t + i * 0.13) * 3) % 2 == 0)
        local fake = {
            x = 1.5 + (i - 1) * 2.6, y = hop and 10 or 11,
            on_ground = not m.ready, time = s.t,
        }
        if m == s then mine = fake
        else claudio.draw_runner(sc, fake, cam, COLORS[m.color].px) end
        bars[#bars + 1] = { color = m.color, frac = m.ready and 1 or 0, done = m.ready }
    end
    if mine then claudio.draw_runner(sc, mine, cam, COLORS[s.color].px) end
    draw_bars(sc, bars)

    local ready, total = 0, #lobby.members
    for _, m in ipairs(lobby.members) do if m.ready then ready = ready + 1 end end

    local col = COLORS[s.color]
    line(s, "title", "CARRERA CLAUDIO  -  eres " .. col.name, col.hex)
    if total < 2 then
        line(s, "big", "ESPERANDO JUGADORES" .. string.rep(".", math.floor(s.t * 2) % 4), 0xFF6666)
    elseif lobby.ready_since then
        local left = math.max(0, math.ceil(AUTO_START - (now() - lobby.ready_since)))
        line(s, "big", "PARTE EN " .. left .. " s", 0xFFE066)
    else
        line(s, "big", "SALA: " .. total .. " JUGADORES", 0xFFE066)
    end
    line(s, "status", "Listos " .. ready .. "/" .. total .. "     " ..
        (s.ready and "TU: LISTO" or (arcade.key_jump(s) .. " = estoy listo")), 0xFFFFFF)
    line(s, "hint", arcade.hint_text(s, { pc = "Meta a " .. FINISH_M .. " m, hasta 6 jugadores",
        touch = "Meta a " .. FINISH_M .. " m" }), 0x99AACC)
end

-- ------------------------------------------------------------
-- CARRERA
-- ------------------------------------------------------------

local function start_race(list)
    local race = {
        world    = lobby.world,
        members  = list,
        start_at = now() + COUNTDOWN,
        finished = 0,
    }
    for _, s in ipairs(list) do
        for i, m in ipairs(lobby.members) do
            if m == s then table.remove(lobby.members, i) break end
        end
        s.mode        = "race"
        s.race        = race
        s.runner      = core.new_runner()
        s.falls       = 0
        s.finish_time = nil
        s.respawn_at  = nil
        s.last_ground = s.runner.x
        s.go          = false
        s._lines      = nil
        line(s, "big", tostring(COUNTDOWN), 0xFFE066)
    end
    races[race] = true
    -- Los que no estaban listos siguen en la sala, con otro mapa.
    if #lobby.members == 0 then
        lobby = nil
    else
        lobby.world, lobby.ready_since = core.new_world(claudio.new_seed()), nil
    end
end

local function progress_x(s)
    if s.finish_time then return FINISH_X end
    return s.runner.best_x
end

-- Orden: primero los que llegaron (por tiempo), luego por distancia.
local function standings(race)
    local list = {}
    for _, s in ipairs(race.members) do
        if valid(s) then list[#list + 1] = s end
    end
    table.sort(list, function(a, b)
        if a.finish_time and b.finish_time then return a.finish_time < b.finish_time end
        if a.finish_time or b.finish_time then return a.finish_time ~= nil end
        return a.runner.best_x > b.runner.best_x
    end)
    for i, s in ipairs(list) do s.place = i end
    return list
end

local function race_camera(s, list)
    local r = s.runner
    if s.finish_time then
        -- Ya llegaste: la camara sigue al primero que aun corre.
        for _, m in ipairs(list) do
            if not m.finish_time and not m.runner.dead then return claudio.cam_for(m.runner) end
        end
        return claudio.cam_for({ x = FINISH_X })
    end
    return claudio.cam_for(r)
end

local function draw_race(s)
    local race = s.race
    local sc   = s.screen
    local list = standings(race)
    local cam  = race_camera(s, list)

    claudio.draw_world(sc, race.world, cam)
    claudio.draw_finish(sc, cam, FINISH_X, s.t)

    local bars = {}
    for _, m in ipairs(list) do
        bars[#bars + 1] = {
            color = m.color, done = m.finish_time ~= nil,
            frac  = math.min(1, (progress_x(m) - core.START_X) / (FINISH_X - core.START_X)),
        }
        local mr = m.runner
        if m ~= s and not m.finish_time and not mr.dead then
            if not claudio.draw_runner(sc, mr, cam, COLORS[m.color].px) then
                -- Fuera de vista: flecha parpadeante de su color en el borde.
                if math.floor(s.t * 4) % 2 == 0 then
                    local row = math.max(1, math.min(H, math.floor(mr.y) - 1))
                    sc:set(mr.x < cam and 1 or W, row, COLORS[m.color].px)
                end
            end
        end
    end
    local blink = s.freeze_until and math.floor(s.t * 8) % 2 == 0
    if not s.finish_time and not s.runner.dead and not blink then
        claudio.draw_runner(sc, s.runner, cam, COLORS[s.color].px)
    end
    draw_bars(sc, bars)

    local col = COLORS[s.color]
    line(s, "title", "CARRERA CLAUDIO  -  eres " .. col.name, col.hex)
    local meters = math.min(FINISH_M, core.meters(s.runner))
    local txt
    if s.finish_time then
        txt = "LLEGASTE " .. s.place .. "o en " .. fmt_time(s.finish_time) ..
            "  -  esperando al resto"
    else
        txt = "Lugar " .. s.place .. "/" .. #list .. "    " .. meters .. " / " ..
            FINISH_M .. " m    Caidas " .. s.falls
    end
    line(s, "status", txt, 0xFFFFFF)
end

local function race_step(s, dtime, pressed, ctrl)
    local race = s.race
    local t    = now()
    local left = race.start_at - t

    if left > 0 then
        line(s, "big", tostring(math.ceil(left)), 0xFFE066)
        line(s, "hint", arcade.hint_text(s, { pc = "ESPACIO saltar   A/D lento/rapido",
            touch = "SALTO o toca = saltar" }), 0x99AACC)
        draw_race(s)
        return
    end
    if not s.go then
        s.go = true
        line(s, "big", "YA!", 0x9BE05A)
        s.ya_until = t + 0.8
    elseif s.ya_until and t > s.ya_until then
        s.ya_until = nil
        if not s.finish_time and not s.respawn_at then line(s, "big", "") end
    end

    local r = s.runner
    if s.finish_time then
        -- espectador
    elseif r.dead then
        if not s.respawn_at then
            s.respawn_at = t + RESPAWN
            s.falls = s.falls + 1
            line(s, "big", "CAISTE!", 0xFF6666)
        elseif t >= s.respawn_at then
            local p    = core.platform_at(race.world, s.last_ground)
            local best = r.best_x
            s.runner = core.new_runner(core.respawn_x(p), p.y)
            s.runner.best_x = best
            s.respawn_at   = nil
            s.freeze_until = t + FREEZE
            line(s, "big", "")
        end
    elseif s.freeze_until and t < s.freeze_until then
        -- recien reaparecido: quieto un momento (draw_race lo hace parpadear)
    else
        s.freeze_until = nil
        core.step(r, race.world, dtime, claudio.read_input(pressed, ctrl))
        if r.on_ground then s.last_ground = r.x end
        if r.x >= FINISH_X then
            -- Momento exacto en que cruzo la linea dentro de este paso: sin
            -- esto, todos los que llegan en el mismo paso empatan.
            local over = (r.x - FINISH_X) / math.max(r.vx, 1)
            s.finish_time = math.max(0.1, t - race.start_at - over)
            race.finished = race.finished + 1
            race.first_finish_at = race.first_finish_at or t
            line(s, "big", race.finished == 1 and "PRIMER LUGAR!" or
                ("LLEGASTE " .. race.finished .. "o!"), COLORS[s.color].hex)
            for _, m in ipairs(race.members) do
                if valid(m) and m ~= s then
                    minetest.chat_send_player(m.pname, minetest.colorize(COLORS[s.color].chat,
                        s.pname .. " llego a la meta (" .. race.finished .. "o, " ..
                        fmt_time(s.finish_time) .. ")"))
                end
            end
        end
    end
    draw_race(s)
end

local function end_race(race)
    races[race] = nil
    local list = standings(race)
    if #list == 0 then return end

    local podium = {}
    for i = 1, math.min(3, #list) do
        local m = list[i]
        podium[#podium + 1] = i .. ". " .. m.pname .. " " ..
            (m.finish_time and fmt_time(m.finish_time) or (core.meters(m.runner) .. " m"))
    end
    local podium_txt = table.concat(podium, "\n")

    for _, s in ipairs(list) do
        -- El record de este juego es el mejor tiempo (en decimas, menor gana).
        s.score = s.finish_time and math.max(1, math.floor(s.finish_time * 10 + 0.5)) or 0
        local head = s.place == 1 and "GANASTE LA CARRERA!" or
            ("LUGAR " .. s.place .. " DE " .. #list)
        arcade.game_over(s, head)
        s._lines = nil
        s.screen:line("big", head .. "\n\n" .. podium_txt, 0xFFE066)
        s.screen:line("status", s.rank and ("NUEVO RECORD #" .. s.rank .. "!") or
            (s.finish_time and ("Tu tiempo: " .. fmt_time(s.finish_time)) or "No alcanzaste a llegar"))
        arcade.hint(s, { pc = "ESPACIO = otra carrera", touch = "SALTO = otra carrera" })
    end

    local w = list[1]
    if #list >= 2 then
        chat_all(COLORS[w.color].chat, "Carrera Claudio: gano " .. w.pname .. " " ..
            (w.finish_time and ("en " .. fmt_time(w.finish_time)) or
                ("con " .. core.meters(w.runner) .. " m")) ..
            " (" .. #list .. " jugadores)")
    end
end

-- Logica comun a sala y carreras: una vez por paso del servidor.
minetest.register_globalstep(function()
    local t = now()

    if lobby then
        prune(lobby.members)
        if #lobby.members == 0 then
            lobby = nil
        else
            local ready = {}
            for _, m in ipairs(lobby.members) do
                if m.ready then ready[#ready + 1] = m end
            end
            if #ready >= 2 and #ready == #lobby.members then
                start_race(ready)
            elseif #ready >= 2 then
                lobby.ready_since = lobby.ready_since or t
                if t - lobby.ready_since >= AUTO_START then start_race(ready) end
            else
                lobby.ready_since = nil
            end
        end
    end

    for race in pairs(races) do
        local present, done, min_x, max_x = 0, 0, math.huge, -math.huge
        for _, s in ipairs(race.members) do
            if valid(s) then
                present = present + 1
                if s.finish_time then
                    done = done + 1
                else
                    min_x = math.min(min_x, s.runner.x, s.last_ground or s.runner.x)
                    max_x = math.max(max_x, s.runner.x)
                end
            end
        end
        if present > 0 and max_x > -math.huge then
            core.extend(race.world, math.max(max_x + W + 10, FINISH_X + W), min_x - W)
        end
        if present == 0 then
            races[race] = nil
        elseif done == present
                or (race.first_finish_at and t - race.first_finish_at > AFTER_FIRST)
                or t - race.start_at > MAX_RACE then
            end_race(race)
        end
    end
end)

-- ------------------------------------------------------------
-- REGISTRO
-- ------------------------------------------------------------

arcade.register_game({
    id       = GAME_ID,
    title    = "Carrera Claudio (2-6)",
    desc     = "Carrera multijugador a 500 m",
    realtime = true,
    w = W, h = H, scale = 1.2,
    panel_w = #COLORS, panel_h = H,
    controls = { pc = "ESPACIO = estoy listo", touch = "SALTO o toca = estoy listo" },
    lower_is_better = true,
    restart_delay   = 2,
    format_score = function(score) return fmt_time(score / 10) end,

    on_start = function(s)
        if not join_lobby(s) then
            minetest.after(0, arcade.stop, s.pname)
            return
        end
        draw_lobby(s)
    end,

    on_stop = function(s)
        if lobby and s.mode == "lobby" then
            for i, m in ipairs(lobby.members) do
                if m == s then table.remove(lobby.members, i) break end
            end
        end
    end,

    on_step = function(s, dtime, pressed, ctrl)
        if s.mode == "lobby" then
            if pressed.jump or pressed.up then s.ready = not s.ready end
            draw_lobby(s)
        elseif s.mode == "race" then
            race_step(s, dtime, pressed, ctrl)
        end
    end,
})

minetest.register_chatcommand("claudio", {
    description = "Entra a la sala de la Carrera Claudio (2 a 6 jugadores)",
    func = function(name)
        if not minetest.get_player_by_name(name) then
            return false, "No estas conectado."
        end
        arcade.start(name, GAME_ID)
        return true
    end,
})
