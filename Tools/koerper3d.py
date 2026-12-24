"""Erzeugt web/js/koerper3d-daten.js: Körper (Mann, Frau) und Organe als kleine Dreiecksnetze.
Körperform: MakeHuman-Grundmodell und Formziele, CC0 (makehumancommunity/makehuman, LICENSE.ASSETS.md).
Organe: eigene, vereinfachte Formen. Aufruf: python3 Tools/koerper3d.py <makehuman-ordner> <ziel.js>"""
import base64, json, sys
from pathlib import Path
import numpy as np
from scipy import sparse
from skimage import measure

MH = Path(sys.argv[1]) / 'makehuman/data'
T = MH / 'targets/macrodetails'

def load_obj():
    v, faces, joints, eyes, g = [], [], {}, [], None
    for line in open(MH / '3dobjs/base.obj'):
        p = line.split()
        if not p: continue
        if p[0] == 'v': v.append([float(x) for x in p[1:4]])
        elif p[0] == 'g': g = p[1]
        elif p[0] == 'f':
            idx = [int(x.split('/')[0]) - 1 for x in p[1:]]
            if g == 'body': faces.append(idx)
            elif g in ('helper-l-eye', 'helper-r-eye'): eyes.append(idx)
            elif g.startswith('joint-'): joints.setdefault(g[6:], set()).update(idx)
    return np.array(v), faces, {k: sorted(s) for k, s in joints.items()}, eyes

def target(name):
    out = {}
    for line in open(T / f'{name}.target'):
        if line.startswith('#') or not line.strip(): continue
        i, x, y, z = line.split()
        out[int(i)] = (float(x), float(y), float(z))
    return out

def apply(v, name, k):
    v = v.copy()
    for i, d in target(name).items(): v[i] += np.array(d) * k
    return v

base, faces, joints, eyes = load_obj()
W = json.load(open(MH / 'rigs/default_weights.mhw'))['weights']
n = len(base)
def weight(pred):
    w = np.zeros(n)
    for bone, lst in W.items():
        if pred(bone):
            for i, x in lst: w[i] += x
    return w
total = np.maximum(weight(lambda b: True), 1e-9)
armw = {s: weight(lambda b, s=s: b.endswith('.' + s) and b.startswith(('upperarm', 'lowerarm', 'wrist', 'finger', 'metacarpal'))) / total for s in 'LR'}
should = {s: weight(lambda b, s=s: b.endswith('.' + s) and b.startswith(('shoulder01',))) / total for s in 'LR'}
hand = {s: weight(lambda b, s=s: b.endswith('.' + s) and b.startswith(('wrist', 'finger', 'metacarpal'))) / total for s in 'LR'}
lowarm = {s: weight(lambda b, s=s: b.endswith('.' + s) and b.startswith(('lowerarm', 'wrist', 'finger', 'metacarpal'))) / total for s in 'LR'}
legw = {s: weight(lambda b, s=s: b.endswith('.' + s) and b.startswith(('upperleg', 'lowerleg', 'foot', 'toe'))) / total for s in 'LR'}
headw = weight(lambda b: b.startswith(('head', 'jaw', 'neck', 'eye', 'levator', 'oculi', 'orbic', 'oris', 'risor', 'special', 'tongue'))) / total

def J(v, name): return v[joints[name]].mean(0)

def rot(points, center, deg, w):
    a = np.radians(deg) * w
    d = points - center
    c, s = np.cos(a), np.sin(a)
    q = d.copy()
    q[:, 0] = d[:, 0] * c - d[:, 1] * s
    q[:, 1] = d[:, 0] * s + d[:, 1] * c
    return center + q

def pose(v):
    """Arme etwas anlegen, Beine etwas schließen."""
    v = v.copy()
    for s, sign in (('L', -1), ('R', 1)):
        c = J(v, f'{s.lower()}-shoulder')
        v = rot(v, c, sign * 31, np.clip(armw[s] + should[s] * 0.5, 0, 1))
        # Unterarm etwas nach hinten, damit die Hand neben der Hüfte hängt (Drehung um die x-Achse am Ellbogen).
        c = J(v, f'{s.lower()}-elbow'); a = np.radians(-20) * -1 * np.clip(lowarm[s], 0, 1); d = v - c
        y = d[:, 1] * np.cos(a) - d[:, 2] * np.sin(a); z = d[:, 1] * np.sin(a) + d[:, 2] * np.cos(a)
        v = c + np.stack([d[:, 0], y, z], 1)
    return v

