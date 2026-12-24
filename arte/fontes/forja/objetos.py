"""Móveis e adereços esculpidos: quinas gastas, veio da madeira, ferrugem, limo.

python3 objetos.py [nomes]
"""
import math
import sys

import numpy as np

from bichos import BASE_OSSO, COURO, FERRO, FERRO_PRETO, FOGO, FUNDO, LATAO, cranio, pano
from escultor import Escultura, liso, mistura, rgb, tinta
from malha import SAIDA, Glb, rot

V = np.array
TODOS = {}


def obj(nome, pasta="", tri=700, passo=0.010, tam=128, luzes=(), chao=(0.12, 0.10, 0.08), rugas=0.0, semente=1, chato=2.4):
    def deco(f):
        def faz():
            e = Escultura(rugas=rugas)
            e.chato = chato
            f(e, np.random.default_rng(semente))
            e.esculpir(tri, passo); e.pintar(MOVEL, tam, luzes, V(chao))
            grava(nome, [(nome, e, (0, 0, 0))], pasta)
        TODOS[(pasta + "/" if pasta else "") + nome] = faz
        return f
    return deco


def grava(nome, partes, pasta=""):
    g = Glb()
    g.g["scenes"][0]["nodes"] = list(range(len(partes)))
    for i, (n, e, onde) in enumerate(partes):
        g.g["meshes"].append({"name": n, "primitives": [e.primitiva(g)]})
        g.g["nodes"].append({"name": n + "_mesh", "mesh": i, "translation": [float(v) for v in onde]})
    g.gravar(SAIDA / pasta / (nome + ".glb"))
    print(f"  {pasta + '/' if pasta else ''}{nome}: {sum(len(e.F) for _, e, _ in partes)} triângulos")


def madeira(base, escuro, claro, eixo, semente):
    est = [1.0, 1.0, 1.0]; est[eixo] = 0.10
    f = tinta(base, escuro, claro, None, 6, 0.55, 0.08, (30, tuple(est), 0.42), semente, gasto=0.8, sujo=1.0)
    no = tinta(escuro, "120a05", base)
    def g(t):
        c = f(t)
        k = t.esticado(7, tuple(est), 2, semente + 30)
        return mistura(c, no(t), np.clip((k - 0.42) * 6, 0, 1) * 0.7)
    return g


MOVEL = {**BASE_OSSO, "preto": FERRO_PRETO, "chama": FOGO["chama"], "carvao": FOGO["carvao"], "racha": FOGO["racha"], "claro": FOGO["claro"],
         "mx": madeira("6b4727", "2f1b0d", "a5763f", 0, 1), "my": madeira("6b4727", "2f1b0d", "a5763f", 1, 2), "mz": madeira("6b4727", "2f1b0d", "a5763f", 2, 3),
         "ex": madeira("48301c", "1c1008", "7c5a36", 0, 4), "ey": madeira("48301c", "1c1008", "7c5a36", 1, 5), "ez": madeira("48301c", "1c1008", "7c5a36", 2, 6),
         "barro": tinta("9a5d3a", "4a2614", "cf9468", ("3a2a1c", 8, 0.18, 0.5), 9, 0.6, 0.08, None, 7, gasto=0.7, sujo=1.0),
         "faixa": tinta("d2b98a", "7f6640", "efdcb4", sujo=0.9), "juta": pano("93794f", "4a381e", "c7ad7c", ("3a2c18", 7, 0.1, 0.5), 8),
         "palha": pano("a08a52", "5a4722", "d6c486", None, 9), "manta": pano("5c6b45", "28301c", "93a06e", ("20180f", 7, 0.1, 0.5), 10), "linho": pano("b7ab8a", "6d6146", "e2d8b8", None, 12),
         "pedra": tinta("7d7b74", "35342f", "b9b6aa", ("4c5a38", 7, 0.10, 0.55), 9, 0.7, 0.12, None, 13, gasto=0.9, sujo=1.0, pinga=("2a2a24", 10, 0.18, 0.5)),
         "clara": tinta("a89f8a", "57503f", "ddd5be", ("5d6a44", 7, 0.16, 0.5), 9, 0.7, 0.10, None, 14, gasto=0.9, sujo=1.0, pinga=("3b372b", 10, 0.16, 0.5)),
         "umida": tinta("5f706b", "22302c", "9fb3aa", ("46692f", 6, 0.02, 0.8), 9, 0.7, 0.12, None, 15, gasto=0.9, sujo=1.0, pinga=("1c2a20", 10, 0.12, 0.6)),
         "seca": tinta("8b7550", "3f3018", "c9b283", ("4a3a22", 7, 0.10, 0.5), 9, 0.7, 0.12, None, 16, gasto=0.9, sujo=1.0, pinga=("2c2010", 10, 0.18, 0.5)),
         "basalto": tinta("474040", "191516", "857a74", ("6b2a10", 8, 0.22, 0.5), 9, 0.7, 0.12, None, 17, gasto=0.9, sujo=1.0),
         "cera": tinta("dcc890", "94783e", "f6ecc8", sujo=0.6), "chaminha": lambda t: mistura(np.broadcast_to(rgb("ff8a24"), (len(t.p), 3)), rgb("fff0b0"), (t.n[:, 1] * -1 + 0.6)),
         "sangue": tinta("3f0a0c", "1c0406", "5e1614", sujo=0.6), "runa": liso("7fe8d6"), "chapeu": lambda t: mistura(np.broadcast_to(rgb("2f9c94"), (len(t.p), 3)), rgb("c4fff2"), 0.35 + t.ruido(14, 3, 5) * 1.6 + t.quina * 0.2),
         "talo": tinta("b9c7a8", "5b6b58", "e8f0d8", None, 20, 0.6, sujo=0.9), "agua": liso("6fd8e8"), "folha": tinta("4c6a34", "1c2c14", "86a454"),
         "ouro": tinta("c9962e", "6b430c", "ffe08a", None, 14, 0.6, gasto=1.0, sujo=0.9), "rubi": tinta("b3202c", "4a0610", "ff7a7a", None, 14, 0.6, gasto=1.0), "jade": tinta("2f9a78", "0d3f30", "a4f0d0", None, 14, 0.6, gasto=1.0)}


# ------------------------------------------------------------------ madeira

def bau_corpo(e):
    for i in range(3): e.caixa("mx" if i % 2 else "ex", (0, 0.105 + 0.125 * i, 0), (0.94, 0.120, 0.50), None, 0.014)
    for x in (-0.36, 0.36):
        e.caixa("ferro", (x, 0.215, 0), (0.070, 0.39, 0.535), None, 0.012)
        for y in (0.08, 0.215, 0.35):
            for z in (-0.268, 0.268): e.bola("ferro", (x, y, z), (0.017, 0.017, 0.014), None, 0.003)
    for x in (-0.47, 0.47):
        for z in (-0.25, 0.25): e.caixa("ferro", (x, 0.20, z), (0.055, 0.40, 0.055), None, 0.012)
        e.tubo("ferro", [(x * 1.03, 0.30, -0.08), (x * 1.11, 0.24, -0.07), (x * 1.11, 0.24, 0.07), (x * 1.03, 0.30, 0.08)], [0.014] * 4, 0.006)
    e.caixa("latao", (0, 0.33, 0.262), (0.15, 0.15, 0.03), None, 0.014)
    e.cone("fundo", (0, 0.335, 0.24), (0, 0.335, 0.30), 0.017, 0.017, 0.0, tira=True); e.caixa("fundo", (0, 0.30, 0.28), (0.015, 0.05, 0.03), None, 0.003, 0.0, tira=True)


