"""Martian boss v2 — high-detail organic SDF sculpt -> marching cubes -> skinned .glb
Units metres, +Y up, faces +Z. ~2.4 m tall.
usage: python build_boss.py [voxel_size=0.007] [out_prefix=martian_boss]
Writes <prefix>.glb (hero detail) and <prefix>_game.glb (lighter LOD).
"""
import json, struct, sys, time
import numpy as np
from skimage.measure import marching_cubes
from scipy.ndimage import map_coordinates

RES = float(sys.argv[1]) if len(sys.argv) > 1 else 0.0055
PREFIX = sys.argv[2] if len(sys.argv) > 2 else "martian_boss"
T0 = time.time()

LO = np.array([-0.85, -0.03, -0.42], np.float32)
HI = np.array([0.85, 2.52, 0.40], np.float32)
SHAPE = (np.ceil((HI - LO) / RES).astype(int) + 1)
xs, ys, zs = [LO[i] + np.arange(SHAPE[i], dtype=np.float32) * RES for i in range(3)]
FAR = np.float32(0.25)
PAD = 0.06  # extra evaluation margin so the exterior field (used for AO) isn't clipped
D = np.full(SHAPE, FAR, np.float32)      # body field
BONE = np.full(SHAPE, FAR, np.float32)   # bone parts (for colour)
VEIN = np.full(SHAPE, FAR, np.float32)   # veins (for colour)
ROCK = np.full(SHAPE, FAR, np.float32)   # martian crust plates
NOD = np.full(SHAPE, FAR, np.float32)    # hematite nodules
ROOT = np.full(SHAPE, FAR, np.float32)   # (unused)
ARM = np.full(SHAPE, FAR, np.float32)    # arm membership (for posing)
HAND = np.full(SHAPE, FAR, np.float32)   # hands (kept lean when bulking)
TAGS = []   # fields that every U() also records into
RS = 1.0    # radius scale for primitives (bulk)
BULGE = 1.0 # muscle-belly scale


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)
print("grid", SHAPE, f"{D.nbytes/1e6:.0f}MB")


def V(*a):
    return np.array(a[0] if len(a) == 1 else a, np.float32)


def region(lo, hi):
    i0 = np.clip(np.floor((lo - LO) / RES).astype(int), 0, SHAPE - 1)
    i1 = np.clip(np.ceil((hi - LO) / RES).astype(int) + 1, 1, SHAPE)
    sl = tuple(slice(a, b) for a, b in zip(i0, i1))
    P = (xs[sl[0]][:, None, None], ys[sl[1]][None, :, None], zs[sl[2]][None, None, :])
    return sl, P


# ------------------------------------------------------------------ primitives -> (lo, hi, fn)
def seg(a, b, ra, rb=None, bulge=0.0, ring=None):
    """tapered capsule; bulge = fusiform muscle belly; ring=(t0,t1,amp,n) growth rings"""
    rb = ra if rb is None else rb
    ra, rb, bulge = ra * RS, rb * RS, bulge * RS * BULGE
    a, b = V(a), V(b)
    ba = b - a
    L2 = float(ba @ ba) + 1e-12

    def f(P):
        px, py, pz = P[0] - a[0], P[1] - a[1], P[2] - a[2]
        h = np.clip((px * ba[0] + py * ba[1] + pz * ba[2]) / L2, 0, 1)
        dx, dy, dz = px - ba[0] * h, py - ba[1] * h, pz - ba[2] * h
        r = ra + (rb - ra) * h
        if bulge:
            r = r + bulge * np.clip(np.sin(np.pi * h), 0, 1) ** 1.3
        if ring is not None:
            t0, t1, amp, n = ring
            r = r * (1 + amp * np.sin(2 * np.pi * n * (t0 + (t1 - t0) * h)))
        return np.sqrt(dx * dx + dy * dy + dz * dz) - r

    m = max(ra, rb) + bulge + 0.01
    return np.minimum(a, b) - m, np.maximum(a, b) + m, f


def ell(c, r):
    c, r = V(c), V(r) * RS

    def f(P):
        k0 = np.sqrt(((P[0] - c[0]) / r[0]) ** 2 + ((P[1] - c[1]) / r[1]) ** 2 + ((P[2] - c[2]) / r[2]) ** 2)
        return (k0 - 1.0) * r.min()

    return c - r.max() - 0.01, c + r.max() + 0.01, f


def chain(pts, r0, r1, ring_amp=0.0, rings=0):
    pts = [V(p) for p in pts]
    n = len(pts) - 1
    segs = []
    for i in range(n):
        ring = (i / n, (i + 1) / n, ring_amp, rings) if ring_amp else None
        segs.append(seg(pts[i], pts[i + 1], r0 + (r1 - r0) * i / n, r0 + (r1 - r0) * (i + 1) / n, ring=ring))
    lo = np.min([s[0] for s in segs], 0)
    hi = np.max([s[1] for s in segs], 0)

    def f(P):
        d = None
        for s in segs:
            e = s[2](P)
            d = e if d is None else np.minimum(d, e)
        return d

    return lo, hi, f


def bez(p0, p1, p2, n=8):
    t = np.linspace(0, 1, n)[:, None]
    return (1 - t) ** 2 * V(p0) + 2 * (1 - t) * t * V(p1) + t ** 2 * V(p2)


def smin(a, b, k):
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0, 1)
    return b + (a - b) * h - k * h * (1 - h)


# ------------------------------------------------------------------ field ops
def U(prim, k=0.03, tag=None):
    lo, hi, f = prim
    sl, P = region(lo - k - PAD, hi + k + PAD)
    d = f(P)
    D[sl] = smin(D[sl], d, k)
    if tag is not None:
        tag[sl] = np.minimum(tag[sl], d)
    for tg in TAGS:
        tg[sl] = np.minimum(tg[sl], d)


def S(prim, k=0.01):
    lo, hi, f = prim
    sl, P = region(lo - k - PAD, hi + k + PAD)
    D[sl] = -smin(-D[sl], f(P), k)


BONEQ = []


def UB(prim, k=0.015):
    # bone is applied after the bulking pass so spikes/claws stay crisp; remember the active tags
    BONEQ.append((prim, k, list(TAGS)))


def sample(F, pts, lo=LO, res=RES):
    return map_coordinates(F, ((pts - lo) / res).T, order=1, mode="nearest")


def grad(F, pts, lo=LO, res=RES):
    e = np.eye(3, dtype=np.float32) * res
    g = np.stack([sample(F, pts + e[i], lo, res) - sample(F, pts - e[i], lo, res) for i in range(3)], 1)
    return g / (np.linalg.norm(g, axis=1, keepdims=True) + 1e-9)


def project(pts, offset=0.0, iters=8):
    p = np.array(pts, np.float32)
    for _ in range(iters):
        p = p - (sample(D, p) - offset)[:, None] * grad(D, p)
    return p


def wrinkles(c, axis, sigma, wl, amp):
    c, axis = V(c), V(axis) / np.linalg.norm(axis)
    sl, P = region(c - 2.5 * sigma, c + 2.5 * sigma)
    px, py, pz = P[0] - c[0], P[1] - c[1], P[2] - c[2]
    along = px * axis[0] + py * axis[1] + pz * axis[2]
    r2 = px * px + py * py + pz * pz
    D[sl] = D[sl] + amp * np.sin(2 * np.pi * along / wl) * np.exp(-r2 / sigma ** 2)


rng = np.random.default_rng(42)


def ortho(axis):
    axis = axis / np.linalg.norm(axis)
    u = np.cross(axis, [0, 0, 1.0])
    if np.linalg.norm(u) < 1e-3:
        u = np.cross(axis, [1.0, 0, 0])
    u /= np.linalg.norm(u)
    return u, np.cross(axis, u)


