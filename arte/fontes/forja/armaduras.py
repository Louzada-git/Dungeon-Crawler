"""As dez armaduras, esculpidas no corpo do aventureiro (heroi.py): vestem por
cima do gibão e por baixo da meia capa, e deixam braços, cinto e pescoço livres.

python3 armaduras.py [ids...]   grava em jogo/assets/itens/<id>.glb
"""
import json
import math
import sys

import numpy as np
from scipy.spatial.transform import Rotation as R

from boneco import Boneco
from escultor import Escultura, liso, mistura, rgb, tinta
from heroi import so_ossos, tecido, volta
from malha import RAIZ, Glb, rot

V = np.array
# O mesmo de DungeonPlayer.MOUNTS["spine"], no espaço da Spine em descanso.
# (lá o osso é a Spine1, na mesma posição de descanso)
PONTO = (R.from_quat([0.039866824, 0.705982, -0.03986682, 0.705982]).as_matrix(), V([0.0030038357, -0.06060183, -0.025849571]))
ITENS = json.loads((RAIZ / "jogo/data/itens.json").read_text())
SAIDA = RAIZ / "jogo/assets/itens"
_, P, _J = so_ossos()
B = Boneco(); _T, _Q = B.repouso(); _T[B.no["Hips"]] = P["Hips"]; _, G0 = B.mundo(_T, _Q)
q, a, b, c, n = (P[k] for k in ("Hips", "Spine", "Spine1", "Spine2", "Neck"))


def corpo_do_item(o, nome):
    if isinstance(o, dict):
        if nome in o and isinstance(o[nome], dict) and "corpo" in o[nome]: return o[nome]["corpo"]
        for v in o.values():
            r = corpo_do_item(v, nome)
            if r: return r
    return None


def casca(e, m, f, base=0.0, gola=True):
    """Tronco vestido, `f` metros por fora do gibão. `base`: quanto desce abaixo do cinto."""
    e.bola(m, a + [0, 0.045, -0.006], (0.130 + f, 0.085, 0.098 + f), None, 0.0)
    e.bola(m, b + [0, 0.045, -0.006], (0.152 + f, 0.13, 0.106 + f), None, 0.05)
    e.bola(m, c + [0, 0.012, -0.004], (0.172 + f, 0.130 + f * 0.6, 0.112 + f), None, 0.05)
    for s in (-1, 1):
        e.cone(m, n + [s * 0.05, -0.030, 0.0], n + [s * 0.115, -0.040, 0.004], 0.052 + f, 0.050 + f, 0.04)
    if base: e.saia(m, q + [0, 0.075 - base, -0.012], base, 0.176 + f + base * 0.16, 0.140 + f, 9, 0.006, 0.78, 0.35, 0.9, 0.02)
    # Cava do braço e decote.
    for s in (-1, 1): e.bola("forro", P["LeftArm" if s > 0 else "RightArm"] + [s * 0.034, -0.040, 0.0], (0.060, 0.098, 0.082), None, 0.006, True)
    if gola: e.bola("forro", n + [0, 0.045, 0.006], (0.070, 0.062, 0.072), None, 0.008, True)


def cinta(e, m, y, rx, rz, r=0.014, de=0.0, ate=math.tau, sobe=lambda t: 0.0, n_=17):
    e.tubo(m, volta(V([0, y, c[2] + 0.012]), rx, rz, 0.0, de, ate, n_, sobe), [r] * n_, 0.003)


def aneis(cor="8b9196"):
    """Malha de ferro: fileiras de argolas desencontradas."""
    f = tinta(cor, "33373b", "c4c9cb", ("6b3d20", 9, 0.16, 0.55), 12, 0.5, 0.08, None, 4, gasto=0.7, sujo=1.0)
    def g(t):
        k = f(t); ang = np.arctan2(t.p[:, 0], t.p[:, 2] - c[2]); y = t.p[:, 1] / 0.0135
        fila = np.floor(y); u = ang * 0.15 / 0.0150 + 0.5 * (fila % 2)
        d = np.hypot((u - np.floor(u)) - 0.5, (y - fila) - 0.5)
        return k * (0.48 + 0.75 * np.clip(1 - np.abs(d - 0.36) / 0.17, 0, 1))[:, None]
    return g


