-- What the addon takes for granted about ToME and beholder_powers.lua doesn't cover. Runs in the integration
-- suite only, and fails where the game or a DLC isn't installed. Run it after every ToME update.

local lu = require "vendor.luaunit"
local engine = require "support.engine"
local gamecode = require "support.gamecode"
local real_world = require "support.real_world"

local tests = {}

-- All the addon's code that ToME runs, without comments.
local function addonCode()
	local code = {}
	for _, path in ipairs{
		"hooks/load.lua", "superload/mod/class/Actor.lua", "data/timed_effects.lua", "data/damage_types.lua", "data/talents/spells.lua",
		"data/birth/races/beholder.lua", "data/birth/classes/eyes.lua", "data/general/objects/beholder_rings.lua",
	} do
		table.insert(code, engine.code(path))
	end
	for path in code[5]:gmatch('load%("/data%-wkbeholder/([^"]+)"%)') do table.insert(code, engine.code("data/"..path)) end
	return table.concat(code, "\n")
end

function tests.test_the_functions_the_addon_wraps_take_the_same_arguments()
	gamecode.need()
	for _, case in ipairs{
		{"tome", "mod/class/Actor.lua", "init", "t, no_default"},
		{"tome", "mod/class/Actor.lua", "useEnergy", "val"},
		{"tome", "mod/class/Actor.lua", "act", ""},
		{"tome", "mod/class/Actor.lua", "getTalentCooldown", "t, base"},
		{"tome", "mod/class/Game.lua", "changeLevelReal", "lev, zone, params"},
		{"tome", "mod/class/Grid.lua", "block_move", "x, y, e, act, couldpass"},
		{"tome", "mod/class/interface/Combat.lua", "bumpInto", "target, x, y"},
		{"tome", "mod/dialogs/LevelupDialog.lua", "learnType", "tt, v"},
		{"engine", "engine/Target.lua", "getType", "t"},
		{"engine", "engine/interface/ActorProject.lua", "project", "t, x, y, damtype, dam, particles"},
	} do
		local archive, path, name, expected = unpack(case)
		local _, params = gamecode.source(gamecode[archive](path), name)
		lu.assertEquals(params, expected, name)
	end
	-- ToME also passes itself a third argument, which the addon drops: it only makes overlapping areas brighter.
	local _, params = gamecode.source(gamecode.engine("engine/Target.lua"), "realDisplay")
	lu.assertStrContains(params, "dispx, dispy")
end

function tests.test_tome_still_triggers_the_hooks()
	gamecode.need()
	local code = {}
	for _, files in ipairs{gamecode.files("tome", "mod/*", "data/*.lua"), gamecode.files("engine", "engine/*")} do
		for _, text in pairs(files) do table.insert(code, text) end
	end
	code = table.concat(code, "\n")
	local count = 0
	for hook in engine.code("hooks/load.lua"):gmatch('bindHook%("([^"]+)"') do
		lu.assertTrue(code:find('"'..hook..'"', 1, true) ~= nil, hook)
		count = count + 1
	end
	lu.assertTrue(count > 5)
end

function tests.test_the_talents_effects_and_trees_the_addon_names_exist()
	local w, code = real_world.new(gamecode), addonCode()
	-- The addon still asks for these, which it or ToME removed. That causes no errors.
	local removed = {
		T_PARALYZING_GAZE = true, EFF_MASTERED_THE_GAZE = true, T_GREATER_TELEKINETIC_GRASP = true, T_FRENZIED_PSIFIGHTING = true,
	}
	for prefix, list in pairs{["T_"] = w.talents, ["EFF_"] = w.effects} do
		for name in code:gmatch("%f[%w_]"..prefix.."[A-Z_]+") do
			lu.assertTrue(removed[name] or list[name] ~= nil, name)
		end
	end
	for rune in code:gmatch('resolvers%.inscription%("([^"]+)"') do lu.assertNotNil(w.talents["T_"..rune.."_1"], rune) end
	for _, id in ipairs(w.own_talents) do
		local t = w.talents[id]
		lu.assertTrue(t.require ~= nil or t.type[1] == "race/beholder-other", id) -- nil if ToME renames its lists
	end
	local trees = w.globals.engine.interface.ActorTalents.talents_types_def
	for _, birth in ipairs{w.births.subrace.Beholder, w.births.subclass["Mage Eye"]} do
		for tree in pairs(birth.talents_types) do lu.assertNotNil(trees[tree], tree) end
	end
end

function tests.test_the_images_and_particles_the_addon_names_exist()
	gamecode.need()
	local code, found = addonCode(), {}
	for path in gamecode.list("gfx"):gmatch("[^\n]+") do found[path] = true end
	for name in code:gmatch('particleEmitter%([^\n"]-"([^"]+)"') do found[#found+1] = "data/gfx/particles/"..name..".lua" end
	for name in code:gmatch('Particles%.new%("([^"]+)"') do found[#found+1] = "data/gfx/particles/"..name..".lua" end
	for image in code:gmatch('"([%w_/]+%.png)"') do
		if image:match("^object/") or image:match("^npc/") then found[#found+1] = "data/gfx/shockbolt/"..image end
		if image:match("^beholder_phase") then found[#found+1] = "data/gfx/shockbolt/player/runic_golem/"..image end
	end
	lu.assertTrue(#found > 30)
	for _, path in ipairs(found) do lu.assertTrue(found[path] or engine.addonPath("/"..path) ~= nil, path) end
end

function tests.test_the_places_and_things_a_beholder_starts_with_exist()
	gamecode.need("ashes", "cults", "orcs")
	gamecode.tome("data/zones/scintillating-caves/zone.lua")
	gamecode.tome("data/quests/starter-zones.lua")
	local artifacts = gamecode.files("tome", "data/general/objects/*")
	local objects = {engine.code("data/general/objects/beholder_rings.lua")}
	for _, text in pairs(artifacts) do table.insert(objects, text) end
	objects = table.concat(objects, "\n")
	for name in engine.code("data/birth/races/beholder.lua"):gmatch('defined="([^"]+)"') do
		lu.assertTrue(objects:find('define_as = "'..name..'"', 1, true) ~= nil, name)
	end
	gamecode.dlc("orcs", "tome-orcs/data/zones/town-kruk/zone.lua")
	gamecode.dlc("orcs", "tome-orcs/data/quests/kruk-invasion.lua")
	lu.assertStrContains(gamecode.dlc("orcs", "tome-orcs/data/birth/races/orc.lua"), '"playerpop", "orc"')
end

function tests.test_the_dlc_classes_still_choose_their_start_by_race()
	for dlc, path in pairs{ashes = "tome-ashes-urhrok/data/birth/corrupted.lua", cults = "tome-cults/data/birth/demented.lua"} do
		gamecode.need(dlc)
		local code = gamecode.dlc(dlc, path)
		lu.assertStrContains(code, 'self.descriptor.race == "Human"')
		local _, count = code:gsub("class_start_check = start_zone", "") -- the same one for both classes
		lu.assertEquals(count, 2, dlc)
	end
end

return tests
