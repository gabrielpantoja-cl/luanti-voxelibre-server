local modname = minetest.get_current_modname()

-- Admins con todos los privilegios: setting `wetlands_admins` (lista separada
-- por comas, default "gabo"). En produccion lo amplia el override privado de
-- cada mundo (server/config/private/, ver scripts/build-conf.sh); los nombres
-- de admin fuera de "gabo" nunca se escriben en el repo.
local function load_admin_names()
	local raw = minetest.settings:get("wetlands_admins") or ""
	local set, count = {}, 0
	for _, n in ipairs(raw:split(",")) do
		n = n:trim()
		if n ~= "" and not set[n] then
			set[n] = true
			count = count + 1
		end
	end
	if count == 0 then
		set.gabo, count = true, 1
	end
	return set, count
end

-- Los unicos jugadores que pueden volar / tienen todos los privilegios.
local ADMIN_NAMES, ADMIN_COUNT = load_admin_names()

-- Set de privilegios para TODOS los jugadores no-admin en Valdivia.
-- Sin fly, sin noclip, sin give. Con fast. Sin creative (supervivencia).
-- El privilege 'creative' solo se concede a los admins (wetlands_admins).
local PRIVS = {
	interact  = true,
	shout     = true,
	-- creative  = true,   ← quitado: modo supervivencia para jugadores normales
	fast      = true,
	spawn     = true,
	teleport  = true,
}

-- Admins "menores" (familia del admin): modo creativo con inventario completo
-- (/give incluido) y vuelo, pero SIN privilegios de servidor (server, privs,
-- ban, password, protection_bypass, worldedit, settime...).
local CREATIVE_ADMINS = {
	luciano80 = true,
}
local CREATIVE_ADMIN_PRIVS = {
	interact = true, shout = true, fast = true, fly = true, spawn = true,
	teleport = true, creative = true, give = true, home = true,
}

-- El admin recibe TODOS los privilegios registrados (motor + mods). Una lista
-- fija no sirve: set_player_privs REEMPLAZA el set completo, asi que cualquier
-- priv fuera de la lista (server, privs, protect, protection_bypass, worldedit,
-- give, settime...) se borraba en cada join. Mismo fix que wetlands_newplayer.
local function admin_privs()
	local privs = {}
	for priv in pairs(minetest.registered_privileges) do
		privs[priv] = true
	end
	return privs
end

-- Aplica el estado deseado a un jugador no-admin: gamemode creativo (inventario full)
-- y el set exacto de privilegios (sin fly). Corre en cada join.
--
-- Por que en cada join y con minetest.after(0):
--   * mcl_privs/init.lua (VoxeLibre) tiene su propio register_on_joinplayer que OTORGA
--     fly a cualquier jugador con is_creative_enabled()=true (que es true porque seteamos
--     gamemode=creative para el inventario). Ese callback puede correr DESPUES del nuestro.
--   * minetest.after(0) difiere nuestra logica al siguiente game step, ya despues de que
--     TODOS los callbacks de join sincronos (incluido mcl_privs) terminaron. Asi nuestro
--     set de privilegios es el ultimo en escribirse y siempre gana.
--   * Imponerlo en cada join lo hace auto-reparable: aunque la DB tenga un fly viejo
--     (por un writeback de privs cacheados al desconectarse), el proximo join lo limpia.
local function enforce_state(name)
	local meta_player = minetest.get_player_by_name(name)
	if not meta_player then return end
	local meta = meta_player:get_meta()

	if ADMIN_NAMES[name] then
		-- Admin: inventario creativo + fly gestionado manualmente.
		meta:set_string("gamemode", "creative")
		meta:set_int("mcl_privs:fly_changed", 1)
		local privs = admin_privs()
		minetest.set_player_privs(name, privs)
		local count = 0
		for _ in pairs(privs) do count = count + 1 end
		minetest.log("action", "[" .. modname .. "] Admin " .. name ..
			": todos los privilegios registrados (" .. count .. ")")
		return
	end

	if CREATIVE_ADMINS[name] then
		meta:set_string("gamemode", "creative")
		meta:set_int("mcl_privs:fly_changed", 1)
		minetest.set_player_privs(name, CREATIVE_ADMIN_PRIVS)
		minetest.log("action", "[" .. modname .. "] " .. name ..
			": creativo + privilegios limitados")
		return
	end

	-- Jugadores normales: modo supervivencia, sin creative, sin fly.
	-- No se setea gamemode (queda en survival por defecto en VoxeLibre).
	-- Marca fly como "gestionado manualmente" por si acaso.
	meta:set_int("mcl_privs:fly_changed", 1)

	minetest.set_player_privs(name, PRIVS)
	-- 1. Quitar privilegio creativo directamente de su perfil guardado
	local player_privs = minetest.get_player_privs(name)
	if player_privs.creative then
		player_privs.creative = nil
		minetest.set_player_privs(name, player_privs)
	end
	-- 2. Forzar la interfaz de supervivencia usando la API de VoxeLibre
	if mcl_gamemode then
		-- 'meta_player' es el ObjectRef obtenido via minetest.get_player_by_name(name)
		mcl_gamemode.set_gamemode(meta_player, "survival")
	end
	minetest.log("action", "[" .. modname .. "] Privilegios impostos a " .. name .. " (modo supervivencia, sin fly)")
end

minetest.register_on_joinplayer(function(player)
	local name = player:get_player_name()
	minetest.after(0, function()
		enforce_state(name)
	end)
end)

minetest.log("warning", "[" .. modname .. "] Loaded successfully - admins: " .. ADMIN_COUNT)
