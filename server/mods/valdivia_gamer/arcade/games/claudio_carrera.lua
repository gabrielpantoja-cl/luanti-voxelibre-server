-- ============================================================
-- Claudio's Game - practica individual + Carrera Claudio (2 a 6) en un juego
--
-- La version web enfrenta a 2 por WebRTC. Aqui todos estan en el mismo
-- servidor, asi que la carrera vive entera en el server: mismo mapa, misma
-- cuenta regresiva y nada de latencia que compensar.
--
--   PRACTICA  Al entrar (consola o /claudio) corres solo en tu propio mapa
--             infinito; al caer se guarda el record de distancia y partes de
--             nuevo. Todos los que juegan estan en la SALA y tienen un color.
--   SALA      S (o joystick abajo) = listo para carrera. Solo en la sala, S
--             avisa por chat que buscas rival. Parte cuando todos los que
--             practican estan listos (2 o mas), o 15 s despues de haber 2
--             listos (los demas siguen practicando).
--   CARRERA   Meta a 500 m (linea a cuadros). Si caes, reapareces al inicio de
--             tu ultima plataforma: todos llegan, el tiempo decide. A la
--             derecha, una barra de progreso por color. Rivales fuera de vista
--             = flecha de su color en el borde.
--   FINAL     Cuando todos llegan (o 45 s despues del primero): podio y aviso
--             por chat (la carrera no guarda record). Luego, de vuelta a la
--             practica.
-- ============================================================

local arcade  = valdivia_gamer.arcade
local core    = valdivia_gamer.claudio_core
local claudio = valdivia_gamer.claudio

local GAME_ID      = "claudio"
local W, H         = claudio.W, claudio.H
local MAX_PLAYERS  = 6
local FINISH_M     = 500
local FINISH_X     = core.x_for_meters(FINISH_M)
local COUNTDOWN    = 3
local AUTO_START   = 15     -- s desde que hay 2 listos hasta partir igual
local RESPAWN      = 1.2    -- s de castigo al caer (carrera)
local FREEZE       = 0.6    -- s quieto (parpadeando) al reaparecer, para prepararse
local AFTER_FIRST  = 45     -- s que tienen los demas tras la llegada del primero
local MAX_RACE     = 300    -- tope duro de una carrera
local RESULTS_TIME = 4      -- s de podio antes de volver a la practica
local RESULTS_SKIP = 2      -- desde aqui ESPACIO salta el podio
local RETRY_AUTO   = 1.5    -- practica: s tras caer hasta partir solo de nuevo
local RETRY_SKIP   = 0.6    -- practica: desde aqui ESPACIO parte de nuevo
local ANNOUNCE_GAP = 60

local COLORS = {
    { px = "orange", name = "NARANJO",  hex = 0xE8833A, chat = "#E8833A" },
    { px = "purple", name = "LAVANDA",  hex = 0xB48CF0, chat = "#B48CF0" },
    { px = "cyan",   name = "CELESTE",  hex = 0x4FD6F0, chat = "#4FD6F0" },
    { px = "lime",   name = "VERDE",    hex = 0x9BE05A, chat = "#9BE05A" },
    { px = "pink",   name = "ROSADO",   hex = 0xF28CC8, chat = "#F28CC8" },
    { px = "yellow", name = "AMARILLO", hex = 0xF0D84A, chat = "#F0D84A" },
}

local sala          = { members = {} }   -- todos los que juegan; ready_since
local races         = {}                 -- carreras en curso (set)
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

