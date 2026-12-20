-- wetlands_newplayer: Privilegios para jugadores nuevos en Wetlands
-- VoxeLibre ignora default_privs de minetest.conf, asi que los otorgamos via mod
--
-- Supervivencia dura (2026-07-31): jugadores nuevos reciben solo lo basico
-- (interact, shout, teleport). Los admins (setting wetlands_admins) reciben todos los privilegios.
--
-- Ademas (2026-07-24): bienvenida plant-based en CADA join + comando /veganinfo
-- para que los jugadores vean que mods veganos estan activos.

local modname = minetest.get_current_modname()

local DEFAULT_PRIVS = {
	interact = true,
	shout = true,
	teleport = true,
}

-- El admin recibe TODOS los privilegios registrados (motor + mods). No basta
-- con que sea el `name` del servidor: el motor solo le da los que tienen
-- give_to_admin, y settime/rollback/protection_bypass/bring/fly/give no lo tienen.
local function admin_privs()
	local privs = {}
	for priv in pairs(minetest.registered_privileges) do
		privs[priv] = true
	end
	return privs
end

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

-- Jugadores que reciben todos los privilegios al unirse.
local ADMIN_NAMES, ADMIN_COUNT = load_admin_names()

-- Jugadores en modo creativo (inventario con todos los items, vuelo,
-- velocidad y noclip) sin ser admin.
-- 2026-12-14: pollito_exe, personaje de Luciano.
-- 2026-12-16: AMIGO67, amigo del servidor.
local CREATIVE_NAMES = {
	["pollito_exe"] = true,
	["AMIGO67"] = true,
}

local CREATIVE_PRIVS = {
	interact = true,
	shout = true,
	teleport = true,
	creative = true,
	fast = true,
	fly = true,
	noclip = true,
	settime = true,
}

local function target_privs(name)
	if ADMIN_NAMES[name] then return admin_privs() end
	if CREATIVE_NAMES[name] then return CREATIVE_PRIVS end
	return DEFAULT_PRIVS
end

local function role(name)
	if ADMIN_NAMES[name] then return " (admin)" end
	if CREATIVE_NAMES[name] then return " (creativo)" end
	return " (supervivencia)"
end

-- 2026-07-30: VEGAN_WELCOME ya no se envia al join (chat minimalista).
-- La bienvenida breve vive en `motd` (luanti-original.conf) y /veganinfo
-- sigue disponible bajo demanda.

local VEGAN_MODS = {
	{mod = "vegan_food",          desc = "Recetas plant-based: tofu, seitan, notfish, plant milk, syrups"},
	{mod = "vegan_replacements",  desc = "Elimina 13 items animales (carne, cuero, etc.) y los reemplaza con alternativas vegetales"},
	{mod = "education_blocks",    desc = "Bloques y comandos educativos sobre compasión y sostenibilidad"},
	{mod = "wetlands_no_creeper", desc = "Bloquea creepers para mantener la paz nocturna"},
}

-- Mensaje de bienvenida + privs para jugadores NUEVOS
minetest.register_on_newplayer(function(player)
	local name = player:get_player_name()
	local target = target_privs(name)

	minetest.set_player_privs(name, target)
	minetest.log("action", "[" .. modname .. "] Privilegios otorgados a nuevo jugador: " .. name
		.. role(name))
end)

-- Reconcilia privilegios al reconectar un jugador existente. Garantiza que
-- jugadores en supervivencia no acumulen creative/fly/noclip de cuando el
-- servidor estaba en modo creativo.
--
-- 2026-07-31 fix supervivencia dura: ademas de las privs, forzamos
-- `meta.gamemode = "survival"` para jugadores no-admin. Antes el mod
-- `pvp_arena` setaba `gamemode = "creative"` + otorgaba la priv creative
-- en su propio register_on_joinplayer (fix 2026-01-16), lo que dejaba a
-- pepelomo/gabo77 con inventario creativo aunque wetlands_newplayer les
-- quitara la priv. Ahora pvp_arena ya no toca gamemode en join; nosotros
-- lo forzamos a survival via `minetest.after(0, ...)` para correr DESPUES
-- de cualquier callback de otro mod en este mismo join.
minetest.register_on_joinplayer(function(player)
	local name = player:get_player_name()
	local target = target_privs(name)
	local current = minetest.get_player_privs(name)
	local changed = false

	for priv, _ in pairs(current) do
		if target[priv] == nil then
			current[priv] = nil
			changed = true
		end
	end

	for priv, _ in pairs(target) do
		if current[priv] ~= true then
			current[priv] = true
			changed = true
		end
	end

	if changed then
		minetest.set_player_privs(name, current)
		minetest.log("action", "[" .. modname .. "] Privilegios reconciliados para " .. name
			.. role(name))
	end

	-- Forzar gamemode survival para no-admin (incluso si pvp_arena lo
	-- intento setear a creative en este mismo join). Deferred 0s para
	-- correr al final del tick actual, despues de otros on_joinplayer.
	-- Jugadores en CREATIVE_NAMES reciben gamemode creative (inventario
	-- creativo de VoxeLibre); el admin queda como este.
	if not ADMIN_NAMES[name] then
		local mode = CREATIVE_NAMES[name] and "creative" or "survival"
		minetest.after(0, function()
			local p = minetest.get_player_by_name(name)
			if p then
				p:get_meta():set_string("gamemode", mode)
				minetest.log("action", "[" .. modname .. "] gamemode forzado a " .. mode .. " para " .. name)
			end
		end)
	end
end)

-- Mensaje plant-based en CADA join (no solo primer join).
-- 2026-07-30: deshabilitado para mantener el chat minimalista al ingresar.
-- La bienvenida breve vive en `motd` (luanti-original.conf). El detalle sigue
-- disponible via /veganinfo.

-- Comando /veganinfo: muestra los mods veganos activos y resumen
minetest.register_chatcommand("veganinfo", {
	description = "Muestra los mods plant-based/veganos activos en el servidor",
	func = function(name, param)
		minetest.chat_send_player(name, "🌱 INFORMACIÓN PLANT-BASED DE WETLANDS")
		minetest.chat_send_player(name, "")
		minetest.chat_send_player(name, "Wetlands es un servidor compassivo con compromiso")
		minetest.chat_send_player(name, "plant-based: promovemos alternativas vegetales y")
		minetest.chat_send_player(name, "reemplazamos items de origen animal.")
		minetest.chat_send_player(name, "")
		minetest.chat_send_player(name, "📦 Mods activos que mantienen este compromiso:")
		for _, entry in ipairs(VEGAN_MODS) do
			minetest.chat_send_player(name, "  • " .. entry.mod .. " — " .. entry.desc)
		end
		minetest.chat_send_player(name, "")
		minetest.chat_send_player(name, "📖 Más info: /reglas  |  🌐 Filosofía: docs/01-ORIGINAL-30000/VEGAN_PHILOSOPHY.md")
		return true
	end,
})

minetest.log("action", "[" .. modname .. "] Mod cargado - privilegios nuevos jugadores: interact, shout, teleport")
minetest.log("warning", "[" .. modname .. "] Admins con todos los privilegios: " .. ADMIN_COUNT)
minetest.log("action", "[" .. modname .. "] Mensaje plant-based + comando /veganinfo activos")