def escamas_(cor="6f7a80"):
    """Escamas em fileiras, a de cima cobrindo a de baixo."""
    f = tinta(cor, "2a3035", "b9c2c4", ("4c5a45", 8, 0.10, 0.6), 12, 0.5, 0.08, None, 6, gasto=0.8, sujo=1.0)
    def g(t):
        k = f(t); ang = np.arctan2(t.p[:, 0], t.p[:, 2] - c[2]); y = t.p[:, 1] / 0.034
        fila = np.floor(y); u = ang * 0.15 / 0.036 + 0.5 * (fila % 2)
        x, h = (u - np.floor(u)) - 0.5, y - fila
        borda = 0.55 - np.sqrt(np.clip(0.25 - x * x, 0, 1)) * 1.05       # arco de baixo de cada escama
        dentro = np.clip((h - borda) * 6, 0, 1)
        return k * (0.42 + 0.50 * dentro + 0.30 * np.clip(1 - np.abs(h - borda - 0.10) * 9, 0, 1) - 0.25 * np.clip(h - 0.72, 0, 1))[:, None]
    return g


def rebites(base, passo=0.040):
    """Pano com fileiras de rebites (brigantina)."""
    def g(t):
        k = base(t); ang = np.arctan2(t.p[:, 0], t.p[:, 2] - c[2]); y = t.p[:, 1] / passo
        fila = np.floor(y); u = ang * 0.15 / 0.030
        d = np.hypot(((u - np.floor(u)) - 0.5) * 0.030, ((y - fila) - 0.5) * passo)
        k = k * (1 - 0.35 * np.clip(1 - np.abs(y - fila) * 12, 0, 1))[:, None]
        return mistura(k, rgb("b99a5a") * (0.7 + 0.5 * t.n[:, 1:2]), np.clip(1.6 - d / 0.0048, 0, 1))
    return g


def gomos(base, linhas=13, funda=0.8):
    def g(t):
        k = base(t); u = np.arctan2(t.p[:, 0], t.p[:, 2] - c[2]) * linhas / math.pi
        d = np.abs(u - np.round(u))
        return k * (0.86 + 0.24 * np.cos(d * math.pi) - funda * np.clip(1 - d / 0.13, 0, 1) * 0.6)[:, None]
    return g


def couro(cor, esc, cla, s): return tinta(cor, esc, cla, ("1f130a", 9, 0.16, 0.5), 11, 0.7, 0.10, None, s, gasto=0.9, sujo=0.9)
def ferro(cor="8f9499", s=3): return tinta(cor, "34373a", "d2d5d3", ("6e3a1c", 8, 0.18, 0.6), 13, 0.5, 0.06, (50, (1, 0.14, 1), 0.10), s, gasto=1.0, sujo=0.9)


TIRA = tinta("432b18", "1c110a", "77532f", None, 12, 0.6, 0.10, None, 9, gasto=0.9, sujo=0.8)
METAL = ferro("868885", 25); LATAO = tinta("9c7331", "4b3110", "e2bd6a", None, 12, 0.6, 0.08, None, 6, gasto=0.9, sujo=0.9)
FORRO = tecido("5f5138", "2c2417", "85744f", None, 31)
GERAL = {"tira": TIRA, "metal": METAL, "latao": LATAO, "forro": FORRO}
FEITAS = {}


def armadura(nome, tintas):
    def deco(f): FEITAS[nome] = (f, tintas); return f
    return deco


def fivelas(e, xs=(-1, 1), y=0.0):
    """Correias dos lados, abaixo do braço."""
    for s in xs:
        for k in (0.0, 0.075):
            o = b + [s * 0.166, 0.015 + k + y, 0.0]
            e.caixa("tira", o, (0.020, 0.024, 0.120), None, 0.006); e.caixa("metal", o + [s * 0.006, 0, 0.030], (0.018, 0.030, 0.026), None, 0.005)


@armadura("gibao", {"pano": gomos(tecido("9a8a66", "544527", "c9b98c", ("4d3f28", 7, 0.1, 0.5), 41)), "barra": tecido("6f6350", "332c20", "95876a", None, 42)})
def _(e):
    casca(e, "pano", 0.012, 0.13)
    cinta(e, "barra", q[1] - 0.045, 0.208, 0.158, 0.012)
    for i in range(6):       # cordão na frente
        y = 0.115 - i * 0.052; e.cone("tira", b + [-0.018, y, 0.122 + 0.006 * math.sin(i)], b + [0.018, y - 0.026, 0.122], 0.0055)
        e.cone("tira", b + [0.018, y, 0.122], b + [-0.018, y - 0.026, 0.122], 0.0055)


