-- ============================================================================
-- valdivia_gamer / carreras.lua
-- Carreras de autos con cronometro (reemplaza a broom_racing, las escobas).
--
-- Un admin (priv server) arma una pista con postes:
--   * Largada     (1 por pista)   donde parte el cronometro.
--   * Checkpoint  (1..30)         hay que pasarlos en orden.
--   * Meta        (opcional)      si no hay, la llegada es la misma largada
--                                 (circuito: largada -> checkpoints -> largada).
-- Los postes van al costado del camino: se detecta por distancia (radio 6),
-- no hace falta pisarlos. Solo cuenta quien MANEJA un auto de automobiles_pck.
--
-- Las pistas y los mejores tiempos viven en mod_storage: sobreviven a los
-- reinicios (broom_racing los perdia porque estaban solo en memoria).
--
-- Comandos: /carreras            lista de pistas y su record
--           /carreras <pista>     top 5 de la pista
--           /carreras cancelar    abandona tu carrera
--           /carreras borrar <pista>   (admin) borra la pista y sus tiempos
-- ============================================================================

local modname = minetest.get_current_modname()
local storage = minetest.get_mod_storage()

local RADIUS      = 6      -- distancia horizontal al poste que cuenta como "paso"
local RADIUS_Y    = 6
local CHECK_EVERY = 0.1
local MAX_TIME    = 15 * 60
local MAX_CP      = 30
local MAX_TIMES   = 5

local carreras = {}
valdivia_gamer.carreras = carreras

-- ------------------------------------------------------------
-- registro de pistas (mod_storage)
-- ------------------------------------------------------------

local function load_pistas()
    local raw = storage:get_string("car_pistas")
    return raw ~= "" and (minetest.deserialize(raw) or {}) or {}
end

local pistas = load_pistas()

local function save_pistas()
    storage:set_string("car_pistas", minetest.serialize(pistas))
end

local function same(a, b)
    return a and b and a.x == b.x and a.y == b.y and a.z == b.z
end

local function vcopy(p)
    return { x = p.x, y = p.y, z = p.z }
end

-- Quita esta posicion de cualquier pista donde estuviera registrada.
local function unregister_pos(pos)
    for name, p in pairs(pistas) do
        if same(p.largada, pos) then p.largada = nil end
        if same(p.meta, pos) then p.meta = nil end
        for n, cp in pairs(p.cps or {}) do
            if same(cp, pos) then p.cps[n] = nil end
        end
        if not p.largada and not p.meta and next(p.cps or {}) == nil then
            pistas[name] = nil
        end
    end
    save_pistas()
end

local function pista(name)
    pistas[name] = pistas[name] or { cps = {} }
    pistas[name].cps = pistas[name].cps or {}
    return pistas[name]
end