def bau_tampa(e):
    """Tampa curva; a origem é a dobradiça, atrás."""
    c = V([0, -0.02, 0.25])
    for i in range(6):
        a = math.pi * (i + 0.5) / 6
        p = c + V([0, math.sin(a) * 0.165, -math.cos(a) * 0.225])
        e.caixa("mx" if i % 2 else "ex", p, (0.95, 0.050, 0.135), rot(x=math.degrees(math.atan2(-math.cos(a) * 0.165, math.sin(a) * 0.225))), 0.012, 0.01)
    e.bola("ex", c + [0, 0.0, 0], (0.455, 0.150, 0.215), None, 0.01); e.caixa("ex", c + [0, -0.12, 0], (1.1, 0.24, 0.7), None, 0.0, 0.0, tira=True)
    for x in (-0.36, 0.36): e.tubo("ferro", [c + V([x, math.sin(a) * 0.188 + 0.004, -math.cos(a) * 0.250]) for a in np.linspace(0.02, math.pi - 0.02, 9)], [0.030] * 9, 0.004, achata=0.5, eixo_achata=(0, 1, 0))
    e.caixa("latao", c + [0, 0.02, 0.262], (0.11, 0.10, 0.03), None, 0.012)


def _bau():
    a = Escultura(); a.chato = 2.4; bau_corpo(a); a.esculpir(900, 0.0085); a.pintar(MOVEL, 128, (), V([0.12, 0.10, 0.08]))
    b = Escultura(); bau_tampa(b); b.esculpir(600, 0.0085); b.pintar(MOVEL, 128)
    grava("bau", [("bau_corpo", a, (0, 0, 0)), ("bau_tampa", b, (0, 0.42, -0.25))])
TODOS["bau"] = _bau


@obj("barril", tri=1000, chato=3.0)
def _(e, r):
    n = 12
    e.cone("ey", (0, 0.06, 0), (0, 0.76, 0), 0.255, 0.255)
    for i in range(n):
        a = math.tau * i / n
        p = lambda y, q: (math.sin(a) * q, y, math.cos(a) * q)
        e.tubo("my", [p(0.04, 0.262), p(0.22, 0.300), p(0.42, 0.315), p(0.62, 0.297), p(0.80, 0.258)], [0.070, 0.082, 0.087, 0.081, 0.069], 0.004, achata=0.42, eixo_achata=(math.sin(a), 0, math.cos(a)))
    e.cone("fundo", (0, 0.80, 0), (0, 0.95, 0), 0.215, 0.215, 0.004, tira=True); e.cone("mx", (0, 0.735, 0), (0, 0.750, 0), 0.22, 0.22, 0.0)
    e.cone("fundo", (0.09, 0.75, 0.04), (0.09, 0.80, 0.04), 0.022, 0.022, 0.0, tira=True); e.cone("ey", (0.09, 0.74, 0.04), (0.09, 0.785, 0.04), 0.018, 0.018)
    for y, q in ((0.10, 0.306), (0.27, 0.340), (0.57, 0.338), (0.73, 0.306)): e.cone("ferro", (0, y - 0.016, 0), (0, y + 0.016, 0), q, q, 0.003); e.bola("ferro", (0, y, q), (0.02, 0.02, 0.018), None, 0.004)


@obj("caixote", tri=850)
def _(e, r):
    e.caixa("fundo", (0, 0.31, 0), (0.56, 0.54, 0.56), None, 0.01)
    for i in range(4):
        y = 0.095 + 0.145 * i
        for g, m in ((0, "mx"), (90, "mx")):
            for s in (-1, 1): e.caixa(m if i % 2 else "ex", rot(y=g) @ V([0, y, s * 0.29]), (0.60, 0.132, 0.036), rot(y=g, z=r.uniform(-1.2, 1.2)), 0.009)
        e.caixa("mz" if i % 2 else "ez", (-0.225 + 0.15 * i, 0.615, 0), (0.138, 0.036, 0.62), rot(y=r.uniform(-1.5, 1.5)), 0.009)
    for x in (-1, 1):
        for z in (-1, 1): e.caixa("ey", (x * 0.298, 0.31, z * 0.298), (0.085, 0.63, 0.085), None, 0.012)
    for g in (0, 90, 180, 270):
        e.caixa("ex", rot(y=g) @ V([0, 0.31, 0.322]), (0.74, 0.080, 0.030), rot(y=g) @ rot(z=40), 0.008)
        for x, y in ((-0.26, 0.10), (0.26, 0.52)): e.bola("ferro", rot(y=g) @ V([x, y, 0.340]), 0.013, None, 0.002)


@obj("mesa", tri=700)
def _(e, r):
    for i in range(4): e.caixa("mx" if i % 2 else "ex", (r.uniform(-.015, .015), 0.765, -0.276 + 0.184 * i), (1.42 + r.uniform(-.03, .03), 0.052, 0.176), rot(z=r.uniform(-.4, .4)), 0.013)
    for x in (-0.55, 0.55):
        for z in (-0.25, 0.25): e.cone("ey", (x, 0.73, z), (x * 1.04, 0.0, z * 1.06), 0.050, 0.040, 0.01)
        e.caixa("ez", (x, 0.70, 0), (0.07, 0.075, 0.62), None, 0.012); e.caixa("ez", (x * 1.02, 0.20, 0), (0.055, 0.06, 0.55), None, 0.012)
    e.caixa("mx", (0, 0.20, 0), (1.16, 0.075, 0.045), None, 0.012)
    e.cone("cera", (0.05, 0.79, -0.12), (0.05, 0.89, -0.12), 0.034, 0.026, 0.02); e.caixa("ferro", (-0.10, 0.80, 0.10), (0.26, 0.012, 0.035), rot(y=28), 0.004); e.cone("couro", (-0.21, 0.802, 0.04), (-0.29, 0.802, 0.00), 0.016, 0.014)


@obj("banco", tri=420)
def _(e, r):
    for z in (-0.095, 0.095): e.caixa("mx", (0, 0.45, z), (1.04, 0.055, 0.182), rot(z=z * 6), 0.014)
    for x in (-0.40, 0.40):
        e.caixa("ez", (x, 0.40, 0), (0.07, 0.05, 0.34), None, 0.01)
        for z in (-0.12, 0.12): e.cone("ey", (x, 0.42, z), (x * 1.08, 0.0, z * 1.25), 0.036, 0.028, 0.01)
    e.cone("ex", (-0.42, 0.15, 0), (0.42, 0.15, 0), 0.022, 0.022, 0.01)


@obj("catre", tri=900, rugas=0.003)
def _(e, r):
    for x in (-0.38, 0.38): e.caixa("ez", (x, 0.30, 0), (0.075, 0.11, 1.95), None, 0.016); [e.cone("ey", (x, 0.44 if z < 0 else 0.36, z), (x, 0.0, z), 0.046, 0.038, 0.01) for z in (-0.92, 0.92)]
    for z in (-0.92, 0.92): e.caixa("ex", (0, 0.32, z), (0.78, 0.12, 0.06), None, 0.014)
    e.caixa("palha", (0, 0.385, 0), (0.76, 0.13, 1.84), None, 0.055, 0.02); e.caixa("palha", (0, 0.44, 0.2), (0.62, 0.10, 1.2), None, 0.045, 0.06)
    e.caixa("manta", (0.02, 0.465, 0.28), (0.84, 0.055, 1.16), rot(y=3), 0.025, 0.02); e.caixa("manta", (0.415, 0.36, 0.30), (0.045, 0.24, 1.05), rot(y=3, z=-5), 0.02, 0.05)
    for i in range(4): e.cone("manta", (-0.36, 0.492, -0.12 + 0.26 * i), (0.38, 0.496, -0.04 + 0.26 * i), 0.020, 0.012, 0.03)
    e.bola("linho", (0, 0.49, -0.66), (0.27, 0.085, 0.165), rot(y=8), 0.01)


@obj("vaso", tri=420)
def _(e, r):
    e.tubo("barro", [(0, 0.05, 0), (0, 0.17, 0), (0, 0.30, 0), (0, 0.40, 0), (0, 0.46, 0)], [0.095, 0.185, 0.190, 0.095, 0.110], 0.05)
    e.cone("barro", (0, 0.012, 0), (0, 0.035, 0), 0.105, 0.10, 0.01); e.cone("barro", (0, 0.465, 0), (0, 0.485, 0), 0.128, 0.128, 0.01)
    e.cone("fundo", (0, 0.40, 0), (0, 0.60, 0), 0.078, 0.095, 0.004, tira=True)
    for y, q in ((0.225, 0.196), (0.262, 0.198)): e.cone("faixa", (0, y - 0.006, 0), (0, y + 0.006, 0), q, q, 0.002)
    for s in (-1, 1): e.tubo("barro", [(s * 0.10, 0.44, 0), (s * 0.195, 0.43, 0), (s * 0.205, 0.33, 0), (s * 0.17, 0.28, 0)], [0.018] * 4, 0.012)


