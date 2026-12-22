-- The few pieces of ToME that the addon's files need in order to load outside the game.
-- Keep it small: if a stub needs ToME's own rules to be useful, test against the real game code
-- instead (see real_world.lua).

local M = {}

local function noop() end

-- ToME adds these to strings. The real tformat also translates.
string.tformat = string.format -- luacheck: ignore 122 142 143
function string.capitalize(s) return s:sub(1, 1):upper()..s:sub(2) end -- luacheck: ignore 122 142 143
function string.ordinal(n) return n.."th" end -- luacheck: ignore 122 142 143

--- An environment for addon files. Using a global that is neither standard Lua nor in stubs is an
-- error, so a missing stub fails loudly instead of acting as nil.
function M.env(stubs)
	stubs._t = stubs._t or function(s) return s end
	stubs.print = noop -- ToME and the addon print to the game's log
	return setmetatable(stubs, {__index = function(_, name)
		local value = _G[name]
		if value == nil then error("the tests have no stub for the global '"..tostring(name).."'", 2) end
		return value
	end})
end

--- Run one of the addon's files in env.
function M.load(path, env, ...)
	return setfenv(assert(loadfile(path)), env)(...)
end

--- A stand-in for require that only knows the given modules.
function M.requirer(modules)
	return function(name)
		return modules[name] or error("module '"..name.."' not found (no stub)", 2)
	end
end

--- The path in this repo of the file that ToME would find at path, or nil if it is not one of the addon's.
function M.addonPath(path)
	local found, count = path:gsub("^/?data%-wkbeholder/", "data/")
	if count == 1 then return found end
	local overload = io.open("overload"..path, "rb")
	if overload then
		overload:close()
		return "overload"..path
	end
end

--- The text of one of the addon's Lua files, without its comments.
function M.code(path)
	local f = assert(io.open(path, "rb"))
	local text = f:read("*a"):gsub("\r\n", "\n"):gsub("%-%-[^\n]*", "")
	f:close()
	return text
end

--- The ids of the talents among all_talents that are in the addon's own trees.
function M.ownTalents(all_talents)
	local trees, ids = {}, {}
	for tree in M.code("data/talents/spells.lua"):gmatch('newTalentType{[^}]-type="([^"]+)"') do trees[tree] = true end
	for id, t in pairs(all_talents) do
		if trees[t.type[1] ] then table.insert(ids, id) end
	end
	table.sort(ids)
	return ids
end

--- What init.lua tells ToME about the addon.
function M.init()
	local init = {}
	setfenv(assert(loadfile("init.lua")), init)()
	return init
end

--- ToME's random numbers, but always the highest roll and the first entry. A test can replace any of them.
function M.rng()
	return {
		avg = function(_, max) return max end, chance = function() return true end, dice = function(n, sides) return n * sides end,
		float = function(_, max) return max end, mbonus = function(max) return max end, normal = function(mean) return mean end,
		percent = function(chance) return chance > 0 end, range = function(_, max) return max end, seed = noop,
		table = function(t) return t[1], 1 end, tableIndex = function(t) return next(t) end,
		tableRemove = function(t) return table.remove(t, 1) end, tableSample = function(t) return t end,
		tableSampleIterator = function(t, n)
			local i = 0
			return function()
				i = i + 1
				return i <= (n or #t) and t[i] or nil
			end
		end,
	}
end

--- The parts of ToME's game object that both worlds share. Anything else is an error.
function M.game()
	local game = {
		turn = 0, energy_to_act = 1000, energy_per_tick = 100, zone = {}, level = {level = 1, data = {}, entities = {}},
		player = {}, target = {active = false}, party = {members = {}}, dialogs = {}, viewer_faction = nil,
		flyers = {add = noop}, uiset = {}, object_known_types = {}, achievement_data = {}, state = {birth = {}},
	}
	for _, name in ipairs{
		"log", "logPlayer", "logSeen", "logRollback", "logVisible", "logMessage", "delayedLogDamage", "delayedLogMessage",
		"playSound", "playSoundNear", "addEntity", "removeEntity",
	} do game[name] = noop end
	function game.logNewest() return "", 0 end
	function game:hasEntity() return true end
	function game:onTickEnd(f) f() end
	function game:hasDialogUp() return false end
	function game:getPlayer() return self.player end
	function game:unregisterDialog() end
	function game.party:hasMember(actor) return self.members[actor] end
	function game.party:addMember(actor, def) self.members[actor] = def end
	function game.party:findMember() return game.player end
	return game
end

return M
