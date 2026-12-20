-- ============================================================================
-- valdivia_gamer / claudio/core.lua
-- Nucleo de Claudio's Game sin API de Luanti: generador de mapa y fisica.
-- Port de games.gabrielpantoja.cl/public/claudios-game/js/{claudio,world}.js
-- escalado a celdas (1 celda = 30 px del juego web).
--
-- Se puede cargar con `lua` pelado (tools/test_core.lua) para probar que todo
-- mapa es jugable. Por eso no toca `minetest` ni usa operadores de bits: el
-- PRNG (Park-Miller) cabe exacto en un double y da lo mismo en LuaJIT y 5.5.
--
-- Coordenadas: x crece a la derecha, y crece hacia ABAJO (como el canvas).
-- r.x es el centro de Claudio y r.y la altura de sus pies.
-- ============================================================================

local C = {}

-- Fisica (valores web / 30, en celdas y segundos)
C.GRAVITY     = 53.3
C.JUMP_VY     = -20.7
C.JUMP_CUT_VY = -7.3
C.MAX_FALL    = 40
C.RUN_SPEED   = 7.33
C.MAX_SPEED   = 12
C.SLOW_SPEED  = C.RUN_SPEED * 0.45
C.ACCEL       = 30
C.COYOTE_TIME = 0.10
C.JUMP_BUFFER = 0.15     -- un poco mas que en la web: el server muestrea cada 0.09 s
C.HITBOX_HALF = 0.95     -- 62% de los 3 de ancho, como el juego web
C.SUBSTEP     = 1 / 60

-- Mundo
C.VIEW_ROWS   = 15       -- filas visibles: y de 0 a 15
C.DEATH_Y     = 17       -- pies bajo esto = caiste
C.MIN_Y, C.MAX_Y = 5, 13 -- altura de las plataformas (el techo deja saltar)
C.START_W     = 16       -- plataforma inicial larga y segura
C.METERS_PER_CELL = 3    -- 1 m = 10 px en la web

local MAX_JUMP_H  = C.JUMP_VY * C.JUMP_VY / (2 * C.GRAVITY)          -- ~4.0
local MAX_AIRTIME = math.abs(2 * C.JUMP_VY / C.GRAVITY)               -- ~0.78 s
local MAX_JUMP_DX = C.RUN_SPEED * MAX_AIRTIME                          -- ~5.7
C.MAX_JUMP_H, C.MAX_JUMP_DX = MAX_JUMP_H, MAX_JUMP_DX

-- ------------------------------------------------------------
-- PRNG determinista (Park-Miller minimal standard)
-- ------------------------------------------------------------
local M = 2147483647

local function new_rng(seed)
    local state = math.floor(math.abs(seed or 1)) % M
    if state == 0 then state = 1 end
    return function()
        state = (state * 16807) % M
        return state / M
    end
end

-- ------------------------------------------------------------
-- Generador de plataformas (reglas de world.js)
-- ------------------------------------------------------------

-- Dificultad por posicion (no por avance del jugador): mismo mapa para dos.
local function difficulty_at(x)
    return math.min(3, math.max(0, (x - 47) / 100))
end

local function round(v) return math.floor(v + 0.5) end