@obj("saco", tri=520, rugas=0.006)
def _(e, r):
    e.bola("juta", (0, 0.17, 0), (0.24, 0.20, 0.205)); e.bola("juta", (0.03, 0.10, 0.03), (0.25, 0.12, 0.21), None, 0.06); e.cone("juta", (0.01, 0.30, 0), (0.03, 0.42, 0.0), 0.14, 0.050, 0.06)
    e.cone("juta", (0.03, 0.44, 0.0), (0.05, 0.53, 0.01), 0.040, 0.092, 0.02); e.cone("fundo", (0.05, 0.53, 0.01), (0.055, 0.60, 0.01), 0.05, 0.08, 0.004, tira=True); e.cone("couro", (0.03, 0.425, 0), (0.03, 0.445, 0), 0.056, 0.056, 0.006)
    for i in range(6): a = i * 1.05; e.cone("juta", (0.03 + math.sin(a) * .045, 0.41, math.cos(a) * .045), (math.sin(a) * 0.19, 0.24, math.cos(a) * 0.165), 0.016, 0.006, 0.035)
    e.caixa("vermelho", (0.0, 0.17, 0.205), (0.11, 0.10, 0.02), rot(x=-8, z=9), 0.008, 0.004)


@obj("tocha", tri=260, passo=0.007, tam=64, chao=(0.1, 0.09, 0.08))
def _(e, r):
    e.cone("ey", (0, 0.02, 0.05), (0, 0.50, 0.0), 0.024, 0.032); e.cone("juta", (0, 0.46, 0.0), (0, 0.63, -0.012), 0.056, 0.044, 0.01); e.cone("fundo", (0, 0.60, -0.01), (0, 0.66, -0.014), 0.045, 0.030, 0.01)
    e.cone("ferro", (0, 0.45, 0.003), (0, 0.47, 0.002), 0.052, 0.054, 0.002); e.cone("ferro", (0, 0.55, -0.006), (0, 0.565, -0.007), 0.058, 0.058, 0.002)
    e.tubo("ferro", [(0, 0.20, 0.035), (0, 0.17, -0.06), (0, 0.24, -0.13)], [0.014, 0.014, 0.016], 0.008); e.cone("ferro", (0, 0.20, 0.032), (0, 0.225, 0.029), 0.040, 0.040, 0.002)


@obj("carroca", "cisternas", tri=1000)
def _(e, r):
    for i in range(4): e.caixa("mz" if i % 2 else "ez", (-0.285 + 0.19 * i, 0.47, 0), (0.182, 0.045, 1.12), None, 0.01)
    for s in (-1, 1):
        for i in range(2): e.caixa("mz", (s * 0.40, 0.57 + 0.115 * i, 0), (0.038, 0.108, 1.12), None, 0.009)
        for z in (-0.45, 0.0, 0.45): e.caixa("ey", (s * 0.43, 0.60, z), (0.04, 0.30, 0.055), None, 0.009)
        a = (s * 0.50, 0.31, 0.12) if s > 0 else (s * 0.50, 0.31, 0.12)
        for t in np.linspace(0, math.tau, 13)[:-1]:
            u = t + math.tau / 12; p = lambda q, k: (a[0], a[1] + math.sin(q) * k, a[2] + math.cos(q) * k)
            e.cone("ey", p(t, 0.275), p(u, 0.275), 0.034, 0.034, 0.01); e.cone("ferro", p(t, 0.305), p(u, 0.305), 0.017, 0.017, 0.003)
        for t in np.linspace(0, math.pi, 5)[:-1]: e.cone("ey", p(t, 0.26), p(t + math.pi, 0.26), 0.020, 0.020, 0.008)
        e.cone("ferro", (s * 0.44, 0.31, 0.12), (s * 0.55, 0.31, 0.12), 0.050, 0.040, 0.008); e.cone("ez", (s * 0.30, 0.47, 0.5), (s * 0.30, 0.10, 1.05), 0.036, 0.030, 0.02)
    e.cone("ferro", (-0.5, 0.31, 0.12), (0.5, 0.31, 0.12), 0.028, 0.028, 0.0)
    for x, y, z, q in ((0.10, 0.60, -0.25, .19), (-0.17, 0.57, 0.02, .15), (0.14, 0.56, 0.22, .14), (-0.12, 0.60, -0.36, .13)): e.caixa("umida", (x, y, z), (q * 1.5, q, q * 1.3), rot(*r.uniform(-30, 30, 3)), 0.04)


# ------------------------------------------------------------------ pedra e metal

def base_quadrada(e, m, l=0.82, alto=0.38):
    e.caixa(m, (0, 0.06, 0), (l, 0.12, l), None, 0.020); e.caixa(m, (0, alto * 0.55, 0), (l * 0.84, alto * 0.75, l * 0.84), None, 0.018, 0.01); e.caixa(m, (0, alto - 0.03, 0), (l * 0.95, 0.08, l * 0.95), None, 0.022, 0.01)


@obj("estatua", "cisternas", chato=0.8, tri=1500, tam=256, rugas=0.004, passo=0.011)
def _(e, r):
    base_quadrada(e, "umida")
    e.saia("umida", (0, 0.36, 0), 0.74, 0.26, 0.165, 9, 0.026, 0.85, 0.5, 0.7); e.cone("umida", (0, 1.05, 0), (0, 1.38, 0.0), 0.155, 0.185, 0.05, 0.75); e.cone("umida", (-0.17, 1.43, 0), (0.17, 1.43, 0), 0.075, 0.075, 0.06)
    e.cone("umida", (0, 1.44, 0), (0, 1.60, 0.02), 0.058, 0.055, 0.03); e.bola("umida", (0, 1.70, 0.02), (0.088, 0.115, 0.100), None, 0.02); e.bola("umida", (0, 1.73, -0.035), (0.118, 0.135, 0.115), None, 0.02); e.cone("umida", (0, 1.68, -0.08), (0, 1.36, -0.11), 0.09, 0.13, 0.05, 0.6)
    for s in (-1, 1): e.tubo("umida", [(s * 0.21, 1.41, 0), (s * 0.27, 1.17, 0.10), (s * 0.13, 1.05, 0.29)], [0.068, 0.055, 0.042], 0.03); e.bola("fundo", (s * 0.032, 1.705, 0.112), (0.020, 0.012, 0.014), None, 0.01, True)
    e.tubo("clara", [(0, 0.92, 0.26), (0, 1.04, 0.29), (0, 1.17, 0.31), (0, 1.25, 0.33), (0, 1.29, 0.34)], [0.055, 0.115, 0.125, 0.060, 0.078], 0.03); e.cone("fundo", (0, 1.27, 0.335), (0, 1.36, 0.36), 0.045, 0.06, 0.004, tira=True)
    e.caixa("clara", (0.16, 1.62, 0.12), (0.2, 0.2, 0.2), rot(20, 30, 40), 0.02, 0.01, tira=True)


