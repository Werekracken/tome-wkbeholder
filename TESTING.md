# Testing

How this addon is tested and why. The approach comes from the [Gnomes addon](https://github.com/Werekracken/tome-gnomes/blob/main/TESTING.md), which also explains how to use it in other Tales of Maj'Eyal (ToME) addons.

## Intent

The most coverage and impact from a small number of tests. Each test should protect something that matters to players, ideally several things at once, and cost little to keep up to date. Cover what the addon is for first, then what could spoil a game, such as errors, lost items, or changes to characters that have nothing to do with beholders. Skip rare cases with little effect, and anything another test already covers.

- **Test behavior:** every talent can be learned, used, turned off and unlearned without errors or leftovers, and hits enemies but not friends.
- **Don't test data:** damage, durations and prices are for the addon's files to say.
- **Leave to playtesting:** balance, how things look, and how well creatures use the talents.

## Running the checks

Run them before committing **and after every ToME update**.

| Check | What it catches | Windows | Linux | CI (Linux) |
|---|---|---|---|---|
| Luacheck | Typos in names, unused code | Yes | Yes | Yes |
| Unit tests | Bugs in the addon's own logic | Yes | Yes | Yes |
| Integration tests | ToME changing something the addon relies on | Yes, needs ToME and three DLCs | No | No |

### Windows

Install LuaJIT with `winget install DEVCOM.LuaJIT`, and put [`luacheck.exe`](https://github.com/lunarmodules/luacheck/releases) in a folder on your PATH. Then this runs everything:

```powershell
powershell -ExecutionPolicy Bypass -File ./Tools/Check.ps1
```

The integration tests look for ToME in the default Steam folder. If yours is elsewhere, set `TOME_DIR` to the folder that contains `t-engine.exe`. They fail if ToME isn't found, or one of the DLCs whose classes and campaign the addon supports: Ashes of Urh'Rok, Embers of Rage and Forbidden Cults. Without the game, add `-SkipIntegration` to run everything else.

### Linux

Install LuaJIT and Luacheck, for example from your distribution's packages or LuaRocks. Then, from the repo's root folder:

```bash
luacheck .
luajit tests/run.lua unit
```

The integration tests are Windows only: `tests/support/gamecode.lua` uses Windows paths and Windows' own `tar`.

## Approach

**Load the real addon files.** The tests load the addon the way ToME does, through `hooks/load.lua` and `superload`. The addon's code isn't rearranged to suit the tests. In the unit tests, using a global, module or damage type with no stub is an error, not a silent `nil`.

**Run the same scenarios twice.** The danger with stubs is that ToME changes, they don't, and the tests keep passing. So the scenarios in `tests/cases/beholder_powers.lua` are written once and run on two worlds:

- `tests/support/simple_world.lua` (unit): a short imitation of ToME's actors, talents, effects, damage, map and items.
- `tests/support/real_world.lua` (integration): ToME's own classes, with all of its talents, effects and damage types, and the addon on top. What stays stubbed is C code (such as fields of view, in `tests/support/fov.lua`), the user interface, sounds and particles, and random numbers, which always roll high.

If the imitation goes stale, the two disagree.

**Test the rest where it's cheapest.**

| File in `tests/cases` | Suite | What it covers |
|---|---|---|
| `beholder_powers.lua` | Both | Talents, effects, gaze, disguise, growth and ring |
| `new_characters.lua` | Unit | Campaigns, DLC classes, equipment slots, intro and quest |
| `superloads.lua` | Unit | ToME's functions that the addon wraps, for beholders and for everyone else |
| `game_assumptions.lua` | Integration | Functions, hooks, talents, images, places and DLC code that the addon expects to exist |

**Read the game's files, don't start the game.** ToME's archives (`.team`, `.teae`, `.teaac`) are zip files. `tests/support/gamecode.lua` reads files from them with Windows' own `tar`. No game code is copied into this repo.

**Fail quickly and say what broke.** Checks on ToME's text use `gamecode.assertHas`, not LuaUnit's own text checks such as `assertStrContains`. Those put the whole text in the failure message, and with a large file that can take minutes and looks like a hang.

## Decisions

| Decision | Why |
|---|---|
| LuaJIT, not Lua 5.3 or later | ToME embeds LuaJIT 2.0.2 (Lua 5.1). Lua 5.3 and later accept code that breaks in the game. |
| LuaUnit, not busted | LuaUnit is one Lua file, kept in `tests/vendor`. busted needs LuaRocks and compiled modules, which is awkward on Windows. |
| Load all of ToME's classes, not single functions | The addon touches so much of ToME that picking out functions would need more stubs than loading everything, which takes about a second. |
| Integration tests don't run on CI | They need ToME and its DLCs, which can't be put on a public server. |
| Integration tests fail, not skip, when ToME isn't found | A check that quietly didn't run looks the same as one that passed. |
| `tests/`, `Tools/` and this file stay out of the released addon | Players don't need them. ToME loads only `init.lua`, `data`, `hooks`, `overload` and `superload`, so copy just those. |

## Adding a test

1. A new talent or effect is covered by the loops in `tests/cases/beholder_powers.lua` as it is. Add a scenario there only for what makes it special, and it runs in both suites. For the other files, see the table above. To check that ToME's text contains something, use `gamecode.assertHas`. Put a new test file in `tests/cases`, say at the top which suites it runs in, and add it to them in `tests/run.lua`.
2. If the unit tests need a new stub, add it to `simple_world.lua` and keep it to a few lines.
3. **Break the addon on purpose and check that the test fails.** For a bug fix, check that it fails without the fix.

If an integration test fails after a ToME update, a `game_assumptions` failure names what changed. A `beholder_powers` failure that the unit suite doesn't have means ToME's code no longer behaves like the imitation, or now uses something that `real_world.lua` doesn't stub. Fix the addon and its stub together, then playtest that feature.