local function practicing()
    local list, ready = {}, {}
    for _, m in ipairs(sala.members) do
        if m.mode == "practice" then
            list[#list + 1] = m
            if m.ready then ready[#ready + 1] = m end
        end
    end
    return list, ready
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

local function title(s)
    local col = COLORS[s.color]
    line(s, "title", "CLAUDIO'S GAME  -  eres " .. col.name, col.hex)
end

-- ------------------------------------------------------------
-- PRACTICA + SALA
-- ------------------------------------------------------------

local function start_practice(s, ready_time)
    s.mode       = "practice"
    s.ready      = false
    s.race       = nil
    s.dead_at    = nil
    s.finish_time, s.place = nil, nil
    claudio.new_run(s, ready_time)
    line(s, "big", "LISTO?", 0xFFE066)
end

local function join_sala(s)
    prune(sala.members)
    if #sala.members >= MAX_PLAYERS then
        minetest.chat_send_player(s.pname,
            "Claudio's Game esta lleno (" .. MAX_PLAYERS .. " jugadores). Prueba en un ratito.")
        return false
    end
    s.color  = free_color(sala.members)
    s._lines = nil
    table.insert(sala.members, s)
    for _, m in ipairs(sala.members) do
        if m ~= s then
            minetest.chat_send_player(m.pname, minetest.colorize(COLORS[s.color].chat,
                s.pname .. " entro a Claudio's Game (" .. COLORS[s.color].name ..
                "). S = listo para carrera"))
        end
    end
    start_practice(s)
    return true
end

-- S: listo / no listo. Solo en la sala, ademas avisa por chat (con limite).
local function toggle_ready(s)
    s.ready = not s.ready
    if not s.ready then return end
    local list = practicing()
    local t = now()
    if #list == 1 and (last_announce[s.pname] or -1e9) + ANNOUNCE_GAP < t then
        last_announce[s.pname] = t
        chat_all("#E8833A", s.pname .. " busca rival en Claudio's Game! Unete con /claudio" ..
            " o desde la consola (hasta 6 jugadores)")
    end
end

local function draw_practice(s)
    local sc  = s.screen
    local r   = s.runner
    local cam = claudio.cam_for(r)
    claudio.draw_world(sc, s.world, cam)
    if not r.dead then claudio.draw_runner(sc, r, cam, COLORS[s.color].px) end

    local bars = {}
    for _, m in ipairs(sala.members) do
        bars[#bars + 1] = { color = m.color, frac = (m.ready or m.mode ~= "practice") and 1 or 0,
            done = m.mode ~= "practice" }
    end
    draw_bars(sc, bars)

    title(s)
    local best = arcade.best_score(GAME_ID)
    local txt  = "Distancia: " .. s.score .. " m"
    if best then txt = txt .. "   Record: " .. best.score .. " m (" .. best.name .. ")" end
    line(s, "status", txt, 0xFFFFFF)

    local list, ready = practicing()
    local key = s.touch and "ABAJO" or "S"
    local hint
    if #list < 2 then
        hint = s.ready and ("Buscando rival...  " .. key .. " = cancelar")
            or (key .. " = buscar rival para una carrera")
    else
        hint = "Sala " .. #list .. "  -  listos " .. #ready .. "/" .. #list .. "  -  " ..
            (s.ready and ("TU: LISTO (" .. key .. " = cancelar)") or (key .. " = listo para carrera"))
    end
    line(s, "hint", hint, s.ready and 0x9BE05A or 0x99AACC)

    if s.dead_at then return end
    if sala.ready_since and s.ready then
        local left = math.max(0, math.ceil(AUTO_START - (now() - sala.ready_since)))
        line(s, "big", "CARRERA EN " .. left .. " s", 0xFFE066)
    elseif s.wait <= 0 then
        line(s, "big", "")
    end
end

local function practice_step(s, dtime, pressed, ctrl)
    if pressed.down then toggle_ready(s) end
    local t = now()
    if s.dead_at then
        local since = t - s.dead_at
        if since >= RETRY_AUTO or (since >= RETRY_SKIP and (pressed.jump or pressed.up)) then
            claudio.new_run(s, 0.8)
            s.dead_at = nil
            line(s, "big", "LISTO?", 0xFFE066)
        end
    elseif claudio.run_step(s, dtime, pressed, ctrl) then
        s.dead_at = t
        local rank = arcade.add_score(GAME_ID, s.pname, s.score)
        line(s, "big", "CAISTE!  " .. s.score .. " m" ..
            (rank and ("\nNUEVO RECORD #" .. rank .. "!") or ""), 0xFF6666)
    end
    draw_practice(s)
end

-- ------------------------------------------------------------
-- CARRERA
-- ------------------------------------------------------------

local function start_race(list)
    local race = {
        world    = core.new_world(claudio.new_seed()),
        members  = list,
        start_at = now() + COUNTDOWN,
        finished = 0,
    }
    for _, s in ipairs(list) do
        s.mode        = "race"
        s.race        = race
        s.ready       = false
        s.dead_at     = nil
        s.runner      = core.new_runner()
        s.falls       = 0
        s.finish_time = nil
        s.respawn_at  = nil
        s.freeze_until = nil
        s.last_ground = s.runner.x
        s.go          = false
        s._lines      = nil
        line(s, "big", tostring(COUNTDOWN), 0xFFE066)
    end
    races[race] = true
    sala.ready_since = nil
end

local function progress_x(s)
    if s.finish_time then return FINISH_X end
    return s.runner.best_x
end

-- Orden: primero los que llegaron (por tiempo), luego por distancia.
local function standings(race)
    local list = {}
    for _, s in ipairs(race.members) do
        if valid(s) and s.race == race then list[#list + 1] = s end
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

-- Fin de carrera: podio unos segundos (sin record) y de vuelta a practicar.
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

    local t = now()
    for _, s in ipairs(list) do
        s.mode          = "results"
        s.results_since = t
        s.race          = nil
        local head = s.place == 1 and "GANASTE LA CARRERA!" or
            ("LUGAR " .. s.place .. " DE " .. #list)
        line(s, "big", head .. "\n\n" .. podium_txt, 0xFFE066)
        line(s, "status", s.finish_time and ("Tu tiempo: " .. fmt_time(s.finish_time))
            or "No alcanzaste a llegar", 0xFFFFFF)
        line(s, "hint", arcade.hint_text(s, { pc = "ESPACIO = seguir practicando",
            touch = "SALTO = seguir practicando" }), 0x99AACC)
    end

    local w = list[1]
    if #list >= 2 then
        chat_all(COLORS[w.color].chat, "Carrera Claudio: gano " .. w.pname .. " " ..
            (w.finish_time and ("en " .. fmt_time(w.finish_time)) or
                ("con " .. core.meters(w.runner) .. " m")) ..
            " (" .. #list .. " jugadores)")
    end
end

local function results_step(s, pressed)
    local since = now() - s.results_since
    if since >= RESULTS_TIME or (since >= RESULTS_SKIP and (pressed.jump or pressed.up)) then
        s._lines = nil
        start_practice(s, 0.8)
        draw_practice(s)
    end
end

-- Logica comun a la sala y las carreras: una vez por paso del servidor.
minetest.register_globalstep(function()
    local t = now()

    prune(sala.members)
    local list, ready = practicing()
    if #ready >= 2 and #ready == #list then
        start_race(ready)
    elseif #ready >= 2 then
        sala.ready_since = sala.ready_since or t
        if t - sala.ready_since >= AUTO_START then start_race(ready) end
    else
        sala.ready_since = nil
    end

    for race in pairs(races) do
        local present, done, min_x, max_x = 0, 0, math.huge, -math.huge
        for _, s in ipairs(race.members) do
            if valid(s) and s.race == race then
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
    title    = "Claudio's Game",
    desc     = "Corre y salta. Carrera de 2 a 6",
    realtime = true,
    w = W, h = H, scale = 1.2,
    panel_w = #COLORS, panel_h = H,
    controls = { pc = "ESPACIO saltar   A/D lento/rapido   S = carrera",
                 touch = "SALTO o toca = saltar   ABAJO = carrera" },
    format_score = function(score) return score .. " m" end,

    on_start = function(s)
        if not join_sala(s) then
            minetest.after(0, arcade.stop, s.pname)
            return
        end
        draw_practice(s)
    end,

    on_stop = function(s)
        for i, m in ipairs(sala.members) do
            if m == s then table.remove(sala.members, i) break end
        end
    end,

    on_step = function(s, dtime, pressed, ctrl)
        if s.mode == "practice" then
            practice_step(s, dtime, pressed, ctrl)
        elseif s.mode == "race" then
            race_step(s, dtime, pressed, ctrl)
        elseif s.mode == "results" then
            results_step(s, pressed)
        end
    end,
})

minetest.register_chatcommand("claudio", {
    description = "Juega Claudio's Game: practica sola y carreras de 2 a 6 jugadores",
    func = function(name)
        if not minetest.get_player_by_name(name) then
            return false, "No estas conectado."
        end
        local cur = arcade.session(name)
        if cur and cur.game == GAME_ID then
            return true, "Ya estas en Claudio's Game. S (o ABAJO) = listo para carrera."
        end
        arcade.start(name, GAME_ID)
        return true
    end,
})