def tris(fs):
    out = []
    for f in fs:
        out.append([f[0], f[1], f[2]])
        if len(f) == 4: out.append([f[0], f[2], f[3]])
    return np.array(out)

ALL = tris(faces + eyes)
used = np.unique(ALL)
remap = -np.ones(n, int); remap[used] = np.arange(len(used))
F = remap[ALL]
# Glätten nur am Kopf, damit das Gesicht wie bei einer Puppe bleibt.
e = np.vstack([F[:, [0, 1]], F[:, [1, 2]], F[:, [2, 0]]])
A = sparse.coo_matrix((np.ones(len(e)), (e[:, 0], e[:, 1])), shape=(len(used),) * 2).tocsr(); A = ((A + A.T) > 0).astype(float)
L = sparse.diags(1 / np.maximum(np.asarray(A.sum(1)).ravel(), 1)) @ A

def seg():
    out = np.zeros(n, int)                              # 0 Kopf
    best = np.full(n, 0.0)
    trunk = 1 - headw - armw['L'] - armw['R'] - legw['L'] - legw['R']
    stack = np.stack([headw, trunk, armw['L'], armw['R'], legw['L'], legw['R']])
    return stack.argmax(0)                               # 1 Rumpf, 2 Arm links, 3 Arm rechts, 4 Bein links, 5 Bein rechts
SEG = seg()[used]
ZONE = np.stack([armw['L'], armw['R'], legw['L'], legw['R'], headw], 1)[used]
for _ in range(6): ZONE = 0.4 * ZONE + 0.6 * (L @ ZONE)

def body(sex):
    v = base.copy()
    for eth in ('caucasian', 'asian'): v = apply(v, f'{eth}-{sex}-young', 0.5)
    m = apply(v, f'universal-{sex}-young-maxmuscle-minweight', 1.0 if sex == 'male' else 0.85)
    v = apply(v, f'universal-{sex}-young-minmuscle-averageweight', 0.0)
    v, m = pose(v), pose(m)
    jt = {k: J(v, k) for k in joints}
    P, M = v[used], m[used]
    hw = np.clip((headw[used] - 0.6) / 0.4, 0, 1)[:, None]
    # Brust und Schritt glatt wie bei einer Schaufensterpuppe.
    bw = np.clip(weight(lambda b: b.startswith('breast'))[used] * (1.6 if sex == 'female' else 0), 0, 1)
    c = J(v, 'pelvis') * [0, 1, 0] + (J(v, 'l-upper-leg') + J(v, 'r-upper-leg')) * [0, 0.0, 0.5] - [0, 0.3, 0]
    gw = np.clip(1.6 - np.linalg.norm((P - c) / [0.34, 0.55, 1.2], axis=1), 0, 1) * (P[:, 2] > c[2])
    chest = weight(lambda b: b.startswith('breast'))[used] > 0.3
    for X in (P, M):
        for _ in range(26): X += (L @ X - X) * 0.6 * bw[:, None]
        for _ in range(12): X += (L @ X - X) * 0.5 * gw[:, None]
        for _ in range(22):                                 # Taubin: glättet, ohne zu schrumpfen
            X += (L @ X - X) * 0.62 * hw
            X -= (L @ X - X) * 0.64 * hw
        # Spitzen an der Brust durch die glatte Fläche drumherum ersetzen (neutrale Schaufensterpuppe).
        for side in (1, -1):
            ids = np.where(chest & (P[:, 0] * side > 0.1))[0]
            tip = X[ids[X[ids, 2].argmax()]].copy()
            for _ in range(2):
                d = np.linalg.norm(X - tip, axis=1)
                ring = np.where((d > 0.34) & (d < 1.0) & (X[:, 2] > tip[2] - 0.9))[0]; inner = np.where(d < 0.5)[0]
                q = lambda i: np.stack([np.ones(len(i)), *(X[i, :2] - tip[:2]).T, *((X[i, :2] - tip[:2]) ** 2).T, (X[i, 0] - tip[0]) * (X[i, 1] - tip[1])], 1)
                k = np.linalg.lstsq(q(ring), X[ring, 2], rcond=None)[0]
                t = np.clip((0.5 - d[inner]) / 0.16, 0, 1)
                X[inner, 2] = X[inner, 2] * (1 - t) + (q(inner) @ k) * t
            w = np.clip(1.5 - np.linalg.norm(X - tip, axis=1) / 0.62, 0, 1)[:, None]
            for _ in range(30): X += (L @ X - X) * 0.6 * w * [0.15, 0.15, 1]
    return P, M, jt


