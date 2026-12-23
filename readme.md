# Werekracken's Beholder Fork

- [Werekracken's Beholder Fork](#werekrackens-beholder-fork)
  - [Beholder race](#beholder-race)
    - [Race trees](#race-trees)
  - [Mage Eye class](#mage-eye-class)
    - [Generic trees](#generic-trees)
    - [Class trees](#class-trees)
  - [Testing](#testing)
  - [AI disclosure](#ai-disclosure)
  - [License](#license)
  - [Changelog](#changelog)

---

This addon for [Tales of Maj'Eyal](https://te4.org/) is a fork of the [Beholder (Eye Fix)](https://te4.org/games/addons/tome/beholder-efix), which was a fork of [Beholder (Continuation)](https://te4.org/games/addons/tome/beholder-cont), which was a fork of [Beholder race/classes](https://te4.org/games/addons/tome/beholder-raceclasses). It's been over a year since Beholder (Eye Fix) was updated last and it's been broken for a while, so here is the third fork.

Adds Beholders as a playable race and the Mage Eye as a Beholder only class.

Nekarcos's Quality of Life 07: Visible Size Categories addon is recommended in conjunction with beholders because it's fun to see their size change as they grow.

## Beholder race

Beholders resemble floating orbs of flesh with large mouths, a single central eye, and lots of smaller eyestalks on top with deadly magical powers. They grow by absorbing the energy of arcane items, which makes them tougher. Mage Eyes must also grow before they can unlock their tri-beam and death-eye talent trees. They cannot wear body armour, cloaks, belts, gloves or boots, but can wear up to eight rings.

-2 Strength, +2 Dexterity, +0 Constitution, +3 Magic, +4 Willpower, +2 Cunning
+10% Lightning, Fire, and Cold resist
-20% movement speed

### Race trees

- race/beholder: Basic abilities common to all Beholders.
- technique/tentacle-combat: Strike nearby foes with your tentacles.

## Mage Eye class

Mage eyes focus on harnessing the powers of their eyestalks.

- +6 Magic, +3 Willpower

### Generic trees

- spell/aegis
- spell/divination
- spell/conveyance
- cunning/survival (locked)
- technique/tentacle-combat: Strike nearby foes with your tentacles

### Class trees

- spell/phantasm (locked)
- spell/meta
- spell/fire-eye: Flame eye abilities
- spell/frost-eye: Frost eye abilities
- spell/lightning-eye: Lightning eye abilities
- spell/central-eye: Central eye anti-magic abilities
- spell/tri-beam (locked): Refocus your central eye's energies. You must reach the 3rd beholder growth stage to be able to learn this talent tree.
- spell/death-eye (locked): Death eye abilities. You must reach the 5th beholder growth stage to be able to learn this talent tree.

## Testing

See [TESTING.md](TESTING.md) for how the addon is tested and how to run the checks.

## AI disclosure

Sometimes AI assistance is used for code and documentation, but not for art or audio.

## License

The code is licensed under the [GNU GPL v3](LICENSE), the same license as ToME's.

## Changelog

- v1.8.1 Fixed the Ring of Command taking a whole stack of gems, which caused errors after swapping gems (new characters only: rings in existing saves keep the old behavior). Fixed the disguise from Cloak of Deception losing its image when your central eye closes or opens. Tentacles strike more enemies during Frenzied Focus again. Overlapping target areas are highlighted as in the base game again.
- v1.8.0 Updated for ToME 1.7.6. Draining Gaze no longer hits more than once a turn or affects your allies, and its area is easier to see without being distracting. Disintegrate no longer hits allies and can now only kill rares and stronger creatures once they are below 20% of their life. Growth stage 5 no longer gives its life bonus twice. Fixed Temporal Gaze ignoring its rank limits, plus bugs in Frost Laser, Freeze Ray, Intensify Gaze, Invigorate Eyestalks, Extraplanar Origin, Invoke Fear, Spawn Beholderkin, Cloak of Deception and Absorb Magic. Tentacle attacks now break stealth and use the game's own weapon mastery rules, and beholder Writhing Ones from the Cults DLC no longer get a second tentacle tree. The race, class and talent text was rewritten to match what everything actually does. Under the hood, the addon now builds on the game's code instead of replacing it, and is checked automatically.
- v1.7.16 Fix faction when playing Recaiden's Demons campaign. Remove cooldown on Absorb Magic.
- v1.7.15 Make Absorb Magic and Beholder's Cloak of Deception not unlearnable so that if auto-assign at birth is disabled new chars will still get them.
- v1.7.14 Fix for compatibility with Zizzo's Passive Cooldowns.
- v1.7.13 Take the innate Use Tentacles off of non-Mage Eye Beholders and give them Tentacle Combat generic tree unlocked at 1.0 mastery (to help make up for not being able to wear most gear), and make Channel Mastery useful for classes other than Mage Eye. Fix error when trying to unlearn Tentacle Mastery. Add some base game spell talent trees to Mage Eye to expand the options. Fix log lines for Manadrain Gaze effect damage. Add class icons from Rexocorum for Mage Eye.
- v1.7.12 Fix the Draining Gaze map effect so you can see the area of effect of your gaze.
- v1.7.11 Fix Absorb Magic so you can only drain items whose material level is equal or higher than your growth stage (it wasn't being applied to unique and rare items).
- v1.7.10 Normalize talent levels (.0 or .3).
- v1.7.9  Re-fix beholder tile update on growth. When you change faction via your Cloak ability, the faction of your summons change with it. Take out T_ARMOUR_TRAINING = 2 from Beholder race definition, that should be class based.
- v1.7.8 Add a ring slot to replace the one lost by the quiver.
- v1.7.7 Fix starting rings. Improve quest information about growth. Fix alchemist golem tile.
- v1.7.6  Update all beholder character models with new art from Rexocorum! Increase the amount of points it takes to grow for stages 3/4/5 and update the Beholder race quest information in the quest log. Take out display size changing with growth because Nekarcos's Quality of Life 07: Visible Size Categories addon does a much better job of that. Add display of equipment for the Beholder and it's cloaked human model (but not at the character creation menu because of reasons.) Fix issue where growing while Cloaked made your character tile disappear. Take out chance for unique gems and rings on birth. Add quiver slot back in because some classes need it.
- v1.7.5 Make the Beholder cosmetic size changes into actual size changes as well. Add handling of Nekarcos's Quality of Life 07: Visible Size Categories addon. Fix instant graphic update on size changes.
- v1.7.4 Change Temporal Gaze to not kill the target when it's over and to not follow you around. Reduce cooldown and duration of Temporal Gaze. Fix talent cooldown reduction while beholder addon is active (like with Windtouched Speed).
- v1.7.3 Bumping version number to fix the fact that tome version and addon version got switched up.
- v1.0.4 Make all classes (except wilders) available to the Beholder race. Make beholders levitate by default instead of at stage 5 growth. Changed them from starting with 10 infravision to getting +2 infravision for each growth stage.
- v1.0.3 Make Beholder playable in Embers of Rage.
- v1.0.2 Fix Channel Mastery to correctly randomly use known masteries. Add sounds for Frost Laser and Lightning Laser.
- v1.0.1 Fixed and issue that caused bump attacks to error in conjunction with other addons.
- v1.0.0 Took out some logic around redefining some AI rules for talent usage because it was breaking this from loading and breaking other add ons as well. Made Temporal Gaze thralls so that you can't switch and control them because that was causing errors too.