@obj("estatua", "ossario", chato=0.8, tri=1500, tam=256, rugas=0.004, passo=0.011)
def _(e, r):
    base_quadrada(e, "seca")
    e.saia("clara", (0, 0.36, 0), 1.0, 0.31, 0.19, 11, 0.032, 0.85, 0.2, 0.7); e.cone("clara", (0, 1.25, 0), (0, 1.52, 0), 0.19, 0.20, 0.06, 0.8); e.cone("clara", (0, 1.58, 0), (0, 1.80, 0.0), 0.15, 0.13, 0.06)
    e.bola("clara", (0, 1.86, -0.01), (0.145, 0.185, 0.155), None, 0.03); e.cone("clara", (0, 1.99, -0.05), (0, 2.03, -0.12), 0.06, 0.02, 0.04); e.bola("fundo", (0, 1.83, 0.13), (0.092, 0.130, 0.105), None, 0.02, True)
    for s in (-1, 1):
        e.tubo("clara", [(s * 0.21, 1.50, 0), (s * 0.27, 1.25, 0.12), (s * 0.05, 1.22, 0.30)], [0.085, 0.080, 0.060], 0.04); e.cone("clara", (s * 0.20, 1.24, 0.16), (s * 0.18, 0.92, 0.17), 0.08, 0.045, 0.06)
        for i in range(3): e.cone("clara", (s * 0.022, 1.20 + 0.0 * i, 0.31), (s * (0.010), 1.40 - 0.03 * i, 0.30 + 0.018 * i), 0.018, 0.012, 0.01)
    e.tubo("clara", [(0.02 + math.sin(t) * 0.02, 1.16 - 0.06 * t, 0.33) for t in range(6)], [0.016] * 6, 0.004)


def coluna(e, m, enfeite):
    e.caixa(m, (0, 0.07, 0), (0.84, 0.14, 0.84), None, 0.024); e.cone(m, (0, 0.17, 0), (0, 0.21, 0), 0.355, 0.345, 0.02); e.cone(m, (0, 0.27, 0), (0, 0.29, 0), 0.315, 0.305, 0.02)
    for i, (a, b) in enumerate(((0.31, 0.86), (0.875, 1.40), (1.415, 1.93))): e.cone(m, (0, a + 0.02, 0), (0, b - 0.02, 0), 0.272 - 0.008 * i, 0.268 - 0.008 * i, 0.0)
    e.cone(m, (0, 0.1, 0), (0, 2.1, 0), 0.245, 0.235, 0.0)
    e.cone(m, (0, 1.95, 0), (0, 2.03, 0), 0.26, 0.33, 0.02); e.caixa(m, (0, 2.17, 0), (0.80, 0.24, 0.80), None, 0.026, 0.01)
    enfeite(e)


@obj("pilar", "cisternas", tri=900, tam=256, rugas=0.007, passo=0.013)
def _(e, r):
    def enfeite(e):
        for i in range(8): a = math.tau * i / 8; e.cone("umida", (math.sin(a) * .285, 0.34, math.cos(a) * .285), (math.sin(a) * .270, 1.9, math.cos(a) * .270), 0.032, 0.030, 0.02, tira=True)
        e.caixa("umida", (0.30, 1.25, 0.18), (0.3, 0.34, 0.3), rot(20, 40, 30), 0.03, 0.02, tira=True)
        for i in range(5): a = 0.6 * i; e.tubo("folha", [(math.sin(a) * .29, 2.02, math.cos(a) * .29), (math.sin(a + .15) * .30, 1.72, math.cos(a + .15) * .30), (math.sin(a + .1) * .29, 1.72 - 0.12 * (1 + i % 3), math.cos(a + .1) * .29)], [0.045, 0.034, 0.010], 0.03)
    coluna(e, "umida", enfeite)


@obj("pilar", "ossario", tri=1900, tam=256, rugas=0.003, passo=0.011)
def _(e, r):
    def enfeite(e):
        for i in range(13):
            a = math.tau * i / 13
            for y0, y1 in ((0.34, 0.88), (0.94, 1.48)):
                p = lambda y, q=0.285: (math.sin(a + (y - y0) * 0.25) * q, y, math.cos(a + (y - y0) * 0.25) * q)
                e.tubo("osso" if (i + int(y0)) % 3 else "velho", [p(y0), p(y0 + 0.08), p(y1 - 0.08), p(y1)], [0.038, 0.025, 0.025, 0.040], 0.01)
        for y in (0.91, 1.51): e.cone("seca", (0, y - 0.012, 0), (0, y + 0.012, 0), 0.325, 0.325, 0.006)
        for i in range(6): a = math.tau * i / 6; cranio(e, V([math.sin(a) * 0.215, 1.60, math.cos(a) * 0.215]), 1.28, rot(y=math.degrees(a)), "osso", None)
    coluna(e, "seca", enfeite)


@obj("pilar", "fornalhas", tri=1000, tam=256, passo=0.012, luzes=("chama",))
def _(e, r):
    e.caixa("preto", (0, 0.08, 0), (0.88, 0.16, 0.88), None, 0.024); e.caixa("basalto", (0, 0.24, 0), (0.72, 0.18, 0.72), None, 0.03); e.caixa("preto", (0, 2.17, 0), (0.86, 0.26, 0.86), None, 0.028); e.caixa("basalto", (0, 1.98, 0), (0.70, 0.16, 0.70), None, 0.03)
    e.caixa("chama", (0, 1.12, 0), (0.42, 1.6, 0.42))
    for x in (-1, 1):
        for z in (-1, 1): e.caixa("ferro", (x * 0.24, 1.12, z * 0.24), (0.15, 1.66, 0.15), None, 0.020)
    for y, a in ((0.50, 0.34), (1.72, 0.40)): e.caixa("ferro", (0, y, 0), (0.55, a, 0.55), None, 0.016)
    e.caixa("ferro", (0, 1.12, 0), (0.56, 0.11, 0.56), None, 0.016)
    for g in range(4):
        G = rot(y=90 * g)
        for x in (-0.09, 0.0, 0.09): e.cone("preto", G @ V([x, 0.6, 0.235]), G @ V([x, 1.6, 0.235]), 0.016, 0.016)
        for x in (-0.24, 0.24):
            for y in (0.42, 0.62, 1.12, 1.62, 1.84): e.bola("latao", G @ V([x, y, 0.318]), 0.019, None, 0.003)


@obj("sarcofago", "ossario", tri=1700, tam=256, rugas=0.004, passo=0.011)
def _(e, r):
    e.caixa("seca", (0, 0.05, 0), (0.98, 0.10, 2.0), None, 0.02); e.caixa("seca", (0, 0.30, 0), (0.84, 0.46, 1.84), None, 0.02, 0.01); e.caixa("seca", (0, 0.545, 0), (0.93, 0.07, 1.94), None, 0.02, 0.01)
    for s in (-1, 1):
        for i in range(4): e.bola("fundo", (s * 0.45, 0.30, -0.66 + 0.44 * i), (0.05, 0.15, 0.15), None, 0.01, True); cranio(e, V([s * 0.385, 0.22, -0.66 + 0.44 * i]), 0.95, rot(y=90 * s), "seca", None, "seca")
    e.caixa("seca", (0.05, 0.64, 0.02), (0.92, 0.11, 1.95), rot(y=3.5), 0.03)
    g = rot(y=3.5); q = lambda x, y, z: g @ V([x, 0, z]) + V([0.05, y, 0.02])
    e.cone("clara", q(0, 0.72, 0.82), q(0, 0.75, 0.05), 0.105, 0.150, 0.03, 0.85, (0, 1, 0)); e.cone("clara", q(0, 0.75, 0.05), q(0, 0.76, -0.38), 0.15, 0.175, 0.05, 0.75, (0, 1, 0)); e.bola("clara", q(0, 0.80, -0.66), (0.098, 0.090, 0.125), None, 0.02); e.caixa("linho", q(0, 0.735, -0.69), (0.36, 0.09, 0.26), g, 0.04, 0.01)
    for s in (-1, 1): e.tubo("clara", [q(s * 0.19, 0.77, -0.36), q(s * 0.20, 0.79, -0.08), q(s * 0.03, 0.88, -0.16)], [0.055, 0.050, 0.036], 0.03); e.bola("fundo", q(s * 0.034, 0.872, -0.64), (0.018, 0.01, 0.012), None, 0.006, True)
    e.cone("clara", q(0, 0.90, -0.24), q(0, 0.87, 0.55), 0.020, 0.012, 0.01); e.cone("clara", q(-0.09, 0.90, -0.12), q(0.09, 0.90, -0.12), 0.016, 0.016, 0.01)