# ---------- Organe (vereinfacht, eigene Formen) ----------

ORGANS = ['kopf', 'hals', 'lunge', 'herz', 'leber', 'magen', 'stoffwechsel', 'nieren', 'hormone', 'blut', 'knochen', 'gene']

def ell(p, c, r):
    q = (p - np.array(c)) / np.array(r)
    k = np.linalg.norm(q, axis=-1)
    return (k - 1) * min(r)
def smin(a, b, k):
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0, 1)
    return b * (1 - h) + a * h - k * h * (1 - h)
def smax(a, b, k): return -smin(-a, -b, k)

def mesh(f, lo, hi, h=0.07):
    h = h * 1.75
    axes = [np.arange(a, b + h, h) for a, b in zip(lo, hi)]
    g = np.stack(np.meshgrid(*axes, indexing='ij'), -1)
    v, t, _, _ = measure.marching_cubes(f(g), 0.0, spacing=(h,) * 3)
    return v + np.array(lo), t[:, ::-1]

def catmull(pts, n=10):
    p = np.array(pts, float); q = np.vstack([2 * p[0] - p[1], p, 2 * p[-1] - p[-2]]); out = []
    for i in range(1, len(q) - 2):
        a, b, c, d = q[i - 1], q[i], q[i + 1], q[i + 2]
        for t in np.linspace(0, 1, n, endpoint=False):
            out.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    out.append(p[-1]); return np.array(out)

def tube(pts, r, sides=8, n=6, raw=False):
    if not raw: sides, n = max(5, round(sides * 0.8)), max(2, round(n * 0.7))
    c = catmull(pts, n) if len(pts) > 2 else np.linspace(pts[0], pts[1], 8)
    r = np.interp(np.linspace(0, 1, len(c)), np.linspace(0, 1, len(np.atleast_1d(r))), np.atleast_1d(r)) if np.ndim(r) else np.full(len(c), r)
    d = np.gradient(c, axis=0); d /= np.linalg.norm(d, axis=1, keepdims=True)
    u = np.cross(d[0], [0.3, 0.2, 1.0]); u /= np.linalg.norm(u); V, T = [], []
    for i in range(len(c)):
        u = u - d[i] * (u @ d[i]); u /= np.linalg.norm(u); w = np.cross(d[i], u)
        for k in range(sides):
            a = 2 * np.pi * k / sides
            V.append(c[i] + r[i] * (np.cos(a) * u + np.sin(a) * w))
        if i:
            for k in range(sides):
                a, b = (i - 1) * sides + k, (i - 1) * sides + (k + 1) % sides
                T += [[a, b, a + sides], [b, b + sides, a + sides]]
    m = len(V); V += [c[0] - d[0] * r[0] * 0.6, c[-1] + d[-1] * r[-1] * 0.6]
    for k in range(sides):
        T += [[m, (k + 1) % sides, k], [m + 1, m - sides + k, m - sides + (k + 1) % sides]]
    return np.array(V), np.array(T)

