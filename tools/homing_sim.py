"""Monte-carlo sim of the homing bolt vs. a target that moves like the player.

Usage:
  python3 tools/homing_sim.py                      # the old (pre-rule) bolt, for reference
  python3 tools/homing_sim.py "speed=70,a_max=70,lag=0.25,blind=0.15,give_up=60,radius=0.22,max_lead=0.6"
Keys: speed, a_max (sideways accel), lag (tracking_lag), blind (commit_time), give_up (deg),
radius (bolt), max_lead (max_lead_time), spread (launch scatter deg, default 7),
launch_lead (1 = fire at predicted intercept, default 1). See docs/homing.md.

2D top-down (altitude doesn't matter for dodging). The target moves like the player:
its run/sprint speeds, acceleration, sprint delay and dash are read from scripts/player.gd,
so the sim follows any change to the player's movement.
"""
import math, os, random, re, sys

DT = 1 / 120


def _player_exports():
    """The numeric @export defaults in scripts/player.gd."""
    path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "scripts", "player.gd")
    with open(path) as f:
        return {m[1]: float(m[2]) for m in
                re.finditer(r"@export var (\w+) := (-?[\d.]+)", f.read())}


_P = _player_exports()
RUN, SPRINT, ACCEL = _P["run_speed"], _P["sprint_speed"], _P["ground_accel"]
DASH_V, DASH_T, SPRINT_DELAY = _P["dash_speed"], _P["dash_duration"], _P["sprint_delay"]
TARGET_R = 0.6  # dummy / player capsule radius


def v_add(a, b): return (a[0] + b[0], a[1] + b[1])
def v_sub(a, b): return (a[0] - b[0], a[1] - b[1])
def v_mul(a, s): return (a[0] * s, a[1] * s)
def v_len(a): return math.hypot(a[0], a[1])
def v_norm(a):
    l = v_len(a)
    return (a[0] / l, a[1] / l) if l > 1e-9 else (0.0, 0.0)
def v_rot(a, ang):
    c, s = math.cos(ang), math.sin(ang)
    return (a[0] * c - a[1] * s, a[0] * s + a[1] * c)
def move_toward(v, target, maxd):
    d = v_sub(target, v)
    l = v_len(d)
    return target if l <= maxd else v_add(v, v_mul(d, maxd / l))


def intercept(shooter, speed, p, u):
    """Point where a projectile at `speed` meets a target at p moving with constant u."""
    r = v_sub(p, shooter)
    a = u[0] ** 2 + u[1] ** 2 - speed ** 2
    b = 2 * (r[0] * u[0] + r[1] * u[1])
    c = r[0] ** 2 + r[1] ** 2
    t = None
    if abs(a) < 1e-9:
        t = -c / b if abs(b) > 1e-9 else None
    else:
        disc = b * b - 4 * a * c
        if disc >= 0:
            ts = [x for x in ((-b - math.sqrt(disc)) / (2 * a), (-b + math.sqrt(disc)) / (2 * a)) if x > 0]
            t = min(ts) if ts else None
    return v_add(p, v_mul(u, t)) if t else p


class Target:
    """Moves like the player. `plan(t, tgo)` returns (wish_dir, dash_now)."""
    def __init__(self, pos, plan):
        self.p, self.v, self.plan = pos, (0.0, 0.0), plan
        self.move_t, self.dash_t, self.dashed = 0.0, 0.0, False
        self.dash_dir = (0.0, 0.0)

    def step(self, t, tgo):
        wish, dash = self.plan(self, t, tgo)
        if dash and not self.dashed:
            self.dashed = True
            self.dash_t = DASH_T
            self.dash_dir = dash
            self.move_t = SPRINT_DELAY  # out of a dash already sprinting, as in the game
        if self.dash_t > 0:
            self.dash_t -= DT
            self.v = v_mul(self.dash_dir, DASH_V)
        else:
            self.move_t = self.move_t + DT if v_len(wish) > 0 else 0.0
            speed = SPRINT if self.move_t >= SPRINT_DELAY else RUN
            self.v = move_toward(self.v, v_mul(wish, speed), ACCEL * DT)
        self.p = v_add(self.p, v_mul(self.v, DT))