@obj("caixao", "ossario", tri=700, passo=0.011)
def _(e, r):
    for i in range(3): e.caixa("mz" if i % 2 else "ez", (0, 0.08 + 0.115 * i, 0), (0.62, 0.108, 1.78), None, 0.012)
    e.caixa("fundo", (0, 0.36, 0), (0.50, 0.30, 1.66), None, 0.02, 0.0, tira=True); cranio(e, V([-0.02, 0.17, -0.62]), 1.05, rot(x=-62), "velho", None); e.tubo("velho", [(-.12, .22, -.35), (-.02, .24, -.1), (.1, .22, .2)], [0.03, 0.02, 0.03], 0.01)
    g = rot(y=11, z=-7)
    for i in range(3): e.caixa("mz" if i % 2 else "ez", V([0.17, 0.385, 0.05]) + g @ V([-0.225 + 0.225 * i, 0, 0]), (0.216, 0.045, 1.86), g, 0.012)
    for z in (-0.55, 0.55): e.caixa("ferro", V([0.17, 0.412, 0.05]) + g @ V([0, 0, z]), (0.70, 0.016, 0.07), g, 0.004)
    e.caixa("latao", V([0.17, 0.42, 0.05]) + g @ V([0, 0, -0.18]), (0.05, 0.02, 0.46), g, 0.006); e.caixa("latao", V([0.17, 0.42, 0.05]) + g @ V([0, 0, -0.27]), (0.22, 0.02, 0.05), g, 0.006)


@obj("pilha_ossos", "ossario", tri=2400, tam=256, passo=0.0095)
def _(e, r):
    e.bola("velho", (0, 0.02, 0), (0.36, 0.13, 0.33))
    for i in range(20):
        h = (i / 20) ** 0.8; a = r.uniform(0, math.tau); q = (1 - h) * 0.33; x, z = math.cos(a * 3) * q, math.sin(a * 3) * q; d = V([math.cos(a) * 0.21, r.uniform(-.03, .05), math.sin(a) * 0.21]); c = V([x, 0.07 + h * 0.25, z])
        e.tubo("osso" if i % 3 else "velho", [c - d, c - d * 0.7, c + d * 0.7, c + d], [0.034, 0.018, 0.018, 0.034], 0.012)
    for x, y, z, a, b in [(0, 0.33, 0.03, 8, -6), (0.24, 0.12, 0.19, 38, 5), (-0.24, 0.13, 0.17, -34, 0), (0.12, 0.13, -0.27, 160, 0), (-0.29, 0.05, -0.12, 240, 10)]: cranio(e, V([x, y, z]), 1.25, rot(b, a, b), "osso", None, boca=0.4 if y > .3 else 0.0)


def _ossos_soltos():
    e = Escultura(); r = np.random.default_rng(5)
    for i in range(15):
        a = r.uniform(0, math.tau); c = V([r.uniform(-.8, .8), r.uniform(0.02, 0.10), r.uniform(-.8, .8)]); d = V([math.cos(a), r.uniform(-.1, .1), math.sin(a)]) * r.uniform(.12, .22)
        e.tubo("osso" if i % 3 else "velho", [c - d, c - d * 0.7, c + d * 0.7, c + d], [0.036, 0.019, 0.019, 0.036], 0.012)
    for i in range(4): cranio(e, V([r.uniform(-.65, .65), 0.02, r.uniform(-.65, .65)]), 1.2, rot(r.uniform(-50, 10), r.uniform(0, 360), r.uniform(-30, 30)), "osso", None)
    for i in range(3): c = V([r.uniform(-.6, .6), 0.03, r.uniform(-.6, .6)]); [e.tubo("velho", [c + V([math.sin(t) * .13 * s, .02 + math.cos(t) * .06, .05 * k]) for t in np.linspace(.2, 2.2, 5)], [0.012] * 5, 0.004) for s in (-1, 1) for k in range(3)]
    e.esculpir(1700, 0.0115); e.pintar(MOVEL, 256, (), V([0.16, 0.12, 0.08])); grava("ossos_soltos", [("ossos_soltos", e, (0, 0, 0))], "ossario")
TODOS["ossario/ossos_soltos"] = _ossos_soltos


@obj("urna", "ossario", tri=560)
def _(e, r):
    e.tubo("barro", [(0, 0.06, 0), (0, 0.22, 0), (0, 0.36, 0), (0, 0.48, 0), (0, 0.54, 0)], [0.105, 0.225, 0.235, 0.12, 0.145], 0.05); e.cone("barro", (0, 0.015, 0), (0, 0.04, 0), 0.135, 0.12, 0.01)
    e.cone("faixa", (0, 0.27, 0), (0, 0.31, 0), 0.245, 0.247, 0.002); e.cone("faixa", (0, 0.40, 0), (0, 0.41, 0), 0.215, 0.205, 0.002)
    for i in range(3): cranio(e, V([math.sin(i * 2.09) * 0.165, 0.215, math.cos(i * 2.09) * 0.165]), 0.95, rot(y=i * 120), "faixa", None, "faixa")
    e.cone("barro", (0, 0.565, 0), (0, 0.585, 0), 0.165, 0.155, 0.01); e.cone("barro", (0, 0.60, 0), (0, 0.66, 0), 0.10, 0.035, 0.02); e.bola("barro", (0, 0.69, 0), 0.040, None, 0.01)


@obj("velas", "ossario", tri=1100, tam=128, luzes=("chaminha",), passo=0.0075)
def _(e, r):
    e.bola("cera", (0, 0.005, 0), (0.30, 0.045, 0.26))
    for x, z, h, q in [(0, 0, 0.40, .045), (0.14, 0.06, 0.26, .040), (-0.13, 0.09, 0.31, .042), (0.05, -0.14, 0.20, .036), (-0.13, -0.10, 0.15, .038), (0.22, -0.08, 0.12, .034), (-0.03, 0.17, 0.10, .032)]:
        e.cone("cera", (x, 0, z), (x, h, z), q * 1.15, q * 0.86, 0.035); e.cone("fundo", (x, h + 0.02, z), (x, h + 0.05, z), q * 0.55, q * 0.7, 0.01, tira=True); e.cone("fundo", (x, h, z), (x, h + 0.035, z), 0.005, 0.005); e.tubo("chaminha", [(x, h + 0.045, z), (x, h + 0.075, z), (x + 0.004, h + 0.13, z)], [0.012, 0.018, 0.002], 0.008)
        for i in range(3): a = r.uniform(0, 6.28); e.cone("cera", (x + math.cos(a) * q * .85, h - 0.01, z + math.sin(a) * q * .85), (x + math.cos(a) * q * 1.05, h * r.uniform(.3, .7), z + math.sin(a) * q * 1.05), 0.010, 0.014, 0.012)
    cranio(e, V([0.04, 0.03, 0.27]), 1.05, rot(y=10), "velho", None)


@obj("cogumelos", "cisternas", tri=1000, tam=128, luzes=("chapeu",), passo=0.0085, chao=(0.08, 0.12, 0.10))
def _(e, r):
    e.bola("umida", (0, 0.0, 0), (0.42, 0.10, 0.36)); e.bola("umida", (0.18, 0.02, 0.10), (0.2, 0.11, 0.17), None, 0.03)
    for x, z, h, q in [(-0.12, 0.05, 0.56, .20), (0.15, -0.07, 0.40, .16), (0.05, 0.19, 0.26, .115), (-0.25, -0.13, 0.31, .115), (0.29, 0.14, 0.20, .085), (-0.32, 0.12, 0.17, .07), (0.02, -0.22, 0.22, .08)]:
        e.tubo("talo", [(x * 0.85, 0.03, z * 0.85), (x * 0.95 + 0.01, h * 0.5, z * 0.95), (x * 1.12, h, z * 1.12)], [0.042, 0.027, 0.030], 0.02)
        e.bola("chapeu", (x * 1.12, h, z * 1.12), (q, q * 0.68, q), rot(z=-x * 30, x=z * 30), 0.01); e.bola("talo", (x * 1.12, h - q * 0.46, z * 1.12), (q * 1.05, q * 0.46, q * 1.05), None, 0.008, True); e.cone("talo", (x * 1.08, h - q * 1.05, z * 1.08), (x * 1.12, h + q * .2, z * 1.12), 0.027, 0.032, 0.01); e.cone("talo", (x * 1.115, h - q * 0.12, z * 1.115), (x * 1.115, h - q * 0.09, z * 1.115), 0.045, 0.040, 0.004)


