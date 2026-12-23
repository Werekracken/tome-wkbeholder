-- A short imitation of the parts of ToME that the addon uses, for the unit suite. Its numbers are simpler
-- than ToME's, but what happens to whom should be the same: the integration suite runs the same tests on
-- ToME's own code (real_world.lua).

local engine = require "support.engine"
local fov = require "support.fov"

local M = {}

local function noop() end

-- A table of names, each its own value unless given. Reading a name that is not there is an error, so
-- that the addon can't use something that the tests don't know of.
local function names(what, list, values)
	local t = values or {}
	for name in list:gmatch("%S+") do t[name] = name end
	return setmetatable(t, {__index = function(_, k) error("the tests have no "..what.." "..tostring(k), 2) end})
end

-- Raise t[prop] by value, or by each number in it if it is a table. A sign of -1 takes it away again.
local function add(t, prop, value, sign)
	if type(value) == "table" then
		t[prop] = t[prop] or {}
		for k, v in pairs(value) do add(t[prop], k, v, sign) end
	else
		t[prop] = (t[prop] or 0) + value * sign
	end
end

-- Between low at x = 1 and high at x = 5, which is how ToME's talent formulas are written.
local function scale(x, low, high) return low + (high - low) * (x - 1) / 4 end

local STATS = {STAT_STR = 1, STAT_DEX = 2, STAT_MAG = 3, STAT_WIL = 4, STAT_CUN = 5, STAT_CON = 6}