def surface_path(a, b, theta0, drift=0.22, n=22, t0=0.05, t1=0.95, reach=0.12):
    a, b = V(a), V(b)
    ax = b - a
    u, w = ortho(ax)
    th = theta0 + np.cumsum(rng.normal(0, drift, n))
    t = np.linspace(t0, t1, n)
    axis_pts = a + np.outer(t, ax)
    pts = axis_pts + reach * (np.outer(np.cos(th), u) + np.outer(np.sin(th), w))
    pp = project(pts)
    # reject points that landed on a different limb (too far from this limb's axis)
    dist = np.linalg.norm(np.cross(pp - a, ax / np.linalg.norm(ax)), axis=1)
    return pp, th, t, dist


def clean(pts, guide, maxmove=0.09, maxgap=0.035):
    ok = np.linalg.norm(pts - guide, axis=1) < maxmove
    runs, cur = [], []
    for i, p in enumerate(pts):
        if ok[i] and (not cur or np.linalg.norm(p - cur[-1]) < maxgap):
            cur.append(p)
        else:
            if len(cur) >= 4:
                runs.append(np.array(cur))
            cur = [p] if ok[i] else []
    if len(cur) >= 4:
        runs.append(np.array(cur))
    return runs


def vein(pts, r=0.0055, k=0.007, taper=0.55, guide=None):
    runs = [pts] if guide is None else clean(pts, guide)
    for run in runs:
        U(chain(run, r, r * taper), k, VEIN)


def limb_veins(a, b, n, r=0.0055, thetas=None, branches=True):
    for i in range(n):
        th0 = thetas[i] if thetas is not None else rng.uniform(0, 2 * np.pi)
        pts, th, t, dist = surface_path(a, b, th0)
        lim = np.median(dist) * 1.6 + 0.01
        guide = np.where((dist < lim)[:, None], pts, pts + 10)
        vein(pts, r, guide=guide)
        if branches and rng.random() < 0.8:
            j = rng.integers(4, len(pts) - 8)
            a_, b_ = V(a), V(b)
            ax = b_ - a_
            u, w = ortho(ax)
            th2 = th[j] + np.linspace(0, rng.choice([-1, 1]) * 0.9, 8)
            tt = t[j] + np.linspace(0, 0.25, 8)
            bp = a_ + np.outer(tt, ax) + 0.12 * (np.outer(np.cos(th2), u) + np.outer(np.sin(th2), w))
            pb = project(bp)
            db = np.linalg.norm(np.cross(pb - a_, ax / np.linalg.norm(ax)), axis=1)
            vein(pb, r * 0.7, taper=0.4, guide=np.where((db < lim)[:, None], pb, pb + 10))


def groove(pts, r=0.006, k=0.01):
    # wide, shallow, soft valley: tube of radius 1.8r centred 0.9r above the skin -> depth ~0.9r
    R = r * 1.8
    S(chain(project(pts, R * 0.5), R, R * 0.8), k)


# ================================================================== SCULPT — primary forms
# torso
U(ell((0, 1.70, 0.01), (0.255, 0.255, 0.185)))                     # barrel rib cage
U(ell((0, 1.80, 0.03), (0.24, 0.13, 0.16)), 0.06)                  # upper chest mass
U(seg((0, 1.55, 0.0), (0, 1.32, 0.0), 0.128, 0.108), 0.09)         # tapered V waist (reference)
U(ell((0, 1.18, -0.01), (0.175, 0.12, 0.125)), 0.06)               # pelvis
U(ell((0, 1.10, 0.035), (0.055, 0.08, 0.042)), 0.045)              # groin plate
U(seg((0, 1.86, -0.02), (0, 2.07, 0.05), 0.085, 0.07), 0.06)       # bull neck
U(seg((0, 1.92, -0.07), (0, 2.16, -0.08), 0.085, 0.08), 0.07)      # back of neck
for s in (-1, 1):
    U(seg((s * 0.03, 2.0, -0.06), (s * 0.30, 1.88, -0.03), 0.085, 0.06), 0.07)    # massive trapezius
    U(seg((s * 0.06, 1.98, -0.11), (s * 0.20, 1.70, -0.15), 0.07, 0.04), 0.06)    # trap slope down the back

# head
U(ell((0, 2.27, -0.03), (0.118, 0.122, 0.158)), 0.05)              # cranium
U(ell((0, 2.31, -0.12), (0.098, 0.088, 0.118)), 0.08)              # rear dome
U(ell((0, 2.17, 0.08), (0.074, 0.098, 0.072)), 0.05)               # face
U(ell((0, 2.065, 0.108), (0.04, 0.045, 0.04)), 0.04)               # chin

for s in (-1, 1):
    sh, el, wr = (s * 0.33, 1.82, 0.0), (s * 0.47, 1.42, -0.06), (s * 0.56, 1.04, 0.05)
    hip, kn, hk, ball = (s * 0.15, 1.12, 0.0), (s * 0.22, 0.66, 0.07), (s * 0.25, 0.24, -0.09), (s * 0.27, 0.05, 0.08)
    TAGS.append(ARM)
    U(seg(sh, el, 0.07, 0.055), 0.04)                              # humerus core
    U(seg(el, wr, 0.065, 0.045), 0.04)                             # forearm core (heavy)
    TAGS.pop()
    U(seg(hip, kn, 0.085, 0.06), 0.04)                             # femur core
    U(seg(kn, hk, 0.055, 0.04), 0.035)                             # shin core
    U(seg(hk, ball, 0.04, 0.034), 0.03)                            # metatarsal

print(f"primary {time.time()-T0:.1f}s")

# ================================================================== SECONDARY — muscles & anatomy
BULGE = 1.45
RS = 1.2
# chest
for s in (-1, 1):
    U(ell((s * 0.11, 1.79, 0.09), (0.125, 0.075, 0.07)), 0.035)                       # pectoral (slab)
    U(seg((s * 0.03, 1.885, 0.085), (s * 0.27, 1.905, 0.02), 0.015, 0.013), 0.02)      # clavicle
    U(seg((s * 0.25, 1.90, 0.07), (s * 0.025, 1.60, 0.135), 0.022, 0.012, bulge=0.006), 0.03)  # V chest plate ridge
    U(seg((s * 0.21, 1.86, 0.10), (s * 0.03, 1.66, 0.14), 0.016, 0.01), 0.03)        # inner V layer
    U(seg((s * 0.03, 1.705, 0.15), (s * 0.20, 1.715, 0.11), 0.012, 0.009), 0.025)    # under-pec shelf
    for i in range(4):                                                                 # serratus
        yy = 1.74 - 0.055 * i
        U(seg((s * 0.165, yy, 0.085), (s * 0.225, yy + 0.02, -0.01), 0.017, 0.011, bulge=0.004), 0.02)
    for i in range(3):                                                                 # side ribs
        yy = 1.64 - 0.06 * i
        U(seg((s * 0.20, yy, 0.03), (s * 0.19, yy - 0.03, -0.09), 0.012), 0.02)
    U(seg((s * 0.17, 1.62, 0.02), (s * 0.12, 1.26, 0.02), 0.05, 0.045, bulge=0.008), 0.05)  # obliques
    U(seg((s * 0.155, 1.26, 0.05), (s * 0.055, 1.11, 0.085), 0.02, 0.012), 0.025)    # iliac / inguinal ridge
    for yy in (1.60, 1.515, 1.43):                                               # abs
        U(ell((s * 0.044, yy, 0.083), (0.042, 0.037, 0.03)), 0.02)
    # back
    U(ell((s * 0.13, 1.78, -0.135), (0.085, 0.10, 0.035)), 0.03)                      # scapula
    U(seg((s * 0.20, 1.76, -0.07), (s * 0.10, 1.36, -0.085), 0.045, 0.03, bulge=0.02), 0.04)  # lats
    U(ell((s * 0.085, 1.16, -0.085), (0.08, 0.085, 0.055)), 0.04)                       # glute