@obj("canos", "cisternas", tri=1100, tam=256, passo=0.012)
def _(e, r):
    for i, (x, y) in enumerate([(-0.31, 0.155), (0.02, 0.155), (0.35, 0.155), (-0.145, 0.44), (0.185, 0.44)]):
        z = 0.05 * (i % 3) - 0.05
        e.cone("ferro", (x, y, z - 0.56), (x, y, z + 0.50), 0.138, 0.138); e.cone("ferro", (x, y, z + 0.47), (x, y, z + 0.54), 0.158, 0.158, 0.01); e.cone("ferro", (x, y, z - 0.05), (x, y, z - 0.01), 0.150, 0.150, 0.008)
        e.cone("fundo", (x, y, z + 0.40), (x, y, z + 0.85), 0.100, 0.100, 0.0, tira=True); e.cone("umida", (x, y - 0.05, z + 0.40), (x, y - 0.06, z + 0.55), 0.05, 0.035, 0.01)
        for a in range(6): e.bola("ferro", (x + math.cos(a * 1.047) * .148, y + math.sin(a * 1.047) * .148, z + 0.565), 0.016, None, 0.003)


@obj("escombros", tri=700, tam=128, rugas=0.012)
def _(e, r):
    for i in range(11):
        a = r.uniform(0, math.tau); q = r.uniform(0, 0.36); s = r.uniform(0.10, 0.24)
        e.caixa("pedra", (math.cos(a) * q, s * 0.33, math.sin(a) * q), (s * r.uniform(1, 1.6), s * 0.8, s * r.uniform(.8, 1.3)), rot(*r.uniform(-35, 35, 3)), s * 0.16, 0.004)


@obj("caldeira", "fornalhas", tri=1500, tam=256, luzes=("chama",), passo=0.012)
def _(e, r):
    e.tubo("preto", [(0, 0.42, 0), (0, 0.80, 0), (0, 1.22, 0)], [0.475, 0.49, 0.44], 0.0); e.bola("preto", (0, 1.30, 0), (0.43, 0.33, 0.43), None, 0.05); e.cone("ferro", (0, 0.10, 0), (0, 0.18, 0), 0.50, 0.47, 0.02)
    e.cone("ferro", (0, 0.15, 0), (0, 0.45, 0), 0.44, 0.46, 0.0)
    for i in range(3): a = i * 2.094; e.cone("ferro", (math.sin(a) * .36, 0.2, math.cos(a) * .36), (math.sin(a) * .44, 0.0, math.cos(a) * .44), 0.06, 0.07, 0.02)
    for y, q in ((0.42, 0.500), (0.80, 0.510), (1.18, 0.475)):
        e.cone("latao", (0, y - 0.025, 0), (0, y + 0.025, 0), q, q, 0.004)
        for i in range(16): a = math.tau * i / 16; e.bola("ferro", (math.sin(a) * (q + .018), y, math.cos(a) * (q + .018)), 0.017, None, 0.002)
    e.caixa("ferro", (0, 0.60, 0.47), (0.46, 0.36, 0.12), None, 0.03, 0.01); e.caixa("fundo", (0, 0.60, 0.52), (0.33, 0.24, 0.14), None, 0.02, 0.0, tira=True); e.caixa("chama", (0, 0.58, 0.44), (0.34, 0.24, 0.05), None, 0.01)
    for x in (-0.11, -0.037, 0.037, 0.11): e.cone("preto", (x, 0.48, 0.515), (x, 0.73, 0.515), 0.013, 0.013)
    e.cone("ferro", (0, 1.55, 0), (0, 2.2, 0), 0.115, 0.115, 0.03); e.cone("ferro", (0, 1.88, 0), (0, 1.93, 0), 0.135, 0.135, 0.006); e.cone("latao", (0.20, 1.02, 0.44), (0.215, 1.03, 0.51), 0.085, 0.085, 0.004); e.cone("linho", (0.213, 1.03, 0.505), (0.216, 1.031, 0.518), 0.068, 0.068); e.cone("sangue", (0.216, 1.03, 0.522), (0.25, 1.07, 0.522), 0.007, 0.004)
    e.tubo("ferro", [(-0.40, 1.10, 0.20), (-0.62, 1.10, 0.20), (-0.64, 0.6, 0.20), (-0.64, 0.0, 0.20)], [0.05] * 4, 0.02); e.cone("latao", (-0.64, 0.62, 0.20), (-0.64, 0.68, 0.20), 0.075, 0.075, 0.004)


@obj("bigorna", "fornalhas", tri=800, tam=128, luzes=("racha",), passo=0.0095)
def _(e, r):
    e.tubo("ey", [(0, 0.02, 0), (0, 0.22, 0), (0, 0.40, 0)], [0.30, 0.27, 0.28], 0.02); e.cone("ferro", (0, 0.10, 0), (0, 0.13, 0), 0.305, 0.30, 0.004); e.cone("ferro", (0, 0.33, 0), (0, 0.36, 0), 0.295, 0.295, 0.004)
    e.caixa("preto", (0, 0.475, 0), (0.36, 0.12, 0.27), None, 0.025, 0.01, 0.8); e.caixa("preto", (0, 0.59, 0), (0.19, 0.18, 0.16), None, 0.03, 0.05); e.caixa("preto", (0.0, 0.725, 0), (0.50, 0.14, 0.235), None, 0.018, 0.04); e.cone("preto", (0.22, 0.735, 0), (0.54, 0.775, 0), 0.075, 0.012, 0.03); e.caixa("ferro", (-0.02, 0.795, 0), (0.46, 0.022, 0.225), None, 0.008)
    e.caixa("racha", (-0.08, 0.825, 0.0), (0.30, 0.034, 0.05), rot(y=14), 0.01); e.cone("ey", (0.05, 0.835, 0.08), (-0.18, 0.84, 0.25), 0.017, 0.017); e.caixa("ferro", (0.08, 0.85, 0.06), (0.09, 0.08, 0.16), rot(y=-38), 0.014)


@obj("carrinho", "fornalhas", tri=1300, tam=256, luzes=("racha",), passo=0.011)
def _(e, r):
    e.caixa("preto", (0, 0.50, 0), (0.62, 0.46, 0.92), None, 0.03, 0.0, 1.0); e.caixa("preto", (0, 0.60, 0), (0.74, 0.32, 1.02), None, 0.03, 0.02); e.caixa("fundo", (0, 0.78, 0), (0.62, 0.30, 0.90), None, 0.02, 0.0, tira=True)
    for y in (0.34, 0.75): e.caixa("ferro", (0, y, 0), (0.70 if y < .5 else 0.79, 0.05, 1.0 if y < .5 else 1.07), None, 0.012); 
    e.caixa("fundo", (0, 0.80, 0), (0.62, 0.22, 0.90), None, 0.02, 0.0, tira=True)
    for i in range(14): q = r.uniform(.09, .16); e.caixa("racha" if i % 3 else "carvao", (r.uniform(-.24, .24), 0.70 + r.uniform(0, .09), r.uniform(-.36, .36)), (q, q * .8, q), rot(*r.uniform(-40, 40, 3)), q * .2, 0.006)
    for z in (-0.32, 0.32):
        e.cone("ferro", (-0.40, 0.17, z), (0.40, 0.17, z), 0.026, 0.026)
        for x in (-0.36, 0.36): e.cone("ferro", (x - .025, 0.17, z), (x + .025, 0.17, z), 0.165, 0.165); e.cone("preto", (x - .04, 0.17, z), (x + .04, 0.17, z), 0.06, 0.06, 0.006); [e.cone("fundo", (x - .08, 0.17 + math.sin(a) * .105, z + math.cos(a) * .105), (x + .08, 0.17 + math.sin(a) * .105, z + math.cos(a) * .105), 0.030, 0.030, 0.004, tira=True) for a in np.arange(5) * 1.2566]
    for s in (-1, 1):
        for z in (-0.42, -0.14, 0.14, 0.42): e.bola("latao", (s * 0.375, 0.60, z), 0.018, None, 0.003)
    e.tubo("ferro", [(-0.2, 0.66, 0.53), (-0.2, 0.86, 0.66), (0.2, 0.86, 0.66), (0.2, 0.66, 0.53)], [0.020] * 4, 0.01)