-- Checkpoints en orden (los numeros pueden tener saltos: 1, 2, 5).
local function ordered_cps(p)
    local nums = {}
    for n in pairs(p.cps) do nums[#nums + 1] = n end
    table.sort(nums)
    local list = {}
    for _, n in ipairs(nums) do list[#list + 1] = p.cps[n] end
    return list
end

function carreras.lista_pistas()
    local names = {}
    for name, p in pairs(pistas) do
        if p.largada then names[#names + 1] = name end
    end
    table.sort(names)
    return names
end

-- ------------------------------------------------------------
-- tiempos
-- ------------------------------------------------------------

function carreras.fmt(t)
    local m = math.floor(t / 60)
    return string.format("%d:%04.1f", m, t - m * 60)
end

local function get_times(name)
    local raw = storage:get_string("car_t_" .. name)
    return raw ~= "" and (minetest.deserialize(raw) or {}) or {}
end

function carreras.mejor_tiempo(name)
    return get_times(name)[1]
end

-- Devuelve el lugar (1..5) si entro a la tabla, o nil.
local function add_time(name, pname, t)
    local list = get_times(name)
    list[#list + 1] = { name = pname, t = t }
    table.sort(list, function(a, b) return a.t < b.t end)
    while #list > MAX_TIMES do table.remove(list) end
    storage:set_string("car_t_" .. name, minetest.serialize(list))
    for i, e in ipairs(list) do
        if e.name == pname and e.t == t then return i end
    end
end

-- ------------------------------------------------------------
-- quien maneja
-- ------------------------------------------------------------

-- automobiles_lib sienta al piloto en un pivot_mesh pegado al auto, y el auto
-- guarda driver_name (automobiles_lib/init.lua). Se sube por la cadena.
local function driving(player)
    local pname = player:get_player_name()
    local obj   = player:get_attach()
    for _ = 1, 4 do
        if not obj then return false end
        local ent = obj:get_luaentity()
        if ent and ent.driver_name == pname then return true end
        obj = obj:get_attach()
    end
    return false
end

-- ------------------------------------------------------------
-- HUD y estado de cada piloto
-- ------------------------------------------------------------

local racers     = {}   -- pname -> { pista, order, next_i, t0, hud }
local must_leave = {}   -- pname -> pista (salir de la largada antes de repetir)
local last_pos   = {}

local function hud_set(player, st, text)
    if not st.hud then
        st.hud = player:hud_add({
            type      = "text",
            position  = { x = 0.5, y = 0.12 },
            alignment = { x = 0, y = 0 },
            offset    = { x = 0, y = 0 },
            scale     = { x = 100, y = 100 },
            text      = text,
            number    = 0xFFE066,
            style     = 1,
            size      = { x = 2, y = 0 },
            z_index   = 10,
        })
        st.text = text
    elseif st.text ~= text then
        player:hud_change(st.hud, "text", text)
        st.text = text
    end
end

local function stop_race(pname, msg)
    local st = racers[pname]
    if not st then return end
    racers[pname] = nil
    local player = minetest.get_player_by_name(pname)
    if player and st.hud then player:hud_remove(st.hud) end
    if msg then minetest.chat_send_player(pname, msg) end
end

local function now()
    return minetest.get_us_time() / 1e6
end

-- Distancia horizontal de c al segmento a-b (lo recorrido en este paso):
-- a 100 km/h un auto avanza ~3 nodos por paso y no se "salta" el poste.
local function near_segment(a, b, c)
    if math.abs(b.y - c.y) > RADIUS_Y and math.abs(a.y - c.y) > RADIUS_Y then
        return false
    end
    local dx, dz = b.x - a.x, b.z - a.z
    local len2 = dx * dx + dz * dz
    local t = 0
    if len2 > 0 then
        t = math.max(0, math.min(1, ((c.x - a.x) * dx + (c.z - a.z) * dz) / len2))
    end
    local px, pz = a.x + t * dx - c.x, a.z + t * dz - c.z
    return px * px + pz * pz <= RADIUS * RADIUS
end

local function start_race(player, name, p)
    local pname = player:get_player_name()
    local order = ordered_cps(p)
    if #order == 0 and not p.meta then
        if must_leave[pname] ~= name then
            minetest.chat_send_player(pname, "La pista '" .. name ..
                "' todavia no tiene checkpoints ni meta.")
        end
        must_leave[pname] = name
        return
    end
    local st = { pista = name, order = order, next_i = 1, t0 = now() }
    racers[pname]     = st
    must_leave[pname] = name
    minetest.chat_send_player(pname, minetest.colorize("#9BE05A",
        "Carrera '" .. name .. "': YA! " .. #order .. " checkpoints" ..
        (p.meta and " y meta." or " y vuelta a la largada.")))
    local best = carreras.mejor_tiempo(name)
    if best then
        minetest.chat_send_player(pname, "Record: " .. best.name .. " " .. carreras.fmt(best.t))
    end
end

local function finish_race(player, st)
    local pname = player:get_player_name()
    local t     = now() - st.t0
    local prev  = carreras.mejor_tiempo(st.pista)
    local rank  = add_time(st.pista, pname, t)
    stop_race(pname)
    must_leave[pname] = st.pista
    local msg = "Llegaste! " .. st.pista .. ": " .. carreras.fmt(t)
    if rank then msg = msg .. "  (lugar " .. rank .. " de la tabla)" end
    minetest.chat_send_player(pname, minetest.colorize("#FFE066", msg))
    if rank == 1 and (not prev or t < prev.t) then
        minetest.chat_send_all(minetest.colorize("#FFE066",
            "Nuevo record en la pista '" .. st.pista .. "': " .. pname ..
            " " .. carreras.fmt(t)))
    end
end

local acc = 0
minetest.register_globalstep(function(dtime)
    acc = acc + dtime
    if acc < CHECK_EVERY then return end
    acc = 0
    local t = now()

    for _, player in ipairs(minetest.get_connected_players()) do
        local pname = player:get_player_name()
        local pos   = player:get_pos()
        local prev  = last_pos[pname] or pos
        last_pos[pname] = pos
        local st    = racers[pname]

        if not driving(player) then
            if st then stop_race(pname, "Te bajaste del auto: carrera cancelada.") end
        elseif st then
            local p = pistas[st.pista]
            if not p or not p.largada then
                stop_race(pname, "La pista se borro: carrera cancelada.")
            elseif t - st.t0 > MAX_TIME then
                stop_race(pname, "Pasaron 15 minutos: carrera cancelada.")
            else
                local n = #st.order
                if st.next_i <= n then
                    if near_segment(prev, pos, st.order[st.next_i]) then
                        st.next_i = st.next_i + 1
                        minetest.chat_send_player(pname, "Checkpoint " ..
                            (st.next_i - 1) .. "/" .. n)
                    end
                elseif near_segment(prev, pos, p.meta or p.largada) then
                    finish_race(player, st)
                end
                if racers[pname] then
                    local goal = st.next_i <= n and
                        ("CP " .. st.next_i .. "/" .. n) or (p.meta and "a la META" or "a la LARGADA")
                    hud_set(player, st, st.pista .. "   " .. carreras.fmt(t - st.t0) ..
                        "   " .. goal)
                end
            end
        else
            for name, p in pairs(pistas) do
                if p.largada then
                    local inside = near_segment(prev, pos, p.largada)
                    if must_leave[pname] == name then
                        local dx, dz = pos.x - p.largada.x, pos.z - p.largada.z
                        if dx * dx + dz * dz > (RADIUS + 4) ^ 2 then must_leave[pname] = nil end
                    elseif inside then
                        start_race(player, name, p)
                        break
                    end
                end
            end
        end
    end
end)

minetest.register_on_leaveplayer(function(player)
    local pname = player:get_player_name()
    racers[pname], must_leave[pname], last_pos[pname] = nil, nil, nil
end)

-- ------------------------------------------------------------
-- postes (nodos)
-- ------------------------------------------------------------

local function is_admin(name)
    return minetest.check_player_privs(name, { server = true })
end

local editing = {}   -- pname -> pos del poste que esta configurando

local TIPOS = {
    largada    = { desc = "Poste de Largada",    color = "#9BE05A" },
    checkpoint = { desc = "Poste de Checkpoint", color = "#4FD6F0" },
    meta       = { desc = "Poste de Meta",       color = "#FFE066" },
}

local function show_cfg(pname, pos, tipo)
    local meta = minetest.get_meta(pos)
    local fs = "formspec_version[4]size[8,4.6]" ..
        "label[0.5,0.6;" .. minetest.formspec_escape(TIPOS[tipo].desc) .. "]" ..
        "field[0.5,1.4;7,0.8;pista;Nombre de la pista;" ..
        minetest.formspec_escape(meta:get_string("pista")) .. "]"
    if tipo == "checkpoint" then
        fs = fs .. "field[0.5,2.7;3,0.8;numero;Numero (1-" .. MAX_CP .. ");" ..
            math.max(1, meta:get_int("numero")) .. "]"
    end
    fs = fs .. "button_exit[4.5,3.5;3,0.8;guardar;Guardar]"
    editing[pname] = pos
    minetest.show_formspec(pname, modname .. ":carrera_" .. tipo, fs)
end

local function infotext(tipo, name, n)
    if tipo == "checkpoint" then
        return "Pista " .. name .. " - Checkpoint " .. n
    end
    return "Pista " .. name .. " - " .. (tipo == "largada" and "Largada" or "Meta")
end

for tipo, def in pairs(TIPOS) do
    minetest.register_node(modname .. ":carrera_" .. tipo, {
        description = def.desc .. " (carreras de autos, admin)",
        _doc_items_longdesc = "Marca una pista de carreras de autos. Solo admins.",
        tiles = { modname .. "_poste_top.png", modname .. "_poste_top.png",
                  modname .. "_poste_" .. tipo .. ".png" },
        inventory_image = modname .. "_poste_" .. tipo .. ".png",
        drawtype   = "nodebox",
        paramtype  = "light",
        light_source = 6,
        node_box = {
            type  = "fixed",
            fixed = {
                { -0.1, -0.5, -0.1, 0.1, 0.5, 0.1 },     -- poste
                { -0.3,  0.1, -0.05, 0.3, 0.45, 0.05 },  -- letrero
            },
        },
        groups = { handy = 1, cracky = 3, deco_block = 1 },
        is_ground_content     = false,
        _mcl_blast_resistance = 1200,
        _mcl_hardness         = 0.5,

        after_place_node = function(pos, placer)
            local name = placer and placer:get_player_name() or ""
            if not is_admin(name) then
                minetest.remove_node(pos)
                minetest.chat_send_player(name, "Solo un admin puede armar pistas de carrera.")
                return true
            end
            minetest.get_meta(pos):set_string("infotext", def.desc .. " (click derecho para configurar)")
        end,
        can_dig = function(pos, player)
            return player and is_admin(player:get_player_name())
        end,
        on_blast = function() end,
        on_rightclick = function(pos, node, player, itemstack)
            local name = player and player:get_player_name()
            if name and is_admin(name) then show_cfg(name, pos, tipo) end
            return itemstack
        end,
        after_destruct = function(pos)
            unregister_pos(pos)
        end,
    })
end

minetest.register_on_player_receive_fields(function(player, formname, fields)
    local tipo = formname:match("^" .. modname .. ":carrera_(%a+)$")
    if not tipo or not TIPOS[tipo] then return false end
    local pname = player:get_player_name()
    local pos   = editing[pname]
    if not pos or not fields.guardar or not is_admin(pname) then return true end
    editing[pname] = nil
    if minetest.get_node(pos).name ~= modname .. ":carrera_" .. tipo then return true end

    local name = (fields.pista or ""):gsub("^%s+", ""):gsub("%s+$", ""):sub(1, 24)
    if name == "" or not name:match("^[%w _%-]+$") then
        minetest.chat_send_player(pname, "Nombre invalido: usa letras, numeros, espacio o guion.")
        return true
    end

    unregister_pos(pos)
    local p = pista(name)
    local n = 0
    if tipo == "largada" then
        p.largada = vcopy(pos)
    elseif tipo == "meta" then
        p.meta = vcopy(pos)
    else
        n = math.floor(tonumber(fields.numero) or 0)
        if n < 1 or n > MAX_CP then
            minetest.chat_send_player(pname, "El numero va de 1 a " .. MAX_CP .. ".")
            return true
        end
        p.cps[n] = vcopy(pos)
    end
    save_pistas()

    local meta = minetest.get_meta(pos)
    meta:set_string("pista", name)
    meta:set_int("numero", n)
    meta:set_string("infotext", infotext(tipo, name, n))
    minetest.chat_send_player(pname, "Guardado: " .. infotext(tipo, name, n) ..
        "   (" .. #ordered_cps(p) .. " checkpoints, " ..
        (p.largada and "con" or "SIN") .. " largada)")
    return true
end)

-- ------------------------------------------------------------
-- comando
-- ------------------------------------------------------------

minetest.register_chatcommand("carreras", {
    params      = "[<pista> | cancelar | borrar <pista>]",
    description = "Pistas de carreras de autos y sus mejores tiempos",
    func = function(name, param)
        param = param:gsub("^%s+", ""):gsub("%s+$", "")
        if param == "cancelar" then
            if not racers[name] then return true, "No estas en una carrera." end
            stop_race(name)
            return true, "Carrera cancelada."
        end
        local borrar = param:match("^borrar%s+(.+)$")
        if borrar then
            if not is_admin(name) then return false, "Solo admins." end
            if not pistas[borrar] then return false, "No existe la pista '" .. borrar .. "'." end
            pistas[borrar] = nil
            save_pistas()
            storage:set_string("car_t_" .. borrar, "")
            return true, "Pista '" .. borrar .. "' y sus tiempos borrados (los postes quedan; " ..
                "rompelos o configuralos de nuevo)."
        end
        if param ~= "" then
            local list = get_times(param)
            if not pistas[param] then return false, "No existe la pista '" .. param .. "'." end
            if #list == 0 then return true, "Pista '" .. param .. "': sin tiempos todavia." end
            local out = { "Pista '" .. param .. "':" }
            for i, e in ipairs(list) do
                out[#out + 1] = "  " .. i .. ". " .. e.name .. "  " .. carreras.fmt(e.t)
            end
            return true, table.concat(out, "\n")
        end
        local names = carreras.lista_pistas()
        if #names == 0 then return true, "Todavia no hay pistas de carrera." end
        local out = { "Pistas de carrera (sube a un auto y pasa por la largada):" }
        for _, n in ipairs(names) do
            local best = carreras.mejor_tiempo(n)
            out[#out + 1] = "  " .. n .. " - " .. #ordered_cps(pistas[n]) .. " checkpoints - " ..
                (best and ("record " .. best.name .. " " .. carreras.fmt(best.t)) or "sin record")
        end
        return true, table.concat(out, "\n")
    end,
})
