local modname = core.get_current_modname()

if not core.get_modpath("fireworks_reimagined") then
	core.log("warning", "[" .. modname .. "] fireworks_reimagined no esta activo, no se carga")
	return
end

local YEAR = "2027"
local DISTANCE = 35
local COLORS = {"#FF0000", "#FFFF00", "#00C0C0", "#FF00FF", "#FF903F", "#FFFFFF", "#FF69B4", "#33CC33"}
local SHAPES = fireworks_reimagined.get_enabled_shapes()

local FONT = {
	["0"] = {"01110", "10001", "10011", "10101", "11001", "10001", "01110"},
	["2"] = {"01110", "10001", "00001", "00010", "00100", "01000", "11111"},
	["7"] = {"11111", "00001", "00010", "00100", "01000", "01000", "01000"},
	E = {"11111", "10000", "10000", "11110", "10000", "10000", "11111"},
	F = {"11111", "10000", "10000", "11110", "10000", "10000", "10000"},
	I = {"11111", "00100", "00100", "00100", "00100", "00100", "11111"},
	L = {"10000", "10000", "10000", "10000", "10000", "10000", "11111"},
	Z = {"11111", "00001", "00010", "00100", "01000", "10000", "11111"},
}

-- Cambia con cada show y con /anonuevo stop: las tareas viejas se descartan.
local run_id = 0
local running = false
local huds = {}

