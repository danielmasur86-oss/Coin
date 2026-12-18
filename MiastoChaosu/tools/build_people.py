#!/usr/bin/env python3
"""Buduje realistyczne postacie z zasobów MakeHuman (CC0) dla szkieletu postaci Kenney.

Użycie: build_people.py <katalog data MPFB2> <kenney_skel.json> <wyjście.json>

Dla każdego wariantu (płeć, wiek, waga, mięśnie, pochodzenie) siatka bazowa MakeHuman
jest kształtowana makro-celami, przekładana z pozy „A” do pozy spoczynkowej szkieletu Kenney
(ręce w poziomie) i skórowana do jego kości, więc istniejące animacje działają bez zmian.
Do ciała dochodzą: oczy, rzęsy, warstwa ubrania (z pomocniczej siatki „tights”), spódnica,
krótkie włosy (powłoka na skórze głowy) i długie włosy. Maski twarzy (usta, powieki, brwi)
trafiają do koloru wierzchołków, a parametry kończyn (gdzie kończy się rękaw, nogawka)
do UV2 – shader rysuje z nich różne ubrania i fryzury.
"""
import gzip
import json
import math
import os
import sys

import numpy as np
from PIL import Image

DATA, SKEL, OUT = sys.argv[1], sys.argv[2], sys.argv[3]

# ---------- siatka bazowa ----------
V = []
VT = []
faces = []  # (group, [vi], [ti])
group = None
for line in open(os.path.join(DATA, "3dobjs/base.obj")):
    if line.startswith("v "):
        V.append([float(x) for x in line.split()[1:4]])
    elif line.startswith("vt "):
        VT.append([float(x) for x in line.split()[1:3]])
    elif line.startswith("g "):
        group = line.split()[1]
    elif line.startswith("f "):
        p = line.split()[1:]
        faces.append((group, [int(a.split("/")[0]) - 1 for a in p], [int(a.split("/")[1]) - 1 for a in p]))
V0 = np.array(V)
VT = np.array(VT)
groups = {}
for g, vi, _ in faces:
    groups.setdefault(g, set()).update(vi)
groups = {g: np.array(sorted(s)) for g, s in groups.items()}


def load_target(name):
    path = os.path.join(DATA, "targets/macrodetails", name + ".target.gz")
    if not os.path.exists(path):
        return None
    idx = []
    d = []
    with gzip.open(path, "rt") as f:
        for line in f:
            if line.startswith("#") or not line.strip():
                continue
            a = line.split()
            idx.append(int(a[0]))
            d.append([float(a[1]), float(a[2]), float(a[3])])
    if not idx:
        return None
    return np.array(idx, dtype=int), np.array(d)


_tcache = {}


def add_target(P, name, w):
    if w < 1e-4:
        return
    if name not in _tcache:
        _tcache[name] = load_target(name)
    t = _tcache[name]
    if t is None:
        return
    P[t[0]] += t[1] * w


def morph(gender, age, muscle, weight, height, prop, races):
    P = V0.copy()
    gw = {"female": 1.0 - gender, "male": gender}
    if age < 0.5:
        aw = {"child": (0.5 - age) / 0.3125, "young": 1.0 - (0.5 - age) / 0.3125}
    else:
        aw = {"young": 1.0 - (age - 0.5) / 0.5, "old": (age - 0.5) / 0.5}
    mw = {"minmuscle": max(0.0, 1.0 - muscle / 0.5), "averagemuscle": 1.0 - abs(muscle - 0.5) / 0.5, "maxmuscle": max(0.0, (muscle - 0.5) / 0.5)}
    ww = {"minweight": max(0.0, 1.0 - weight / 0.5), "averageweight": 1.0 - abs(weight - 0.5) / 0.5, "maxweight": max(0.0, (weight - 0.5) / 0.5)}
    for r, rw in races.items():
        for g, a in gw.items():
            for ag, b in aw.items():
                add_target(P, f"{r}-{g}-{ag}", rw * a * b)
    for g, a in gw.items():
        for ag, b in aw.items():
            for m, c in mw.items():
                for wt, d in ww.items():
                    k = a * b * c * d
                    add_target(P, f"universal-{g}-{ag}-{m}-{wt}", k)
                    if height > 0.5:
                        add_target(P, f"height/{g}-{ag}-{m}-{wt}-maxheight", k * (height - 0.5) * 2.0)
                    else:
                        add_target(P, f"height/{g}-{ag}-{m}-{wt}-minheight", k * (0.5 - height) * 2.0)
                    add_target(P, f"proportions/{g}-{ag}-{m}-{wt}-idealproportions", k * prop)
    return P