def organs(P, jt, sex):
    trunk = P[(SEG == 1) | (SEG >= 4)]
    hip, clav = jt['l-upper-leg'][1], jt['l-clavicle'][1]
    H = clav - hip
    def slice_(y):
        s = trunk[np.abs(trunk[:, 1] - y) < 0.35]
        s = s[np.abs(s[:, 0]) < 0.6]
        return s[:, 2].min(), s[:, 2].max()
    ys = np.linspace(-0.1, 1.0, 23); zr = np.array([slice_(hip + H * y) for y in ys])
    hw = np.abs(trunk[np.abs(trunk[:, 1] - (hip + H * 0.62)) < 0.3][:, 0]).max()
    K = H / 4.79                                              # Größe im Vergleich zum Mann
    def at(x, y, z):
        a, b = np.interp(y, ys, zr[:, 0]), np.interp(y, ys, zr[:, 1])
        return np.array([x * hw, hip + H * y, a + (b - a) * z])
    R = lambda *r: np.array(r) * K
    out = {o: [] for o in ORGANS}
    def add(o, m): out[o].append(m)
    def blob(o, f, c, r, h=0.07): add(o, mesh(f, np.array(c) - r, np.array(c) + r, h * K))

    # Gehirn: zwei Hälften mit Windungen, dazu Kleinhirn
    hd = jt['head']; hp = P[(SEG == 0) & (P[:, 1] > jt['neck'][1] + 0.9)]
    top, back, frontz = hp[:, 1].max(), hp[:, 2].min(), hp[:, 2].max()
    bc = np.array([0, top - 0.78, (back + frontz) / 2 - 0.08])
    def brain(p):
        q = p - bc
        fold = 0.045 * np.sin(q[..., 2] * 9 + 2.2 * np.sin(q[..., 1] * 7)) * np.cos(q[..., 1] * 8 + 1.7 * np.sin(q[..., 0] * 6 + q[..., 2] * 4))
        l = smin(ell(p, bc + [0.29, 0, 0], (0.36, 0.5, 0.72)), ell(p, bc + [-0.29, 0, 0], (0.36, 0.5, 0.72)), 0.03)
        cb = ell(p, bc + [0, -0.42, -0.36], (0.42, 0.22, 0.3))
        return smin(l + fold, cb + 0.02 * np.sin(q[..., 1] * 40), 0.05)
    blob('kopf', brain, bc, np.array([0.9, 0.9, 1.0]), 0.05)

    # Schilddrüse
    nk = jt['neck']; s = P[(np.abs(P[:, 1] - (nk[1] - 0.12)) < 0.2) & (np.abs(P[:, 0]) < 0.3)]
    tc = np.array([0, nk[1] - 0.12, s[:, 2].max() - 0.24])
    blob('hals', lambda p: smin(smin(ell(p, tc + R(0.2, 0.05, 0), R(0.13, 0.28, 0.12)), ell(p, tc + R(-0.2, 0.05, 0), R(0.13, 0.28, 0.12)), 0.03), ell(p, tc + R(0, -0.08, 0.05), R(0.22, 0.09, 0.08)), 0.08), tc, R(0.6, 0.6, 0.4), 0.035)

    # Lunge: oben schmal, unten breit, links Platz fürs Herz
    hc = at(0.10, 0.64, 0.66)
    for sg in (1, -1):
        c = at(sg * 0.42, 0.72, 0.5)
        def lung(p, c=c, sg=sg):
            q = (p - c) / K
            t = np.clip((q[..., 1] + 1.0) / 2.1, 0, 1)
            w = 0.30 + 0.36 * (1 - t) ** 0.8 * np.minimum(1, t * 6 + 0.55)
            d = np.sqrt(((q[..., 0] + sg * 0.12 * t) / w) ** 2 + (q[..., 2] / (w * 1.28)) ** 2 + (q[..., 1] / 1.12) ** 4) - 1
            d = d * 0.3 * K
            d = smax(d, -ell(p, hc + R(0.05, 0, 0.1), R(0.66, 0.72, 0.7)), 0.12)
            cut = np.abs(q[..., 1] - 0.1 - 0.5 * q[..., 2]) - 0.018      # Lappengrenze
            return smax(d, -cut * K, 0.04)
        blob('lunge', lung, c, R(0.95, 1.3, 1.05), 0.075)
    tr0 = np.array([0, nk[1] - 0.45, tc[2] - 0.12]); tr1 = at(0, 0.8, 0.5)
    add('lunge', tube([tr0, (tr0 + tr1) / 2, tr1], 0.1 * K, 10)); add('lunge', tube([tr1, at(0.16, 0.755, 0.48), at(0.28, 0.72, 0.48)], 0.07 * K)); add('lunge', tube([tr1, at(-0.16, 0.755, 0.48), at(-0.28, 0.72, 0.48)], 0.07 * K))

    # Herz mit Gefäßstümpfen
    ax = np.array([0.5, -0.78, 0.36]); ax /= np.linalg.norm(ax)
    def heart(p):
        q = (p - hc) / K; l = q @ ax; rr = np.linalg.norm(q - l[..., None] * ax, axis=-1)
        t = np.clip((l + 0.52) / 1.08, 0, 1); w = 0.47 * np.sqrt(np.clip(1 - t ** 2.4, 0, 1)) + 0.02
        v = np.maximum(rr - w, np.abs(l) - 0.56) * 0.8
        atr = ell(q, np.array([-0.26, 0.38, 0.05]), (0.32, 0.3, 0.3)); atl = ell(q, np.array([0.2, 0.44, -0.12]), (0.3, 0.24, 0.28))
        groove = 0.02 * np.exp(-((q[..., 0] - 0.12 + 0.3 * q[..., 1]) / 0.06) ** 2) * (q[..., 2] > 0)
        return (smin(smin(v, atr, 0.1), atl, 0.1) + groove) * K
    blob('herz', heart, hc, R(1.0, 1.0, 0.95), 0.05)
    ao = [hc + R(0.02, 0.42, 0.05), hc + R(-0.04, 0.8, 0.05), hc + R(0.12, 1.04, -0.1), hc + R(0.28, 0.84, -0.32)]
    add('herz', tube(ao, 0.13 * K, 10)); add('herz', tube([hc + R(0.12, 0.4, 0.2), hc + R(0.2, 0.68, 0.14), hc + R(0.4, 0.74, -0.05)], 0.11 * K, 10)); add('herz', tube([hc + R(-0.3, 0.5, -0.02), hc + R(-0.32, 0.95, -0.02)], 0.1 * K, 10))

    # Leber: Keil von rechts nach links
    lc = at(-0.30, 0.475, 0.58)
    def liver(p):
        q = (p - lc) / K; x = q[..., 0]
        k = np.clip((1.35 - x) / 2.2, 0.03, 1)
        d = np.sqrt((x / 1.12) ** 2 + ((q[..., 1] - 0.22 * x - 0.05) / (0.72 * k + 0.06)) ** 2 + ((q[..., 2]) / (0.86 * k + 0.12)) ** 2) - 1
        d = smax(d * 0.45, -(q[..., 1] + 0.62 - 0.42 * x) * 0.8, 0.1)
        return smax(d, -(np.abs(x - 0.36) - 0.015), 0.04) * K
    blob('leber', liver, lc, R(1.35, 1.1, 1.1), 0.07)

    # Magen und Darm
    st = [at(0.10, 0.575, 0.45), at(0.33, 0.55, 0.5), at(0.42, 0.46, 0.58), at(0.27, 0.385, 0.68), at(0.06, 0.395, 0.68), at(-0.06, 0.41, 0.62)]
    add('magen', tube(st, np.array([0.12, 0.36, 0.42, 0.36, 0.22, 0.13]) * K, 14, 8))
    co = [at(-0.44, 0.05, 0.62), at(-0.50, 0.16, 0.6), at(-0.50, 0.30, 0.6), at(-0.30, 0.315, 0.74), at(0.0, 0.275, 0.8), at(0.32, 0.325, 0.74), at(0.50, 0.32, 0.58), at(0.52, 0.18, 0.58), at(0.42, 0.03, 0.6), at(0.18, -0.02, 0.56), at(0.03, -0.06, 0.4)]
    v, t = tube(co, 0.2 * K, 8, 11, raw=True); c = catmull(co, 11)
    ring = np.repeat(np.arange(len(c)), 8); ctr = c[ring]; v[:len(ring)] = ctr + (v[:len(ring)] - ctr) * (1 + 0.16 * np.sin(ring * 1.15))[:, None]
    add('magen', (v, t))
    rng = np.random.default_rng(4); pts = []
    for i, y in enumerate(np.linspace(0.255, 0.03, 9)):
        xs = np.linspace(-0.33, 0.33, 4) * (1 if i % 2 else -1)
        for x in xs: pts.append(at(x * (1 - 0.15 * abs(i - 4) / 4), y + rng.uniform(-0.012, 0.012), 0.63 + rng.uniform(-0.13, 0.12)))
    add('magen', tube(pts, 0.125 * K, 8, 5))

    # Bauchspeicheldrüse
    pc = [at(-0.16, 0.36, 0.5), at(-0.02, 0.385, 0.5), at(0.16, 0.40, 0.45), at(0.36, 0.43, 0.36)]
    v, t = tube(pc, np.array([0.19, 0.15, 0.13, 0.08]) * K, 12, 12); v = v + 0.018 * K * np.sin(v[:, :1] * 22) * np.array([[0, 1, 0.6]])
    add('stoffwechsel', (v, t))

    # Nieren mit Harnleitern und Blase
    bl = at(0, -0.02, 0.6)
    for sg in (1, -1):
        c = at(sg * 0.36, 0.385 if sg > 0 else 0.36, 0.26)
        def kid(p, c=c, sg=sg):
            q = (p - c) / K; x = q[..., 0] * sg - 0.13 * q[..., 1] * -1
            return smax(np.sqrt((x / 0.29) ** 2 + (q[..., 1] / 0.56) ** 2 + (q[..., 2] / 0.25) ** 2) * 0.27 - 0.27, -(np.sqrt((x + 0.33) ** 2 + (q[..., 1] / 1.3) ** 2 + (q[..., 2] / 1.6) ** 2) - 0.19), 0.06) * K
        blob('nieren', kid, c, R(0.6, 0.75, 0.5), 0.05)
        add('nieren', tube([c + R(-sg * 0.16, -0.05, 0), at(sg * 0.2, 0.24, 0.3), at(sg * 0.2, 0.08, 0.4), bl + R(sg * 0.18, 0.05, -0.1)], 0.035 * K, 6))
    blob('nieren', lambda p: ell(p, bl, R(0.36, 0.3, 0.3)), bl, R(0.5, 0.45, 0.45), 0.06)

    # Hormone: zwei kleine Drüsen im Becken und die Nebennieren (schematisch)
    gy = -0.11 if sex == 'male' else 0.06; gx = 0.09 if sex == 'male' else 0.27; gz = 0.82 if sex == 'male' else 0.5
    for sg in (1, -1):
        g = at(sg * gx, gy, gz); blob('hormone', lambda p, g=g: ell(p, g, R(0.13, 0.17, 0.13)), g, R(0.3, 0.3, 0.3), 0.045)
        k = at(sg * 0.33, 0.50 if sg > 0 else 0.475, 0.27); blob('hormone', lambda p, k=k: ell(p, k, R(0.17, 0.09, 0.1)), k, R(0.3, 0.3, 0.3), 0.045)

    # Blut: Hauptschlagader und Arterien in Arme und Beine
    J_ = lambda a: jt[a]
    add('blut', tube([hc + R(0.28, 0.84, -0.32), at(0.09, 0.6, 0.3), at(0.05, 0.4, 0.33), at(0.02, 0.2, 0.36)], 0.085 * K, 8))
    mir = np.array([-1, 1, 1])
    for sg in (np.array([1, 1, 1]), mir):
        le = [at(0.02, 0.2, 0.36), at(0.2, 0.06, 0.45) * sg, (J_('l-upper-leg') + [-0.1, -0.35, 0.35]) * sg, (J_('l-upper-leg') * 0.5 + J_('l-knee') * 0.5 + [-0.12, 0, 0.2]) * sg, (J_('l-knee') + [-0.08, 0, -0.18]) * sg, (J_('l-knee') * 0.5 + J_('l-ankle') * 0.5 + [0.02, 0, -0.1]) * sg, (J_('l-ankle') + [-0.05, 0.1, 0.05]) * sg]
        add('blut', tube(le, np.array([0.07, 0.07, 0.06, 0.05, 0.045, 0.035, 0.025]) * K, 7))
        ar = [hc + R(0.12, 1.04, -0.1), (J_('l-clavicle') * 0.45 + J_('l-shoulder') * 0.55 + [0, -0.22, 0.05]) * sg, (J_('l-shoulder') + [0.12, -0.5, 0.02]) * sg, (J_('l-elbow') + [-0.08, 0.1, 0.12]) * sg, (J_('l-elbow') * 0.5 + J_('l-hand') * 0.5 + [0, 0, 0.05]) * sg, J_('l-hand') * sg]
        add('blut', tube(ar, np.array([0.07, 0.06, 0.05, 0.045, 0.035, 0.025]) * K, 7))
        ca = [hc + R(0.12, 1.04, -0.1), np.array([0.26, nk[1] - 0.6, nk[2] + 0.1]) * sg, np.array([0.3, nk[1] + 0.3, nk[2] + 0.15]) * sg, np.array([0.42, hd[1] + 0.15, hd[2] - 0.1]) * sg]
        add('blut', tube(ca, np.array([0.06, 0.045, 0.04, 0.02]) * K, 7))

    # Knochen: Wirbelsäule, Rippen, Becken, Röhrenknochen
    sp = catmull([np.array([0, hd[1] - 0.05, hd[2] - 0.35]), np.array([0, nk[1], nk[2] - 0.2]), at(0, 0.92, 0.16), at(0, 0.72, 0.13), at(0, 0.5, 0.17), at(0, 0.3, 0.24), at(0, 0.12, 0.2), at(0, 0.0, 0.14)], 4)
    for i in range(len(sp) - 1):
        d = sp[i + 1] - sp[i]; r = np.interp(i / len(sp), [0, 0.3, 1], [0.12, 0.17, 0.25]) * K
        add('knochen', tube([sp[i] + d * 0.12, sp[i] + d * 0.8], r, 8))
    for i in range(9):
        y = 0.93 - i * 0.052; w = [0.42, 0.56, 0.66, 0.72, 0.76, 0.78, 0.78, 0.75, 0.70][i]; f = [0.80, 0.84, 0.87, 0.89, 0.90, 0.9, 0.88, 0.82, 0.70][i]
        for sg in (1, -1):
            end = at(sg * [0.10, 0.1, 0.1, 0.1, 0.12, 0.17, 0.26, 0.36, 0.48][i], y - [0.05, 0.07, 0.09, 0.1, 0.11, 0.1, 0.09, 0.08, 0.07][i], f)
            add('knochen', tube([at(sg * 0.05, y + 0.02, 0.14), at(sg * w * 0.6, y + 0.02, 0.10), at(sg * w, y - 0.02, 0.36), at(sg * w * 0.86, y - 0.055, 0.68), end], 0.06 * K, 6, 7))
    add('knochen', tube([at(0, 0.9, 0.86), at(0, 0.76, 0.9), at(0, 0.64, 0.9)], np.array([0.15, 0.1, 0.07]) * K, 8))
    for sg in (np.array([1, 1, 1]), mir):
        hp_, kn, an, sh, el, ha, cl = (J_(k) * sg for k in ('l-upper-leg', 'l-knee', 'l-ankle', 'l-shoulder', 'l-elbow', 'l-hand', 'l-clavicle'))
        side = sg * np.array([1, 0, 0])
        add('knochen', tube([hp_ + side * -0.02, hp_ + side * 0.24 + [0, -0.3, 0], hp_ * 0.5 + kn * 0.5 + side * 0.06, kn + [0, 0.22, -0.02]], np.array([0.17, 0.14, 0.11, 0.2]) * K, 9))
        add('knochen', tube([kn + [0, -0.12, -0.02], kn * 0.55 + an * 0.45, an + [0, 0.12, 0]], np.array([0.2, 0.11, 0.12]) * K, 9))
        add('knochen', tube([kn + side * 0.16 + [0, -0.3, -0.12], an + side * 0.14 + [0, 0.1, -0.02]], 0.05 * K, 6))
        pt = kn + np.array([0, 0.08, 0.26]) * K; add('knochen', mesh(lambda p, pt=pt: ell(p, pt, R(0.17, 0.2, 0.09)), pt - R(0.3, 0.3, 0.2), pt + R(0.3, 0.3, 0.2), 0.06))
        add('knochen', tube([sh + side * -0.05, sh * 0.5 + el * 0.5, el + [0, 0.08, 0]], np.array([0.18, 0.1, 0.14]) * K, 9))
        add('knochen', tube([el + side * 0.07, ha + side * 0.06], 0.06 * K, 7)); add('knochen', tube([el - side * 0.07, ha - side * 0.05], 0.06 * K, 7))
        add('knochen', tube([cl, cl * 0.5 + sh * 0.5 + [0, 0.12, 0.05], sh + [0, 0.12, 0]], 0.065 * K, 7))
        # Beckenschaufel als gebogene Schale
        S = sg[0]; pv = at(S * 0.34, 0.09, 0.42)
        def pel(p, pv=pv, S=S):
            q = (p - pv) / K; x = q[..., 0] * S
            sh_ = np.abs(np.sqrt((x + 0.35) ** 2 + (q[..., 1] * 0.75 + 0.1) ** 2 + (q[..., 2] * 0.8 - 0.1) ** 2) - 0.78) - 0.045
            return smax(sh_, np.sqrt((x / 0.66) ** 2 + ((q[..., 1] - 0.08) / 0.62) ** 2 + (q[..., 2] / 0.75) ** 2) * 0.6 - 0.6, 0.05) * K
        blob('knochen', pel, pv, R(0.85, 0.85, 0.95), 0.07)

    # DNA-Doppelhelix, steht frei neben dem Kopf
    a = np.linspace(0, 2 * np.pi * 1.6, 34); y = np.linspace(-1.35, 1.35, 34)
    for ph in (0, np.pi * 0.86): add('gene', tube(np.stack([np.cos(a + ph) * 0.42, y, np.sin(a + ph) * 0.42], 1), 0.075, 8, 2))
    for i in range(1, 33, 2):
        add('gene', tube([np.array([np.cos(a[i]) * 0.42, y[i], np.sin(a[i]) * 0.42]), np.array([np.cos(a[i] + np.pi * 0.86) * 0.42, y[i], np.sin(a[i] + np.pi * 0.86) * 0.42])], 0.035, 5))
    return out

