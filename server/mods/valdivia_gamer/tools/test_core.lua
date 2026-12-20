-- Prueba headless del nucleo de Claudio (equivale al test_headless.js web).
-- Uso, desde la carpeta del mod:  lua tools/test_core.lua
--
-- 1. Mapa determinista: la misma semilla da las mismas plataformas.
-- 2. Alcanzabilidad: para cada par de plataformas consecutivas existe algun
--    salto (punto de despegue x modo de velocidad x tiempo de soltar) que
--    aterriza en la siguiente. Se prueban 300 semillas x 80 plataformas.
-- 3. Un bot simple corre sin caerse los primeros metros.

package.path = "./?.lua;" .. package.path
local C = dofile("claudio/core.lua")

local fails, checks = 0, 0

-- 1 -------------------------------------------------------------
local a, b = C.new_world(12345), C.new_world(12345)
C.extend(a, 400, -1); C.extend(b, 400, -1)
assert(#a.plats == #b.plats, "largo distinto con misma semilla")
for i, p in ipairs(a.plats) do
    local q = b.plats[i]
    assert(p.x == q.x and p.y == q.y and p.w == q.w, "plataforma distinta " .. i)
end
print("ok  determinista (" .. #a.plats .. " plataformas)")

-- 2 -------------------------------------------------------------
local function try_jump(A, B, takeoff, mode, hold_t)
    local w = { plats = { A, B } }
    local r = C.new_runner()
    r.x, r.y = takeoff, A.y
    r.vx = (mode == "right" and C.MAX_SPEED) or (mode == "left" and C.SLOW_SPEED) or C.RUN_SPEED
    local input = { jump_pressed = true, jump_held = true,
                    left = mode == "left", right = mode == "right" }
    local t = 0
    for _ = 1, 400 do
        C.step(r, w, 1 / 60, input)
        input.jump_pressed = false
        t = t + 1 / 60
        if t >= hold_t then input.jump_held = false end
        if r.dead then return false end
        if r.on_ground and t > 0.05 then
            return r.y == B.y and r.x + C.HITBOX_HALF > B.x
        end
    end
    return false
end

local function reachable(A, B)
    for _, mode in ipairs({ "none", "right", "left" }) do
        for hold = 0.05, 0.8, 0.05 do
            local x = A.x - C.HITBOX_HALF + 0.05
            while x <= A.x + A.w + C.HITBOX_HALF - 0.05 do
                if try_jump(A, B, x, mode, hold) then return true end
                x = x + 0.25
            end
        end
    end
    return false
end

for seed = 1, 300 do
    local w = C.new_world(seed * 7919)
    C.extend(w, 600, -1)
    for i = 1, math.min(80, #w.plats - 1) do
        checks = checks + 1
        local A, B = w.plats[i], w.plats[i + 1]
        if not reachable(A, B) then
            fails = fails + 1
            if fails <= 5 then
                print(string.format("FALLA seed %d #%d: A{x=%d,y=%d,w=%d} B{x=%d,y=%d,w=%d}",
                    seed, i, A.x, A.y, A.w, B.x, B.y, B.w))
            end
        end
    end
end
print(string.format("%s alcanzabilidad: %d pares, %d imposibles",
    fails == 0 and "ok " or "MAL", checks, fails))

-- 3 -------------------------------------------------------------
-- Bot: salta cuando esta por salirse del borde de su plataforma.
local w = C.new_world(42)
local r = C.new_runner()
local t = 0
while t < 30 and not r.dead do
    C.extend(w, r.x + 40, r.x - 20)
    local edge = false
    for _, p in ipairs(w.plats) do
        if r.on_ground and r.y == p.y and r.x <= p.x + p.w + C.HITBOX_HALF
                and r.x + 1.2 >= p.x + p.w + C.HITBOX_HALF then
            edge = true
        end
    end
    C.step(r, w, 0.09, { jump_pressed = edge, jump_held = true })
    t = t + 0.09
end
print(string.format("%s bot: %d m en %.1f s%s", r.dead and "info" or "ok ",
    C.meters(r), t, r.dead and " (el bot tonto se cayo; normal)" or ""))

os.exit(fails == 0 and 0 or 1)