# ---------- szkielety ----------
rig = json.load(open(os.path.join(DATA, "rigs/standard/rig.game_engine.json")))
mh_w = json.load(open(os.path.join(DATA, "rigs/standard/weights.game_engine.json")))["weights"]
ken = json.load(open(SKEL))
KN = [b["name"] for b in ken]
KI = {n: i for i, n in enumerate(KN)}
KPAR = [b["parent"] for b in ken]


def kglob(i):
    g = ken[i]["g"]
    B = np.array([g[0:3], g[3:6], g[6:9]]).T  # kolumny = osie X, Y, Z
    return B, np.array(g[9:12])


def mh_to_ken(b):
    if b in ("Root", "pelvis"):
        return "Hips"
    m = {"spine_01": "Spine", "spine_02": "Chest", "spine_03": "UpperChest", "neck_01": "Neck", "head": "Head"}
    if b in m:
        return m[b]
    side = "Left" if b.endswith("_l") else "Right"
    base = b[:-2]
    m = {"clavicle": "Shoulder", "upperarm": "Arm", "lowerarm": "ForeArm", "hand": "Hand",
         "thigh": "UpLeg", "calf": "Leg", "foot": "Foot", "ball": "Toes"}
    if base in m:
        return side + m[base]
    return side + "Hand"  # palce poruszają się razem z dłonią


SRC = {}  # kość Kenney -> kość MakeHuman (głowa/ogon)
for b in rig:
    k = mh_to_ken(b)
    if b == "Root" or (k.endswith("Hand") and not b.startswith("hand")):
        continue
    SRC[k] = b
DEFORM = [n for n in KN if n in SRC]

# Wagi MakeHuman zebrane do kości Kenney (macierz rzadka jako listy).
NV = len(V0)
wk = [dict() for _ in range(NV)]
for b, lst in mh_w.items():
    k = KI[mh_to_ken(b)]
    for vi, w in lst:
        wk[vi][k] = wk[vi].get(k, 0.0) + w


def top4(d):
    it = sorted(d.items(), key=lambda x: -x[1])[:4]
    s = sum(w for _, w in it) or 1.0
    it = [(k, w / s) for k, w in it]
    while len(it) < 4:
        it.append((0, 0.0))
    return it


W4 = [top4(d) for d in wk]


def joint(P, spec):
    if spec["strategy"] == "CUBE":
        return P[groups[spec["cube_name"]]].mean(0)
    return P[spec["vertex_indices"]].mean(0)


def rot_between(a, b):
    a = a / np.linalg.norm(a)
    b = b / np.linalg.norm(b)
    v = np.cross(a, b)
    c = float(np.dot(a, b))
    if c > 0.999999:
        return np.eye(3)
    if c < -0.999999:
        ax = np.cross(a, [1, 0, 0])
        if np.linalg.norm(ax) < 1e-6:
            ax = np.cross(a, [0, 1, 0])
        ax /= np.linalg.norm(ax)
        return 2 * np.outer(ax, ax) - np.eye(3)
    vx = np.array([[0, -v[2], v[1]], [v[2], 0, -v[0]], [-v[1], v[0], 0]])
    return np.eye(3) + vx + vx @ vx / (1 + c)


