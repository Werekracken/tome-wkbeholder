-- What a beholder can do: its talents, gaze, disguise, growth and ring. Runs in both suites, on the worlds in
-- support/simple_world.lua (unit) and support/real_world.lua (integration).

local lu = require "vendor.luaunit"
local engine = require "support.engine"

return function(newWorld)
	local tests = {}

	-- A Mage Eye facing an enemy caster two tiles away, with a friend next to that enemy.
	local function newFight(campaign, subclass)
		local w = newWorld()
		local mage_eye = subclass == nil
		local beholder = w.beholder(campaign or "Maj'Eyal", mage_eye and "Eyes" or "Mage", subclass or "Mage Eye")
		beholder.faction = "undead"
		beholder.max_mana, beholder.mana = 10000, 10000
		beholder.max_life, beholder.life = 1000, 1000
		w.place(beholder, 10, 10)
		w.game.player = beholder
		w.game.party:addMember(beholder, {})
		-- In place of the list of items to choose from. Returns whether item could be chosen, or any if it is nil.
		function beholder:showInventory(_, inven, filter, action)
			function w.choose(item)
				for i, o in ipairs(inven) do
					if filter(o) and (item or o) == o then return true, action(o, i) end
				end
				return false
			end
			return {}
		end
		return w, beholder, w.caster(12, 10, "enemies"), w.caster(12, 11, "undead")
	end

	local function learn(beholder, id, level)
		while beholder:getTalentLevelRaw(id) < level do beholder:learnTalent(id, true) end
	end

	local function learnAll(w, beholder)
		for _, id in ipairs(w.own_talents) do learn(beholder, id, w.talents[id].points) end
	end

	-- Every number that an actor has, with those of its tables except ToME's own records of what it changed.
	-- An absent one counts as 0.
	local function numbers(actor)
		local found = {}
		for k, v in pairs(actor) do
			if type(v) == "number" then found[k] = v end
			if type(v) == "table" and k ~= "talents_learn_vals" and k ~= "compute_vals" then
				for k2, v2 in pairs(v) do
					if type(v2) == "number" then found[k.."."..tostring(k2)] = v2 end
				end
			end
		end
		return setmetatable(found, {__index = function() return 0 end})
	end

	local function assertSameNumbers(actual, expected, message)
		for _, side in ipairs{actual, expected} do
			for k in pairs(side) do lu.assertAlmostEquals(actual[k], expected[k], 1e-6, message..": "..k) end
		end
	end

	function tests.test_every_talent_can_be_learned_used_and_unlearned()
		local ids = newWorld().own_talents
		lu.assertTrue(#ids > 30)
		-- With the other talents known too, since many talents change each other.
		for _, with_all in ipairs{false, true} do
			for _, id in ipairs(ids) do
				local w, beholder, enemy = newFight()
				local t, message = w.talents[id], id..(with_all and " with all others" or "")
				if with_all then learnAll(w, beholder) end
				while beholder:knowTalent(id) do beholder:unlearnTalent(id) end

				local before = numbers(beholder)
				learn(beholder, id, t.points)
				for _ = 1, t.points do beholder:unlearnTalent(id) end
				assertSameNumbers(numbers(beholder), before, message)

				learn(beholder, id, t.points)
				lu.assertIsString(t.info(beholder, t), message) -- fails if its text and values don't match up
				beholder.max_stamina, beholder.stamina = 100, 100
				if id == "T_BEHOLDER_INVIGORATE" then beholder.talents_cd.T_FLAME_LASER = 3 end
				if t.on_pre_use and not t.on_pre_use(beholder, t, true) then -- for talents that improve a gaze
					learn(beholder, "T_DRAINING_GAZE", 1)
					lu.assertTrue(w.use(beholder, "T_DRAINING_GAZE", enemy), message)
				end
				local accuracy, crit = beholder.combat_atk or 0, beholder.combat_spellcrit
				if t.mode ~= "passive" then lu.assertTrue(w.use(beholder, id, enemy), message) end
				lu.assertEquals({beholder.combat_atk or 0, beholder.combat_spellcrit}, {accuracy, crit}, message) -- some raise them for one attack
				for _ = 1, 3 do w.turn(beholder, enemy) end
				if beholder:isTalentActive(id) then
					lu.assertTrue(w.use(beholder, id, enemy), message.." turned off")
					-- On and off again without a turn in between leaves nothing behind either.
					beholder.talents_cd, beholder.turn_procs = {}, {}
					before = numbers(beholder)
					if not t.on_pre_use or t.on_pre_use(beholder, t, true) then
						for _ = 1, 2 do lu.assertTrue(w.use(beholder, id, enemy), message) end
					end
					beholder.turn_procs = {}
					local after = numbers(beholder)
					for _, spent in ipairs{"mana", "energy.value", "talents_cd."..id} do before[spent], after[spent] = nil, nil end
					assertSameNumbers(after, before, message.." turned off")
				end
				w.turn(beholder, enemy)
			end
		end
	end

	function tests.test_every_effect_wears_off_completely()
		local w, beholder, enemy = newFight()
		learnAll(w, beholder)
		local count = 0
		for name in engine.code("data/timed_effects.lua"):gmatch('name = "([A-Z_]+)"') do
			local id = "EFF_"..name
			-- Nothing gives the effects of the removed Paralyzing Gaze any more.
			if w.effects[id].gaze ~= "Paralyzing Gaze" and name ~= "IMMUNE_PARALYZING_GAZE" then
				for _, target in ipairs{beholder, enemy} do
					local before, faction, tile = numbers(target), target.faction, target.moddable_tile_base
					target:setEffect(id, 3, {src = beholder, power = 20})
					lu.assertIsString(w.effects[id].long_desc(target, target:hasEffect(id)), id)
					target:removeEffect(id)
					assertSameNumbers(numbers(target), before, id)
					lu.assertEquals({target.faction, target.moddable_tile_base}, {faction, target == beholder and tile or nil}, id)
					count = count + 1
				end
			end
		end
		lu.assertTrue(count > 10)
	end

	function tests.test_every_laser_hurts_enemies_and_does_nothing_if_aiming_is_cancelled()
		for _, id in ipairs{"T_FLAME_LASER", "T_FROST_LASER", "T_LIGHTNING_LASER", "T_DEATH_RAY", "T_TRI_LASER"} do
			for _, with_all in ipairs{false, true} do
				local w, beholder, enemy = newFight()
				local behind = w.caster(13, 10, "enemies")
				if with_all then learnAll(w, beholder) end
				learn(beholder, id, 1)
				enemy.rank, behind.rank = 4, 4 -- Death Ray can't kill these outright

				local before = numbers(beholder)
				lu.assertFalse(w.use(beholder, id), id)
				lu.assertEquals(enemy.life, 1000, id)
				lu.assertEquals(beholder.combat_spellcrit, before.combat_spellcrit, id) -- raised while it fires

				lu.assertTrue(w.use(beholder, id, behind), id)
				lu.assertTrue(enemy.life < 1000, id)
				lu.assertEquals(beholder.combat_spellcrit, before.combat_spellcrit, id)
				if with_all then lu.assertTrue(behind.life < 1000, id) end
			end
		end
	end

	function tests.test_death_ray_kills_outright_only_weak_enemies()
		local w, beholder, weak, friend = newFight()
		learnAll(w, beholder)
		local boss, dying_boss = w.caster(13, 10, "enemies"), w.caster(14, 10, "enemies")
		boss.rank, dying_boss.rank, dying_boss.life = 4, 4, 190
		friend:move(15, 10, true)
		for _, actor in ipairs{weak, boss, dying_boss, friend} do actor.resists = {all = 90} end -- only disintegrating is deadly

		w.use(beholder, "T_DEATH_RAY", friend)
		lu.assertTrue(weak.dead)
		lu.assertTrue(dying_boss.dead)
		lu.assertFalse(boss.dead or false)
		lu.assertFalse(friend.dead or false)
	end

	function tests.test_draining_gaze_follows_the_beholder_and_hits_only_enemies_once_a_turn()
		local w, beholder, enemy, friend = newFight()
		learnAll(w, beholder)
		local gazed_at = enemy.EFF_DRAINED_BY_THE_GAZE
		lu.assertFalse(w.use(beholder, "T_DRAINING_GAZE")) -- aiming cancelled
		w.use(beholder, "T_DRAINING_GAZE", enemy)
		w.turn(beholder, enemy, friend)

		local mana = enemy.mana
		w.turn(beholder, enemy, friend)
		local drained = mana - enemy.mana
		lu.assertTrue(drained > 0)
		lu.assertTrue(enemy:hasEffect(gazed_at) and true)
		lu.assertNil(friend:hasEffect(gazed_at) or nil)
		lu.assertEquals(friend.mana, friend.max_mana)

		-- Old areas used to stay behind and hit again, more with every turn.
		for _ = 1, 3 do
			beholder:move(beholder.x, beholder.y == 10 and 9 or 10)
			beholder.facing_direction = 6
			w.turn(beholder, enemy, friend)
		end
		lu.assertEquals(#w.map.effects, 1)
		mana = enemy.mana
		w.turn(beholder, enemy, friend)
		lu.assertAlmostEquals(mana - enemy.mana, drained, drained / 2)

		-- It turns with the beholder, and lets go of the enemy.
		beholder:move(beholder.x - 1, beholder.y)
		lu.assertEquals(beholder.facing_direction, 4)
		lu.assertNil(enemy:hasEffect(gazed_at) or nil)

		w.use(beholder, "T_DRAINING_GAZE")
		lu.assertEquals(#w.map.effects, 0)
		lu.assertNil(beholder:getGaze())
	end

	function tests.test_direct_gaze_follows_its_target_until_it_dies()
		local w, beholder, enemy = newFight()
		learn(beholder, "T_DRAINING_GAZE", 1)
		w.use(beholder, "T_DRAINING_GAZE", enemy)
		lu.assertTrue(beholder:knowTalent("T_DIRECT_GAZE")) -- comes with Draining Gaze
		lu.assertTrue(w.use(beholder, "T_DIRECT_GAZE", enemy))
		enemy:move(10, 12, true)
		w.turn(beholder)
		lu.assertEquals(beholder.facing_direction, 2)
		lu.assertTrue(enemy:hasEffect(enemy.EFF_DRAINED_BY_THE_GAZE) and true)
		enemy:die(beholder)
		w.turn(beholder)
		lu.assertFalse(beholder:isTalentActive("T_DIRECT_GAZE") and true or false)
	end

	function tests.test_casting_in_a_draining_gaze_costs_the_enemy()
		local w, beholder, enemy, friend = newFight()
		learn(beholder, "T_DRAINING_GAZE", 5)
		local spell = w.talents.T_FLAME_LASER
		local cooldown = friend:getTalentCooldown(spell)
		for _, actor in ipairs{enemy, friend} do learn(actor, "T_FLAME_LASER", 1) end
		w.use(beholder, "T_DRAINING_GAZE", enemy)
		w.turn(beholder)
		function w.rng.percent(chance) return chance >= 100 end -- the gaze can also make spells fail

		local life = enemy.life
		lu.assertTrue(w.use(enemy, "T_FLAME_LASER", beholder))
		lu.assertTrue(enemy.life < life)
		lu.assertTrue(enemy:getTalentCooldown(spell) > cooldown)
		lu.assertTrue(w.use(friend, "T_FLAME_LASER", enemy))
		lu.assertEquals(friend.life, 1000)
		lu.assertEquals(friend:getTalentCooldown(spell), cooldown)
	end

	function tests.test_intensify_gaze_ends_by_itself_and_closes_the_eye()
		local w, beholder, enemy = newFight()
		learnAll(w, beholder)
		w.use(beholder, "T_DRAINING_GAZE", enemy)
		w.use(beholder, "T_INTENSIFY_GAZE")
		w.turn(beholder)
		w.turn(beholder)
		lu.assertTrue(enemy:hasEffect(enemy.EFF_SILENCED) and true)
		for _ = 1, w.talents.T_INTENSIFY_GAZE.getDuration(beholder, w.talents.T_INTENSIFY_GAZE) + 1 do w.turn(beholder) end
		lu.assertFalse(beholder:isTalentActive("T_INTENSIFY_GAZE") and true or false)
		lu.assertEquals(#w.map.effects, 0)
		beholder.talents_cd = {}
		lu.assertFalse(w.use(beholder, "T_TRI_LASER", enemy))
		for _ = 1, 10 do w.turn(beholder) end
		lu.assertTrue(#w.map.effects > 0) -- open again
	end

	function tests.test_invigorate_makes_every_laser_ready()
		local w, beholder, enemy = newFight()
		learnAll(w, beholder)
		local lasers = {"T_FLAME_LASER", "T_FROST_LASER", "T_LIGHTNING_LASER", "T_DEATH_RAY"}
		for _, id in ipairs(lasers) do
			w.use(beholder, id, enemy)
			lu.assertNotNil(beholder.talents_cd[id], id)
		end
		w.use(beholder, "T_BEHOLDER_INVIGORATE")
		for _, id in ipairs(lasers) do lu.assertNil(beholder.talents_cd[id], id) end
	end

	function tests.test_central_eye_talents_protect_from_manaburn()
		local w, beholder, enemy = newFight()
		local function burn()
			beholder.life = 1000
			w.DamageType:get("MANABURN").projector(enemy, beholder.x, beholder.y, "MANABURN", 100)
			return 1000 - beholder.life
		end
		local unprotected = burn()
		lu.assertTrue(unprotected > 0)
		for _, id in ipairs{"T_DRAINING_GAZE", "T_TEMPORAL_GAZE", "T_BEHOLDER_FOCUS"} do learn(beholder, id, 5) end
		lu.assertAlmostEquals(burn(), 0.7 * unprotected, 1) -- 2% for each point
	end

	function tests.test_extraplanar_origin_halves_only_its_owners_damage()
		local w, beholder, enemy = newFight()
		learn(beholder, "T_E_ORIGIN", 1)
		local function burn(target)
			local life = target.life
			w.DamageType:get("FIRE").projector(target, target.x, target.y, "FIRE", 100)
			return life - target.life
		end
		local before = {burn(beholder), burn(enemy)}
		w.use(beholder, "T_E_ORIGIN")
		lu.assertAlmostEquals(burn(beholder), before[1] / 2, 1)
		lu.assertAlmostEquals(burn(enemy), before[2], 1)
	end

	function tests.test_temporal_gaze_borrows_an_enemy_and_gives_it_back()
		local w, beholder, enemy = newFight()
		learn(beholder, "T_TEMPORAL_GAZE", 1)
		local boss, summon = w.caster(10, 12, "enemies"), w.caster(8, 10, "enemies")
		boss.rank, boss.life, summon.summoner = 4, 500, enemy
		for _, immune in ipairs{boss, summon} do
			w.use(beholder, "T_TEMPORAL_GAZE", immune)
			lu.assertEquals(immune.faction, "enemies")
		end

		lu.assertTrue(w.use(beholder, "T_TEMPORAL_GAZE", enemy))
		lu.assertEquals(enemy.faction, "undead")
		enemy:removeEffect(enemy.EFF_TEMPORAL_SWAP)
		lu.assertEquals(enemy.faction, "enemies")
	end

	function tests.test_invoke_fear_and_beholderkin_are_on_your_side()
		local w, beholder, enemy, friend = newFight()
		learnAll(w, beholder)
		w.use(beholder, "T_INVOKE_FEAR")
		lu.assertTrue(enemy:hasEffect(enemy.EFF_PANICKED) and true)
		lu.assertNil(friend:hasEffect(friend.EFF_PANICKED) or nil)

		w.use(beholder, "T_SPAWN_BEHOLDERKIN")
		local summons = {}
		for actor in pairs(w.game.level.entities) do
			if actor.summoner == beholder then table.insert(summons, actor) end
		end
		lu.assertEquals(#summons, w.talents.T_SPAWN_BEHOLDERKIN.getSummonCount(beholder, w.talents.T_SPAWN_BEHOLDERKIN))
		for _, summon in ipairs(summons) do
			lu.assertEquals(summon.faction, beholder.faction)
			lu.assertTrue(summon.summon_time > 0)
			lu.assertTrue(math.abs(summon.x - beholder.x) <= 2 and math.abs(summon.y - beholder.y) <= 2)
		end

		-- They change sides with the beholder.
		w.use(beholder, "T_BEHOLDER_CLOAKING")
		lu.assertEquals(summons[1].faction, "allied-kingdoms")
	end

	function tests.test_the_disguise_fits_the_campaign_and_comes_off()
		for campaign, faction in pairs{["Maj'Eyal"] = "allied-kingdoms", Orcs = "kruk-pride", Demons = "fearscape"} do
			local w, beholder = newFight()
			beholder.descriptor.world = campaign -- the last two campaigns come with a DLC and an addon
			local before = {}
			for _, field in ipairs{"faction", "moddable_tile_base", "moddable_attachement_spots", "moddable_tile_nude"} do
				before[field] = beholder[field]
			end
			lu.assertTrue(w.use(beholder, "T_BEHOLDER_CLOAKING"))
			lu.assertEquals(beholder.faction, faction)
			lu.assertEquals(beholder.moddable_tile, "human_male")
			local disguise = beholder.moddable_tile_base
			beholder:setEffect(beholder.EFF_DRAINED_CENTRAL_EYE, 3, {})
			lu.assertEquals(beholder.moddable_tile_base, disguise)
			beholder:removeEffect(beholder.EFF_DRAINED_CENTRAL_EYE)
			lu.assertEquals(beholder.moddable_tile_base, disguise)
			lu.assertTrue(w.use(beholder, "T_BEHOLDER_CLOAKING"))
			for field, value in pairs(before) do lu.assertEquals(beholder[field], value, campaign..": "..field) end
			lu.assertEquals(beholder.moddable_tile, "runic_golem")
		end
	end

	function tests.test_tentacles_strike_an_adjacent_enemy_each_turn_and_nobody_else()
		local w, beholder, enemy, friend = newFight()
		w.use(beholder, "T_USE_TENTACLES")
		friend:move(10, 11, true)
		beholder:useEnergy(1000)
		lu.assertEquals(enemy.life, 1000) -- too far away
		enemy:move(11, 10, true)
		enemy:setEffect(enemy.EFF_DAZED, 3, {})
		beholder:useEnergy(1000)
		lu.assertEquals(enemy.life, 1000) -- would wake it
		enemy:removeEffect(enemy.EFF_DAZED)
		beholder:useEnergy(1000)
		lu.assertTrue(enemy.life < 1000)
		lu.assertEquals(friend.life, 1000)

		-- As many as ToME's own weapon strikes in the same frenzy.
		local second = w.caster(9, 10, "enemies")
		enemy.life = 1000
		beholder:setEffect(beholder.EFF_PSIFRENZY, 3, {power = 2, damage = 0})
		beholder:useEnergy(1000)
		lu.assertTrue(enemy.life < 1000)
		lu.assertTrue(second.life < 1000)
		lu.assertEquals(friend.life, 1000)
	end

	local function absorb(w, beholder)
		w.use(beholder, "T_MAGEEYE_DEVOUR")
		return w.choose()
	end

	function tests.test_absorbing_magic_eats_one_item_at_a_time_and_grows_the_beholder()
		local w, beholder = newFight()
		local pack = beholder:getInven("INVEN")
		local function add(props)
			props.name, props.type, props.power_source = props.name or "wand", "test", props.power_source or {arcane = true}
			beholder:addObject(pack, w.object(props))
		end
		local start = numbers(beholder)

		add{material_level = 5, power_source = {nature = true}}
		add{material_level = 1, name = "tinker", is_tinker = true}
		lu.assertFalse(absorb(w, beholder)) -- neither of these can be absorbed
		for i = 1, 14 do add{material_level = 5, unique = i > 1 and "U"..i or nil, rare = i == 1 or nil} end

		w.use(beholder, "T_BEHOLDER_CLOAKING")
		local disguise = beholder.moddable_tile_base
		for expected = 15, 3, -1 do
			lu.assertTrue(absorb(w, beholder))
			lu.assertEquals(#pack, expected)
		end
		lu.assertEquals(beholder.growth_stage, 5)
		lu.assertEquals(beholder.moddable_tile_base, disguise) -- there is no image of a human beholder
		w.use(beholder, "T_BEHOLDER_CLOAKING")
		lu.assertEquals(beholder.moddable_tile_base, "beholder_phase_5.png")
		add{material_level = 4}
		while #pack > 3 do lu.assertTrue(absorb(w, beholder)) end
		lu.assertFalse(absorb(w, beholder)) -- items below its growth stage no longer help
		lu.assertEquals(beholder.unused_talents - start.unused_talents, 2)
		lu.assertEquals(beholder.life_rating - start.life_rating, 4)
		lu.assertEquals(beholder.max_life - start.max_life, 4 * beholder.level)
		lu.assertEquals(beholder.size_category - start.size_category, 3)
	end

	function tests.test_the_ring_of_command_swaps_gems_without_losing_any()
		local w, beholder = newFight()
		local ring = w.object(w.ring())
		beholder:addObject(beholder:getInven("FINGER"), ring)
		local pack, quests = beholder:getInven("INVEN"), beholder.quests or {}
		lu.assertNotNil(quests["mage-eye-beholder-start"]) -- putting it on starts the addon's quest
		local before = beholder:getMag()

		local gems = {}
		for i, color in ipairs{"red", "blue"} do
			gems[i] = w.object{
				name = color.." gem", type = "gem", subtype = color, material_level = 2 * i, stacking = true, identified = true,
				imbue_powers = {inc_stats = {[beholder.STAT_CUN] = 5 * i}},
			}
			beholder:addObject(pack, gems[i])
		end
		beholder.hotkey = {{"inventory", ring.name}}
		local function socket(gem)
			ring.use_power.use(ring, beholder)
			lu.assertTrue(w.choose(gem))
			lu.assertEquals(beholder.hotkey[1][2], ring.name)
		end

		local cunning = beholder:getCun()
		socket(gems[1])
		lu.assertEquals({#pack, pack[1]}, {1, gems[2]})
		lu.assertEquals(beholder:getCun(), cunning + 5)
		socket(gems[2])
		lu.assertEquals({#pack, pack[1]}, {1, gems[1]})
		lu.assertEquals(beholder:getCun(), cunning + 10)
		lu.assertEquals(beholder:getMag(), before + 2) -- only the new gem's bonuses are left

		-- A gem from a stack leaves the rest of the stack in the pack, where it can go back to.
		lu.assertTrue(gems[1]:stack(w.object{
			name = gems[1].name, type = "gem", subtype = "red", material_level = 2, stacking = true, identified = true,
			imbue_powers = gems[1].imbue_powers,
		}))
		local function owned() return ring.Gem:getNumber() + pack[1]:getNumber() + (pack[2] and pack[2]:getNumber() or 0) end
		lu.assertEquals(owned(), 3)
		for _, gem in ipairs{gems[1], gems[2], gems[1]} do
			socket(gem)
			beholder:sortInven(pack)
			lu.assertEquals({owned(), ring.Gem:getNumber()}, {3, 1})
		end

		beholder:removeObject(beholder:getInven("FINGER"), 1)
		lu.assertEquals(beholder:getCun(), cunning)
	end

	return tests
end
