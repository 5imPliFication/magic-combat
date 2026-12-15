# Homing rules

Homing attacks predict where the target is going and curve toward it, but they are deliberately
imperfect. Steady movement gets punished. Changing direction can make a bolt miss even without
dashing. A well-timed dash always escapes.

## The five limits

| Limit | What it does | Basic bolt | Charged bolt |
|---|---|---|---|
| `max_turn_accel` (a) | Cap on sideways acceleration, in m/s² | 70 | 40 |
| `tracking_lag` (τ) | The bolt reads the target's velocity through this smoothing delay | 0.25 s | 0.25 s |
| `max_lead_time` | Predicts at most this far ahead | 0.6 s | 0.6 s |
| `commit_time` (t_c) | Stops steering when this little flight time is left | 0.15 s | 0.12 s |
| `give_up_angle` | Stops homing for good once the target is this far off its nose | 60° | 45° |

The caster also launches each bolt toward the predicted intercept point, not the target's current
position.

## The maths

**Turning follows from speed.** The bolt's turn rate is `ω = a / v`, and its turn radius is `R = v² / a`.
A faster bolt with the same `a` turns wider, so speed and homing trade off automatically.

| | speed v | a | turn rate | turn radius |
|---|---|---|---|---|
| Basic | 80 m/s | 70 m/s² | 50°/s | 91 m |
| Charged | 130 m/s | 40 m/s² | 18°/s | 420 m |
| Perfect charge (sweet-spot release) | 160 m/s | 40 m/s² | 14°/s | 640 m |
| Old bolt, before this rule | 70 m/s | 269 m/s² | 220°/s | 18 m |

**Rule 1: the homing ratio must stay below 1.**

    H = a_bolt / a_target          (a_target = 80 m/s², the player's ground acceleration)

Guided-missile theory (proportional navigation) needs roughly H ≥ 3 to guarantee a hit on a
manoeuvring target.
- The old bolt had H = 3.4, so nothing could out-turn it.
- With H < 1, a target that keeps changing direction moves away from the predicted point faster
  than the bolt can follow.
- Basic: H = 0.875. Charged: H = 0.5, because it hits about 6× harder.
- The perfect charge keeps H = 0.5. Its reward is damage (×1.5), size and speed, never better
  homing.

**Rule 2: the blind window decides the last-moment dodge.** A velocity change Δv made within the
last `τ + t_c` seconds can't be corrected. It dodges when

    Δv · (τ + t_c)  >  r_bolt + r_target

| | blind window | hit radius | Δv needed to dodge |
|---|---|---|---|
| Basic | 0.40 s | 0.82 m | ~2 m/s |
| Charged | 0.37 s | 1.50 m | ~4 m/s |

Any real change of direction in the last ~0.4 s makes a bolt miss. Running alone gives Δv up to
50 m/s (a full sprint reversal at 25 m/s), and a dash gives 34 m/s in one frame.

**Rule 3: cap how far ahead it predicts.** Without `max_lead_time`, a dash's 34 m/s burst makes the
bolt extrapolate far off course, so it never recovers. Every dash then dodges, however early it is.
With the old movement (sprint 18 m/s) the cap also let an early dash at long range get re-caught.
Since the sprint went up to 25 m/s, a dash followed by a full-speed reversal is a 50 m/s change,
more than a bolt with H < 1 can correct, so every dash now escapes every bolt. Getting the early
re-catch back needs H ≥ 1 (tested: a = 80 re-catches 41–100% at 100 m only), which Rule 1 rules out.

**Rule 5: bolt speed scales with the player's sprint.** Faster movement makes a slow bolt's
prediction go stale: at 50 m/s against a 25 m/s sprint, the enemy bolt missed a straight diagonal
sprint 100% of the time. Keep bolts at about 3x the sprint speed or more (basic 80, enemy 70,
charged 130). If the sprint speed changes again, re-run the sim: it reads the movement numbers
from `scripts/player.gd`.

**Rule 4: give up past an angle.** Once a bolt overshoots, it flies on rather than looping back to
chase.

## Measured hit rates

From `tools/homing_sim.py`: 400 shots per cell against a target that moves like the player
(run 12 m/s, sprint 25 m/s after 0.3 s, acceleration 80 m/s², dash 34 m/s for 0.18 s).

**Basic bolt** (80 m/s, a = 70)

| Target behaviour | 30 m | 60 m | 100 m | 140 m |
|---|---|---|---|---|
| standing | 100% | 100% | 100% | 100% |
| sprinting in a straight line (any angle) | 100% | 100% | 100% | 100% |
| zigzag every 1.0 s | 77% | 38% | 4% | 4% |
| zigzag every 0.5 s | 56% | 0% | 9% | 8% |
| random direction changes every 0.3–1 s | 92% | 65% | 41% | 39% |
| any dash (0.25, 0.5 or 1.0 s before impact, with or without a juke) | 0% | 0% | 0% | 0% |

**Charged bolt** (130 m/s, a = 40)

| Target behaviour | 30 m | 60 m | 100 m | 140 m |
|---|---|---|---|---|
| standing or sprinting straight | 100% | 100% | 100% | 100% |
| zigzag every 1.0 s | 98% | 76% | 43% | 14% |
| random direction changes | 100% | 100% | 81% | 59% |
| any dash | 0% | 0% | 0% | 0% |

The charged bolt is nearly as fast as a hitscan weapon up close, so ordinary movement rarely
escapes it, but its weak turning means a dash always does. The basic bolt is the opposite: ordinary
movement escapes it often.

In the game (60 m, against a dummy driven like a player, measured with the old 70 m/s bolt and
18 m/s sprint), basic bolts hit 20% of the time against a 1 s zigzag and 38% against random moves,
close to the simulation at the time.

## Tuning a new homing attack

1. Pick its speed and damage.
2. Set `a` so that H = a / 80 fits its role: 0.8–1.0 for weak, spammable attacks, 0.4–0.6 for
   heavy ones. Never go to 1.5 or above.
3. Run `python3 tools/homing_sim.py "speed=..,a_max=..,lag=0.25,blind=0.15,give_up=60,radius=..,max_lead=0.6"`
   and check the table. Add `spread=0` for attacks without launch scatter.

## Enemy bolt (RangedAttack)

70 m/s, a = 48 (H = 0.6), lag 0.3 s, commit 0.15 s, give up at 50°, radius 0.35, no scatter.
It telegraphs for 0.7 s first (an orb grows over the enemy's head).

| Target behaviour | 30 m | 60 m | 100 m |
|---|---|---|---|
| standing or sprinting straight | 100% | 100% | 100% |
| zigzag every 1.0 s | 72% | 27% | 12% |
| random direction changes | 96% | 57% | 38% |
| any dash | 0% | 0% | 0% |