# spine + small dorsal spikes
for i, yy in enumerate(np.linspace(1.32, 1.84, 7)):
    zz = -0.135 - 0.05 * np.sin((yy - 1.2) * 3.2)
    w = 0.06 + 0.035 * np.sin((yy - 1.25) * 4.5)                          # wider at the mid back
    for s in (-1, 1):
        U(ell((s * (0.05 + w * 0.5), yy, zz), (w, 0.038, 0.036)), 0.022)  # ribbed back segments
for s in (-1, 1):
    U(ell((s * 0.07, 1.24, -0.135), (0.06, 0.05, 0.04)), 0.03)              # sacral bulges

# head detail (normal size — a smaller head makes the body read bigger)
RS = 1.0
for s in (-1, 1):
    U(ell((s * 0.062, 2.238, 0.108), (0.034, 0.02, 0.03)), 0.025)                     # brow
    U(seg((s * 0.055, 2.19, 0.12), (s * 0.105, 2.205, 0.02), 0.012, 0.008), 0.02)     # cheekbone
    U(seg((s * 0.075, 2.165, 0.075), (s * 0.05, 2.03, 0.118), 0.022, 0.011), 0.018)   # mandible plate
    U(seg((s * 0.07, 2.12, -0.045), (s * 0.022, 1.87, 0.085), 0.014, 0.011, bulge=0.005), 0.03)  # neck tendon (SCM)
    U(seg((s * 0.05, 2.05, -0.06), (s * 0.18, 1.92, -0.04), 0.022, 0.018), 0.03)      # rear neck cords

# shoulders, arms, hands
RS, BULGE = 1.2, 1.3
TAGS.append(ARM)
for s in (-1, 1):
    sh, el, wr = V(s * 0.33, 1.82, 0.0), V(s * 0.47, 1.42, -0.06), V(s * 0.56, 1.04, 0.05)
    # deltoid, 3 heads
    U(seg((s * 0.27, 1.89, 0.06), (s * 0.38, 1.69, 0.035), 0.028, 0.015, bulge=0.03), 0.025)
    U(seg((s * 0.34, 1.91, 0.0), (s * 0.405, 1.69, 0.0), 0.03, 0.015, bulge=0.032), 0.025)
    U(seg((s * 0.29, 1.89, -0.075), (s * 0.39, 1.69, -0.045), 0.028, 0.015, bulge=0.03), 0.025)
    # carapace: layered plates (not bulked — keeps the shoulder silhouette rounded)
    RS = 1.0
    U(ell((s * 0.335, 1.905, -0.03), (0.12, 0.055, 0.11)), 0.025)
    U(ell((s * 0.40, 1.85, -0.02), (0.08, 0.065, 0.10)), 0.018)
    U(ell((s * 0.43, 1.79, -0.015), (0.055, 0.055, 0.085)), 0.015)
    RS = 1.2
    # horns (ringed) and spikes
    UB(chain(bez((s * 0.30, 1.92, -0.05), (s * 0.55, 2.05, -0.08), (s * 0.45, 2.40, -0.02), 14), 0.05, 0.003, 0.07, 11), 0.02)
    UB(chain(bez((s * 0.43, 1.86, -0.02), (s * 0.54, 1.90, -0.03), (s * 0.575, 1.975, -0.02), 7), 0.022, 0.002, 0.08, 5), 0.013)
    UB(chain(bez((s * 0.38, 1.80, 0.06), (s * 0.46, 1.80, 0.12), (s * 0.48, 1.84, 0.15), 6), 0.016, 0.002, 0.08, 4), 0.01)
    UB(chain(bez((s * 0.24, 1.93, -0.09), (s * 0.27, 1.99, -0.15), (s * 0.25, 2.05, -0.18), 6), 0.017, 0.002, 0.08, 4), 0.01)
    # upper arm
    U(seg((s * 0.37, 1.76, 0.03), (s * 0.455, 1.47, 0.005), 0.024, 0.016, bulge=0.03), 0.02)   # biceps
    U(seg((s * 0.385, 1.80, -0.06), (s * 0.465, 1.48, -0.09), 0.024, 0.017, bulge=0.034), 0.02)  # triceps long
    U(seg((s * 0.40, 1.78, -0.03), (s * 0.47, 1.50, -0.07), 0.02, 0.015, bulge=0.022), 0.02)    # triceps lateral
    U(ell(el + V(0, 0.0, -0.035), (0.03, 0.03, 0.025)), 0.02)                                     # elbow knob
    UB(chain(bez(el + V(0, 0.01, -0.04), el + V(s * 0.03, 0.0, -0.13), el + V(s * 0.06, 0.05, -0.19), 7), 0.024, 0.002, 0.09, 5), 0.012)
    # forearm
    U(seg((s * 0.455, 1.50, -0.02), (s * 0.55, 1.12, 0.065), 0.02, 0.013, bulge=0.026), 0.018)  # brachioradialis
    U(seg((s * 0.465, 1.41, -0.085), (s * 0.54, 1.10, 0.005), 0.019, 0.012, bulge=0.022), 0.018)  # flexors
    U(seg((s * 0.495, 1.43, -0.045), (s * 0.575, 1.10, 0.035), 0.016, 0.011, bulge=0.018), 0.018)  # extensors
    for t in (0.35, 0.55):                                                                        # forearm spines
        p = el + (wr - el) * t + V(s * 0.03, 0, -0.03)
        UB(chain(bez(p, p + V(s * 0.03, 0.0, -0.025), p + V(s * 0.045, 0.03, -0.04), 5), 0.012, 0.001, 0.1, 3), 0.008)
    # hand (big, but kept lean so fingers stay sharp)
    RS = 1.25
    TAGS.append(HAND)
    palm = V(s * 0.585, 0.97, 0.065)
    U(ell(palm, (0.033, 0.058, 0.048)), 0.025)
    U(seg(wr, palm + V(0, 0.03, 0), 0.03, 0.03), 0.02)
    for j, (dz, spread, ln) in enumerate([(0.05, 0.0, 1.0), (0.015, 0.012, 1.12), (-0.02, 0.022, 1.02), (0.06, -0.05, 0.6)]):
        base = palm + V(s * 0.01, -0.045, dz)
        if j == 3:
            pts = bez(base, base + V(-s * 0.03, -0.05, 0.06) * ln, base + V(-s * 0.05, -0.13, 0.08) * ln, 7)
        else:
            pts = bez(base, base + V(s * spread, -0.14, 0.03 * dz / 0.05) * ln, base + V(s * (spread + 0.005), -0.27, 0.05) * ln, 7)
        U(chain(pts, 0.016, 0.01), 0.012)
        for q in (1, 3, 5):                                                                         # knuckles
            U(ell(pts[q], (0.0145, 0.011, 0.0145)), 0.008)
        tip = pts[-1]
        UB(chain(bez(tip, tip + V(0, -0.06, 0.025), tip + V(0, -0.10, 0.07), 6), 0.0115, 0.0008), 0.005)
    TAGS.pop()
    RS = 1.2
TAGS.pop()
RS, BULGE = 1.1, 1.25