local function pick(list)
	return list[math.random(#list)]
end

local function clear_hud(player)
	local name = player:get_player_name()
	if huds[name] then
		player:hud_remove(huds[name])
		huds[name] = nil
	end
end

local function banner(text, color, seconds)
	for _, player in ipairs(core.get_connected_players()) do
		clear_hud(player)
		local id = player:hud_add({
			type = "text",
			position = {x = 0.5, y = 0.25},
			text = text,
			number = color,
			size = {x = 4, y = 4},
			style = 1,
			z_index = 500,
		})
		local name = player:get_player_name()
		huds[name] = id
		core.after(seconds, function()
			local p = core.get_player_by_name(name)
			if p and huds[name] == id then
				clear_hud(p)
			end
		end)
	end
end

core.register_on_leaveplayer(function(player)
	huds[player:get_player_name()] = nil
end)

local function point(stage, side, up, depth)
	return vector.new(
		stage.base.x + stage.right.x * side + stage.forward.x * (depth or 0),
		stage.base.y + up,
		stage.base.z + stage.right.z * side + stage.forward.z * (depth or 0))
end

local function rocket(stage, side, shape, c1, c2)
	local name = "fireworks_reimagined:white_" .. shape .. "_firework_entity"
	local object = core.add_entity(point(stage, side, 1, math.random(-6, 6)), name)
	if not object then
		return
	end
	local entity = object:get_luaentity()
	entity.color1 = c1
	entity.color2 = c2
	-- Vuelo corto: mas alto salen del area activa y desaparecen sin explotar.
	entity.time_remaining = 1.3 + math.random() * 0.6
	core.sound_play("fireworks_launch", {pos = object:get_pos(), max_hear_distance = 80, gain = 0.6}, true)
end

-- Letrero de particulas quietas, de frente al que lanzo el show.
local function write_text(stage, text, up, color, seconds)
	local step = 1.3
	local width = (#text * 6 - 1) * step
	for i = 1, #text do
		local glyph = FONT[text:sub(i, i)]
		for row = 1, 7 do
			for col = 1, 5 do
				if glyph and glyph[row]:sub(col, col) == "1" then
					local side = ((i - 1) * 6 + col - 1) * step - width / 2
					core.add_particle({
						pos = point(stage, side, up + (7 - row) * step),
						expirationtime = seconds,
						size = 12,
						glow = 14,
						texture = "fireworks_white.png^[colorize:" .. color,
					})
				end
			end
		end
	end
end

local function stop_show()
	run_id = run_id + 1
	running = false
	for _, player in ipairs(core.get_connected_players()) do
		clear_hud(player)
	end
end

local function start_show(stage)
	stop_show()
	running = true
	local id = run_id

	local function at(seconds, task)
		core.after(seconds, function()
			if id == run_id then
				task()
			end
		end)
	end

	for i = 0, 9 do
		at(i, function()
			banner(tostring(10 - i), 0xFFFF55, 1)
			core.sound_play("fireworks_launch", {gain = 0.8, pitch = 1.6}, true)
		end)
	end

	at(10, function()
		banner("¡FELIZ AÑO NUEVO " .. YEAR .. "!", 0xFFD700, 8)
		core.chat_send_all(core.colorize("#FFD700", "¡Feliz Año Nuevo " .. YEAR .. "!"))
		write_text(stage, "FELIZ", 32, "#FFD700", 12)
		write_text(stage, YEAR, 20, "#FFFFFF", 12)
		for i = -3, 3 do
			rocket(stage, i * 7, "burst", pick(COLORS), pick(COLORS))
		end
	end)

	-- Acto 1: de a uno, paseando de izquierda a derecha.
	for i = 0, 29 do
		at(13 + i * 0.8, function()
			rocket(stage, -21 + (i % 10) * 4.7, pick(SHAPES), pick(COLORS), pick(COLORS))
		end)
	end

	-- Acto 2: parejas simetricas de un mismo color.
	for i = 0, 11 do
		at(38 + i * 2, function()
			local shape, color = pick(SHAPES), pick(COLORS)
			local side = 4 + (i % 6) * 3.5
			rocket(stage, -side, shape, color, "#FFFFFF")
			rocket(stage, side, shape, color, "#FFFFFF")
		end)
	end

	-- Acto 3: abanico tricolor (azul, blanco, rojo).
	for i = 0, 5 do
		at(63 + i * 2.5, function()
			local shape = i % 2 == 0 and "sphere" or "star"
			if not fireworks_reimagined.is_shape_enabled(shape) then
				shape = pick(SHAPES)
			end
			rocket(stage, -15, shape, "#0404B4", "#0404B4")
			rocket(stage, 0, shape, "#FFFFFF", "#FFFFFF")
			rocket(stage, 15, shape, "#FF0000", "#FF0000")
		end)
	end

	-- Final: traca y letrero de cierre.
	for i = 0, 39 do
		at(80 + i * 0.3, function()
			rocket(stage, math.random(-24, 24), pick(SHAPES), pick(COLORS), pick(COLORS))
		end)
	end
	at(93, function()
		write_text(stage, "FELIZ", 32, "#FF69B4", 10)
		write_text(stage, YEAR, 20, "#FFD700", 10)
		banner("¡Feliz " .. YEAR .. " para todos!", 0xFFD700, 8)
	end)
	at(104, function()
		running = false
	end)
end

core.register_chatcommand("anonuevo", {
	params = "[stop]",
	description = "Lanza (o detiene) el show de Año Nuevo frente a ti",
	privs = {server = true},
	func = function(name, param)
		if param == "stop" then
			stop_show()
			return true, "Show detenido."
		end
		if running then
			return false, "Ya hay un show en curso. Usa /anonuevo stop."
		end
		local player = core.get_player_by_name(name)
		if not player then
			return false, "Hay que estar dentro del juego."
		end
		local yaw = player:get_look_horizontal()
		local forward = vector.new(-math.sin(yaw), 0, math.cos(yaw))
		start_show({
			forward = forward,
			right = vector.new(forward.z, 0, -forward.x),
			base = vector.add(vector.round(player:get_pos()), vector.multiply(forward, DISTANCE)),
		})
		core.log("action", "[" .. modname .. "] show lanzado por " .. name)
		return true, "Show en marcha: mira al frente y hacia arriba."
	end,
})

core.log("warning", "[" .. modname .. "] Loaded successfully")