@obj("lingotes", "fornalhas", tri=500, tam=128, passo=0.0085)
def _(e, r):
    for i, (x, y, z, g) in enumerate([(-0.19, 0.055, -0.12, 4), (0.14, 0.055, -0.13, -5), (-0.18, 0.055, 0.13, -3), (0.15, 0.055, 0.14, 6), (-0.09, 0.165, 0.0, 88), (0.13, 0.165, 0.02, 94), (0.02, 0.275, 0.0, 12)]): e.caixa("ouro" if i % 3 else "ferro", (x, y, z), (0.30, 0.105, 0.19), rot(y=g), 0.016, 0.0, 0.78); e.caixa("fundo", V([x, y + 0.058, z]), (0.12, 0.014, 0.06), rot(y=g), 0.004, 0.002, tira=True)


@obj("engrenagem", "fornalhas", tri=900, tam=128, passo=0.0095)
def _(e, r):
    g = rot(x=78); o = V([0, 0.52, -0.10]); n = g @ V([0, 1, 0])
    e.cone("ferro", o - n * 0.045, o + n * 0.045, 0.40, 0.40)
    for i in range(12): a = math.tau * i / 12; e.caixa("ferro", o + g @ V([math.cos(a) * 0.43, 0, math.sin(a) * 0.43]), (0.15, 0.10, 0.11), g @ rot(y=-math.degrees(a)), 0.014, 0.006, 1.0)
    for i in range(5): a = math.tau * i / 5; e.cone("fundo", o + g @ V([math.cos(a) * 0.24, -0.2, math.sin(a) * 0.24]), o + g @ V([math.cos(a) * 0.24, 0.2, math.sin(a) * 0.24]), 0.092, 0.092, 0.01, tira=True)
    e.cone("latao", o - n * 0.075, o + n * 0.075, 0.115, 0.115, 0.006); e.cone("fundo", o - n * 0.2, o + n * 0.2, 0.05, 0.05, 0.0, tira=True)


@obj("braseiro", "fornalhas", tri=1000, tam=128, luzes=("racha", "chama"), passo=0.0095)
def _(e, r):
    for i in range(3): a = math.tau * i / 3; e.tubo("ferro", [(math.cos(a) * 0.36, 0.02, math.sin(a) * 0.36), (math.cos(a) * 0.20, 0.20, math.sin(a) * 0.20), (math.cos(a) * 0.13, 0.42, math.sin(a) * 0.13), (math.cos(a) * 0.26, 0.66, math.sin(a) * 0.26)], [0.036, 0.024, 0.024, 0.030], 0.012)
    e.cone("ferro", (0, 0.36, 0), (0, 0.39, 0), 0.165, 0.165, 0.006); e.bola("preto", (0, 0.80, 0), (0.385, 0.24, 0.385)); e.caixa("fundo", (0, 1.07, 0), (1.0, 0.40, 1.0), None, 0.0, 0.0, tira=True); e.bola("fundo", (0, 0.88, 0), (0.33, 0.20, 0.33), None, 0.006, True)
    e.tubo("ferro", [(math.cos(a) * 0.375, 0.865, math.sin(a) * 0.375) for a in np.linspace(0, math.tau, 17)], [0.024] * 17, 0.004); e.bola("chama", (0, 0.74, 0), (0.30, 0.10, 0.30), None, 0.0)
    for i in range(13): a = r.uniform(0, 6.28); q = r.uniform(0, .23); s = r.uniform(.08, .13); e.caixa("racha", (math.cos(a) * q, 0.83 + r.uniform(-.02, .03), math.sin(a) * q), (s, s * .8, s), rot(*r.uniform(-40, 40, 3)), s * .2, 0.004)


# ------------------------------------------------------------------ comuns

@obj("altar", tri=1700, tam=256, luzes=("runa",), rugas=0.004, passo=0.011)
def _(e, r):
    e.caixa("pedra", (0, 0.09, 0), (1.52, 0.18, 1.02), None, 0.03); e.caixa("pedra", (0, 0.50, 0), (1.06, 0.72, 0.62), None, 0.025, 0.01, 0.94); e.caixa("pedra", (0, 0.90, 0), (1.40, 0.16, 0.88), None, 0.03, 0.01)
    e.bola("fundo", (0, 1.02, 0.0), (0.33, 0.10, 0.23), None, 0.02, True); e.bola("sangue", (0, 0.93, 0.0), (0.27, 0.035, 0.19)); e.tubo("sangue", [(0.02, 0.965, 0.22), (0.02, 0.975, 0.42), (0.02, 0.82, 0.452), (0.03, 0.55, 0.335), (0.02, 0.30, 0.330)], [0.050, 0.055, 0.040, 0.030, 0.012], 0.02, achata=0.5)
    for s in (-1, 1):
        cranio(e, V([s * 0.40, 0.42, 0.265]), 1.55, None, "osso", None, boca=0.5); e.tubo("osso", [(s * 0.62, 0.98, 0.0), (s * 0.80, 1.10, 0.05), (s * 0.84, 1.36, 0.10), (s * 0.70, 1.55, 0.16)], [0.075, 0.062, 0.042, 0.004], 0.03)
        for i in range(4): e.caixa("runa", (s * (0.12 + 0.04 * (i % 2)), 0.32 + 0.12 * i, 0.302 - 0.004 * i), (0.055, 0.014, 0.02), rot(z=35 * (-1) ** i), 0.002); e.caixa("runa", (s * (0.15 - 0.03 * (i % 2)), 0.35 + 0.12 * i, 0.302 - 0.004 * i), (0.014, 0.060, 0.02), None, 0.002)
        e.cone("cera", (s * 0.55, 0.97, 0.30), (s * 0.55, 1.09, 0.30), 0.035, 0.028, 0.02)
    e.cone("ferro", (0.42, 0.995, 0.24), (0.36, 0.995, -0.08), 0.022, 0.003, 0.0, 0.35, (0, 1, 0)); e.cone("couro", (0.42, 0.995, 0.24), (0.44, 0.995, 0.34), 0.015, 0.015, 0.003); e.cone("ouro", (0.385, 0.995, 0.245), (0.455, 0.995, 0.235), 0.012, 0.012, 0.002)


@obj("fonte", tri=1700, tam=256, rugas=0.004, passo=0.012)
def _(e, r):
    e.cone("clara", (0, 0.04, 0), (0, 0.08, 0), 0.80, 0.78, 0.0); e.cone("clara", (0, 0.10, 0), (0, 0.40, 0), 0.66, 0.70, 0.03); e.cone("clara", (0, 0.48, 0), (0, 0.51, 0), 0.735, 0.735, 0.02); e.cone("fundo", (0, 0.32, 0), (0, 0.80, 0), 0.585, 0.62, 0.02, tira=True)
    for i in range(8): a = math.tau * (i + .5) / 8; e.cone("clara", (math.sin(a) * .70, 0.10, math.cos(a) * .70), (math.sin(a) * .725, 0.47, math.cos(a) * .725), 0.058, 0.045, 0.015); 
    for i in range(4): a = math.tau * i / 4; cranio(e, V([math.sin(a) * 0.655, 0.20, math.cos(a) * 0.655]), 1.15, rot(y=90 * i), "clara", None, "clara", boca=0.9)
    e.tubo("clara", [(0, 0.24, 0), (0, 0.36, 0), (0, 0.60, 0), (0, 0.82, 0)], [0.21, 0.15, 0.095, 0.13], 0.03); e.bola("clara", (0, 0.96, 0), (0.33, 0.13, 0.33), None, 0.02); e.bola("fundo", (0, 1.06, 0), (0.29, 0.14, 0.29), None, 0.015, True)
    e.tubo("clara", [(0, 0.90, 0), (0, 1.06, 0), (0, 1.16, 0)], [0.075, 0.055, 0.075], 0.03); e.bola("clara", (0, 1.24, 0), (0.085, 0.10, 0.085), None, 0.02); e.cone("clara", (0, 1.30, 0), (0, 1.40, 0), 0.05, 0.006, 0.03)


