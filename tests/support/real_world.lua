-- ToME's own classes, talents, effects and damage types, loaded from the installed game with the addon on
-- top, for the integration suite. Only what is C code or draws on the screen is stubbed.

local engine = require "support.engine"
local fov = require "support.fov"

local M = {}

local function noop() end

-- Stands in for user interface code: any field or call gives itself back.
local inert = {}
do
	local mt = {__newindex = noop}
	for _, event in ipairs{"index", "call", "add", "sub", "mul", "div", "pow", "unm"} do
		mt["__"..event] = function() return inert end
	end
	setmetatable(inert, mt)
end

-- Not needed for what the tests check. Every engine.ui and dialogs module is left out as well.
local left_out = {
	["Json2"] = true, ["lpeg"] = true, ["engine.Chat"] = true, ["engine.FontPackage"] = true, ["engine.KeyBind"] = true,
	["mod.class.interface.PartyLore"] = true, ["mod.class.interface.PartyIngredients"] = true,
	["mod.class.interface.WorldAchievements"] = true, ["mod.class.Store"] = true,
	["engine.Savefile"] = true, ["engine.Shader"] = true, ["engine.Tiles"] = true,
}

-- Globals like ToME's, separate from the tests' own. String functions are shared, as there is only one string type.
local function newGlobals(files)
	local G, loaded = {__uids = {}, __class_module = true, print = noop}, {}
	for k, v in pairs(_G) do if G[k] == nil then G[k] = v end end
	for _, lib in ipairs{"table", "math", "os"} do
		G[lib] = {}
		for k, v in pairs(_G[lib]) do G[lib][k] = v end
	end
	G._G = G
	G.package = {loaded = loaded, seeall = noop}

	function G.loadfile(path)
		local addon = engine.addonPath(path)
		if addon then return setfenv(assert(loadfile(addon)), G) end
		path = path:gsub("^/", "")
		return setfenv(assert(loadstring(files[path] or error("ToME has no file "..path), "@/"..path)), G)
	end
	function G.loadstring(...)
		local f, err = loadstring(...)
		return f and setfenv(f, G), err
	end
	function G.dofile(path) return G.loadfile(path)() end

	-- As ToME's own (engine/class.lua), but keeping modules out of the tests' globals.
	function G.module(name, _, ...)
		local class, parent = {_NAME = name}, G
		class._M, loaded[name] = class, class
		for part in name:gmatch("([^.]+)%.") do
			parent[part] = parent[part] or {}
			parent = parent[part]
		end
		parent[name:match("[^.]+$")] = class
		for _, modifier in ipairs{...} do modifier(class) end
		setfenv(2, setmetatable({}, {__newindex = class, __index = function(_, k)
			local v = rawget(class, k)
			if v == nil then return G[k] end
			return v
		end}))
	end

	function G.require(name)
		if loaded[name] then return loaded[name] end
		if left_out[name] or name:match("^engine%.ui%.") or name:match("%.dialogs%.") then return inert end
		local path = name:gsub("%.", "/")..".lua"
		loaded[name] = G.loadfile(path)(name) or loaded[name] or G[name:match("[^.]+$")]
		-- ToME runs the addon's superloads over each of its classes.
		local superload = loadfile("superload/"..path)
		if superload then
			setfenv(superload, setmetatable({loadPrevious = function() return loaded[name] end}, {__index = G}))(name)
		end
		return loaded[name]
	end

	G.rng = engine.rng()
	G.config = {settings = {cheat = true, tome = {smooth_move = 0, gfx = {size = "64x64", tiles = "shockbolt"}}}}
	G.profile = {mod = {}}
	G.world = {gainAchievement = noop}
	G.fs = {exists = function(path) return type(path) == "string" and (engine.addonPath(path) or files[path:sub(2)]) ~= nil end, getRealPath = noop, open = noop, list = function() return {} end}
	local function surface() return setmetatable({}, {__index = {glTexture = noop}}) end
	G.core = {
		fov = {
			calc_circle = fov.calc_circle, calc_beam_any_angle = fov.calc_beam_any_angle, distance = fov.distance,
			line_base = fov.line, newCache = function() return inert end,
			calc_beam = noop, -- the addon replaces the tiles that this finds
		},
		display = setmetatable({}, {__index = function() return surface end}),
		game = {stdout_write = noop, exit_engine = noop, getTime = function() return 0 end, getFrameTime = function() return 0 end},
		shader = {active = noop}, map = inert, key = inert, noise = inert,
		particles = {newEmitter = function() return inert end},
	}
	return G
end