# legs, feet
for s in (-1, 1):
    hip, kn, hk, ball = V(s * 0.15, 1.12, 0.0), V(s * 0.22, 0.66, 0.07), V(s * 0.25, 0.24, -0.09), V(s * 0.27, 0.05, 0.08)
    U(seg((s * 0.165, 1.06, 0.065), (s * 0.215, 0.72, 0.10), 0.03, 0.02, bulge=0.034), 0.025)   # rectus femoris
    U(seg((s * 0.215, 1.06, 0.0), (s * 0.25, 0.72, 0.055), 0.03, 0.02, bulge=0.034), 0.025)     # vastus lateralis
    U(seg((s * 0.13, 0.92, 0.04), (s * 0.185, 0.70, 0.085), 0.024, 0.02, bulge=0.03), 0.025)   # vastus medialis
    U(seg((s * 0.135, 1.08, -0.06), (s * 0.21, 0.71, -0.02), 0.03, 0.02, bulge=0.03), 0.025)   # hamstrings
    U(seg((s * 0.10, 1.03, 0.05), (s * 0.13, 0.80, 0.06), 0.022, 0.018, bulge=0.012), 0.025)   # adductors
    U(ell(kn + V(0, 0.01, 0.035), (0.038, 0.045, 0.028)), 0.02)                                 # kneecap
    UB(chain(bez(kn + V(s * 0.03, 0.0, 0.0), kn + V(s * 0.07, 0.02, -0.01), kn + V(s * 0.09, 0.06, -0.02), 5), 0.013, 0.001, 0.1, 3), 0.008)
    U(seg((s * 0.205, 0.62, -0.005), (s * 0.245, 0.36, -0.085), 0.022, 0.016, bulge=0.034), 0.02)  # gastroc medial
    U(seg((s * 0.245, 0.62, 0.0), (s * 0.27, 0.38, -0.075), 0.019, 0.014, bulge=0.028), 0.02)     # gastroc lateral
    U(seg((s * 0.225, 0.62, 0.10), (s * 0.255, 0.30, -0.025), 0.013, 0.01), 0.02)                  # shin ridge
    U(seg((s * 0.25, 0.40, -0.11), hk + V(0, -0.01, -0.035), 0.012, 0.016), 0.02)                  # achilles
    UB(chain(bez(hk + V(0, 0.0, -0.03), hk + V(0, -0.04, -0.09), hk + V(0, -0.12, -0.12), 6), 0.022, 0.002, 0.09, 4), 0.012)  # hock spur
    for dx in (-0.012, 0.012):                                                                     # metatarsal tendons
        U(seg(hk + V(s * dx, 0, 0.03), ball + V(s * dx, 0.02, 0.02), 0.008), 0.012)
    for ang in (-0.45, 0.0, 0.45):
        dirv = V(np.sin(ang) * s * 0.9, 0, np.cos(ang))
        b1 = ball + dirv * 0.09 + V(0, -0.012, 0)
        b2 = ball + dirv * 0.17 + V(0, -0.02, 0)
        U(chain([ball, b1, b2], 0.029, 0.016), 0.018)
        U(ell(b1 + V(0, 0.006, 0), (0.024, 0.02, 0.024)), 0.01)
        UB(chain(bez(b2, b2 + dirv * 0.045, b2 + dirv * 0.075 + V(0, -0.032, 0), 6), 0.014, 0.001), 0.007)
    UB(chain(bez(ball + V(0, -0.01, -0.03), ball + V(0, -0.02, -0.09), ball + V(0, -0.045, -0.125), 6), 0.016, 0.0015), 0.009)

RS, BULGE = 1.0, 1.0

# ---- bulk: inflate the whole body (not head, hands, bone tips) so it reads heavy
for i0 in range(0, SHAPE[0], 32):
    sl = slice(i0, i0 + 32)
    Y = ys[None, :, None]
    head = smoothstep(1.98, 2.12, Y)
    feet = smoothstep(0.16, 0.06, Y)
    hand = np.clip(1 - HAND[sl] / 0.03, 0, 1)
    T = 0.02 * (1 - head) * (1 - 0.7 * feet) * (1 - 0.85 * hand)
    D[sl] -= T
for prim, k, tags in BONEQ:
    saved = TAGS[:]
    TAGS[:] = tags
    U(prim, k, BONE)
    TAGS[:] = saved
print(f"secondary {time.time()-T0:.1f}s")

# ================================================================== CARVING (subtract)
for s in (-1, 1):
    S(ell((s * 0.052, 2.205, 0.135), (0.031, 0.018, 0.026)), 0.01)               # eye sockets
    S(ell((s * 0.013, 2.158, 0.158), (0.0045, 0.014, 0.012)), 0.004)             # nasal slits
S(ell((0, 2.098, 0.148), (0.028, 0.0045, 0.03)), 0.006)                          # mouth slit

# ================================================================== TERTIARY — surface-hugging detail
# muscle separation grooves
groove(bez((0, 1.66, 0.14), (0, 1.48, 0.14), (0, 1.25, 0.12), 14), 0.0065)       # linea alba
groove(bez((0, 1.92, -0.25), (0, 1.60, -0.26), (0, 1.22, -0.17), 24), 0.013)      # deep spine groove (reference)
# reference V chest plate, sculpted on the final skin: twin raised ridges from the shoulders to the sternum
VLINES = []
for s in (-1, 1):
    for (a_, b_, c_), r_ in [(((s * 0.27, 1.93, 0.15), (s * 0.15, 1.78, 0.30), (s * 0.02, 1.58, 0.25)), 0.018),
                             (((s * 0.22, 1.90, 0.18), (s * 0.12, 1.78, 0.30), (s * 0.03, 1.64, 0.26)), 0.012)]:
        pts = project(bez(a_, b_, c_, 20), -r_ * 0.35)
        U(chain(pts, r_, r_ * 0.6), 0.02)
        VLINES.append(pts)
    shelf = project(bez((s * 0.03, 1.70, 0.3), (s * 0.12, 1.69, 0.3), (s * 0.21, 1.72, 0.25), 12), -0.004)
    U(chain(shelf, 0.011, 0.008), 0.015)                                                 # under-pec shelf
VLINES = np.concatenate(VLINES)
for yy in (1.557, 1.473):
    groove(bez((-0.075, yy, 0.12), (0, yy - 0.005, 0.13), (0.075, yy, 0.12), 9), 0.005)
groove(bez((0, 2.24, 0.14), (0, 2.42, -0.02), (0, 2.30, -0.22), 18), 0.0055)     # skull mid-groove
for s in (-1, 1):
    groove(bez((s * 0.04, 1.73, 0.14), (s * 0.12, 1.72, 0.13), (s * 0.21, 1.78, 0.08), 10), 0.006)  # pec lower edge
    groove(bez((s * 0.25, 1.86, 0.10), (s * 0.29, 1.78, 0.10), (s * 0.30, 1.70, 0.08), 8), 0.006)  # delto-pec
    groove(bez((s * 0.43, 1.70, 0.08), (s * 0.45, 1.58, 0.05), (s * 0.46, 1.48, 0.02), 9), 0.005)  # bicep/tricep
    groove(bez((s * 0.52, 1.36, 0.06), (s * 0.55, 1.24, 0.08), (s * 0.57, 1.12, 0.08), 9), 0.0045)  # forearm
    groove(bez((s * 0.22, 1.02, 0.12), (s * 0.20, 0.88, 0.13), (s * 0.18, 0.74, 0.12), 10), 0.006)  # thigh
    groove(bez((s * 0.25, 0.58, 0.03), (s * 0.27, 0.46, -0.02), (s * 0.27, 0.36, -0.07), 8), 0.005)  # calf split
    groove(bez((s * 0.10, 1.85, -0.17), (s * 0.18, 1.75, -0.17), (s * 0.20, 1.62, -0.13), 9), 0.0055)  # scapula edge
    # skull crests (raised)
    U(chain(project(bez((s * 0.045, 2.25, 0.125), (s * 0.075, 2.41, -0.02), (s * 0.05, 2.33, -0.21), 18)), 0.007, 0.004), 0.008)
    U(chain(project(bez((s * 0.105, 2.22, 0.03), (s * 0.125, 2.30, -0.06), (s * 0.09, 2.30, -0.18), 12)), 0.005, 0.003), 0.006)