-- ToME's Actor, as far as the addon needs it. defs has the talents, effects and hooks.
local function newActorClass(env, defs)
	local Actor = {talents_def = defs.talents, tempeffect_def = defs.effects}
	for name, id in pairs(STATS) do
		Actor[name] = id
		local stat = name:sub(6, 6)..name:sub(7):lower()
		Actor["get"..stat] = function(self) return 10 + (self.inc_stats[id] or 0) + (self.inc_stats[stat:lower()] or 0) end
	end
	-- T_ and EFF_ constants, and methods. A talent or effect that doesn't exist is nil, as in ToME.
	local mt = {__index = function(_, k)
		if type(k) ~= "string" then return nil end
		if Actor[k] ~= nil then return Actor[k] end
		if defs.talents[k] or defs.effects[k] then return k end
	end}

	function Actor:init(props)
		local start = {
			inven = {}, talents = {}, talents_types = {}, talents_cd = {}, sustain_talents = {}, tmp = {}, turn_procs = {},
			inc_stats = {}, resists = {}, resists_self = {}, energy = {value = 0}, energyBase = 0, life = 1000, max_life = 1000, die_at = 0, mana = 0, max_mana = 0,
			vim = 0, positive = 0, negative = 0, paradox = 0, level = 1, rank = 2, combat_spellcrit = 0, unused_talents = 0,
			life_rating = 10, size_category = 3, movement_speed = 1, air = 100, max_air = 100, hotkey = {}, descriptor = {},
		}
		for k, v in pairs(start) do self[k] = v end
		for k, v in pairs(props) do self[k] = v end
	end
	function Actor.new(props)
		local actor = setmetatable({}, mt)
		actor:init(props)
		return actor
	end

	function Actor:attr(prop, value)
		if value then add(self, prop, value, 1) end
		return self[prop] ~= 0 and self[prop] or nil
	end
	function Actor:addTemporaryValue(prop, value)
		add(self, prop, value, 1)
		return {value = value}
	end
	function Actor:removeTemporaryValue(prop, id) add(self, prop, id.value, -1) end
	function Actor:effectTemporaryValue(eff, prop, value) eff[prop.."_id"] = {prop, self:addTemporaryValue(prop, value)} end

	-- Talents
	function Actor:getTalentFromId(id) return type(id) == "table" and id or defs.talents[id] end
	function Actor:getTalentLevelRaw(id) return self.talents[type(id) == "table" and id.id or id] or 0 end
	Actor.getTalentLevel = Actor.getTalentLevelRaw
	function Actor:knowTalent(id) return self:getTalentLevelRaw(id) > 0 end
	function Actor:knowTalentType(tree) return self.talents_types[tree] end
	function Actor:getTalentTypeLevelRaw(tree)
		local points = 0
		for id, level in pairs(self.talents) do if defs.talents[id].type[1] == tree then points = points + level end end
		return points
	end
	function Actor:learnTalent(id, _, levels)
		local t = assert(defs.talents[id], id)
		for _ = 1, levels or 1 do
			self.talents[id] = self:getTalentLevelRaw(id) + 1
			if t.on_learn then t.on_learn(self, t) end
		end
	end
	function Actor:unlearnTalent(id)
		local t, level = defs.talents[id], self:getTalentLevelRaw(id) - 1
		if level == 0 and self:isTalentActive(id) then self:forceUseTalent(id) end
		self.talents[id] = level > 0 and level or nil
		if t.on_unlearn then t.on_unlearn(self, t) end
	end
	function Actor:unlearnTalentFull(id) while self:knowTalent(id) do self:unlearnTalent(id) end end
	function Actor:callTalent(id, name, ...) return defs.talents[id][name](self, defs.talents[id], ...) end
	function Actor:isTalentActive(id) return self.sustain_talents[id] end
	local function valueOf(field, default)
		return function(self, t)
			t = self:getTalentFromId(t)
			local value = t[field] or default
			return type(value) == "function" and value(self, t) or value
		end
	end
	Actor.getTalentRange, Actor.getTalentRadius = valueOf("range", 1), valueOf("radius", 0)
	Actor.getTalentTarget, Actor.getTalentCooldown = valueOf("target"), valueOf("cooldown")
	function Actor:startTalentCooldown(t)
		t = self:getTalentFromId(t)
		self.talents_cd[t.id] = self:getTalentCooldown(t)
	end
	function Actor:useTalent(id)
		local t = defs.talents[id]
		local p = self.sustain_talents[id]
		if t.on_pre_use and not p and not t.on_pre_use(self, t) then return nil end
		local ret
		if t.mode ~= "sustained" then
			ret = t.action(self, t)
		elseif p then
			ret = t.deactivate(self, t, p)
			if ret then self.sustain_talents[id] = nil end
		else
			ret = t.activate(self, t)
			if ret == true then ret = {} end
			self.sustain_talents[id] = ret
			if ret then ret.name = t.name end
		end
		if not ret then return nil end
		defs.fire("Actor:postUseTalent", self, {t = t, ret = ret})
		if t.mode ~= "sustained" or p then self:startTalentCooldown(t) end
		if not t.no_energy then self:useEnergy(1000) end
		return ret
	end
	Actor.forceUseTalent = Actor.useTalent
	local function callback(self, name, ...)
		local active = {}
		for id in pairs(self.sustain_talents) do table.insert(active, id) end
		for _, id in ipairs(active) do
			local t = defs.talents[id]
			if t[name] and self:isTalentActive(id) then t[name](self, t, ...) end
		end
	end

	-- Effects
	function Actor:hasEffect(id) return id and self.tmp[id] end
	function Actor:setEffect(id, dur, eff)
		local def, old = defs.effects[id], self.tmp[id]
		for k, v in pairs(def.parameters or {}) do if eff[k] == nil then eff[k] = v end end
		eff.effect_id, eff.dur = id, math.floor(dur)
		if old and def.on_merge then
			self.tmp[id] = def.on_merge(self, old, eff)
			return
		end
		self:removeEffect(id)
		self.tmp[id] = eff
		if def.activate then def.activate(self, eff) end
	end
	function Actor:removeEffect(id)
		local eff, def = self.tmp[id], defs.effects[id]
		if not eff then return end
		self.tmp[id] = nil
		for _, change in pairs(eff) do
			if type(change) == "table" and change[2] and change[2].value then self:removeTemporaryValue(change[1], change[2]) end
		end
		if def.deactivate then def.deactivate(self, eff) end
	end
	function Actor:callEffect(id, name, ...)
		if not self:hasEffect(id) then return end
		return defs.effects[id][name](self, self.tmp[id], ...)
	end

	-- Aiming
	function Actor:getTarget() -- instead of asking the player
		if self.aim then return self.aim.x, self.aim.y, self.aim end
	end
	Actor.getTargetLimited = Actor.getTarget
	function Actor:setTarget() end
	function Actor:lineFOV(x, y) return fov.line(self.x, self.y, x, y) end
	-- The tiles that a bolt or beam passes. A bolt stops at the first actor.
	local function path(self, typ, x, y)
		local tiles, line = {}, fov.line(typ.x or self.x, typ.y or self.y, x, y)
		for px, py in function() return line:step() end do
			table.insert(tiles, {px, py})
			if typ.type == "bolt" and env.game.level.map(px, py, env.Map.ACTOR) then break end
		end
		return tiles
	end
	function Actor:canProject(typ, x, y)
		if typ.type == "bolt" then
			local tiles = path(self, typ, x, y)
			x, y = unpack(tiles[#tiles])
		end
		return true, x, y, x, y
	end
	function Actor:project(t, x, y, damtype, dam)
		local typ = env.require("engine.Target"):getType(t)
		local grids, map = {}, env.game.level.map
		local function hit(_, px, py)
			grids[px] = grids[px] or {}
			grids[px][py] = true
		end
		if typ.type == "cone" then
			fov.calc_beam_any_angle(self.x, self.y, map.w, map.h, typ.cone, typ.cone_angle, 0, 0, x - self.x, y - self.y, nil, hit)
		elseif typ.type == "ball" then
			fov.calc_circle(x, y, map.w, map.h, typ.radius, nil, hit)
		elseif typ.type == "hit" then
			hit(nil, x, y)
		else
			local tiles = path(self, typ, x, y)
			for i, tile in ipairs(tiles) do if typ.type == "beam" or i == #tiles then hit(nil, unpack(tile)) end end
		end
		for px, ys in pairs(grids) do
			for py in pairs(ys) do
				local target = map(px, py, env.Map.ACTOR)
				local spared = target == self and typ.selffire == false
					or target and target ~= self and (typ.friendlyfire == false or typ.friendlyfire == 0) and self:reactionToward(target) >= 0
				if type(damtype) == "function" and not spared then
					damtype(px, py)
				elseif damtype and not spared then
					env.DamageType:get(damtype).projector(self, px, py, damtype, dam)
				end
			end
		end
		return grids, x, y
	end
	function Actor:reactionToward(other) return self.faction == other.faction and 100 or -100 end

	-- Combat, in which every attack hits and nobody resists
	function Actor:spellCrit(dam)
		self.turn_procs.is_crit, self.turn_procs.crit_power = "spell", 1.5
		return dam * 1.5
	end
	function Actor:combatTalentScale(t, low, high) return scale(type(t) == "table" and self:getTalentLevel(t) or t, low, high) end
	function Actor:combatTalentLimit(t, _, low, high) return self:combatTalentScale(t, low, high) end
	Actor.combatTalentSpellDamage, Actor.combatTalentWeaponDamage = Actor.combatTalentScale, Actor.combatTalentScale
	function Actor:combatStatTalentIntervalDamage(t, _, low, high) return self:combatTalentScale(t, low, high) end
	function Actor:combatScale(x, low, x_low, high, x_high) return low + (high - low) * (x - x_low) / (x_high - x_low) end
	function Actor:combatLimit(x, _, ...) return self:combatScale(x, ...) end
	function Actor:combatStatScale(_, low) return low end
	function Actor:rescaleDamage(dam) return dam end
	function Actor:combatSpellpower() return 10 + (self.combat_spellpower or 0) end
	function Actor:combatMentalResist() return 10 end
	function Actor:combatMovementSpeed() return 1 end
	function Actor:combatDefense() return 10 end
	function Actor:checkHit() return true end
	function Actor:checkEvasion() return false end
	function Actor:canBe() return true end
	function Actor:attackTargetWith(target, weapon, _, mult)
		env.DamageType.defaultProjector(self, target.x, target.y, "PHYSICAL", weapon.dam * (mult or 1))
		return 1, true
	end
	function Actor:die()
		self.dead = true
		env.game.level.entities[self] = nil
	end

	for name, max in pairs{Mana = "max_mana", Vim = false, Positive = false, Negative = false, Paradox = false} do
		local field = name:lower()
		Actor["get"..name] = function(self) return self[field] end
		Actor["inc"..name] = function(self, value) self[field] = math.max(0, math.min(self[max] or math.huge, self[field] + value)) end
	end

	-- Turns and moving
	function Actor:useEnergy(value) self.energy.value = self.energy.value - (value or 1000) end
	function Actor:act() self.turn_procs = {} end
	function Actor:actBase()
		defs.fire("Actor:actBase:Effects", self, {})
		callback(self, "callbackOnActBase")
		for id, eff in pairs(self.tmp) do
			eff.dur = eff.dur - 1
			if defs.effects[id].on_timeout then defs.effects[id].on_timeout(self, eff) end
			if eff.dur < 0 then self:removeEffect(id) end
		end
	end
	function Actor:move(x, y, force)
		local ox, oy = self.x, self.y
		self.x, self.y = x, y
		callback(self, "callbackOnMove", true, force, ox, oy, x, y)
		defs.fire("Actor:move", self, {moved = true, force = force, ox = ox, oy = oy})
		return true
	end
	function Actor:heal(value) self.life = math.min(self.max_life, self.life + value) end
	function Actor:pull() end
	function Actor:teleportRandom() end

	-- Items
	function Actor:getInven(name) return type(name) == "table" and name or self.inven[name] end
	function Actor:addObject(inven, o)
		inven = self:getInven(inven)
		table.insert(inven, o)
		if inven.worn then self:onWear(o) end
		return true
	end
	function Actor:removeObject(inven, item)
		inven = self:getInven(inven)
		local o = inven[item]
		if o.stacked and #o.stacked > 0 then return table.remove(o.stacked) end -- one from the stack, not o itself
		table.remove(inven, item)
		if inven.worn then self:onTakeoff(o) end
		return o
	end
	function Actor:sortInven(inven)
		for i = #inven, 2, -1 do
			for j = 1, i - 1 do
				if inven[j].name == inven[i].name then
					inven[j]:stack(inven[i])
					table.remove(inven, i)
					break
				end
			end
		end
	end
	function Actor:onWear(o)
		if o.on_wear then o:on_wear(self) end
		for k, v in pairs(o.wielder or {}) do add(self, k, v, 1) end
	end
	function Actor:onTakeoff(o) for k, v in pairs(o.wielder or {}) do add(self, k, v, -1) end end
	function Actor:grantQuest(id)
		self.quests = self.quests or {}
		self.quests[id] = env.dofile("/data/quests/"..id..".lua")
		self.quests[id]:on_grant(self)
	end

	function Actor:TextRank() return "normal", "" end
	function Actor:getName() return self.name end
	for _, name in ipairs{"updateModdableTile", "removeAllMOs", "addParticles", "removeParticles", "breakStealth", "breakStepUp"} do
		Actor[name] = noop
	end

	return Actor
end

local function newMap()
	local Map = {ACTOR = 1, TERRAIN = 2, PROJECTILE = 3, setViewerFaction = noop}
	local map = {w = 21, h = 21, effects = {}, particles = {}, particleEmitter = noop, updateMap = noop, checkEntity = noop}
	setmetatable(map, {__call = function(self, x, y, layer)
		for e in pairs(layer == Map.ACTOR and self.entities or {}) do if e.x == x and e.y == y then return e end end
	end})
	function map:checkAllEntities(x, y) return self(x, y, Map.ACTOR) ~= nil end
	function map:addEffect(src, _, _, duration, damtype, dam, _, _, _, _, _, _, friendlyfire)
		local eff = {src = src, duration = duration, damtype = damtype, dam = dam, friendlyfire = friendlyfire}
		table.insert(self.effects, eff)
		return eff
	end
	function map:removeEffect(eff)
		for i, e in ipairs(self.effects) do if e == eff then return table.remove(self.effects, i) end end
	end
	return Map, map
end

--- Everything that the addon's files see. A global, module or constant that is missing here is an error.
local function newEnv(game, defs)
	local Map, map = newMap()
	local env
	local DamageType = names("damage type", [[FIRE COLD LIGHTNING LIGHTNING_DAZE DARKNESS ARCANE PHYSICAL MIND SLIME SILENCE MANABURN]],
		{dam_def = {}})
	function DamageType:get(id) return self.dam_def[id] end
	function DamageType.defaultProjector(src, x, y, damtype, dam)
		local target = map(x, y, Map.ACTOR)
		if not target then return 0 end
		local data = {src = src, x = x, y = y, type = damtype, dam = type(dam) == "table" and dam.dam or dam}
		defs.fire("DamageProjector:base", src, data)
		data.dam = data.dam * (1 - (target.resists.all or 0) / 100)
		defs.fire("DamageProjector:final", src, data)
		target.life = target.life - data.dam
		if target.life <= 0 then target:die(src) end
		return data.dam
	end
	for id in pairs(DamageType) do
		if id:match("^%u") then DamageType.dam_def[id] = {projector = DamageType.defaultProjector} end
	end
	DamageType.dam_def.SILENCE.projector = function(_, x, y, _, dam)
		local target = map(x, y, Map.ACTOR)
		if target then target:setEffect("EFF_SILENCED", dam.dur, {}) end
	end
	DamageType.dam_def.MANABURN.projector = function(src, x, y, _, dam) return DamageType.defaultProjector(src, x, y, "ARCANE", dam) end

	local main_env = names("talent definition",
		"spells_req1 spells_req2 spells_req3 spells_req4 spells_req_high1 spells_req_high2 spells_req_high3 spells_req_high4 "..
		"racial_req1 racial_req2 racial_req3 racial_req4")
	main_env.damDesc = function(_, _, dam) return dam end
	main_env.setupSummon = function(_, summon, x, y)
		game.party:addMember(summon, {})
		game.zone:addEntity(game.level, summon, "actor", x, y)
	end

	local Talents = {talents_def = defs.talents, main_env = main_env, T_GOLEM_BEAM = "T_GOLEM_BEAM", T_MANA_POOL = "T_MANA_POOL"}
	local Effects, Birther = {}, {birth_descriptor_def = defs.births}
	local function loadDefinition(_, path) env.load(path) end
	for _, class in ipairs{Talents, Effects, Birther, DamageType} do rawset(class, "loadDefinition", loadDefinition) end
	local class = {}
	function class:bindHook(name, f) table.insert(defs.hooks, {name = name, f = f}) end
	local simple = {new = function(props) return props or {} end} -- a class of which only the fields matter

	local modules = {
		["engine.class"] = class, ["engine.interface.ActorTalents"] = Talents, ["engine.interface.ActorTemporaryEffects"] = Effects,
		["engine.Birther"] = Birther, ["engine.DamageType"] = DamageType, ["engine.Map"] = Map, ["engine.Entity"] = simple,
		["engine.interface.ActorStats"] = STATS, ["engine.interface.ActorInventory"] = {equipdolls = {}},
		["mod.class.interface.Combat"] = {addCombatTraining = noop},
		["mod.class.Object"] = {descCombat = function() return "" end},
		["engine.ui.Dialog"] = {simplePopup = noop},
		["engine.Target"] = {getType = function(_, t) return t end},
	}
	-- A resolver's result is random, so the tests do without. Those that must have one take the first or highest value.
	local resolvers = {rngtable = function(t) return t[1] end, rngavg = function(_, max) return max end, tactic = function() return {} end}
	for _, name in ipairs{"inventory", "equip", "genericlast", "inscription", "talents"} do resolvers[name] = noop end

	env = engine.env{
		game = game, rng = engine.rng(), resolvers = resolvers, class = class, Map = Map, DamageType = DamageType, Talents = Talents,
		Birther = Birther, Entity = simple, Particles = simple, colors = {}, engine = {Map = Map, DamageType = DamageType, Entity = simple},
		config = {settings = {tome = {smooth_move = 0}}},
		core = {fov = fov, shader = {active = noop}},
		require = engine.requirer(modules),
		-- Later talent files use what earlier ones define, so all files share one environment.
		load = function(path) engine.load(assert(engine.addonPath(path), path), env) end,
		dofile = function(path)
			local loaded = setmetatable({}, {__index = env})
			engine.load(assert(engine.addonPath(path), path), loaded)
			return loaded
		end,
		newTalentType = function(t) defs.trees[t.type] = t end,
		newTalent = function(t)
			t.short_name = t.short_name or t.name:upper():gsub("[ ']", "_")
			t.id, t.mode, t.points = "T_"..t.short_name, t.mode or "activated", t.points or 1
			defs.talents[t.id] = t
		end,
		newEffect = function(e) defs.effects["EFF_"..e.name] = e end,
		newDamageType = function(t)
			rawset(DamageType, t.type, t.type)
			t.projector = t.projector or DamageType.defaultProjector
			DamageType.dam_def[t.type] = t
		end,
		newBirthDescriptor = function(d)
			defs.births[d.type] = defs.births[d.type] or {}
			defs.births[d.type][d.name] = d
			table.insert(defs.births[d.type], d)
		end,
		getBirthDescriptor = function(kind, name) return defs.births[kind] and defs.births[kind][name] end,
		util = {
			isHex = function() return false end,
			bound = function(x, min, max) return math.max(min, math.min(max, x)) end,
			-- Directions are those of the number pad: 7 8 9 are up, 1 2 3 are down.
			getDir = function(x, y, from_x, from_y)
				local function sign(n) return n > 0 and 1 or n < 0 and -1 or 0 end
				return 5 + sign(x - from_x) - 3 * sign(y - from_y)
			end,
			dirToCoord = function(dir) return (dir - 1) % 3 - 1, 1 - math.floor((dir - 1) / 3) end,
			dirSides = function(dir)
				local around = {7, 8, 9, 6, 3, 2, 1, 4}
				for i, d in ipairs(around) do
					if d == dir then return {left = around[(i - 2) % 8 + 1], right = around[i % 8 + 1]} end
				end
			end,
			findFreeGrid = function(x, y, radius)
				for px, ys in pairs(fov.circle_grids(x, y, radius)) do
					for py in pairs(ys) do if not map(px, py, Map.ACTOR) then return px, py end end
				end
			end,
		},
		table = setmetatable({
			mergeAdd = function(into, from) for k, v in pairs(from) do add(into, k, v, 1) end end,
			listify = function(t)
				local list = {}
				for k, v in pairs(t) do table.insert(list, {k, v}) end
				return list
			end,
		}, {__index = table}),
	}
	return env, modules, map
end

--- A new level with the addon. more.births can add births that ToME or its DLCs have.
function M.new(more)
	local game = engine.game()
	local defs = {talents = {}, trees = {}, effects = {}, births = {}, hooks = {}}
	function defs.fire(name, self, data)
		for _, hook in ipairs(defs.hooks) do if hook.name == name then hook.f(self, data) end end
	end
	local env, modules, map = newEnv(game, defs)
	map.entities = game.level.entities
	game.level.map = map
	function game.zone:addEntity(level, e, _, x, y)
		e.x, e.y = x, y
		level.entities[e] = true
	end

	-- What the addon uses of ToME's own talents and effects
	for name in ("RUSH DISENGAGE HACK_N_BACK SWITCH_PLACE"):gmatch("%S+") do env.newTalent{name = name, type = {"other"}} end
	for name in ("BLINDED FROZEN BURNING PANICKED DISARMED REGENERATION INSIDIOUS_POISON DAZED SILENCED SLEEP PSIFRENZY"):gmatch("%S+") do env.newEffect{name = name} end
	env.newBirthDescriptor{type = "world", name = "Maj'Eyal", descriptor_choices = {race = {__ALL__ = "disallow"}}}
	for _, d in ipairs(more and more.births or {}) do env.newBirthDescriptor(d) end

	local Actor = newActorClass(env, defs)
	-- Run the addon's superload of that name over class.
	local function superload(path, class)
		return engine.load("superload/"..path..".lua", setmetatable({loadPrevious = function() return class end}, {__index = env}))
	end
	superload("engine/Target", modules["engine.Target"])
	superload("engine/interface/ActorProject", Actor)
	superload("mod/class/Actor", Actor)
	modules["mod.class.NPC"] = Actor
	engine.load("hooks/load.lua", env)
	defs.fire("ToME:load", env.class, {})

	local world = {
		game = game, map = map, ACTOR = env.Map.ACTOR, rng = env.rng, env = env, superload = superload, fire = defs.fire,
		talents = defs.talents, trees = defs.trees, effects = defs.effects, births = defs.births,
		DamageType = env.DamageType, own_talents = engine.ownTalents(defs.talents),
	}

	function world.place(actor, x, y) game.zone:addEntity(game.level, actor, "actor", x, y) end

	function world.caster(x, y, faction)
		local actor = Actor.new{name = "caster", faction = faction, mana = 1000, max_mana = 1000}
		world.place(actor, x, y)
		return actor
	end

	--- A new character with what the descriptors give, if this world has them.
	function world.beholder(campaign, class, subclass)
		local actor = Actor.new{name = "beholder", player = true}
		actor.descriptor = {world = campaign, race = "Beholder", subrace = "Beholder", class = class, subclass = subclass}
		for _, slot in ipairs{"INVEN", "FINGER"} do actor.inven[slot] = {worn = slot ~= "INVEN"} end
		for _, kind in ipairs{"race", "subrace", "class", "subclass"} do
			local d = env.getBirthDescriptor(kind, actor.descriptor[kind]) or {}
			for tree, v in pairs(d.talents_types or {}) do actor.talents_types[tree] = v[1] end
			for k, v in pairs(d.copy or {}) do actor[k] = v end
			for k, v in pairs(d.copy_add or {}) do add(actor, k, v, 1) end
			for id, level in pairs(d.talents or {}) do actor:learnTalent(id, true, level) end
		end
		return actor
	end

	local Object = {}
	function Object:getName() return self.name end
	function Object:getNumber() return 1 + #(self.stacked or {}) end
	function Object:stack(other)
		assert(other ~= self, "stacked an item onto itself") -- an error in ToME too
		self.stacked = self.stacked or {}
		for _, o in ipairs(other.stacked or {}) do table.insert(self.stacked, o) end
		other.stacked = nil
		table.insert(self.stacked, other)
		return true
	end
	function world.object(props) return setmetatable(props, {__index = Object}) end

	function world.ring()
		local ring
		env.newEntity = function(o) ring = o end
		env.load("/data-wkbeholder/general/objects/beholder_rings.lua")
		return ring
	end

	function world.use(actor, id, target)
		actor.aim = target
		return actor:useTalent(id) and true or false
	end

	function world.turn(...)
		for i = #map.effects, 1, -1 do
			local eff = map.effects[i]
			for x, ys in pairs(eff.grids) do
				for y in pairs(ys) do
					local target = map(x, y, env.Map.ACTOR)
					if not (target and eff.friendlyfire == 0 and eff.src:reactionToward(target) >= 0) then
						env.DamageType:get(eff.damtype).projector(eff.src, x, y, eff.damtype, eff.dam)
					end
				end
			end
			eff.duration = eff.duration - 1
			if eff.duration <= 0 then map:removeEffect(eff) end
		end
		for _, actor in ipairs{...} do
			if not actor.dead then
				actor:actBase()
				actor:act()
			end
		end
	end

	return world
end

return M
