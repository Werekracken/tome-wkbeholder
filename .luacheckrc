-- ToME runs addons on LuaJIT (Lua 5.1).
std = "luajit"
codes = true
max_line_length = false

exclude_files = {
  ".luarocks",
  ".install",
}

-- Talent, effect and hook callbacks get arguments fixed by the game (self, t,
-- eff, err, ...) that are often unused.
unused_args = false

-- Extensions provided by the T-Engine4 environment.
read_globals = {
  table = { fields = { "clone", "listify", "mergeAdd" } },
  string = { fields = { "ordinal" } },
  "_t", "tstring", "util", "rng", "core", "game", "engine", "resolvers",
  "colors", "config",
}

-- init.lua declares the addon by setting these globals; any other global there
-- (for example a typo such as `hook = true`) is reported.
files["init.lua"] = {
  globals = {
    "long_name", "short_name", "for_module", "version", "addon_version",
    "weight", "author", "tags", "homepage", "description",
    "overload", "superload", "hooks", "data",
  },
}

-- Superloaded files get the class they extend from loadPrevious.
files["superload/"] = {
  read_globals = { "loadPrevious" },
}

-- Data files run in the game's definition loader environments.
files["data/timed_effects.lua"] = {
  read_globals = { "newEffect", "DamageType", "Map", "Particles" },
}
files["data/damage_types.lua"] = {
  read_globals = { "newDamageType", "DamageType", "Map" },
}
files["data/birth/"] = {
  read_globals = { "newBirthDescriptor", "getBirthDescriptor", "ActorTalents",
    "Birther" },
}
files["data/general/objects/"] = {
  read_globals = { "newEntity" },
}
files["overload/data/quests/"] = {
  globals = { "name", "desc", "on_grant" },
}

-- The talent loader environment provides these. spells.lua and
-- tentaclecombat.lua define helpers in that shared environment, which the
-- other talent files use.
local talent_env = {
  "newTalentType", "newTalent", "load",
  "DamageType", "Map", "Particles",
}
local talent_shared = {
  "Talents", "damDesc", "setupSummon", "getEyeDelay",
  "combatStatTalentIntervalDamage", "combatTalentScale", "combatTalentLimit",
  "mage_stage_2", "mage_stage_3", "mage_stage_4", "mage_stage_5",
  "spells_req1", "spells_req2", "spells_req3", "spells_req4",
  "wil_req1", "wil_req2", "wil_req3", "wil_req4",
  "getGemLevel", "getGazeGrids", "getGazeDirection", "getGazeDelta",
  "purgeGazeGrids", "purgeGazeParticles", "handleDirectGaze",
  "getTentacle",
}
files["data/talents/"] = {
  read_globals = talent_env,
  globals = talent_shared,
}

-- Particle definitions run with their parameters (tx, ty, radius, ...) as
-- globals, and set globals such as base_size that the engine reads back.
files["overload/data/gfx/particles/"] = {
  allow_defined_top = true,
  read_globals = {
    "tx", "ty", "dx", "dy", "radius", "size", "spread", "nb_circles",
    "distortion_factor", "life",
    "rm", "rM", "gm", "gM", "bm", "bM", "am", "aM",
  },
}

-- The UI superload sets game.tooltip_x/y the same way the base Minimalist does.
files["superload/mod/class/uiset/Minimalist.lua"] = {
  globals = { "game" },
}