def fix_winding(v, t):
    """Dreiecke nach außen drehen (Volumen positiv)."""
    a, b, c = v[t[:, 0]], v[t[:, 1]], v[t[:, 2]]
    return t if (a * np.cross(b, c)).sum() > 0 else t[:, ::-1]

def levels(P):
    """Höhe, bis zu der x % des Körpervolumens liegen (Querschnitte auf einem Raster)."""
    from scipy.spatial import cKDTree
    lo, hi = P.min(0) - 0.1, P.max(0) + 0.1; h = 0.12
    a, b, c = P[F[:, 0]], P[F[:, 1]], P[F[:, 2]]
    ys = np.arange(lo[1], hi[1], h); area = []
    for y in ys:                                               # Fläche des Schnitts über Kantenintegral
        s = 0.0
        d = np.stack([a[:, 1] - y, b[:, 1] - y, c[:, 1] - y], 1); cross = (d.min(1) < 0) & (d.max(1) >= 0)
        for A_, B_, C_, dd in zip(a[cross], b[cross], c[cross], d[cross]):
            q = []
            for p0, p1, d0, d1 in ((A_, B_, dd[0], dd[1]), (B_, C_, dd[1], dd[2]), (C_, A_, dd[2], dd[0])):
                if (d0 < 0) != (d1 < 0): q.append((p0 + (p1 - p0) * (d0 / (d0 - d1)), d0 < 0))
            if len(q) == 2:
                (p, up), (r, _) = q; p, r = (p, r) if up else (r, p)
                s += p[0] * r[2] - r[0] * p[2]
        area.append(abs(s) / 2)
    cum = np.concatenate([[0], np.cumsum(area)]); cum /= cum[-1]
    return np.interp(np.linspace(0, 1, 51), cum, np.append(ys, hi[1]))