# wrinkles / skin folds
for s in (-1, 1):
    wrinkles((s * 0.47, 1.42, 0.0), (0.35, -0.94, 0.0), 0.05, 0.018, 0.0028)     # elbow crease
    wrinkles((s * 0.22, 0.66, -0.02), (0.1, -1, 0.15), 0.055, 0.02, 0.003)       # back of knee
    wrinkles((s * 0.21, 1.40, 0.0), (0, 1, 0), 0.035, 0.02, 0.002)              # waist side folds
    wrinkles((s * 0.27, 1.75, -0.02), (0.2, 1, 0), 0.04, 0.016, 0.0025)          # armpit
    wrinkles((s * 0.565, 1.02, 0.06), (0.1, -1, 0.1), 0.02, 0.01, 0.0015)        # wrist
    wrinkles((s * 0.26, 0.20, -0.06), (0, -1, 0.5), 0.05, 0.015, 0.0025)         # ankle
wrinkles((0, 1.97, 0.07), (0, 1, 0.2), 0.06, 0.016, 0.003)                       # throat folds
wrinkles((0, 2.06, -0.11), (0, 1, -0.3), 0.06, 0.02, 0.0025)                     # nape

# veins
VT = time.time()
for s in (-1, 1):
    sh, el, wr = V(s * 0.33, 1.82, 0.0), V(s * 0.47, 1.42, -0.06), V(s * 0.56, 1.04, 0.05)
    hip, kn, hk = V(s * 0.15, 1.12, 0.0), V(s * 0.22, 0.66, 0.07), V(s * 0.25, 0.24, -0.09)
    limb_veins(sh + (el - sh) * 0.25, el, 2, 0.0055, thetas=[0.3, 2.2])
    limb_veins(el, wr, 2, 0.006)
    limb_veins(hip + (kn - hip) * 0.2, kn, 2, 0.0055, thetas=[0.4 if s > 0 else 2.7, 1.3 if s > 0 else 1.8])
    limb_veins(kn, hk, 2, 0.005)
    limb_veins(V(s * 0.05, 2.12, 0.0), V(s * 0.08, 1.88, 0.06), 2, 0.0045, branches=False)  # neck
    limb_veins(V(s * 0.06, 2.35, 0.02), V(s * 0.10, 2.20, 0.06), 1, 0.004)                   # temple
    g_ = bez((s * 0.13, 1.30, 0.10), (s * 0.10, 1.20, 0.11), (s * 0.05, 1.12, 0.10), 12)
    vein(project(g_), 0.005, guide=g_)  # lower abdomen
print(f"veins {time.time()-VT:.1f}s")

# skin noise: lumps + fine pebbling + sinew striation (chunked)
for i0 in range(0, SHAPE[0], 32):
    X = xs[i0:i0 + 32][:, None, None]
    Y = ys[None, :, None]
    Z = zs[None, None, :]
    wx = X + 0.03 * np.sin(Y * 21 + Z * 13)
    wy = Y + 0.03 * np.sin(Z * 19 + X * 17)
    n1 = np.sin(wx * 41 + np.sin(wy * 13) * 2) * np.sin(wy * 23 + Z * 29) * np.sin(Z * 37 + wx * 11) * 0.0024
    n2 = np.sin(wx * 140 + np.sin(Z * 47) * 3) * np.sin(wy * 125 + np.sin(wx * 53) * 3) * np.sin(Z * 150 + np.sin(wy * 41) * 3) * 0.0009
    n3 = np.sin((wx * 0.6 + Z * 0.8) * 190 + np.sin(wy * 9) * 6) * 0.00035
    D[i0:i0 + 32] += n1 + n2 + n3

    # fine skin creases: thin branching wrinkle network (sharp valleys of |sin|)
    c1 = (1 - np.abs(np.sin(wx * 52 + np.sin(wy * 31) * 2.2 + np.sin(Z * 43) * 1.5))) ** 8
    c2 = (1 - np.abs(np.sin(wy * 61 + np.sin(Z * 37) * 2.0 + np.sin(wx * 29) * 1.7))) ** 8
    pores = np.sin(X * 330 + np.sin(Y * 90) * 2) * np.sin(Y * 310 + np.sin(Z * 80) * 2) * np.sin(Z * 340 + np.sin(X * 70) * 2)
    D[i0:i0 + 32] += (c1 + c2) * 0.0011 + np.clip(pores, 0.5, 1) * 0.0007

print(f"skin {time.time()-T0:.1f}s")


print(f"sculpt done {time.time()-T0:.1f}s")

# ================================================================== GLOW field (fine grid around head/neck/chest)
GR = RES * 0.55
glo = V(-0.24, 1.40, -0.16)
ghi = V(0.24, 2.30, 0.21)
gshape = np.ceil((ghi - glo) / GR).astype(int) + 1
gxs, gys, gzs = [glo[i] + np.arange(gshape[i], dtype=np.float32) * GR for i in range(3)]
G = np.full(gshape, FAR, np.float32)
GE = np.full(gshape, FAR, np.float32)   # eyes (red)
GJ = np.full(gshape, FAR, np.float32)   # upper jaw (dark red)


def GU(prim, F=None):
    F = G if F is None else F
    lo, hi, f = prim
    i0 = np.clip(np.floor((lo - glo) / GR).astype(int), 0, gshape - 1)
    i1 = np.clip(np.ceil((hi - glo) / GR).astype(int) + 1, 1, gshape)
    sl = tuple(slice(a, b) for a, b in zip(i0, i1))
    P = (gxs[sl[0]][:, None, None], gys[sl[1]][None, :, None], gzs[sl[2]][None, None, :])
    F[sl] = np.minimum(F[sl], f(P))


for s in (-1, 1):
    GU(ell((s * 0.052, 2.205, 0.128), (0.026, 0.012, 0.019)), GE)                         # eyes (red)
    # jaw membranes — following the mandible surface, slightly proud
    for path, r in [(bez((s * 0.072, 2.17, 0.10), (s * 0.098, 2.11, 0.09), (s * 0.072, 2.035, 0.08), 10), 0.011),
                    (bez((s * 0.052, 2.125, 0.125), (s * 0.072, 2.075, 0.115), (s * 0.058, 2.025, 0.098), 8), 0.008),
                    (bez((s * 0.09, 2.14, 0.05), (s * 0.10, 2.08, 0.04), (s * 0.08, 2.01, 0.03), 8), 0.007)]:
        GU(chain(project(path[: max(3, int(len(path) * 0.6))], -0.002), r, r * 0.45))   # shorter strips under the eyes
    # top of the jaw only: dark-red glow along the upper edge of each mandible plate
    GU(chain(project(bez((s * 0.098, 2.165, 0.035), (s * 0.085, 2.15, 0.085), (s * 0.06, 2.125, 0.118), 12), -0.0015), 0.0065, 0.004), GJ)
    # bioluminescent veins on the neck & clavicle, like the reference
    for path in [bez((s * 0.075, 2.10, 0.02), (s * 0.09, 2.00, 0.04), (s * 0.07, 1.92, 0.07), 14),
                 bez((s * 0.10, 2.12, -0.03), (s * 0.13, 2.00, -0.02), (s * 0.18, 1.93, 0.0), 14)]:
        GU(chain(project(path[: max(3, int(len(path) * 0.55))], 0.0015), 0.0042, 0.0018))   # shorter neck veins
    # chest/flank nodes
    for c, r in [((s * 0.11, 1.50, 0.08), 0.008), ((s * 0.19, 1.60, 0.06), 0.006), ((s * 0.205, 1.53, 0.05), 0.005)]:
        p = project(np.array([c]), 0.0)[0]
        GU(ell(p, (r, r * 1.3, r)))

# top centre of the jaw line: joins the two upper-jaw arcs across the front, just above the mouth
GU(chain(project(bez((-0.062, 2.124, 0.116), (0.0, 2.112, 0.165), (0.062, 2.124, 0.116), 16), -0.0015), 0.0055, 0.0055), GJ)
# ================================================================== mesh extraction + colour
GLOW_T = None


