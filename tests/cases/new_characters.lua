-- What the addon adds when the game starts: the race and class in each campaign, with or without the DLCs, and
-- the start of a new character. Runs in the unit suite only. game_assumptions.lua checks what ToME and its
-- DLCs must have for this.

local lu = require "vendor.luaunit"
local engine = require "support.engine"
local simple_world = require "support.simple_world"

local tests = {}

local DLC_CLASSES = {"Demonologist", "Doombringer", "Writhing One", "Cultist of Entropy"}

-- A world with the births of ToME's DLCs. seen collects what each start check was told.
local function newWorldWithDLCs(seen)
	local births = {
		{type = "world", name = "Orcs", copy = {}, descriptor_choices = {race = {}}},
	}
	for _, name in ipairs(DLC_CLASSES) do
		table.insert(births, {type = "subclass", name = name, copy = {
			class_start_check = function(self) seen[self.descriptor.subclass] = self.descriptor.race end,
		}})
	end
	return simple_world.new{births = births}
end

function tests.test_the_addon_switches_on_all_its_parts()
	local init = engine.init()
	for _, part in ipairs{"data", "hooks", "overload", "superload"} do lu.assertTrue(init[part], part) end
	lu.assertEquals(init.short_name, "wkbeholder") -- the paths that the addon loads its files from
end

function tests.test_every_campaign_allows_beholders()
	local w = newWorldWithDLCs{}
	for _, campaign in ipairs(w.births.world) do
		lu.assertEquals(campaign.descriptor_choices.race.Beholder, "allow", campaign.name)
	end
	lu.assertEquals(w.births.race.Beholder.descriptor_choices.class.Eyes, "allow")
end

function tests.test_dlc_classes_start_beholders_as_humans()
	local seen = {}
	local w = newWorldWithDLCs(seen)
	for _, name in ipairs(DLC_CLASSES) do
		for race, told in pairs{Beholder = "Human", Dwarf = "Dwarf"} do
			local actor = {descriptor = {race = race, subclass = name}, talents_types = {["technique/tentacle-combat"] = true}}
			w.births.subclass[name].copy.class_start_check(actor)
			lu.assertEquals(seen[name], told, name)
			lu.assertEquals(actor.descriptor.race, race, name)
			-- Writhing Ones have tentacles of their own. A locked tree would still be listed.
			local tentacles = not (name == "Writhing One" and race == "Beholder") or nil
			lu.assertEquals(actor.talents_types["technique/tentacle-combat"], tentacles, name)
		end
	end
end

function tests.test_beholders_join_the_orcs_in_their_campaign()
	local start = newWorldWithDLCs{}.births.world.Orcs.copy.before_starting_zone
	local beholder = {descriptor = {race = "Beholder"}}
	start(beholder)
	lu.assertEquals({beholder.faction, beholder.starting_zone, beholder.starting_quest},
		{"kruk-pride", "orcs+town-kruk", "orcs+kruk-invasion"})
	local orc = {descriptor = {race = "Orc"}}
	start(orc)
	lu.assertEquals(orc, {descriptor = {race = "Orc"}})
end

function tests.test_a_new_beholder_has_only_slots_that_the_equipment_screen_shows()
	local w = simple_world.new()
	local race = w.births.subrace.Beholder
	local doll = w.env.require("engine.interface.ActorInventory").equipdolls[race.copy.equipdoll].list
	local beholder = w.beholder("Maj'Eyal", "Eyes", "Mage Eye")
	beholder.inven = {}
	for slot in pairs(race.body) do
		beholder["INVEN_"..slot] = slot
		beholder.inven[slot] = {}
	end
	beholder:grantQuest("mage-eye-beholder-start")
	for slot in pairs(beholder.inven) do lu.assertEquals(#(doll[slot] or {}), race.body[slot], slot) end
	lu.assertNotNil(beholder.inven.FINGER)
	lu.assertEquals(beholder.moddable_tile, "runic_golem") -- the one with images
end

function tests.test_a_new_beholder_can_read_the_intro_and_its_quest()
	local w = simple_world.new()
	local copy = w.births.subrace.Beholder.copy
	lu.assertStrContains(engine.load("overload/data/texts/intro-"..copy.starting_intro..".lua", w.env), "@name@")
	local beholder = w.beholder("Maj'Eyal", "Eyes", "Mage Eye")
	beholder:grantQuest("mage-eye-beholder-start")
	for stage = 1, 5 do
		beholder.growth_stage = stage
		lu.assertStrContains(beholder.quests["mage-eye-beholder-start"]:desc(beholder), "growth stage: #LIGHT_GREEN#"..stage)
	end
end

function tests.test_the_starting_ring_is_only_added_to_tomes_main_object_list()
	local w = simple_world.new()
	for file, expected in pairs{["/data/general/objects/objects.lua"] = 1, ["/data/general/objects/gem.lua"] = 0} do
		local loaded = {}
		w.fire("Entity:loadList", {loadList = function(_, path) table.insert(loaded, engine.addonPath(path)) end}, {file = file})
		lu.assertEquals(#loaded, expected, file)
	end
end

function tests.test_growing_and_disguise_stay_when_talents_are_unlearned()
	local w = simple_world.new()
	local beholder = w.beholder("Maj'Eyal", "Mage", "Archmage")
	for _, id in ipairs{"T_MAGEEYE_DEVOUR", "T_BEHOLDER_CLOAKING"} do
		lu.assertTrue(beholder:knowTalent(id), id)
		lu.assertTrue(w.talents[id].no_unlearn_last, id)
	end
end

return tests