if __name__ == '__main__':
    q = 3000.0
    b64 = lambda x: base64.b64encode(np.ascontiguousarray(x).tobytes()).decode()
    data = {'scale': 1 / q, 'organs': ORGANS, 'index': b64(F.astype('<u2')), 'zone': b64(np.round(np.clip(ZONE, 0, 1) * 255).astype('u1')), 'sex': {}}
    for sex in ('male', 'female'):
        P, M, jt = body(sex)
        O = organs(P, jt, sex); V, T_, I, base_ = [], [], [], 0; info = {}
        for k, name in enumerate(ORGANS):
            vs = []
            for v, t in O[name]:
                t = fix_winding(v, t); V.append(v); T_.append(t + base_); I.append(np.full(len(v), k)); base_ += len(v); vs.append(v)
            vs = np.vstack(vs); info[name] = [round(float(x), 2) for x in np.concatenate([(vs.min(0) + vs.max(0)) / 2, vs.max(0) - vs.min(0)])]
        V, T_, I = np.vstack(V), np.vstack(T_), np.concatenate(I); assert base_ < 65536, base_
        marks = {k: [round(float(x), 2) for x in jt[k]] for k in ('head', 'neck', 'l-shoulder', 'l-elbow', 'l-hand', 'l-upper-leg', 'l-knee', 'l-ankle')}
        data['sex'][sex] = {'pos': b64(np.round(P * q).astype('<i2')), 'muscle': b64(np.round(M * q).astype('<i2')), 'organPos': b64(np.round(V * q).astype('<i2')), 'organIndex': b64(T_.astype('<u2')), 'organId': b64(I.astype('u1')),
                            'info': info, 'marks': marks, 'levels': [round(float(x), 2) for x in levels(P)], 'box': [round(float(x), 2) for x in [*P.min(0), *P.max(0)]]}
        print(sex, 'Körper', len(P), 'Organe', len(V), len(T_), 'max', np.abs(P * q).max(), info['herz'])
    out = '// Erzeugt von Tools/koerper3d.py – nicht von Hand ändern.\n// Körperform: MakeHuman-Grundmodell und Formziele (CC0). Organe: eigene, vereinfachte Formen.\nexport const BODY = ' + json.dumps(data, separators=(',', ':')) + ';\n'
    Path(sys.argv[2]).write_text(out, encoding='utf-8'); print(len(out) // 1024, 'KB')