@armadura("manto", {"pano": tecido("46573f", "1d271b", "718660", ("20261a", 6, 0.1, 0.6), 43), "barra": tecido("9a8142", "4b3a1a", "c9b06a", None, 44)})
def _(e):
    casca(e, "pano", 0.014, 0.17)
    e.tubo("pano", [n + [-0.10, -0.03, 0.05], c + [-0.03, -0.02, 0.120], b + [0.08, -0.02, 0.112], a + [0.12, 0.0, 0.07]], [0.040, 0.044, 0.042, 0.034], 0.012, achata=0.40)
    e.tubo("barra", [n + [-0.075, -0.045, 0.065], c + [-0.005, -0.045, 0.134], b + [0.105, -0.045, 0.112]], [0.010] * 3, 0.002)
    cinta(e, "barra", q[1] - 0.085, 0.214, 0.164, 0.011)


@armadura("couro", {"couro": couro("7a5232", "38210f", "aa7a4a", 45), "claro": couro("553720", "28170b", "8a6238", 46)})
def _(e):
    casca(e, "couro", 0.012)
    for i, y in enumerate((0.150, 0.080, 0.010)): cinta(e, "claro", a[1] + y, 0.150 + 0.012 * (2 - i) + 0.004, 0.118 + 0.006 * (2 - i), 0.011)
    e.caixa("claro", c + [0, 0.045, 0.114], (0.20, 0.10, 0.026), rot(x=-8), 0.012, 0.006); e.bola("latao", c + [0.062, 0.045, 0.132], 0.011); e.bola("latao", c + [-0.062, 0.045, 0.132], 0.011)
    fivelas(e)


@armadura("couro_fervido", {"couro": couro("6a3f22", "2b170b", "a06a3c", 47), "claro": couro("8a5a30", "422711", "b98650", 48)})
def _(e):
    casca(e, "couro", 0.015)
    e.cone("couro", c + [0, 0.07, 0.112], a + [0, 0.03, 0.100], 0.020, 0.012, 0.035)
    for s in (-1, 1):
        e.tubo("claro", [n + [s * 0.085, -0.06, 0.055], c + [s * 0.108, 0.0, 0.094], b + [s * 0.085, 0.01, 0.106], b + [s * 0.015, -0.055, 0.112]], [0.0085] * 4, 0.004)
        e.caixa("claro", n + [s * 0.098, 0.016, 0.030], (0.062, 0.020, 0.090), rot(z=-s * 14), 0.008, 0.006); e.bola("metal", n + [s * 0.098, 0.022, 0.062], 0.010)
    for i in range(3): cinta(e, "claro", a[1] + 0.070 - i * 0.045, 0.150, 0.118, 0.0095)
    fivelas(e)


@armadura("brigantina", {"pano": rebites(tecido("5f2f30", "2a1214", "8c5049", ("241012", 8, 0.12, 0.5), 49)), "barra": couro("4a2f1c", "1e1109", "7a5434", 50)})
def _(e):
    casca(e, "pano", 0.016, 0.12)
    cinta(e, "barra", q[1] - 0.035, 0.208, 0.160, 0.012); fivelas(e)
    for s in (-1, 1): e.caixa("metal", n + [s * 0.100, 0.018, 0.030], (0.066, 0.018, 0.086), rot(z=-s * 14), 0.008, 0.004)


@armadura("camisa_malha", {"malha": aneis(), "barra": couro("5b3d24", "27170b", "8d6238", 51)})
def _(e):
    casca(e, "malha", 0.012, 0.16)
    cinta(e, "barra", n[1] - 0.030, 0.098, 0.088, 0.010, sobe=lambda t: -0.030 * math.cos(t))


@armadura("cota", {"malha": aneis("7c848b"), "barra": couro("5b3d24", "27170b", "8d6238", 52), "pano": tecido("3d4a5c", "1a212c", "62748a", ("1c1a18", 7, 0.1, 0.5), 53)})
def _(e):
    casca(e, "malha", 0.014, 0.19)
    e.caixa("pano", c + [0, -0.075, 0.108], (0.150, 0.33, 0.036), rot(x=4), 0.012, 0.004); e.caixa("barra", c + [0, 0.095, 0.112], (0.158, 0.022, 0.038), rot(x=-14), 0.008, 0.0)
    e.bola("latao", c + [0, -0.010, 0.130], (0.030, 0.034, 0.010), None, 0.002)
    e.cone("latao", c + [0, -0.06, 0.129], c + [0, 0.05, 0.129], 0.0065); e.cone("latao", c + [-0.042, -0.010, 0.129], c + [0.042, -0.010, 0.129], 0.0065)