def simulate(params, plan, dist, spread_deg, rng):
    v = params["speed"]
    a_max = params["a_max"]
    omega = a_max / v                           # turn rate follows from lateral accel
    lag = params["lag"]
    blind = params["blind"]
    give_up = math.radians(params["give_up"])
    hit_r = params["radius"] + TARGET_R

    tgt = Target((0.0, dist), plan)
    # Target starts already moving the way its plan wants (as in real fights).
    w0, _ = plan(tgt, 0.0, 99.0)
    tgt.v = v_mul(w0, SPRINT if params.get("warm", True) else 0.0)
    tgt.move_t = 1.0
    b = (0.0, 0.0)
    # Fired at the predicted intercept point (or the current position), plus scatter.
    aim0 = intercept(b, v, tgt.p, tgt.v) if params.get("launch_lead", 1) else tgt.p
    d = v_rot(v_norm(v_sub(aim0, b)), math.radians(rng.uniform(-spread_deg, spread_deg)))
    bv = v_mul(d, v)
    est = tgt.v                                  # seeker's estimate of target velocity
    homing, committed = True, False
    t = 0.0
    while t < 3.0:
        rel = v_sub(tgt.p, b)
        dist_now = v_len(rel)
        tgo = dist_now / v
        # Seeker: velocity estimate lags behind reality.
        k = 1.0 - math.exp(-DT / lag) if lag > 0 else 1.0
        est = v_add(est, v_mul(v_sub(tgt.v, est), k))
        if homing and t >= 0.05 and not committed:
            if tgo < blind:
                committed = True                 # too close: flies straight from here
            else:
                aim = v_add(tgt.p, v_mul(est, min(tgo, params.get("max_lead", 99.0))))
                want = v_norm(v_sub(aim, b))
                cur = v_norm(bv)
                ang = math.atan2(cur[0] * want[1] - cur[1] * want[0],
                                 cur[0] * want[0] + cur[1] * want[1])
                if abs(ang) > give_up:
                    homing = False
                else:
                    stepa = max(-omega * DT, min(omega * DT, ang))
                    bv = v_mul(v_rot(cur, stepa), v)
        tgt.step(t, tgo)
        nb = v_add(b, v_mul(bv, DT))
        # Swept hit test: closest approach of the segment b->nb to the target.
        seg = v_sub(nb, b)
        f = max(0.0, min(1.0, ((tgt.p[0] - b[0]) * seg[0] + (tgt.p[1] - b[1]) * seg[1])
                         / max(1e-9, seg[0] ** 2 + seg[1] ** 2)))
        closest = v_add(b, v_mul(seg, f))
        if v_len(v_sub(tgt.p, closest)) < hit_r:
            return True
        b = nb
        t += DT
    return False


# --- Target behaviours -------------------------------------------------------------
def stand(s, t, tgo): return ((0.0, 0.0), None)
def run_perp(s, t, tgo): return ((1.0, 0.0), None)
def run_diag(s, t, tgo): return (v_norm((1.0, 1.0)), None)

def zigzag(period):
    def plan(s, t, tgo):
        if not hasattr(s, "ph"): s.ph = random.random() * period
        side = 1.0 if int((t + s.ph) / period) % 2 == 0 else -1.0
        return ((side, 0.0), None)
    return plan

def wander(s, t, tgo):
    # Random direction changes every 0.3-1.0 s: an unpredictable but dash-free player.
    if not hasattr(s, "next"):
        s.next, s.dir = 0.0, (1.0, 0.0)
    if t >= s.next:
        s.next = t + random.uniform(0.3, 1.0)
        s.dir = v_rot((1.0, 0.0), random.uniform(0, 2 * math.pi))
    return (s.dir, None)

def dash_at(react, juke=False):
    # Running sideways; dashes the other way when the bolt is `react` seconds out,
    # then keeps running that new way (or, if juke, turns back to the original way).
    def plan(s, t, tgo):
        if s.dashed:
            return ((1.0, 0.0) if juke else (-1.0, 0.0), None)
        return ((1.0, 0.0), (-1.0, 0.0) if tgo <= react else None)
    return plan

BEHAVIOURS = [
    ("stand", stand),
    ("sprint diagonal", run_diag),
    ("sprint sideways", run_perp),
    ("zigzag 1.0s", zigzag(1.0)),
    ("zigzag 0.5s", zigzag(0.5)),
    ("random moves", wander),
    ("dash @0.25s", dash_at(0.25)),
    ("dash @0.5s", dash_at(0.5)),
    ("dash @1.0s", dash_at(1.0)),
    ("dash+juke @1.0s", dash_at(1.0, True)),
]


def table(name, params, dists=(30, 60, 100, 140), n=400, spread=7.0):
    rng = random.Random(1)
    random.seed(2)
    print(f"\n{name}: " + ", ".join(f"{k}={v}" for k, v in params.items()))
    print(f"  target: run {RUN:g}, sprint {SPRINT:g}, accel {ACCEL:g}, dash {DASH_V:g} m/s "
          f"for {DASH_T:g} s")
    print(f"{'':18}" + "".join(f"{d:>7}m" for d in dists))
    for label, plan in BEHAVIOURS:
        row = []
        for d in dists:
            hits = sum(simulate(params, plan, d, spread, rng) for _ in range(n))
            row.append(f"{100 * hits / n:>7.0f}%")
        print(f"{label:18}" + "".join(row))


if __name__ == "__main__":
    # Current game values: turn_rate 220 deg/s at 70 m/s (a = 70 * 3.84 = 269 m/s^2), perfect lead.
    if not sys.argv[1:]: table("CURRENT basic", dict(speed=70, a_max=269, lag=0.0, blind=0.0, give_up=100, radius=0.22))
    if not sys.argv[1:]: table("CURRENT charged", dict(speed=130, a_max=363, lag=0.0, blind=0.0, give_up=100, radius=0.9), spread=0)
    for arg in sys.argv[1:]:
        p = dict(kv.split("=") for kv in arg.split(","))
        p = {k: float(v) for k, v in p.items()}
        spread = p.pop("spread", 7.0)
        table("TRY", p, spread=spread)