def build_mesh(step):
    v, f, _, _ = marching_cubes(D, 0.0, spacing=(RES,) * 3, step_size=step, allow_degenerate=False)
    v = (v + LO).astype(np.float32)
    n = grad(D, v)
    return v, f.astype(np.uint32), n


def colourize(v, n, f, step=1):
    px, py, pz = v.T
    up = n[:, 1]
    # ---- flesh: grey-blue with violet bruising and rusty iron-oxide blotches
    skin = np.array([0.29, 0.31, 0.37])
    col = np.tile(skin, (len(v), 1))
    m1 = 0.5 + 0.5 * np.sin(px * 17 + np.sin(py * 9) * 2) * np.sin(py * 13 + pz * 11) * np.sin(pz * 19 + px * 7)
    m2 = 0.5 + 0.5 * np.sin(px * 61 + np.sin(pz * 23) * 2) * np.sin(py * 57 + np.sin(px * 31) * 2)
    m3 = 0.5 + 0.5 * np.sin(px * 9 + np.sin(py * 5) * 3) * np.sin(py * 7 + np.sin(pz * 6) * 3) * np.sin(pz * 8 + px * 4)
    col = col + np.outer(m1 - 0.5, [0.05, -0.01, 0.05]) + np.outer(m2 - 0.5, [-0.03, -0.03, -0.02])
    # pale skull / chest / carapace
    t = np.clip((py - 2.13) / 0.10, 0, 1)
    col = col * (1 - t[:, None]) + np.array([0.64, 0.63, 0.60]) * t[:, None]
    # pale V chest plate (reference): distance to the sculpted V ridges
    from scipy.spatial import cKDTree
    dv, _ = cKDTree(VLINES).query(v)
    chest = np.exp(-(dv / 0.03) ** 2) * np.clip(n[:, 2] * 3 + 0.3, 0, 1)
    col = col * (1 - 0.8 * chest[:, None]) + np.array([0.64, 0.63, 0.60]) * 0.8 * chest[:, None]
    # ---- curvature
    nb_sum = np.zeros_like(v)
    cnt = np.zeros(len(v))
    for a_, b_ in ((0, 1), (1, 2), (2, 0)):
        np.add.at(nb_sum, f[:, a_], v[f[:, b_]]); np.add.at(cnt, f[:, a_], 1)
        np.add.at(nb_sum, f[:, b_], v[f[:, a_]]); np.add.at(cnt, f[:, b_], 1)
    lap = nb_sum / np.maximum(cnt, 1)[:, None] - v
    curv = np.clip(-(lap * n).sum(1) / (RES * 0.35 * step ** 2), -1, 1)
    cv, cc = np.clip(curv, 0, 1), np.clip(-curv, 0, 1)
    # veins
    vt = np.clip(1 - sample(VEIN, v) / 0.004, 0, 1)
    col = col * (1 - 0.6 * vt[:, None]) + np.array([0.18, 0.17, 0.32]) * 0.6 * vt[:, None]
    # ---- martian crust: rust/ochre/butterscotch with dark basalt; black-red cracks
    rd = sample(ROCK, v)
    rk = np.clip(1 - rd / 0.003, 0, 1)
    r1 = 0.5 + 0.5 * np.sin(px * 37 + np.sin(py * 23) * 3) * np.sin(py * 41 + np.sin(pz * 19) * 3) * np.sin(pz * 33 + np.sin(px * 27) * 3)
    r2 = 0.5 + 0.5 * np.sin(px * 95 + np.sin(pz * 60) * 2) * np.sin(py * 88 + np.sin(px * 55) * 2) * np.sin(pz * 101)
    rock = np.array([0.47, 0.22, 0.12]) * (1 - r1[:, None]) + np.array([0.72, 0.50, 0.30]) * r1[:, None]      # rust <-> butterscotch
    basalt = smoothstep(0.5, 0.75, m1)[:, None] * 0.75
    rock = rock * (1 - basalt) + np.array([0.21, 0.17, 0.16]) * basalt                                        # dark basalt patches
    rock = rock * (0.82 + 0.3 * r2[:, None])                                                                   # speckle
    rock = rock * (1 - 0.6 * cc[:, None]) + np.array([0.10, 0.05, 0.04]) * 0.6 * cc[:, None]  # cracks & crater bowls
    rock = rock + 0.12 * cv[:, None] * np.array([1.0, 0.85, 0.7])                                # chipped edges catch light
    col = col * (1 - rk[:, None]) + rock * rk[:, None]
    # fleshy rust-red where flesh meets crust (inflamed seam)
    seam = np.clip(1 - np.abs(rd - 0.004) / 0.004, 0, 1) * (1 - rk)
    col = col * (1 - 0.5 * seam[:, None]) + np.array([0.45, 0.14, 0.10]) * 0.5 * seam[:, None]
    # ---- mineral roots: dark rust-red, glossier than crust
    ro = np.clip(1 - sample(ROOT, v) / 0.003, 0, 1)
    col = col * (1 - 0.85 * ro[:, None]) + np.array([0.40, 0.14, 0.08]) * 0.85 * ro[:, None]
    # ---- hematite nodules: dark steel-grey with blue sheen
    nk = np.clip(1 - sample(NOD, v) / 0.0015, 0, 1)
    hem = np.array([0.17, 0.17, 0.20]) + np.outer(np.clip(n[:, 2], 0, 1), [0.03, 0.04, 0.08])
    col = col * (1 - nk[:, None]) + hem * nk[:, None]
    # ---- bone: ochre-stained ivory
    bt = np.clip(1 - sample(BONE, v) / 0.008, 0, 1)
    horn = np.array([0.80, 0.77, 0.66]) * (0.75 + 0.25 * m2)[:, None]
    col = col * (1 - bt[:, None]) + horn * bt[:, None]
    # ---- flesh curvature tint (not on minerals)
    fl = (1 - rk) * (1 - nk) * (1 - bt) * (1 - ro)
    col = col + np.outer(cv * fl, [0.09, 0.09, 0.09])
    col = col * (1 - 0.5 * (cc * fl))[:, None] + np.array([0.24, 0.08, 0.08]) * 0.5 * (cc * fl)[:, None]
    # green bleed around glowing parts
    gd = map_coordinates(G, ((v - glo) / GR).T, order=1, mode="constant", cval=1.0)
    gt = np.clip(1 - gd / 0.02, 0, 1) ** 2
    col = col * (1 - 0.5 * gt[:, None]) + np.array([0.55, 0.08, 0.05]) * 0.5 * gt[:, None]
    ed = map_coordinates(GE, ((v - glo) / GR).T, order=1, mode="constant", cval=1.0)
    et = np.clip(1 - ed / 0.018, 0, 1) ** 2
    jd = map_coordinates(GJ, ((v - glo) / GR).T, order=1, mode="constant", cval=1.0)
    jt = np.clip(1 - jd / 0.015, 0, 1) ** 2
    col = col * (1 - 0.5 * jt[:, None]) + np.array([0.30, 0.03, 0.02]) * 0.5 * jt[:, None]
    col = col * (1 - 0.6 * et[:, None]) + np.array([0.55, 0.06, 0.04]) * 0.6 * et[:, None]
    ao1 = np.clip(sample(D, v + n * 0.035) / 0.035, 0, 1) ** 0.8
    ao2 = np.clip(sample(D, v + n * 0.01) / 0.01, 0, 1)
    col = col * (0.40 + 0.60 * ao1 * (0.55 + 0.45 * ao2))[:, None]
    # material ids per vertex: 0 flesh, 1 crust, 2 hematite, 3 bone
    mat = np.zeros(len(v), np.int8)
    mat[rk > 0.5] = 1
    mat[bt > 0.5] = 3
    mat[nk > 0.5] = 2
    return np.clip(col, 0, 1), mat


def glow_mesh(F=None):
    F = G if F is None else F
    v, f, _, _ = marching_cubes(F, 0.0, spacing=(GR,) * 3)
    v = (v + glo).astype(np.float32)
    n = grad(F, v, glo, GR)
    # brighter cores in eyes: vertex colour multiplies emissive in most engines' base; keep for preview
    return v, f.astype(np.uint32), n