function M.boot(gamecode)
	gamecode.need()
	local files = gamecode.files("tome", "mod/*", "data/*.lua")
	for _, more in ipairs{
		gamecode.files("engine", "engine/*"), gamecode.files("gfx", "data/gfx/particles/*"),
	} do
		for path, text in pairs(more) do files[path] = text end
	end
	-- The last line loads the game's screens, and starting the game is up to M.new.
	files["mod/load.lua"] = files["mod/load.lua"]:gsub("\nreturn {[^\n]+", "")
	local G = newGlobals(files)
	G.game = engine.game()
	G.dofile "/engine/utils.lua"
	-- ToME's own uses the lpeg library, for text that can also be split at patterns.
	function string.split(s, separator) -- luacheck: ignore 122 142 143
		local parts, start = {}, 1
		while type(separator) == "string" do
			local first, last = s:find(separator, start, true)
			if not first then break end
			parts[#parts+1], start = s:sub(start, first - 1), last + 1
		end
		parts[#parts+1] = s:sub(start)
		return parts
	end
	function string.toTString(s) return G.tstring{s} end -- luacheck: ignore 122 142 143
	G.table.serialize = function() return "" end -- C code, for the particles that C code draws
	G.dofile "/engine/colors.lua"
	G.dofile "/engine/resolvers.lua"
	G.require "engine.class"
	G.require "engine.I18N"
	setfenv(assert(loadfile("hooks/load.lua")), G)()
	G.dofile "/mod/load.lua"
	for _, name in ipairs{"Actor", "NPC", "Object", "Grid"} do G.require("mod.class."..name) end
	return G
end

local G -- loading takes most of a second, so the tests share it

--- A new level with ToME's own classes and the addon.
function M.new(gamecode)
	G = G or M.boot(gamecode)
	for name, roll in pairs(engine.rng()) do G.rng[name] = roll end
	local game, Map = engine.game(), G.engine.Map
	G.game = game
	game.level.map = nil
	Map:setViewPort(0, 0, 640, 640, 64, 64, nil, 20, true)
	game.level.map = Map.new(21, 21)
	function game.level:addEntity(e) self.entities[e] = true end
	function game.level:removeEntity(e) self.entities[e] = nil end
	function game.level:hasEntity(e) return self.entities[e] end
	game.zone.addEntity = G.require("engine.Zone").addEntity
	function game.state:checkPowers() return true end
	function game.state:bossKilled() end
	function game.zone:makeEntity() end -- no random items

	local world = {
		game = game, map = game.level.map, ACTOR = Map.ACTOR, rng = G.rng, globals = G,
		talents = G.engine.interface.ActorTalents.talents_def, effects = G.mod.class.Actor.tempeffect_def,
		births = G.engine.Birther.birth_descriptor_def,
		DamageType = G.engine.DamageType,
	}
	world.own_talents = engine.ownTalents(world.talents)

	function world.place(actor, x, y) game.zone:addEntity(game.level, actor, "actor", x, y) end

	-- Finish an actor or object as ToME does before it enters the game.
	local function resolved(entity)
		entity:resolve()
		entity:resolve(nil, true)
		return entity
	end

	local function newActor(class, props)
		local actor = class.new(props)
		function actor:getTarget() -- instead of asking the player or the AI
			if self.aim then return self.aim.x, self.aim.y, self.aim end
		end
		return actor
	end

	--- An actor with 1000 life and enough mana to cast, or to drain.
	function world.caster(x, y, faction)
		local actor = resolved(newActor(G.mod.class.Actor, {
			name = "caster", faction = faction, level_range = {1, 1}, rank = 2, body = {INVEN = 10},
			max_life = 1000, life_rating = 0, max_mana = 1000, mana_regen = 0, life_regen = 0,
		}))
		actor:learnTalent("T_MANA_POOL", true)
		actor.life, actor.mana, actor.max_mana = 1000, 1000, 1000
		world.place(actor, x, y)
		return actor
	end

	--- A new character, made by ToME's own birth code, but without the random starting items.
	function world.beholder(campaign, class, subclass)
		local actor = newActor(G.mod.class.Actor, {name = "beholder"})
		actor.player = true
		function actor:registerArtifactsPicked() end
		local births, descriptors = G.engine.Birther.birth_descriptor_def, {}
		for _, d in ipairs{
			{"base", "base"}, {"world", campaign}, {"race", "Beholder"}, {"subrace", "Beholder"},
			{"class", class}, {"subclass", subclass},
		} do
			table.insert(descriptors, (assert(births[d[1] ][d[2] ], d[2])))
		end
		G.engine.Birther.apply{actor = actor, descriptors = descriptors}
		for i = #actor, 1, -1 do table.remove(actor, i) end
		return resolved(actor)
	end

	function world.object(props) return resolved(G.mod.class.Object.new(props)) end

	--- The addon's ring, as its file defines it.
	function world.ring()
		return G.mod.class.Object:loadList{
			"/data/general/objects/jewelry.lua", "/data-wkbeholder/general/objects/beholder_rings.lua",
		}.BEHOLDER_SOCKET_RING
	end

	--- Use a talent on target, or without one as if the player pressed escape. Returns whether it was used.
	function world.use(actor, id, target)
		actor.energy.value, actor.aim = game.energy_to_act, target
		return actor:useTalent(id) and true or false
	end

	--- One turn for each actor, after the areas on the map have had theirs, as in ToME.
	function world.turn(...)
		game.turn = game.turn + 10
		world.map:processEffects()
		for _, actor in ipairs{...} do
			actor.energy.value = game.energy_to_act
			if not actor.dead then
				actor:actBase()
				actor:act()
			end
		end
	end

	return world
end

return M
