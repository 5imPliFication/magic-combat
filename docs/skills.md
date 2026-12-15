# Skills

Five slots: **Q E R** basic, **F** assisted, **X** ultimate. Manage them in the skill book (**K**):
drag a skill onto a slot of its type, drag it away (or right-click) to put it away.

## Rules

- **Cast time.** Every skill except assisted ones has a ~1 s cast. While casting you move at 40%
  speed, can't sprint, dash or shoot.
- **Interrupts.** A hit during the cast cancels it, refunds the cost and puts the skill on a 1 s
  cooldown. Skills can opt out (`interruptible = false`): Magic Overload does.
- **Assisted skills** have no cast time and can be used mid-cast: pressing Teleport (or Rush)
  during a cast cancels the cast (refunded) and teleports out.
- **Requirements.** A skill that can't be used right now for a reason other than cost or
  cooldown is greyed out on the bar with the reason ("no target", "range"), and pressing it does
  nothing. Set `requires_target` for skills that need a lock; override `unmet_requirement()` for
  other conditions.
- **Ultimate gauge.** The ultimate costs a full gauge instead of energy and has no cooldown. The
  gauge fills from damage dealt (3000 fills it) and damage taken (600 fills it). Tunable on
  `SkillCaster`.

## Aim commit (instant but dodgeable)

Piercing Ray and Enchained hit instantly, but they don't hit where the target *is*:
1. During the cast a marker (a ring facing you) tracks where the target will be when the cast
   ends, reading its velocity through a 0.25 s lag, like the homing bolts' `tracking_lag`.
2. For the last 0.2 s (`commit_time`) the marker freezes and turns solid.
3. The skill lands on the frozen spot.

So standing still or running straight gets hit, while a change of direction or a dash in the last
~0.45 s (lag + commit) escapes, once it moves the target farther than the hit radius (ray: 1.6 m,
chains: 2.1 m, about 4-5 m/s of change). An earlier dash gets re-tracked, so the dodge has to be
timed. Tested in game: a dummy crossing at 12 m/s is hit running straight and missed after a juke
0.3 s before the hit. Without a lock the marker follows the crosshair instead.

## The skills

| Skill | Slot | Cost | Cooldown | Cast | Effect |
|---|---|---|---|---|---|
| Piercing Ray | basic | 30 energy | 8 s | 1 s | 280 damage to every enemy along a 120 m ray (walls stop it). Aim commit. |
| Enchained | basic | 75 energy | 12 s | 1 s | -75% movement for 4 s, 40 damage. Needs a locked target within 60 m. Aim commit. |
| Magical Amp | basic | 25 energy | 15 s | 1 s | Basic bolts fire 50% faster for 6 s. |
| Teleport | assisted | 30 energy | 10 s | none | Up to 75 m. Tap: to the crosshair. Hold: an upright white circle shows the landing spot, release to go. Works in and into mid-air. The player's capsule is swept along the path, so it stops at ground, walls and enemies. Using it releases the lock-on (lock on again manually). |
| Magic Overload | ultimate | full gauge | none | 1 s | 1500 damage and a 2.5 s stun to every enemy within 25 m. Can't be interrupted. |

## The swordsman

A second character. Switch in the Test Lab (F2 → Player → *Play swordsman* / *Play mage*): the
scene reloads with the chosen one. It's defined in `characters/swordsman.tres` (a `CharacterDef`:
model, basic attack, skills), which `Player._become()` applies in `_ready`.

**Basic attack (`SwordCaster`).** Weapon classes don't use the mage's hold-to-repeat: each click
is one swing, holding charges, and the right mouse button guards.