# ================================================================== rig: skeleton + skin weights
# Joints in sculpt space (before pose()); side +1 is the model's left (+X). art/enemies/pursuer.gd
# animates these bones by name. Every bone's rest rotation is identity.
def joints():
    out = [("hips", None, (0, 1.18, -0.01)), ("spine", "hips", (0, 1.32, 0)), ("chest", "spine", (0, 1.55, 0)),
           ("neck", "chest", (0, 1.92, -0.01)), ("head", "neck", (0, 2.08, 0.0))]
    for s, x in ((1, "_l"), (-1, "_r")):
        out += [("upper_arm" + x, "chest", (s * 0.33, 1.82, 0.0)), ("forearm" + x, "upper_arm" + x, (s * 0.47, 1.42, -0.06)),
                ("hand" + x, "forearm" + x, (s * 0.56, 1.04, 0.05)),
                ("thigh" + x, "hips", (s * 0.15, 1.12, 0.0)), ("shin" + x, "thigh" + x, (s * 0.22, 0.66, 0.07)),
                ("foot" + x, "shin" + x, (s * 0.25, 0.24, -0.09)), ("toe" + x, "foot" + x, (s * 0.27, 0.05, 0.08))]
    return out


JOINTS = joints()
BONE_ID = {name: i for i, (name, _, _) in enumerate(JOINTS)}


def by_distance(v, segments, soft=0.025):
    """weights over (a, b, radius) segments: the nearest surface wins, blending across joints"""
    d = np.stack([seg(a, b, 0.0)[2](v.T) - r for a, b, r in segments], 1)
    w = np.exp(-(d - d.min(1, keepdims=True)) / soft)
    return w / w.sum(1, keepdims=True)


def skin_weights(v):
    """(joint ids, weights), four per vertex, for vertices in sculpt space"""
    x, y = v[:, 0], v[:, 1]
    at = {name: np.array(p, np.float32) for name, _, p in JOINTS}
    W = np.zeros((len(v), len(JOINTS)), np.float32)
    # trunk: by height
    edges = [smoothstep(a, b, y) for a, b in ((1.22, 1.40), (1.46, 1.64), (1.94, 2.02), (2.05, 2.13))]
    below = 1.0
    for name, e in zip(("hips", "spine", "chest", "neck"), edges):
        W[:, BONE_ID[name]] = below * (1 - e)
        below = below * e
    W[:, BONE_ID["head"]] = below
    # legs take over the trunk below the hips; the groin stays with the pelvis
    leg = smoothstep(1.20, 0.98, y) * smoothstep(0.0, 0.10, np.abs(x) + np.maximum(1.0 - y, 0))
    W *= (1 - leg)[:, None]
    left = smoothstep(-0.04, 0.04, x)
    # arms: whatever the ARM field claims; the shoulder carapace, horns and spikes stay on the chest
    arm = smoothstep(0.065, 0.035, sample(ARM, v))
    girdle = smoothstep(1.72, 1.90, y)
    W *= (1 - arm)[:, None]
    W[:, BONE_ID["chest"]] += arm * girdle
    for s, side, share in ((1, "_l", left), (-1, "_r", 1 - left)):
        hip, kn, hk, ball = (at[n + side] for n in ("thigh", "shin", "foot", "toe"))
        w = by_distance(v, [(hip, kn, 0.10), (kn, hk, 0.065), (hk, ball, 0.045),
                            (ball, ball + V(s * 0.02, -0.03, 0.2), 0.035)])
        for i, n in enumerate(("thigh", "shin", "foot", "toe")):
            W[:, BONE_ID[n + side]] += leg * (1 - arm) * share * w[:, i]
        sh, el, wr = (at[n + side] for n in ("upper_arm", "forearm", "hand"))
        w = by_distance(v, [(sh, el, 0.07), (el, wr, 0.06), (wr, V(s * 0.60, 0.68, 0.12), 0.05)], 0.018)
        for i, n in enumerate(("upper_arm", "forearm", "hand")):
            W[:, BONE_ID[n + side]] += arm * (1 - girdle) * (s * x > 0) * w[:, i]
    ids = np.argsort(-W, 1)[:, :4]
    top = np.take_along_axis(W, ids, 1)
    top = np.round(255 * top / top.sum(1, keepdims=True)).astype(np.int32)
    top[:, 0] += 255 - top.sum(1)  # the heaviest takes the rounding error
    ids[top == 0] = 0
    return ids.astype(np.uint8), top.astype(np.uint8)


def write_glb(path, meshes, joint_pos):
    bin_ = bytearray()
    views, accs, gl_meshes, nodes = [], [], [], []

    def push(arr, target, comp, typ, minmax=False):
        nonlocal bin_
        while len(bin_) % 4:
            bin_ += b"\0"
        data = arr.tobytes()
        views.append({"buffer": 0, "byteOffset": len(bin_), "byteLength": len(data), **({"target": target} if target else {})})
        bin_ += data
        a = {"bufferView": len(views) - 1, "componentType": comp, "count": len(arr), "type": typ}
        if minmax:
            a["min"], a["max"] = arr.min(0).tolist(), arr.max(0).tolist()
        accs.append(a)
        return len(accs) - 1

    for name, Vv, parts, Nn, C, (J, Wt) in meshes:
        attrs = {"POSITION": push(Vv.astype(np.float32), 34962, 5126, "VEC3", True),
                 "NORMAL": push(Nn.astype(np.float32), 34962, 5126, "VEC3")}
        if C is not None:
            c4 = np.concatenate([C, np.ones((len(C), 1))], 1)
            attrs["COLOR_0"] = push((c4 * 255).round().astype(np.uint8), 34962, 5121, "VEC4")
            accs[-1]["normalized"] = True
        attrs["JOINTS_0"] = push(J, 34962, 5121, "VEC4")
        attrs["WEIGHTS_0"] = push(Wt, 34962, 5121, "VEC4")
        accs[-1]["normalized"] = True
        prims = []
        for F, mat in parts:
            if len(F) == 0:
                continue
            prims.append({"attributes": attrs, "indices": push(F.astype(np.uint32).reshape(-1), 34963, 5125, "SCALAR"), "material": mat})
        gl_meshes.append({"name": name, "primitives": prims})
        nodes.append({"name": name, "mesh": len(gl_meshes) - 1, "skin": 0})
    # bone nodes after the mesh nodes, then the root
    first = len(nodes)
    for i, (name, parent, _) in enumerate(JOINTS):
        at = joint_pos[i] - (joint_pos[BONE_ID[parent]] if parent else 0)
        node = {"name": name, "translation": [float(c) for c in at]}
        kids = [first + j for j, (_, p, _) in enumerate(JOINTS) if p == name]
        if kids:
            node["children"] = kids
        nodes.append(node)
    inverse = np.tile(np.eye(4, dtype=np.float32), (len(JOINTS), 1, 1))
    inverse[:, 3, :3] = -joint_pos  # column-major: the translation is the last four's first three
    skin = {"joints": list(range(first, len(nodes))), "skeleton": first,
            "inverseBindMatrices": push(inverse.reshape(len(JOINTS), 16), None, 5126, "MAT4")}
    gltf = {
        "asset": {"version": "2.0", "generator": "martian_boss sdf sculpt v2"},
        "extensionsUsed": ["KHR_materials_emissive_strength"],
        "scene": 0,
        "scenes": [{"name": "MartianBoss", "nodes": [len(nodes)]}],
        "nodes": nodes + [{"name": "MartianBoss", "children": list(range(len(gl_meshes))) + [first]}],
        "skins": [skin],
        "meshes": gl_meshes,
        "materials": [
            {"name": "MartianSkin", "pbrMetallicRoughness": {"baseColorFactor": [1, 1, 1, 1], "metallicFactor": 0.0, "roughnessFactor": 0.42}},
            {"name": "Bone", "pbrMetallicRoughness": {"baseColorFactor": [1, 1, 1, 1], "metallicFactor": 0.0, "roughnessFactor": 0.55}},
            {"name": "MartianEyes", "pbrMetallicRoughness": {"baseColorFactor": [1.0, 0.12, 0.08, 1], "metallicFactor": 0.0, "roughnessFactor": 0.2},
             "emissiveFactor": [1.0, 0.08, 0.04], "extensions": {"KHR_materials_emissive_strength": {"emissiveStrength": 6.0}}},
            {"name": "JawGlow", "pbrMetallicRoughness": {"baseColorFactor": [0.45, 0.04, 0.03, 1], "metallicFactor": 0.0, "roughnessFactor": 0.3},
             "emissiveFactor": [0.55, 0.02, 0.01], "extensions": {"KHR_materials_emissive_strength": {"emissiveStrength": 2.5}}},
            {"name": "MartianGlow", "pbrMetallicRoughness": {"baseColorFactor": [1.0, 0.15, 0.1, 1], "metallicFactor": 0.0, "roughnessFactor": 0.25},
             "emissiveFactor": [1.0, 0.1, 0.05], "extensions": {"KHR_materials_emissive_strength": {"emissiveStrength": 4.0}}},
        ],
        "accessors": accs, "bufferViews": views, "buffers": [{"byteLength": len(bin_)}],
    }
    while len(bin_) % 4:
        bin_ += b"\0"
    js = json.dumps(gltf, separators=(",", ":")).encode()
    js += b" " * ((4 - len(js) % 4) % 4)
    with open(path, "wb") as fh:
        fh.write(struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(js) + 8 + len(bin_)))
        fh.write(struct.pack("<II", len(js), 0x4E4F534A) + js)
        fh.write(struct.pack("<II", len(bin_), 0x004E4942) + bytes(bin_))



