-- Plain Lua versions of the parts of core.fov that the tests need. ToME's own are C code inside
-- t-engine.exe, so both worlds use these: open ground, without walls or shadows.

local M = {}

function M.distance(x1, y1, x2, y2)
	return math.floor(math.sqrt((x1 - x2)^2 + (y1 - y2)^2) + 0.5)
end

--- A line that a talent steps along, tile by tile, up to its target or past it.
function M.line(sx, sy, tx, ty)
	local steps, i = math.max(math.abs(tx - sx), math.abs(ty - sy)), 0
	return {
		set_corner_block = function() end,
		step = function(_, past_target)
			i = i + 1
			if steps == 0 or i > steps and not past_target then return nil end
			return math.floor(sx + (tx - sx) * i / steps + 0.5), math.floor(sy + (ty - sy) * i / steps + 0.5)
		end,
	}
end

local function each(x, y, w, h, radius, apply, filter)
	for px = math.max(0, x - radius), math.min(w - 1, x + radius) do
		for py = math.max(0, y - radius), math.min(h - 1, y + radius) do
			if M.distance(x, y, px, py) <= radius and (not filter or filter(px - x, py - y)) then apply(nil, px, py) end
		end
	end
end

function M.calc_circle(x, y, w, h, radius, _, apply) each(x, y, w, h, radius, apply) end

--- A cone from x, y, angle degrees wide, in the direction dx, dy.
function M.calc_beam_any_angle(x, y, w, h, radius, angle, _, _, dx, dy, _, apply)
	each(x, y, w, h, radius, apply, function(px, py)
		local length = math.sqrt((dx^2 + dy^2) * (px^2 + py^2))
		return length == 0 or (px * dx + py * dy) / length >= math.cos(math.rad(angle / 2)) - 0.001
	end)
end

function M.circle_grids(x, y, radius)
	local grids = {}
	each(x, y, math.huge, math.huge, radius, function(_, px, py)
		grids[px] = grids[px] or {}
		grids[px][py] = true
	end)
	return grids
end

return M
