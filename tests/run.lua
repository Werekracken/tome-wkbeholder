-- Runs the tests: luajit tests/run.lua [unit|integration] [LuaUnit options]
-- With no suite named, runs both. Run it from the repo root. See TESTING.md.

package.path = "./tests/?.lua;"..package.path
local lu = require "vendor.luaunit"
local gamecode = require "support.gamecode"
local real_world = require "support.real_world"
local simple_world = require "support.simple_world"

local function newRealWorld() return real_world.new(gamecode) end

-- beholder_powers runs in both suites: on an imitation of ToME's code, and on ToME's own.
local beholder_powers = require "cases.beholder_powers"
local suites = {
	unit = {
		beholder_powers = beholder_powers(simple_world.new),
		new_characters = require "cases.new_characters",
		superloads = require "cases.superloads",
	},
	integration = {
		beholder_powers = beholder_powers(newRealWorld),
		game_assumptions = require "cases.game_assumptions",
	},
}

-- LuaUnit reads its own options from arg, so take the suite name out of it.
local names = {"unit", "integration"}
if suites[arg[1]] then names = {table.remove(arg, 1)} end

for _, suite in ipairs(names) do
	for name, tests in pairs(suites[suite]) do
		_G["Test_"..suite.."_"..name] = tests -- LuaUnit finds tests as globals named Test...
	end
end

os.exit(lu.LuaUnit.run())