# ---------- obszary ciała (do ubrań) ----------
def regions(P, J):
    """Na wierzchołek: (kod obszaru, parametr wzdłuż kończyny)."""
    code = np.zeros(NV)
    par = np.zeros(NV)
    dom = [max(d.items(), key=lambda x: x[1])[0] if d else KI["Hips"] for d in wk]
    crotch = (J["thigh_l"][0][1] + J["thigh_r"][0][1]) / 2.0 - 0.6
    neck = J["neck_01"][0][1]
    for i in range(NV):
        n = KN[dom[i]]
        p = P[i]
        if "Arm" in n or "ForeArm" in n:
            s = "l" if n.startswith("Left") else "r"
            a, b = J["upperarm_" + s][0], J["hand_" + s][0]
            code[i] = 1
            par[i] = np.clip(np.dot(p - a, b - a) / np.dot(b - a, b - a), 0, 1)
        elif "Hand" in n:
            code[i] = 5
            par[i] = 1
        elif "UpLeg" in n or n.endswith("Leg"):
            s = "l" if n.startswith("Left") else "r"
            a, b = J["thigh_" + s][0], J["foot_" + s][0]
            code[i] = 2
            par[i] = np.clip(np.dot(p - a, b - a) / np.dot(b - a, b - a), 0, 1)
        elif "Foot" in n or "Toes" in n:
            code[i] = 3
            par[i] = 1
        elif n in ("Neck", "Head"):
            code[i] = 4
            par[i] = np.clip((p[1] - neck) / 2.0, 0, 1)
        else:
            code[i] = 0
            par[i] = np.clip((p[1] - crotch) / (neck - crotch), 0, 1.2)
    return code, par


# ---------- maski twarzy ----------
def mask_img(name):
    im = Image.open(os.path.join(DATA, "textures", name)).convert("L")
    return np.asarray(im, dtype=np.float32) / 255.0


M_LIPS = mask_img("mpfb_lips.jpg")
M_LIDS = mask_img("mpfb_eyelids.jpg")


def sample(m, uv):
    h, w = m.shape
    x = np.clip((uv[:, 0] * w).astype(int), 0, w - 1)
    y = np.clip(((1.0 - uv[:, 1]) * h).astype(int), 0, h - 1)
    return m[y, x]


def smooth_normals(P, tri):
    n = np.zeros_like(P)
    a, b, c = P[tri[:, 0]], P[tri[:, 1]], P[tri[:, 2]]
    fn = np.cross(b - a, c - a)
    for k in range(3):
        np.add.at(n, tri[:, k], fn)
    l = np.linalg.norm(n, axis=1, keepdims=True)
    return n / np.maximum(l, 1e-9)


# ---------- warianty ----------
VARIANTS = [
    ("m_avg", dict(gender=1.0, age=0.5, muscle=0.5, weight=0.5, height=0.5, prop=0.5, races={"caucasian": 1.0})),
    ("m_fit", dict(gender=1.0, age=0.45, muscle=0.72, weight=0.42, height=0.65, prop=0.8, races={"african": 0.75, "caucasian": 0.25})),
    ("m_heavy", dict(gender=1.0, age=0.62, muscle=0.45, weight=0.88, height=0.45, prop=0.3, races={"caucasian": 0.9, "asian": 0.1})),
    ("m_old", dict(gender=1.0, age=0.86, muscle=0.35, weight=0.6, height=0.4, prop=0.4, races={"caucasian": 0.8, "asian": 0.2})),
    ("f_avg", dict(gender=0.0, age=0.48, muscle=0.5, weight=0.48, height=0.5, prop=0.7, races={"caucasian": 1.0})),
    ("f_slim", dict(gender=0.0, age=0.42, muscle=0.5, weight=0.32, height=0.6, prop=0.8, races={"asian": 0.7, "caucasian": 0.3})),
    ("f_heavy", dict(gender=0.0, age=0.64, muscle=0.4, weight=0.82, height=0.4, prop=0.3, races={"african": 0.6, "caucasian": 0.4})),
]

