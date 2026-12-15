---
name: combat-rules
description: Ground rules for Magic Combat's combat design. Use before adding or changing any attack, spell, skill, enemy, status effect, movement value or combat UI in this project, and when tuning damage, homing, casting, energy or the ultimate gauge.
---

# Magic Combat: combat ground rules

A fast, Armored Core-style third-person fight with magic instead of guns. Feel comes first:
speed, readability, responsiveness. Placeholder art stays primitive.

The numbers below were current on 2026-12-15. The code is the source of truth, so check the
exports before quoting a number. Deeper maths is in `docs/homing.md` and `docs/skills.md`.

## 1. Nothing is undodgeable

Every attack, the player's or an enemy's, must be beatable by movement. Standing still or
running in a straight line gets punished. Changing direction or dashing at the right moment
escapes. Dash *timing* is meant to be the skill.

- **Homing projectiles** (`HomingBolt`):
  - Homing ratio `H = max_turn_accel / 80` must stay below 1. Use 0.8–1.0 for light, spammable
    attacks and 0.4–0.6 for heavy ones. 80 is the player's ground acceleration.
  - Bolt speed must be at least about 3× the player's sprint (25 m/s). Slower bolts' predictions
    go stale and a straight sprint escapes them.
  - Always set `tracking_lag` (~0.25 s), `max_lead_time` (0.6 s), `commit_time` (0.12–0.15 s)
    and `give_up_angle`.
  - Check every new homing attack with
    `python3 tools/homing_sim.py "speed=..,a_max=..,lag=..,blind=..,give_up=..,radius=..,max_lead=0.6"`.
    The sim reads the player's movement from `scripts/player.gd`. Re-run it whenever movement
    changes.
- **Instant hits** (rays, chains) use *aim commit*: extend `TargetedSkill`.
  - During the cast, the aim tracks the target's predicted position through a ~0.25 s lag.
  - It freezes `commit_time` (0.2 s) before landing, then hits the frozen spot.
  - A visible marker shows the aim and turns solid on commit.
- **Melee** (the swordsman's `SwordCaster`): a swing or shield bash commits its direction when it starts and
  lands after a windup (0.15 s, cleave 0.12 s) around wherever the attacker is then, with a faint
  ground arc. Escape by leaving the arc in that window or by being above its reach (3 m). Melee
  skills that land somewhere else (Leaping Strike, Heavy Blow, Heavensplitter) use aim commit like rays.
- **Enemy attacks telegraph:**
  - Ranged: an orb grows over the head for 0.7 s.
  - Melee: a ground circle fills for 0.6 s. Step out of it, or time a jump over it (the strike
    only reaches 1.8 m up).
- **Current baselines:**

| Attack | Speed | a | H |
|---|---|---|---|
| Basic bolt | 80 m/s | 70 | 0.875 |
| Charged bolt | 130 m/s | 40 | 0.5 |
| Enemy bolt | 70 m/s | 48 | 0.6 |

- **Known trade-off:** since the sprint went up to 25 m/s, any dash escapes any bolt. Bringing
  back the early-dash re-catch would need H ≥ 1, which rule 1 forbids. Don't "fix" this by
  raising H.

## 2. Resources

- **Health:** 1000. It never regenerates. It comes back from items, the Mend spell, respawning
  or a reset.
- **Energy (mana):** 100. It regenerates 30/s once 0.6 s pass without spending. Every spell
  costs energy.
  - Basic bolt: 2.5 per shot (~17/s while holding fire).
  - Charged bolt: 6–15 by charge. Starting a charge needs the full 15, and energy doesn't
    regenerate while charging.
- **Ultimate gauge:** 0–100, filled only by damage dealt (3000 fills it) and damage taken (600
  fills it).
  - Damage sources report hits through `Player.on_damage_dealt()`. For projectiles, set
    `HomingBolt.source = player`.
  - The ultimate itself doesn't feed the gauge.

## 3. Skills

- **Slots:** **Q E R** basic, **F** assisted, **X** ultimate. Players manage them in the skill
  book (K). A skill only fits slots of its own kind.
- **Cast time:** every skill except assisted ones has a ~1 s cast. While casting, the player:
  - moves at 40% speed
  - can't sprint, dash or fire bolts
  - gets interrupted by a hit: the cast cancels, the cost is refunded and a 1 s cooldown applies.
    Opt out with `interruptible = false`, used only where losing the cast would feel unfair, such
    as the ultimate.
- **Assisted skills** (`kind = ASSISTED`) have no cast and can be used mid-cast. Doing so cancels the cast, with the
  cost refunded. Teleport releases the lock-on; the player locks on again manually.
- **Ultimates** cost a full gauge, have no cooldown, and show READY with a glow when usable.
- **Requirements:** a skill that can't be used for a reason other than cost or cooldown is
  greyed out on the bar with the reason, and pressing it does nothing.
  - Use `requires_target = true` for "needs a lock".
  - Override `unmet_requirement()` for other conditions such as range, and call super first.
- **Future stats:** effects that depend on stats that don't exist yet (defense, enemy blocking, armor
  penetration) are stored as exports and noted in the skill's `note` and in `docs/skills.md`,
  not faked. Example: Piercing Ray's `armor_penetration = 0.5`.
