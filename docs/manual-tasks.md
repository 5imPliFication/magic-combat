# Manual tasks

Work that needs a person: making or choosing assets, decisions, and playtesting. Once you
have the files, the wiring into code can be done for you.

## Audio
Buses are ready: **Master**, **Music** and **SFX**, with sliders in Settings > Audio.
Nothing plays sound yet.

- **Music:** a title theme, plus one combat or arena loop. Use OGG for music.
- **Combat SFX:** use WAV for short effects.
  - **Mage:** bolt fire, charged bolt release, and the "perfect" gold-flash ping.
  - **Swordsman:** swing, finisher, cleave charge and cleave release.
  - **Block and bash:** block absorbing a hit, and the shield bash.
  - **Swordsman skills:** hook throw, hook latch, leap landing, Heavy Blow slam and the
    Heavensplitter.
  - **Taking damage:** hit taken, hit dealt and stun.
  - **Enemies:** the ranged orb charging and the melee wind-up.
- **Movement SFX:** footsteps, jump, double jump, dash, wall bounce, vault and landing.
- **UI SFX:** hover, click, refused (the red flash), ultimate READY, low health, and lock-on
  and lock switch.

## Models (replace the primitive placeholders)
Keep the node names that the code looks up, or tell me the new ones.

- **Mage:** lives inside `scenes/player.tscn` under `Model`. Its staff tip must stay
  `Model/Staff/Orb`, where bolts come out.
- **Swordsman** (`scenes/swordsman_model.tscn`): needs `SwordPivot`, `ShieldPivot` and
  `CastPoint`.
- **Enemies:** the training dummy (`scenes/dummy.tscn`), and ranged and melee variants if you
  want them to look different.
- **Environment:** the arena is built in code (`scripts/test_arena.gd`) from boxes and
  cylinders. Make modular pieces: floor tiles, columns, low walls, tall walls, platforms and
  ramps. Also the title screen dais and columns.
- **Format:** export as `.glb`, 1 unit = 1 m, facing −Z, with the origin at the feet. The
  player capsule is about 1.8 m tall.

## Animation
Right now the sword is posed procedurally in code (`SwordCaster.pose()`) and the bodies don't
animate. Rigged characters need these clips:

- **Movement:** idle, run, sprint, dash, jump, double jump, fall, land, wall bounce and vault.
- **Mage:** casting loop (slow walk), bolt fire and charged release.
- **Swordsman:**
  - attacks: swings 1–3 (finisher), cleave charge loop and cleave release
  - defence: block hold and shield bash
  - skills: hook throw, leap (rise and fall), Heavy Blow, Battle Fury roar and the
    Heavensplitter
- **Shared:** hit reaction, stun loop and death or respawn.
- **Timing:** attack timing is set by the code's wind-ups (swing 0.15 s, bash 0.12 s, casts
  about 1 s). Make clips fit those times, or tell me the timings you prefer.

## UI art
- **Skill icons:** 11 icons, currently drawn as lines in `skill_slot.gd`. Make 64×64 PNGs on
  transparent backgrounds.
- **Item icons:** health potion, energy potion and the rest of the satchel.
- **Font:** the game uses Godot's fallback font. Pick a fantasy display font for titles and a
  readable one for body text, and check their licences.
- **Panel frame and buttons:** 9-slice textures in the dark-glass, gold-hairline style.
  They're optional, because `UiStyle` already draws that look.
- **HUD:** reticle, lock-on rune and bar frames for health, energy and bash.
- **Title screen:** a logo to replace the "MAGIC COMBAT" text, and optionally key art.
- **Other:** a mouse cursor for menus, and the app icon (`icon.svg` is still Godot's).

## VFX
Bolts, slashes, rings and impacts are plain meshes (`scripts/fx.gd`). They need textures and
particles: bolt trails, a sword slash arc, the impact burst, the block spark, the hook chain,
ground cracks for Heavy Blow and the Heavensplitter beam.

## Decisions and setup
- **Game name and branding.** "Magic Combat" is a working title.
- **Gamepad support:** yes or no? Today only keyboard and mouse can be rebound.
- **Pause:** menus don't pause, by the combat rules. If you want a real pause in the Esc menu,
  say so.
- **Export presets:** in Project > Export, add Windows and Linux templates. The export
  templates have to be downloaded through the editor.
- **First open in the editor:** open the project once in the Godot editor and save
  `scenes/title.tscn`, `scenes/main.tscn` and `scenes/test_arena.tscn`. This gives the new
  nodes their IDs.
- **Asset licences:** keep a `CREDITS.md` listing the source and licence of every asset you
  bring in.

## Playtesting (by hand, with mouse and keyboard)
- **Feel:** mouse sensitivity range, FOV, wall bounce and vault, and hook momentum. Hook
  momentum may be too much travel; lower `latch_carry` or `latch_lift` in `hook_skill.gd` if
  so.
- **Rebinding:** try odd binds, such as moving attack to a side mouse button, and swaps.
- **Display:** check fullscreen and exclusive fullscreen on your monitor, and the frame rate
  cap and VSync.
