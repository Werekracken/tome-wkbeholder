local _M = loadPrevious(...)

local base_learnType = _M.learnType

-- Beholders unlock some talent trees by growing, not only by spending category points.
function _M:learnType(tt, v)
	local tt_def = self.actor.talents_types_def[tt]
	if v and self.actor.descriptor.race == "Beholder" and tt_def and tt_def.beholder_growth_req and not self.actor:knowTalentType(tt) then
		local req = tt_def.beholder_growth_req
		local to_go = req - self.actor.growth_stage
		if to_go > 0 then
			self:simpleLongPopup("Beholder growth requirement",
				([[You must reach the %s beholder growth stage to unlock this talent tree.

That means there's %d more %s to go!

Perhaps it's time to refuel by dining out at one of those lovely Shaloren restaurants... or what was it they call them here in Maj'Eyal, was it "libraries"? "Magic item shops", or something like that? Who cares, it's all the same deliciousness...
]]):format(string.ordinal(req), to_go, (to_go==1 and "stage" or "stages")), 400)
			return
		end
	end
	return base_learnType(self, tt, v)
end

return _M