# Topologia wspólna dla wszystkich wariantów (rozdzielenie wierzchołków na szwach UV).
BODY_G = "body"
SURF_GROUPS = {
    "body": ["body", "helper-l-eye", "helper-r-eye", "helper-l-eyelashes-1", "helper-r-eyelashes-1", "helper-l-eyelashes-2", "helper-r-eyelashes-2"],
    "cloth": ["helper-tights"],
    "skirt": ["helper-skirt"],
}


def build_variant(name, spec, first):
    P = morph(**spec)
    floor = P[groups["body"]][:, 1].min()
    J = {b: (joint(P, rig[b]["head"]), joint(P, rig[b]["tail"])) for b in rig}
    code, par = regions(P, J)

    # Skala: biodra MakeHuman na wysokości bioder Kenney.
    hipsB, hipsO = kglob(KI["Hips"])
    s = hipsO[2] / (J["pelvis"][0][1] - floor)

    def to_k(p):
        p = np.atleast_2d(p)
        return np.stack([p[:, 0], -p[:, 2], p[:, 1] - floor], axis=1) * s

    # Przełożenie pozy: kość po kości, od bioder w dół hierarchii.
    T = {}
    new_head = {}
    for k in DEFORM:
        b = SRC[k]
        h, t = to_k(J[b][0])[0], to_k(J[b][1])[0]
        Bk, _ = kglob(KI[k])
        R = rot_between(t - h, Bk[:, 1])
        par_k = KPAR[KI[k]]
        while par_k >= 0 and KN[par_k] not in T:
            par_k = KPAR[par_k]
        if par_k >= 0:
            Rp, hp, hp2 = T[KN[par_k]]
            nh = Rp @ (h - hp) + hp2
        else:
            nh = h
        T[k] = (R, h, nh)
        new_head[k] = nh

    Pk = to_k(P)

    # Warstwa ubrania trochę od skóry, buty wyraźnie większe.
    Nraw = smooth_normals(P, tri_all_for_normals)
    Nk = np.stack([Nraw[:, 0], -Nraw[:, 2], Nraw[:, 1]], axis=1)
    tight = groups["helper-tights"]
    off = np.full(len(tight), 0.05)
    off[code[tight] == 3] = 0.12
    off += 0.03 * par[tight] * (code[tight] == 2)
    off += 0.03 * np.clip(1.0 - par[tight] / 0.35, 0, 1) * (code[tight] == 1)
    Pk[tight] += Nk[tight] * (off[:, None] * s)
    sk_ = groups["helper-skirt"]
    Pk[sk_] += Nk[sk_] * (0.09 * s)

    # LBS do nowej pozy.
    out = np.zeros_like(Pk)
    for i in range(NV):
        acc = np.zeros(3)
        ws = 0.0
        for k, w in W4[i]:
            if w <= 0:
                continue
            kn = KN[k]
            if kn not in T:
                continue
            R, h, nh = T[kn]
            acc += w * (R @ (Pk[i] - h) + nh)
            ws += w
        out[i] = acc / ws if ws > 0 else Pk[i]

    # Nowe spoczynki kości: osie Kenney, początki z MakeHuman.
    glob_new = {}
    rests = []
    for i, n in enumerate(KN):
        B, O = kglob(i)
        B = B / np.linalg.norm(B, axis=0)
        if n in new_head:
            G = (B, new_head[n])
        elif KPAR[i] >= 0 and KN[KPAR[i]] in glob_new:
            # kość bez odpowiednika: zachowaj lokalne przesunięcie (przeskalowane)
            Bp_old, Op_old = kglob(KPAR[i])
            Bp_old = Bp_old / np.linalg.norm(Bp_old, axis=0)
            loc = Bp_old.T @ (O - Op_old)
            Bp, Op = glob_new[KN[KPAR[i]]]
            G = (B, Op + Bp @ loc)
        else:
            G = (B, O)
        glob_new[n] = G
    for i, n in enumerate(KN):
        B, O = glob_new[n]
        if KPAR[i] >= 0:
            Bp, Op = glob_new[KN[KPAR[i]]]
            lb = Bp.T @ B
            lo = Bp.T @ (O - Op)
        else:
            lb, lo = B, O
        rests.append([*lb[:, 0], *lb[:, 1], *lb[:, 2], *lo])
    gl = []
    for n in KN:
        B, O = glob_new[n]
        gl.append([*B[:, 0], *B[:, 1], *B[:, 2], *O])
    return P, out, code, par, J, s, floor, rests, gl, to_k, T, new_head