SCALE = 1.3   # final size multiplier (~3.1 m tall)


def mesh_normals(v, f):
    fn = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])
    n = np.zeros_like(v)
    for i in range(3):
        np.add.at(n, f[:, i], fn)
    return (n / (np.linalg.norm(n, axis=1, keepdims=True) + 1e-12)).astype(np.float32)


def rot_x(p, pivot, ang):
    q = p - pivot
    c, s_ = np.cos(ang), np.sin(ang)
    y = q[:, 1] * c - q[:, 2] * s_
    z = q[:, 1] * s_ + q[:, 2] * c
    return np.stack([q[:, 0], y, z], 1) + pivot


def pose(v):
    """heroic re-proportioning: broad torso, arms pushed out, smaller head, wide stance, forward hunch, upscale"""
    v = v.astype(np.float64).copy()
    wA = smoothstep(0.075, 0.04, sample(ARM, v.astype(np.float32)))   # solid out past the bulked skin, soft only in the armpit
    x, y, z = v[:, 0].copy(), v[:, 1].copy(), v[:, 2].copy()
    sgn = np.sign(x)
    # torso broadening (chest/shoulders), fading toward pelvis and neck
    bt = smoothstep(1.15, 1.55, y) * (1 - smoothstep(1.97, 2.1, y))
    x_t = x * (1 + 0.16 * bt)
    # chest pushed forward/deeper
    z_t = z + 0.035 * bt * smoothstep(-0.05, 0.12, z)
    # arms: rigid shift outward & slightly forward
    x_a = x + sgn * 0.075
    v[:, 0] = x_t * (1 - wA) + x_a * wA
    v[:, 2] = z_t * (1 - wA) + (z + 0.01) * wA
    # wider stance
    leg = smoothstep(1.15, 0.55, y) * (1 - wA)
    v[:, 0] += sgn * 0.04 * leg
    # smaller head, sunk lower between the traps
    wh = smoothstep(1.99, 2.12, y) * (1 - wA)
    piv = np.array([0, 2.03, 0.03])
    v = v * (1 - wh[:, None]) + ((v - piv) * 0.93 + piv + np.array([0, 0.0, 0.01])) * wh[:, None]
    # forward hunch: upper body leans forward about the lower back; arms ride with the shoulders
    pivot = np.array([0, 1.22, -0.02])
    a_body = 0.17 * smoothstep(1.22, 1.95, v[:, 1])
    a_sh = 0.17 * smoothstep(1.22, 1.95, 1.85)
    sh_pt = np.array([[0.0, 1.85, 0.0]])
    sh_disp = rot_x(sh_pt, pivot, a_sh)[0] - sh_pt[0]
    body_rot = rot_x(v, pivot, a_body)
    arm_tr = v + sh_disp
    v = body_rot * (1 - wA[:, None]) + arm_tr * wA[:, None]
    # head tilts back up so he glares forward
    hp = rot_x(v, np.array([0, 2.0, 0.1]), -0.12)
    v = v * (1 - wh[:, None]) + hp * wh[:, None]
    v *= SCALE
    return v.astype(np.float32)


gv0, gf, _ = glow_mesh()
gv = pose(gv0)
gn = mesh_normals(gv, gf)
ev0, ef, _ = glow_mesh(GE)
ev = pose(ev0)
en = mesh_normals(ev, ef)
jv0, jf, _ = glow_mesh(GJ)
jv = pose(jv0)
jn = mesh_normals(jv, jf)
for step, suffix in ((1, ""), (2, "_game")):
    v, f, n = build_mesh(step)
    c, mat = colourize(v, n, f, step)
    weights = skin_weights(v)
    v = pose(v)
    if step == 1:
        FLOOR = float(v[:, 1].min())
        gv[:, 1] -= FLOOR
        ev[:, 1] -= FLOOR
        jv[:, 1] -= FLOOR
    v[:, 1] -= FLOOR
    joint_pos = pose(np.array([p for _, _, p in JOINTS], np.float32))
    joint_pos[:, 1] -= FLOOR
    n = mesh_normals(v, f)
    fm = mat[f]
    # face material = majority vote of its 3 vertices (ties -> lowest id present twice, else vertex 0)
    fmat = np.where(fm[:, 1] == fm[:, 2], fm[:, 1], fm[:, 0])
    parts = [(f[fmat != 3], 0), (f[fmat == 3], 1)]   # skin, bone
    write_glb(f"{PREFIX}{suffix}.glb", [("Body", v, parts, n, c, weights), ("Eyes", ev, [(ef, 2)], en, None, skin_weights(ev0)),
                                    ("JawGlow", jv, [(jf, 3)], jn, None, skin_weights(jv0)), ("Glow", gv, [(gf, 4)], gn, None, skin_weights(gv0))], joint_pos)
    np.savez(f"mesh{suffix}.npz", v=v, f=f, n=n, c=c, gv=gv, gf=gf, gn=gn, ev=ev, ef=ef, en=en, jv=jv, jf=jf, jn=jn, fmat=fmat)
    print(f"{PREFIX}{suffix}.glb  body tris {len(f):,} (skin {np.sum(fmat!=3):,} bone {np.sum(fmat==3):,})  glow tris {len(gf):,}  height {v[:,1].max():.2f} m")
print(f"total {time.time()-T0:.1f}s")

if "--diag" in sys.argv:
    for ax in range(3):
        dd = np.abs(np.diff(D, axis=ax))
        near = np.abs(np.take(D, range(D.shape[ax] - 1), axis=ax)) < 0.02
        bad = np.argwhere((dd > RES * 1.3) & near)
        if len(bad):
            pts = LO + bad * RES
            print("axis", ax, len(bad), "jumps; y range", pts[:, 1].min(), pts[:, 1].max())
            ys_, cnt = np.unique(np.round(pts[:, 1], 2), return_counts=True)
            print(sorted(zip(cnt, ys_))[-6:])