| Input | Attack | Damage | Reach | Energy |
|---|---|---|---|---|
| Left click | Wide cut, 220°, alternating sides; at most one per 0.35 s (one click buffered) | 70 | 6 m | 3 |
| 3rd click of a combo | Full 360° spin | 110 | 7 m | 3 |
| Left hold (past 0.2 s) | Heavy cleave, 300°, grows over 1 s | 105 → 320 | 6.5 → 9 m | 6 → 15 |
| Release on the gold flash | Perfect cleave, plus a 0.6 s stagger | 480 | 10.5 m | 15 |
| Right hold | Block: frontal hits (180°) lose 80% of their damage; from behind, none. 50% move speed, no sprint; dash still works | | | free |
| Right + left click | Shield bash: short shove, 120° in front, 1 s stun. 10 s cooldown (shown after the energy bar) | 80 | 4 m | free |

Every swing and the bash hit every enemy in their area. They commit their direction when they
start and land after a windup (swing 0.15 s, cleave and bash 0.12 s) around wherever the
swordsman is then, with a faint arc on the ground. Leaving the arc in that window, or being more
than 3 m above the swordsman's feet, escapes. While charging, a ring on the ground shows the
cleave's current reach. Blocking needs a hit direction: `Player.take_damage(amount, from)` returns
what got past the shield; hits without a direction (Vector3.ZERO, e.g. F6) can't be blocked.

| Skill | Slot | Cost | Cooldown | Cast | Effect |
|---|---|---|---|---|---|
| Reaver's Hook | basic | 30 energy | 10 s | 1 s | Chained hook, 35 m. Drags the enemy caught to 2.6 m in front of you and stuns it for 0.8 s, 60 damage. Aim commit; walls stop the chain. If it catches a wall or the ground instead (no enemy at the aim), it yanks you a quarter of the way there (at 45 m/s), then lets go: you keep 75% of that speed plus a 5 m/s hop and fly on, steered by your input and slowed by air drag. Into empty air: nothing. |
| Heavy Blow | basic | 30 energy | 10 s | 1 s | Slams the sword down: a shockwave 14 m long and 1.4 m to each side (4 m wide with bodies), 220 damage and a 1.5 s stun. The rectangle is drawn on the ground and locks 0.2 s before the slam (aim commit). Reaches 3 m up, like a swing: step aside or jump. Walls stop it. Not on the bar by default: drag it from the skill book (K). |
| Leaping Strike | basic | 35 energy | 9 s | 1 s (the leap) | Leap up to 30 m and slam: 180 damage and a 0.5 s stun within 4 m. A flat ring tracks the landing (aim commit). Can't be interrupted (a hit mid-air would strand you); Rush cancels it. |
| Battle Fury | basic | 25 energy | 18 s | 1 s | All damage ×1.4 for 8 s (`SkillCaster.damage_multiplier()`). |
| Rush | assisted | 20 energy | 6 s | none | Charge at the locked target (40 m, any direction, also up to fliers), stopping 2.2 m short. Ends hanging, at run speed. Needs a lock. No damage. |
| Heavensplitter | ultimate | full gauge | none | 1 s | A vertical slash 90 m along the ground toward the committed aim (walls stop it): 1800 damage to everything within 1.5 m of its plane, at any height. Sidestep to dodge; jumping doesn't help. Can't be interrupted. Doesn't feed the gauge. |

Notes:
- **Fury stacks with everything** the swordsman deals, the ultimate included.
- **Fliers** are out of swing reach from the ground. Rush (or Leaping Strike onto one hovering
  low) gets you up there, and swings work in the air.
- Damage numbers are first-pass placeholders, set near the mage's: ~210 single-target DPS from a
  held combo vs ~230 from held bolts, but melee hits everything around it.

## Notes for later

- **Piercing Ray ignores 50% of blocking and defense.** Not applied yet: there is no defense stat.
  It's stored as `armor_penetration = 0.5` on the skill, ready for the stats system.
- Enchained's 40 damage and Magic Overload's numbers are placeholders.

## Adding a skill

Subclass `Skill` (or `TargetedSkill` for aim-commit skills), override the hooks (`cast_finish`,
or `fire` for targeted ones; `hold_*` for hold-to-aim), make a `.tres` in `skills/`, and add it to
`SkillCaster.known`.