# Trójkąty całej siatki (do normalnych).
tri_all = []
for g, vi, _ in faces:
    if g.startswith("joint-") or g in ("helper-tongue", "helper-genital", "helper-upper-teeth", "helper-lower-teeth", "helper-hair"):
        continue
    tri_all.append([vi[0], vi[1], vi[2]])
    if len(vi) == 4:
        tri_all.append([vi[0], vi[2], vi[3]])
tri_all_for_normals = np.array(tri_all)

result = {"bones": KN, "variants": {}}
topo = None
for vi_, (name, spec) in enumerate(VARIANTS):
    print("wariant", name, flush=True)
    P, Pk, code, par, J, s, floor, rests, gl, to_k, T, new_head = build_variant(name, spec, vi_ == 0)

    if topo is None:
        # Ciało: usuń skórę stale zakrytą ubraniem (tułów, górę ud, ramiona).
        def hidden(v):
            c = code[v]
            if c == 0 and par[v] < 0.86:
                return True
            if c == 2 and par[v] < 0.42:
                return True
            if c == 1 and par[v] < 0.2:
                return True
            return False

        # Oczy: środek i kierunek „do przodu”.
        eye_c = {}
        for side in ("l", "r"):
            eye_c[side] = P[groups[f"helper-{side}-eye"]].mean(0)
        # Brwi z położenia (układ MakeHuman, decymetry).
        hl = {}
        topo = {}
        for sname, glist in SURF_GROUPS.items():
            keymap = {}
            verts = []
            idx = []
            for g, vi, ti in faces:
                if g not in glist:
                    continue
                if sname == "body" and g == "body" and all(hidden(v) for v in vi):
                    continue
                if sname == "cloth" and all(code[v] in (4, 5) for v in vi):
                    continue
                corner = []
                for v, t in zip(vi, ti):
                    key = (v, t if sname == "body" else 0)
                    if key not in keymap:
                        keymap[key] = len(verts)
                        verts.append((v, t, g))
                    corner.append(keymap[key])
                # Godot: przód = zgodnie z ruchem wskazówek zegara → odwrotna kolejność niż w OBJ.
                idx += [corner[0], corner[2], corner[1]]
                if len(corner) == 4:
                    idx += [corner[0], corner[3], corner[2]]
            topo[sname] = (verts, idx)
        # Włosy: powłoka na skórze głowy.
        body_verts = topo["body"][0]

    # ---- atrybuty (z pierwszego wariantu topologii, wartości z bieżącego) ----
    Nfull = smooth_normals(Pk, tri_all_for_normals)
    var = {"rests": rests, "global": gl, "surfaces": {}}
    ecl = {sd: P[groups[f"helper-{sd}-eye"]].mean(0) for sd in ("l", "r")}
    for sname, (verts, idx) in topo.items():
        vv = np.array([v for v, _, _ in verts])
        pos = Pk[vv]
        nrm = Nfull[vv]
        sv = {"pos": pos.round(6).ravel().tolist(), "nrm": nrm.round(4).ravel().tolist()}
        if vi_ == 0:
            uv = np.array([VT[t] if sname == "body" else [0, 0] for _, t, _ in verts])
            col = np.zeros((len(verts), 4))
            uv2 = np.stack([par[vv], code[vv] / 8.0], axis=1)
            if sname == "body":
                lips = sample(M_LIPS, uv)
                lids = sample(M_LIDS, uv)
                for j, (v, t, g) in enumerate(verts):
                    p = P[v]
                    if g == "body":
                        # brwi: łuk nad każdym okiem
                        bw = 0.0
                        for sd in ("l", "r"):
                            c = ecl[sd]
                            dx = (p[0] - c[0]) * (1 if sd == "l" else -1)
                            dy = p[1] - (c[1] + 0.25 + 0.035 * math.cos((dx - 0.05) * 3.2) - 0.02 * max(0.0, dx - 0.2) * 3.0)
                            if p[2] > c[2] - 0.05 and -0.32 < dx < 0.42:
                                thick = 0.042 + 0.02 * max(0.0, -dx) * 2.5
                                bw = max(bw, math.exp(-(dy / thick) ** 2 * 2.5) * min(1.0, (0.42 - dx) / 0.1) * min(1.0, (dx + 0.32) / 0.08))
                        col[j] = [lips[j], lids[j], bw, 0.0]
                    elif "eye" in g and "lash" not in g:
                        sd = "l" if "-l-" in g else "r"
                        d = p - ecl[sd]
                        d = d / (np.linalg.norm(d) + 1e-9)
                        col[j] = [d[0] * 0.5 + 0.5, d[1] * 0.5 + 0.5, d[2] * 0.5 + 0.5, 0.5]
                    else:
                        col[j] = [0, 0, 0, 1.0]
            else:
                # region jako one-hot (r ręka, g noga, b stopa, a głowa/dłoń) – płynne granice
                cv = code[vv]
                col[:, 0] = cv == 1
                col[:, 1] = cv == 2
                col[:, 2] = cv == 3
                col[:, 3] = (cv == 4) | (cv == 5)
            # wagi
            bones = []
            wts = []
            for v in vv:
                for k, w in W4[v]:
                    bones.append(int(k))
                    wts.append(round(float(w), 4))
            if sname != "body":
                pass
            sv.update({"uv": uv.round(5).ravel().tolist(), "uv2": uv2.round(4).ravel().tolist(),
                       "col": col.round(3).ravel().tolist(), "bones": bones, "weights": wts, "idx": idx})
        var["surfaces"][sname] = sv

    # ---- krótkie włosy: powłoka na górze głowy ----
    hv = []
    hp = []
    bverts = topo["body"][0]
    eye_y = (ecl["l"][1] + ecl["r"][1]) / 2
    head_c = (J["head"][0] + J["head"][1]) / 2
    if vi_ == 0:
        hair_sel = {}
        for j, (v, t, g) in enumerate(bverts):
            if g != "body" or KN[max(wk[v].items(), key=lambda x: x[1])[0]] not in ("Head", "Neck"):
                continue
            p = P[v]
            phi = math.atan2(p[0] - head_c[0], p[2] - head_c[2])  # 0 = przód
            front = math.cos(phi)
            side = abs(math.sin(phi))
            # linia włosów: czoło wysoko, nad uszami, z tyłu nisko
            bound = eye_y + (0.86 * min(1.0, max(front, 0) * 1.4) ** 0.6 + 0.3 * side * (front > -0.2) - 0.95 * max(-front, 0) ** 1.3)
            if front > -0.3 and side > 0.55:
                bound = max(bound, eye_y + 0.33)
            hp_ = p[1] - bound
            if hp_ > -0.3:
                hair_sel[j] = hp_
        HAIR_SEL = hair_sel
    hverts = sorted(HAIR_SEL)
    hmap = {j: n for n, j in enumerate(hverts)}
    bidx = topo["body"][1]
    hidx = []
    for a in range(0, len(bidx), 3):
        tr = bidx[a:a + 3]
        if all(t in hmap for t in tr):
            hidx += [hmap[t] for t in tr]
    hpos = []
    hnrm = []
    hv_ = [bverts[j][0] for j in hverts]
    top = P[[v for v in hv_]][:, 1].max()
    for j in hverts:
        v = bverts[j][0]
        hh = HAIR_SEL[j]
        thick = (0.06 + 0.09 * np.clip((P[v][1] - eye_y) / (top - eye_y), 0, 1)) * s
        hpos.append(Pk[v] + Nfull[v] * thick)
        hnrm.append(Nfull[v])
    sv = {"pos": np.array(hpos).round(6).ravel().tolist(), "nrm": np.array(hnrm).round(4).ravel().tolist()}
    if vi_ == 0:
        huv = [VT[bverts[j][1]] for j in hverts]
        sv.update({"uv": np.array(huv).round(5).ravel().tolist(),
                   "uv2": [x for j in hverts for x in (round(HAIR_SEL[j], 4), 0.0)],
                   "col": [0, 0, 0, 1] * len(hverts),
                   "bones": [KI["Head"], 0, 0, 0] * len(hverts), "weights": [1, 0, 0, 0] * len(hverts), "idx": hidx})
    var["surfaces"]["hair"] = sv

    # ---- długie włosy: zasłona z tyłu głowy do łopatek ----
    hc = to_k(head_c)[0]
    hc = T["Head"][0] @ (hc - T["Head"][1]) + T["Head"][2]
    headtop = Pk[[bverts[j][0] for j in hverts]][:, 2].max()
    eyek = to_k(np.array([0, eye_y, 0]))[0][2]
    rx = (Pk[[bverts[j][0] for j in hverts]][:, 0].max() - Pk[[bverts[j][0] for j in hverts]][:, 0].min()) / 2 + 0.17 * s
    ry = rx * 1.08
    NU, NV_ = 22, 14
    lpos = []
    lnrm = []
    lbones = []
    lw = []
    luv2 = []
    neck_k = new_head["Neck"]
    zc = hc[2]
    hz = headtop - zc
    for jv in range(NV_ + 1):
        tv = jv / NV_
        z = headtop + 0.04 * s - tv * (headtop + 0.04 * s - (eyek - 2.7 * s))
        if z > zc:
            r = math.sqrt(max(0.12, 1.0 - ((z - zc) / (hz + 0.04 * s)) ** 2))
        else:
            r = 1.0 + 0.35 * min(1.0, (zc - z) / (2.2 * s))
        for ju in range(NU + 1):
            a = math.radians(-112 + 224 * ju / NU)
            x = hc[0] + math.sin(a) * rx * r
            y = hc[1] + math.cos(a) * ry * r  # +y = do tyłu (twarz w -y)
            lpos.append([x, y, z])
            nn = np.array([math.sin(a), math.cos(a), 0.15])
            lnrm.append(nn / np.linalg.norm(nn))
            hw = np.clip((z - (neck_k[2] - 0.2 * s)) / (0.8 * s), 0, 1)
            lbones += [KI["Head"], KI["UpperChest"], 0, 0]
            lw += [round(float(hw), 3), round(1 - float(hw), 3), 0, 0]
            luv2 += [round(ju / NU, 4), round(tv, 4)]
    lidx = []
    for jv in range(NV_):
        for ju in range(NU):
            a = jv * (NU + 1) + ju
            b, c, d = a + 1, a + NU + 1, a + NU + 2
            lidx += [a, b, d, a, d, c]
    sv = {"pos": np.array(lpos).round(6).ravel().tolist(), "nrm": np.array(lnrm).round(4).ravel().tolist()}
    if vi_ == 0:
        sv.update({"uv": luv2, "uv2": luv2, "col": [0, 0, 0, 1] * len(lpos), "bones": lbones, "weights": lw, "idx": lidx})
    else:
        sv["bones"] = lbones
        sv["weights"] = lw
    var["surfaces"]["longhair"] = sv
    zs = np.array(var["surfaces"]["body"]["pos"]).reshape(-1, 3)[:, 2]
    var["height"] = float(zs.max() - zs.min())
    var["min_z"] = float(zs.min())
    var["female"] = spec["gender"] < 0.5
    result["variants"][name] = var

json.dump(result, open(OUT, "w"))
print("zapisano", OUT, os.path.getsize(OUT) // 1024, "KB")
