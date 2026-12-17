--Control growth!

local _M = loadPrevious(...)

--local Faction = require "engine.Faction"

-- local base_levelup = _M.levelup


-- function _M:levelup()

	-- base_levelup(self)
	-- if self:attr("growth_points") then
		-- if self.level == 10 or self.level == 20 or self.level == 36 then
				-- self.unused_talents_types = self.unused_talents_types - 1
		-- end
	-- end
-- end

local base_init = _M.init

local base_useEnergy = _M.useEnergy

local base_act = _M.act

function _M:init(t, no_default)
	base_init(self, t, no_default)
	self.facing_direction = resolvers.rngtable({1, 2, 3, 4, 6, 7, 8, 9})
end

function _M:useEnergy(val)

	base_useEnergy(self,val)
	if self:isTalentActive(self.T_USE_TENTACLES) then
		local t = self:getTalentFromId(self.T_USE_TENTACLES)
		t.do_tkautoattack(self, t)
	end
end

local base_getTalentCooldown = _M.getTalentCooldown

-- Draining Gaze lengthens the cooldown of spells cast by its victims.
function _M:getTalentCooldown(t, base)
	local cd = base_getTalentCooldown(self, t, base)
	if not cd or base or t.fixed_cooldown or not t.is_spell or self:attr("talent_reuse") then return cd end
	local eff = self:hasEffect(self.EFF_DRAINED_BY_THE_GAZE)
	if eff then cd = math.ceil(1 + cd * eff.power) end
	return cd
end

function _M:getGaze()
	if not self:knowTalentType("spell/central-eye") then return nil end
	if self:isTalentActive(self.T_DRAINING_GAZE) then return self.talents_def.T_DRAINING_GAZE end
	if self:isTalentActive(self.T_PARALYZING_GAZE) then return self.talents_def.T_PARALYZING_GAZE end
end


function _M:act()
	if self:hasEffect(self.EFF_DRAINED_BY_THE_GAZE) then  self:callEffect(self.EFF_DRAINED_BY_THE_GAZE, "doCheckInGaze") end
	if self:hasEffect(self.EFF_BEHELD_BY_THE_GAZE) then  self:callEffect(self.EFF_BEHELD_BY_THE_GAZE, "doCheckInGaze") end
	-- if self:hasEffect(self.EFF_THWARTED_BY_THE_GAZE) then  self:callEffect(self.EFF_THWARTED_BY_THE_GAZE, "doCheckInGaze") end
	if self:hasEffect(self.EFF_PARALYZED_BY_THE_GAZE) then  self:callEffect(self.EFF_PARALYZED_BY_THE_GAZE, "doCheckInGaze") end
	if self:hasEffect(self.EFF_PARALYZED_BY_THE_GAZE_INACTIVE) then self:callEffect(self.EFF_PARALYZED_BY_THE_GAZE_INACTIVE, "doCheckInGaze") end
	return base_act(self)
end

return _M