local function add_next(w)
    local last = w.plats[#w.plats]
    local rnd  = w.rng
    local function rand(a, b) return a + rnd() * (b - a) end
    local d = difficulty_at(last.x)

    local max_gap  = math.min(MAX_JUMP_DX * 0.75, 2.8 + d * 1.3)
    local max_rise = math.min(MAX_JUMP_H * 0.62, 1 + d * 0.67)
    local gap = math.max(2, round(rand(1.4, max_gap)))
    local dy  = round(rand(-max_rise, 3))
    -- Minimo 4 (la web llega a 2,7): con el server muestreando cada 0,09 s,
    -- una plataforma de 3 exige un salto cortito demasiado preciso para ninos.
    local wid = math.max(4, round(rand(2.7, 7.3)))
    local y   = math.max(C.MIN_Y, math.min(C.MAX_Y, last.y + dy))

    local p = { x = last.x + last.w + gap, y = y, w = wid }
    w.plats[#w.plats + 1] = p
    return p
end

function C.new_world(seed)
    local w = { rng = new_rng(seed), plats = {}, seed = seed }
    w.plats[1] = { x = 0, y = 11, w = C.START_W }
    for _ = 1, 10 do add_next(w) end
    return w
end

-- Genera hacia adelante hasta upto_x y descarta lo que termina antes de behind_x.
-- En la carrera, behind_x es el jugador mas atrasado: nadie pierde su suelo.
function C.extend(w, upto_x, behind_x)
    while w.plats[#w.plats].x < upto_x do add_next(w) end
    while #w.plats > 1 and w.plats[1].x + w.plats[1].w < behind_x do
        table.remove(w.plats, 1)
    end
end

-- ------------------------------------------------------------
-- Claudio (runner)
-- ------------------------------------------------------------

C.START_X = 4

-- x, y opcionales (reaparecer en una plataforma); best_x se conserva aparte.
function C.new_runner(x, y)
    return {
        x = x or C.START_X, y = y or 11, vx = C.RUN_SPEED, vy = 0,
        on_ground = true, time = 0,
        last_grounded = 0, last_jump_press = -999,
        jump_held = false, dead = false,
        best_x = x or C.START_X,
    }
end

-- Plataforma bajo (o la ultima antes de) la coordenada x: sirve para reaparecer.
function C.platform_at(w, x)
    local best
    for _, p in ipairs(w.plats) do
        if p.x <= x then best = p else break end
    end
    return best or w.plats[1]
end

-- Donde reaparecer en la plataforma p: pegado al borde izquierdo (el hitbox
-- aun se apoya), para tener todo el largo de la plataforma como carrerita.
function C.respawn_x(p)
    return p.x - C.HITBOX_HALF + 0.15
end

function C.x_for_meters(m)
    return C.START_X + m / C.METERS_PER_CELL
end

local function resolve(r, w, prev_y)
    r.on_ground = false
    if r.vy < 0 then return end
    local left, right = r.x - C.HITBOX_HALF, r.x + C.HITBOX_HALF
    for _, p in ipairs(w.plats) do
        if right > p.x and left < p.x + p.w and
                prev_y <= p.y + 0.001 and r.y >= p.y then
            r.y, r.vy, r.on_ground = p.y, 0, true
            return
        end
    end
end

-- input = { jump_pressed, jump_held, left, right }
local function substep(r, w, dt, input)
    r.time = r.time + dt

    local target = C.RUN_SPEED
    if input.right then target = C.MAX_SPEED
    elseif input.left then target = C.SLOW_SPEED end
    local dv = target - r.vx
    local lim = C.ACCEL * dt
    r.vx = r.vx + math.max(-lim, math.min(lim, dv))

    r.vy = math.min(r.vy + C.GRAVITY * dt, C.MAX_FALL)

    if input.jump_pressed then r.last_jump_press = r.time end
    local released = r.jump_held and not input.jump_held
    r.jump_held = input.jump_held

    local can_coyote = (r.time - r.last_grounded) <= C.COYOTE_TIME
    local buffered   = (r.time - r.last_jump_press) <= C.JUMP_BUFFER
    if can_coyote and buffered then
        r.vy = C.JUMP_VY
        r.on_ground = false
        r.last_grounded, r.last_jump_press = -999, -999
    end
    if released and r.vy < C.JUMP_CUT_VY then r.vy = C.JUMP_CUT_VY end

    local prev_y = r.y
    r.x = r.x + r.vx * dt
    r.y = r.y + r.vy * dt
    resolve(r, w, prev_y)
    if r.on_ground then r.last_grounded = r.time end

    if r.x > r.best_x then r.best_x = r.x end
    if r.y > C.DEATH_Y then r.dead = true end
end

-- Avanza dt segundos en pasos fijos. jump_pressed solo cuenta en el primero.
function C.step(r, w, dt, input)
    if r.dead then return end
    dt = math.min(dt, 0.25)   -- un lag grande no teletransporta a Claudio
    local first = true
    while dt > 1e-6 and not r.dead do
        local h = math.min(dt, C.SUBSTEP)
        substep(r, w, h, {
            jump_pressed = first and input.jump_pressed,
            jump_held = input.jump_held,
            left = input.left, right = input.right,
        })
        first = false
        dt = dt - h
    end
end

function C.meters(r)
    return math.max(0, math.floor((r.best_x - C.START_X) * C.METERS_PER_CELL))
end

return C