- **Adding a skill:**
  1. Subclass `Skill` or `TargetedSkill`.
  2. Override the hooks: `cast_finish`, `fire` for targeted skills, or `hold_*` for hold-to-aim.
  3. Make a `.tres` in `skills/` and add it to `SkillCaster.known`.
  4. Document it in `docs/skills.md`.

- **Basic attack input:** the mage holds left mouse to keep firing. Weapon classes (swordsman, and
  later archer, bandit...) don't repeat on hold: each click is one attack (one click buffered),
  holding charges a heavy attack, and right mouse is the class's guard (swordsman: block, and
  right + left for the shield bash, 10 s cooldown).
- **Blocking** exists for the swordsman: 80% off frontal hits. Enemy attacks must pass where they
  come from to `Player.take_damage(amount, from)` so the shield can judge it, and show the
  returned amount. Enemies don't block, so Piercing Ray's armor penetration still does nothing.
- **Characters:** the mage is built into `player.tscn`; others are a `CharacterDef` in
  `characters/` (model with a `CastPoint`, basic-attack script, skills), picked in the Test Lab.
  Effects start from `Player.cast_point()`, never a hard-coded staff path. Damage skills multiply
  by `SkillCaster.damage_multiplier()` (Battle Fury).

## 4. Movement and lock-on (what attacks are balanced against)

- **Movement:**
  - Run 12 m/s, then sprint 25 m/s after 0.3 s of moving.
  - Acceleration 80 m/s².
  - Dash 34 m/s for 0.18 s (0.4 s cooldown, one in the air).
  - Double jump. Jump height is about 2.25 m.
  - Forgiving jumps: coyote time 0.12 s after running off an edge, and a press up to 0.12 s
    before landing is buffered.
  - Wall bounce: jump in the air within 0.5 m of a wall kicks off it (13 m/s out, 11.5 up), up to
    3 times per air stay, without using the double jump.
  - Ledge vault: moving into a ledge climbs onto it in 0.22 s, keeping the run speed. Up to 1.4 m
    above the feet from a run, 1.9 m in the air (so a jump reaches about 4 m tops).
  - Skills can move the body: `Player.lunge()` (a rush that ends in control) and
    `lunge_launch()` (ends by flinging the body on, e.g. the hook's pull).
  - No stamina, boost or jetpack.
- **Lock-on:**
  - Middle mouse or Tab to lock; the wheel switches targets. Q and E are skill keys, so don't
    bind lock-on to them.
  - It auto re-locks onto the nearest enemy when a target dies.
  - Never keep a reference to a freed target. A freed object compares equal to null in GDScript,
    so check with `is_instance_valid()`. Lock-on clears itself on the target's `tree_exiting`.

## 5. Combat UI

- **Never block the centre of the screen.** Menus sit on the sides, and the game keeps running
  while they're open.
- **Left panel:** one tabbed panel, Satchel (I) and Skills (K). New player menus become tabs
  there, in the `left_panel` group with `open_tab()`.
- **Right side:** the Test Lab (F2) and the Esc menu (`GameMenu`, with Settings beside it).
  They share the spot: each is in the `right_panel` group with `close_panel(opener)`. The Esc
  menu doesn't pause either. Esc first closes whatever menu is open, and only then opens it.
- **Settings** (`Settings` autoload, saved to `user://settings.cfg`): mouse sensitivity, invert
  Y, FOV, video, volumes per bus (Master, Music, SFX), key rebinding. Show keys with
  `Settings.key_label(action)`, never hard-coded letters, so rebinding stays truthful.
- **Menus that need the mouse** call `Player.set_menu_open(id, open)`. Register the new menu
  before closing others, or the mouse recaptures and jumps.
- **Bottom-left cluster:** the skill bar, quickslots (1–4), then the health and energy bars.
- **Look:** fantasy, not techno. Dark translucent fills, thin gold hairlines, rune-like shapes
  (`UiStyle`). No grid floors, no glowing sci-fi gauges.
- **Feedback for every outcome:**
  - White flash: used.
  - Red flash: refused.
  - Red screen edges and red numbers: the player was hit.
  - Damage numbers on hits.

## 6. Testing

- **Test arena** (`scenes/test_arena.tscn`, the main scene): 300 × 300 m with range rings every
  30 m, cover at 45, 80 and 115 m, and platforms 4–16 m high.
- **Test Lab (F2):**
  - Spawns static, moving, flying, immortal (shows DPS), ranged and melee enemies.
  - Cheats: infinite health, energy and items; no cooldowns; passive or frozen enemies; slow
    motion.
  - Buttons to fill the ultimate gauge and to hurt yourself.
- **Headless test scripts** (`godot --headless --path . -s script.gd`):
  - Don't name game classes or the `Cheats` autoload as identifiers. Use untyped variables and
    `root.get_node("Cheats")`.
  - The mouse isn't captured headless, so call `SpellCaster._fire()` directly instead of relying
    on rapid fire.
  - Simulated drags need `InputEventMouseMotion.relative` set.
- **Screenshots:** run without `--headless`, with `--resolution 1600x900`, and save
  `root.get_viewport().get_texture().get_image()`.