@obj("escada", tri=1300, tam=256, rugas=0.006, passo=0.0125, semente=4)
def _(e, r):
    # Degraus soltos de laje, com o lado comido e limo nos cantos; sobe para trás (-Z).
    for i in range(6):
        y, z = 0.24 * i, 0.0 - 0.32 * i - 0.0; ultimo = i == 5
        if i: e.caixa("pedra", (0, y * 0.5 - 0.02, z - 0.02), (1.52, y, 0.34), None, 0.02, 0.0)
        x = -0.84
        while x < 0.80:      # cada degrau em duas ou três lajes desencontradas
            w = min(r.uniform(0.48, 0.80), 0.84 - x); w = 0.84 - x if 0.84 - x - w < 0.25 else w
            if y + 0.10 <= 1.21: e.caixa("clara" if r.uniform() < 0.4 else "pedra", (x + w / 2, y + 0.045 if i < 5 else 1.155, z - 0.01), (w - 0.012, 0.090, 0.345), rot(x=r.uniform(-1.5, 1.5), z=r.uniform(-1.2, 1.2)), 0.018, 0.0)
            x += w
        for s in (-1, 1):
            if r.uniform() < 0.6: e.caixa("pedra", (s * 0.85, y + 0.09, z + 0.15), V([0.14, 0.12, 0.13]) * r.uniform(0.7, 1.2), rot(*r.uniform(0, 80, 3)), 0.0, 0.012, tira=True)
    for x, z, t in ((0.70, 0.12, 0.10), (-0.74, 0.10, 0.07)): e.caixa("pedra", (x, t * 0.4, z), (t * 1.3, t, t), rot(*r.uniform(-20, 40, 3)), 0.014, 0.0)


@obj("lapide", tri=1200, tam=256, luzes=("runa",), rugas=0.005, passo=0.0105)
def _(e, r):
    g = rot(x=-6)
    e.caixa("pedra", (0, 0.07, 0), (0.98, 0.14, 0.58), None, 0.03); e.caixa("pedra", (0, 0.17, -0.01), (0.84, 0.10, 0.42), None, 0.025, 0.01); e.caixa("pedra", (0, 0.72, -0.03), (0.74, 1.10, 0.19), g, 0.035, 0.01, 0.97); e.cone("pedra", V([0, 1.22, -0.16]), V([0, 1.22, 0.01]), 0.36, 0.36, 0.02)
    e.caixa("fundo", (0, 0.76, 0.09), (0.58, 0.80, 0.06), g, 0.02, 0.006, tira=True); e.caixa("pedra", (0, 0.76, 0.02), (0.58, 0.80, 0.08), g, 0.01); cranio(e, V([0, 1.19, -0.055]), 1.5, g, "clara", None, "clara")
    for l in range(6):
        y = 0.45 + 0.108 * l; z = 0.064 - (y - .76) * 0.105
        for k in range(5):
            x = -0.20 + 0.10 * k
            for t in range(2): e.caixa("runa", (x + r.uniform(-.012, .012), y + r.uniform(-.012, .012), z), (0.050, 0.012, 0.016), g @ rot(z=r.choice([0, 45, 90, -45])), 0.002)
    e.caixa("clara", (0.40, 1.42, 0), (0.36, 0.42, 0.6), rot(8, 12, 38), 0.02, 0.01, tira=True); e.tubo("folha", [(-0.40, 0.10, 0.10), (-0.36, 0.45, 0.075), (-0.32, 0.72, 0.06), (-0.36, 1.0, 0.03)], [0.034, 0.026, 0.022, 0.008], 0.02)


@obj("relicario", tri=2000, tam=256, luzes=("runa",), rugas=0.003, passo=0.010)
def _(e, r):
    e.cone("pedra", (0, 0.05, 0), (0, 0.09, 0), 0.82, 0.80, 0.0); e.cone("pedra", (0, 0.17, 0), (0, 0.20, 0), 0.62, 0.60, 0.01)
    e.tubo("pedra", [(0, 0.26, 0), (0, 0.45, 0), (0, 0.72, 0), (0, 0.90, 0)], [0.27, 0.17, 0.155, 0.25], 0.04)
    for i in range(3):
        a = math.tau * i / 3; u = V([math.sin(a), 0, math.cos(a)])
        e.tubo("clara", [u * 0.44 + [0, 0.20, 0], u * 0.36 + [0, 0.42, 0], u * 0.24 + [0, 0.56, 0], u * 0.34 + [0, 0.80, 0], u * 0.42 + [0, 0.95, 0]], [0.065, 0.055, 0.045, 0.045, 0.030], 0.02)
        for j in range(3): b = a + (j - 1) * 0.28; e.cone("clara", V([math.sin(b) * .40, 0.92, math.cos(b) * .40]), V([math.sin(b) * .47, 1.08, math.cos(b) * .47]), 0.024, 0.008, 0.016)
        for j in range(3): c = a + 1.047; e.caixa("runa", V([math.sin(c) * .165, 0.45 + 0.10 * j, math.cos(c) * .165]) * [1.02, 1, 1.02], (0.06, 0.014, 0.03), rot(y=math.degrees(c), z=40 * (-1) ** j), 0.002)
    e.cone("pedra", (0, 0.97, 0), (0, 1.0, 0), 0.40, 0.42, 0.02); e.cone("fundo", (0, 1.01, 0), (0, 1.10, 0), 0.33, 0.36, 0.01, tira=True)
    for i, m in enumerate(("ouro", "jade", "rubi")): a = math.tau * i / 3 + 0.5; e.caixa(m, (math.sin(a) * 0.17, 1.09, math.cos(a) * 0.17), (0.13, 0.17, 0.13), rot(45, i * 40, 35), 0.012); e.cone("linho", (math.sin(a) * 0.17, 0.99, math.cos(a) * 0.17), (math.sin(a) * 0.17, 1.01, math.cos(a) * 0.17), 0.11, 0.10, 0.01)


@obj("descida", tri=2200, tam=256, luzes=("runa",), rugas=0.005, passo=0.0135)
def _(e, r):
    for s in (-1, 1):
        e.caixa("pedra", (s * 0.88, 0.14, -0.30), (0.46, 0.28, 0.78), None, 0.035)
        e.caixa("pedra", (s * 0.88, 1.1, -0.34), (0.28, 1.9, 0.54), None, 0.01)
        for i in range(4): e.caixa("pedra", (s * (0.88 + 0.012 * (-1) ** i), 0.47 + 0.40 * i, -0.34), (0.34, 0.385, 0.62), rot(y=2 * (-1) ** i), 0.030)
        e.caixa("clara", (s * 0.88, 2.03, -0.33), (0.46, 0.14, 0.74), None, 0.03); cranio(e, V([s * 0.88, 1.42, -0.02]), 1.75, None, "clara", None, "clara", boca=0.3)
    for i in range(7): a = math.pi * (i + .5) / 7; e.caixa("clara" if i != 3 else "pedra", (math.cos(a) * 0.92, 2.10 + math.sin(a) * 0.36, -0.34), (0.44, 0.36, 0.64 if i != 3 else 0.74), rot(z=math.degrees(a) * 0.55 - 49.5), 0.03)
    e.caixa("pedra", (0, 2.18, -0.44), (1.7, 0.34, 0.36), None, 0.02); cranio(e, V([0, 2.32, -0.02]), 2.2, None, "osso", "runa", boca=0.6)
    e.caixa("fundo", (0, 1.0, -0.64), (1.50, 2.1, 0.06), None, 0.0)
    for i in range(4): e.caixa("pedra", (0, 0.045 - 0.0 * i, 0.16 - i * 0.19), (1.42, 0.09 - 0.012 * i, 0.185), rot(z=r.uniform(-.6, .6)), 0.018)


if __name__ == "__main__":
    for nome in sys.argv[1:] or list(TODOS):
        TODOS[nome]()
