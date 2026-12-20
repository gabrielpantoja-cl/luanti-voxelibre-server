-- ============================================================
-- Claudio's Game - endless runner (1 jugador)
-- Port de games.gabrielpantoja.cl/claudios-game: Claudio corre solo hacia la
-- derecha y hay que saltar entre plataformas. La fisica y el mapa viven en
-- claudio/core.lua (sin API de Luanti, con test en tools/test_core.lua).
-- Aqui solo se dibuja en la pantalla HUD del arcade y se lee el teclado.
-- ============================================================

local arcade = valdivia_gamer.arcade
local core   = valdivia_gamer.claudio_core

local W, H        = 30, core.VIEW_ROWS   -- 30 x 15 celdas
local CAM_OFFSET  = 7                    -- columna en que va Claudio
local READY_TIME  = 1.2                  -- segundos quieto antes de partir

local claudio = {}
valdivia_gamer.claudio = claudio
claudio.W, claudio.H = W, H

-- Camara: columna del mundo que cae en la columna 1 de la pantalla.
function claudio.cam_for(r)
    return math.floor(r.x) - CAM_OFFSET
end

local function draw_platforms(sc, world, cam)
    for _, p in ipairs(world.plats) do
        if p.x + p.w >= cam and p.x <= cam + W then
            for i = p.x, p.x + p.w - 1 do
                local col = i - cam + 1
                if col >= 1 and col <= W then
                    sc:set(col, p.y + 1, "gray")
                    for y = p.y + 1, H - 1 do
                        sc:set(col, y + 1, "frame")
                    end
                end
            end
        end
    end
end

-- Claudio de 3 x 2: cabeza con ojo hacia adelante y dos patas.
-- Devuelve false si quedo fuera de la pantalla (lo usa la flecha del VS).
function claudio.draw_runner(sc, r, cam, color)
    local left = math.floor(r.x - 1.5) - cam + 1
    local head = math.floor(r.y) - 2 + 1
    local legs = head + 1
    if left + 2 < 1 or left > W or legs < 1 or head > H then return false end
    sc:set(left,     head, color)
    sc:set(left + 1, head, color)
    sc:set(left + 2, head, "white")
    sc:set(left,     legs, color)
    -- Patas alternadas mientras corre por el suelo.
    local paso = r.on_ground and (math.floor(r.time * 8) % 2 == 0)
    sc:set(left + 1, legs, paso and color or "off")
    sc:set(left + 2, legs, paso and "off" or color)
    return true
end

function claudio.draw_world(sc, world, cam)
    sc:clear("off")
    draw_platforms(sc, world, cam)
end

-- Linea de meta a cuadros en la columna del mundo fx (2 de ancho, animada).
function claudio.draw_finish(sc, cam, fx, t)
    local shift = math.floor((t or 0) * 3) % 2
    for dx = 0, 1 do
        local col = math.floor(fx) + dx - cam + 1
        if col >= 1 and col <= W then
            for row = 1, H do
                sc:set(col, row, ((row + dx + shift) % 2 == 0) and "white" or "frame")
            end
        end
    end
end

-- Entrada comun a 1P y VS: espacio o W saltan, A frena, D acelera.
function claudio.read_input(pressed, ctrl)
    return {
        jump_pressed = (pressed.jump or pressed.up) and true or false,
        jump_held    = (ctrl.jump or ctrl.up) and true or false,
        left         = ctrl.left and true or false,
        right        = ctrl.right and true or false,
    }
end

function claudio.new_seed()
    return math.random(1, 2147483646)
end

local function status(s)
    local best = arcade.best_score(s.game)
    local txt = "Distancia: " .. s.score .. " m"
    if best then txt = txt .. "   Record: " .. best.score .. " (" .. best.name .. ")" end
    s.screen:line("status", txt)
end

arcade.register_game({
    id       = "claudio",
    title    = "Claudio's Game",
    desc     = "Corre y salta entre plataformas",
    realtime = true,
    w = W, h = H, scale = 1.25,
    controls = { pc = "ESPACIO saltar (mantener = mas alto)   A/D lento/rapido",
                 touch = "SALTO o toca la pantalla = saltar" },

    on_start = function(s)
        s.world  = core.new_world(claudio.new_seed())
        s.runner = core.new_runner()
        s.ready  = READY_TIME
        s.screen:line("big", "LISTO?")
        local cam = claudio.cam_for(s.runner)
        claudio.draw_world(s.screen, s.world, cam)
        claudio.draw_runner(s.screen, s.runner, cam, "orange")
        status(s)
        s.screen:flush()
    end,

    on_step = function(s, dtime, pressed, ctrl)
        local r = s.runner
        if s.ready > 0 then
            s.ready = s.ready - dtime
            if s.ready <= 0 then s.screen:line("big", "") end
            return
        end

        core.extend(s.world, r.x + W + 10, r.x - W)
        core.step(r, s.world, dtime, claudio.read_input(pressed, ctrl))
        s.score = core.meters(r)

        local cam = claudio.cam_for(r)
        claudio.draw_world(s.screen, s.world, cam)
        claudio.draw_runner(s.screen, r, cam, "orange")
        status(s)

        if r.dead then arcade.game_over(s, "CAISTE!") end
    end,
})