@armadura("escamas", {"escama": escamas_(), "barra": couro("4a2f1c", "1e1109", "7a5434", 54)})
def _(e):
    casca(e, "escama", 0.016, 0.15)
    cinta(e, "barra", n[1] - 0.034, 0.100, 0.092, 0.012, sobe=lambda t: -0.030 * math.cos(t)); cinta(e, "barra", q[1] - 0.065, 0.212, 0.163, 0.010); fivelas(e)


@armadura("peitoral", {"aco": ferro("8f969b", 55), "borda": ferro("6a6f72", 56)})
def _(e):
    casca(e, "aco", 0.016)
    e.cone("aco", c + [0, 0.05, 0.118], b + [0, 0.02, 0.126], 0.022, 0.026, 0.05); e.cone("aco", b + [0, 0.02, 0.126], a + [0, 0.02, 0.106], 0.026, 0.012, 0.05)
    cinta(e, "borda", a[1] + 0.012, 0.148, 0.116, 0.012)
    cinta(e, "borda", n[1] - 0.030, 0.098, 0.090, 0.0095, sobe=lambda t: -0.040 * math.cos(t)); fivelas(e)
    for s in (-1, 1): e.caixa("tira", n + [s * 0.098, 0.018, 0.028], (0.040, 0.016, 0.094), rot(z=-s * 14), 0.006, 0.002); e.bola("latao", n + [s * 0.096, 0.004, 0.078], 0.009)


@armadura("placas", {"aco": ferro("a4abb0", 57), "borda": LATAO})
def _(e):
    casca(e, "aco", 0.018)
    e.cone("aco", c + [0, 0.06, 0.120], b + [0, 0.02, 0.132], 0.020, 0.026, 0.05); e.cone("aco", b + [0, 0.02, 0.132], a + [0, 0.02, 0.110], 0.026, 0.012, 0.05)
    for i in range(4): e.saia("aco", q + [0, 0.045 - 0.040 * i, -0.012], 0.056, 0.176 + 0.010 * i, 0.160 + 0.010 * i, 0, 0.0, 0.80, k=0.002)       # faldas
    for i, r in ((0, 0.0085), (1, 0.0085)): e.tubo("borda", [c + [-0.12 + 0.02 * i, 0.055 - 0.085 * i, 0.088 + 0.012 * i], c + [0, 0.040 - 0.105 * i, 0.136], c + [0.12 - 0.02 * i, 0.055 - 0.085 * i, 0.088 + 0.012 * i]], [r * 0.8] * 3, 0.003)
    cinta(e, "borda", n[1] - 0.022, 0.098, 0.092, 0.010, sobe=lambda t: -0.036 * math.cos(t)); cinta(e, "borda", q[1] - 0.072, 0.206, 0.164, 0.009)
    for s in (-1, 1):
        for k in range(2): e.bola("aco", n + [s * (0.104 + 0.022 * k), 0.012 - 0.016 * k, 0.018], (0.056, 0.024, 0.066 - 0.006 * k), rot(z=-s * (16 + 10 * k)), 0.002)
    fivelas(e)


if __name__ == "__main__":
    for nome in [x for x in sys.argv[1:] if not x.startswith("--")] or FEITAS:
        f, tintas = FEITAS[nome]
        e = Escultura(); f(e)
        e.esculpir(1100, 0.0055).pintar({**GERAL, **tintas}, 256)
        lugar = corpo_do_item(ITENS, nome)
        # Do corpo em descanso para o ponto da armadura, desfazendo a posição e a escala do item.
        g = G0[B.no["Spine"]]; m = g @ PONTO[0]; o = P["Spine"] + g @ PONTO[1]; esc = V(lugar["escala"], float)
        e.V = ((e.V - o) @ m - V(lugar["pos"], float)) / esc
        e.VN = (e.VN @ m) * esc; e.VN /= np.linalg.norm(e.VN, axis=1, keepdims=True)
        glb = Glb(); glb.g["meshes"].append({"name": nome, "primitives": [e.primitiva(glb)]}); glb.g["nodes"].append({"name": nome + "_mesh", "mesh": 0})
        glb.g["materials"][0]["name"] = nome; glb.g["images"][0]["name"] = nome
        glb.gravar(SAIDA / (nome + ".glb")); print(f"  {nome}: {len(e.F)} triângulos")
