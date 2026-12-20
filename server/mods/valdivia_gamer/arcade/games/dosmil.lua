-- ============================================================
-- 2048 - por turnos, sobre formspec
-- Reglas identicas al original: 4x4, aparece un 2 (o un 4) tras cada
-- movimiento valido, las fichas iguales se fusionan una sola vez por jugada.
-- ============================================================

local arcade = valdivia_gamer.arcade

local N = 4

local TILE_COLOR = {
    [0]    = "#2b2140",
    [2]    = "#4d4466",
    [4]    = "#5e5280",
    [8]    = "#c47a3c",
    [16]   = "#cf6a33",
    [32]   = "#d9552f",
    [64]   = "#e03b24",
    [128]  = "#d8bf4a",
    [256]  = "#d8b63a",
    [512]  = "#d8ad22",
    [1024] = "#d8a40c",
    [2048] = "#f0d040",
}

-- Desliza una fila de 4 hacia el indice 1. Devuelve nueva fila, puntaje y si cambio.
-- Funcion pura: es la que se testea en tools/test_logic.py.
local function slide_line(line)
    local vals = {}
    for i = 1, N do
        if line[i] then vals[#vals + 1] = line[i] end
    end

    local out, gained = {}, 0
    local i = 1
    while i <= #vals do
        if vals[i + 1] and vals[i + 1] == vals[i] then
            local v = vals[i] * 2
            out[#out + 1] = v
            gained = gained + v
            i = i + 2
        else
            out[#out + 1] = vals[i]
            i = i + 1
        end
    end

    local changed = false
    for k = 1, N do
        if out[k] ~= line[k] then changed = true end
    end
    return out, gained, changed
end

-- Lee la fila/columna en el orden en que se "cae" hacia la direccion dir.
local function read_line(grid, dir, idx)
    local line = {}
    for k = 1, N do
        local x, y
        if dir == "left"  then x, y = k, idx
        elseif dir == "right" then x, y = N + 1 - k, idx
        elseif dir == "up"    then x, y = idx, k
        else                       x, y = idx, N + 1 - k end
        line[k] = grid[y][x]
    end
    return line
end

local function write_line(grid, dir, idx, line)
    for k = 1, N do
        local x, y
        if dir == "left"  then x, y = k, idx
        elseif dir == "right" then x, y = N + 1 - k, idx
        elseif dir == "up"    then x, y = idx, k
        else                       x, y = idx, N + 1 - k end
        grid[y][x] = line[k]
    end
end

local function apply_move(grid, dir)
    local total, moved = 0, false
    for idx = 1, N do
        local line = read_line(grid, dir, idx)
        local out, gained, changed = slide_line(line)
        if changed then moved = true end
        total = total + gained
        write_line(grid, dir, idx, out)
    end
    return moved, total
end

local function empty_cells(grid)
    local free = {}
    for y = 1, N do
        for x = 1, N do
            if not grid[y][x] then free[#free + 1] = { x = x, y = y } end
        end
    end
    return free
end

local function spawn(grid)
    local free = empty_cells(grid)
    if #free == 0 then return false end
    local c = free[math.random(#free)]
    grid[c.y][c.x] = (math.random(10) == 1) and 4 or 2
    return true
end

local function copy_grid(grid)
    local g = {}
    for y = 1, N do
        g[y] = {}
        for x = 1, N do g[y][x] = grid[y][x] end
    end
    return g
end

local function any_move(grid)
    for _, dir in ipairs({ "left", "right", "up", "down" }) do
        local moved = apply_move(copy_grid(grid), dir)
        if moved then return true end
    end
    return false
end

local function best_tile(grid)
    local best = 0
    for y = 1, N do
        for x = 1, N do
            if grid[y][x] and grid[y][x] > best then best = grid[y][x] end
        end
    end
    return best
end

-- Horizontal (12.6 x 7.4): tablero a la izquierda, datos y cruceta a la
-- derecha. Cabe entero en un celular acostado sin que Luanti lo achique.
local function board_formspec(s, msg)
    local fs = {
        arcade.fs_head(12.6, 7.8, "#1b1230"),
    }

    local T, STEP = 1.5, 1.6
    for y = 1, N do
        for x = 1, N do
            local v  = s.grid[y][x]
            local px = 0.4 + (x - 1) * STEP
            local py = 0.5 + (y - 1) * STEP
            fs[#fs + 1] = "box[" .. px .. "," .. py .. ";" .. T .. "," .. T .. ";" ..
                (TILE_COLOR[v or 0] or "#f0d040") .. "]"
            if v then
                local digits = #tostring(v)
                local off    = T / 2 - digits * 0.15
                fs[#fs + 1] = "style_type[label;font=bold;font_size=*1.3]"
                fs[#fs + 1] = "label[" .. (px + off) .. "," .. (py + T / 2) ..
                    ";" .. v .. "]"
                fs[#fs + 1] = "style_type[label;font=normal;font_size=*1]"
            end
        end
    end

    local rx = 7.0
    fs[#fs + 1] = "style_type[label;font=bold;font_size=*1.3]"
    fs[#fs + 1] = "label[" .. rx .. ",0.6;2048]"
    fs[#fs + 1] = "style_type[label;font=normal;font_size=*1]"
    fs[#fs + 1] = "label[" .. rx .. ",1.2;Puntos: " .. s.score .. "]"
    fs[#fs + 1] = "label[" .. rx .. ",1.7;Mayor ficha: " .. best_tile(s.grid) .. "]"
    if msg then
        fs[#fs + 1] = arcade.fs_text(rx - 0.1, 2.0, 5.4, 1.0, msg)
    end

    -- Controles en cruz
    fs[#fs + 1] = "style_type[button;font=bold;font_size=*1.3]"
    fs[#fs + 1] = "button[8.9,3.1;1.7,1.1;up;^]"
    fs[#fs + 1] = "button[7.1,4.3;1.7,1.1;left;<]"
    fs[#fs + 1] = "button[8.9,4.3;1.7,1.1;down;v]"
    fs[#fs + 1] = "button[10.7,4.3;1.7,1.1;right;>]"
    fs[#fs + 1] = "style_type[button;font=normal;font_size=*1]"
    fs[#fs + 1] = "button[7.0,5.55;5.3,1;new;Reiniciar]"
    fs[#fs + 1] = arcade.fs_nav(7.0, 6.65, 5.3)
    return table.concat(fs)
end

local function reset(s)
    s.grid  = {}
    for y = 1, N do s.grid[y] = {} end
    s.score = 0
    s.won   = false
    s.over  = false
    s.rank  = nil
    spawn(s.grid)
    spawn(s.grid)
end

arcade.register_game({
    id       = "dosmil",
    title    = "2048",
    desc     = "Fusiona fichas hasta llegar a 2048",
    realtime = false,

    on_start = function(s)
        reset(s)
        arcade.show(s, "board", board_formspec(s))
    end,

    on_fields = function(s, page, fields)
        if fields.quit then
            arcade.stop(s.pname, true)
            return
        end
        if fields.new then
            reset(s)
            arcade.show(s, "board", board_formspec(s))
            return
        end

        local dir
        for _, d in ipairs({ "left", "right", "up", "down" }) do
            if fields[d] then dir = d end
        end
        if not dir or s.over then return end

        local moved, gained = apply_move(s.grid, dir)
        if not moved then
            arcade.show(s, "board", board_formspec(s, "Por ahi no se mueve nada."))
            return
        end

        s.score = s.score + gained
        spawn(s.grid)

        local msg
        if not s.won and best_tile(s.grid) >= 2048 then
            s.won = true
            s.score = s.score + 2000
            msg = "LLEGASTE A 2048! Puedes seguir jugando."
        end

        if not any_move(s.grid) then
            arcade.game_over(s)
            msg = "Sin movimientos. " .. arcade.record_text(s)
        end

        arcade.show(s, "board", board_formspec(s, msg))
    end,
})

-- Expuesto solo para los tests de tools/test_logic.py
arcade._dosmil_internals = {
    slide_line = slide_line,
    apply_move = apply_move,
    any_move   = any_move,
}
