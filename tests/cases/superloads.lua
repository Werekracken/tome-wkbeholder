-- The functions of ToME that the addon wraps, which run for every character and creature in the game.
-- Runs in the unit suite only. game_assumptions.lua checks that ToME still has these functions.

local lu = require "vendor.luaunit"
local simple_world = require "support.simple_world"

local tests = {}

-- Superload path over a class with only one method, and call that. Returns what the addon's version returned
-- and the calls that reached the original, whose result is "ToME's".
local function call(w, path, method, ...)
	local calls = {}
	local class = w.superload(path, {[method] = function(...)
		table.insert(calls, {...})
		return "ToME's"
	end})
	return class[method](...), calls, class
end

function tests.test_other_characters_get_tomes_own_functions_with_nothing_changed()
	local w = simple_world.new()
	local human, enemy = w.caster(5, 5, "allied-kingdoms"), w.caster(6, 5, "enemies")
	human.descriptor = {race = "Human"}
	local target, bolt = {target_type = {type = "bolt"}, source_actor = human}, {type = "bolt"}
	for method, case in pairs{
		getTalentCooldown = {"mod/class/Actor", human, w.talents.T_FLAME_LASER, false},
		act = {"mod/class/Actor", human},
		project = {"engine/interface/ActorProject", human, bolt, 6, 5, "FIRE", 10, {}},
		block_move = {"mod/class/Grid", {door_opened = "FLOOR"}, 6, 5, human, true, true},
		learnType = {"mod/dialogs/LevelupDialog", {actor = setmetatable({talents_types_def = w.trees}, {__index = human})}, "spell/death-eye", true},
		-- The addon drops what these return.
		useEnergy = {"mod/class/Actor", human, 500, no_result = true},
		init = {"mod/class/Actor", human, {}, true, no_result = true},
		bumpInto = {"mod/class/interface/Combat", human, enemy, 6, 5, no_result = true},
		changeLevelReal = {"mod/class/Game", {player = human}, 2, "trollmire", {}, no_result = true},
		realDisplay = {"engine/Target", target, 0, 0, no_result = true},
	} do
		local result, calls = call(w, unpack(case, 1, 1), method, unpack(case, 2))
		lu.assertEquals(#calls, 1, method)
		for i = 2, #case do lu.assertIs(calls[1][i - 1], case[i], method) end
		if not case.no_result then lu.assertEquals(result, "ToME's", method) end
	end
	lu.assertEquals(bolt, {type = "bolt"})
	lu.assertEquals(#w.map.effects, 0)
end

function tests.test_a_beholder_must_grow_before_unlocking_the_last_trees()
	local w = simple_world.new()
	local beholder = w.beholder("Maj'Eyal", "Eyes", "Mage Eye")
	beholder.talents_types_def = w.trees
	for tree, stage in pairs{["spell/death-eye"] = 5, ["spell/tri-beam"] = 3} do
		for growth = 1, 5 do
			beholder.growth_stage = growth
			local told
			local dialog = {actor = beholder, simpleLongPopup = function() told = true end}
			local _, calls = call(w, "mod/dialogs/LevelupDialog", "learnType", dialog, tree, true)
			lu.assertEquals(#calls, growth >= stage and 1 or 0, tree)
			lu.assertEquals(told, growth < stage or nil, tree)
		end
	end
end

function tests.test_the_gaze_follows_to_new_levels_and_through_doors()
	local w = simple_world.new()
	local beholder = w.beholder("Maj'Eyal", "Eyes", "Mage Eye")
	w.place(beholder, 10, 10)
	beholder:learnTalent("T_DRAINING_GAZE")
	w.use(beholder, "T_DRAINING_GAZE", {x = 12, y = 10})
	w.map.effects = {} -- a new level has none
	call(w, "mod/class/Game", "changeLevelReal", {player = beholder}, 2, "trollmire", {})
	lu.assertEquals(#w.map.effects, 1)
	lu.assertTrue(w.map.effects[1].grids[12][10])

	call(w, "mod/class/Grid", "block_move", {door_opened = "FLOOR"}, 9, 10, beholder, true)
	lu.assertEquals(#w.map.effects, 1)
	lu.assertTrue(w.map.effects[1].grids[8][10])
end

function tests.test_aiming_the_gaze_shows_its_area()
	local w = simple_world.new()
	local beholder = w.beholder("Maj'Eyal", "Eyes", "Mage Eye")
	w.place(beholder, 10, 10)
	local shown = 0
	local function known() return true end
	w.map.seens, w.map.remembers, w.map.mx, w.map.my, w.map.display_x, w.map.display_y = known, known, 0, 0, 0, 0
	w.map._map = {getScroll = function() return 0, 0 end}
	w.env.Map.zoom = 1
	local target = {
		source_actor = beholder, target = {x = 12, y = 10}, tile_w = 64, tile_h = 64,
		target_type = {eye = 5, eye_angle = 55, start_x = 10, start_y = 10},
		sg = {toScreen = function() shown = shown + 1 end},
	}
	call(w, "engine/Target", "realDisplay", target, 0, 0)
	lu.assertTrue(shown > 5)
	lu.assertTrue(shown < 40) -- a cone, not a circle
end

return tests
