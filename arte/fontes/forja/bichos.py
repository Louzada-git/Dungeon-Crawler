"""Os bichos do jogo, esculpidos com escultor.py. Os de duas pernas usam o
esqueleto e as animações do afogado, com a pele presa aos ossos. Depois, rode
monstros_mixamo.py para trocar as animações pelas do jogo.

python3 bichos.py            faz todos (os sem esqueleto estão em bichos_soltos.py)
python3 bichos.py ossada     faz só um
"""
import math
import sys

import numpy as np

from criaturas import LADOS, esqueleto_vazio
from escultor import Escultura, brasa, liso, mistura, rgb, tinta
from malha import SAIDA, Glb, rot

DESTINO = SAIDA / "bichos"
V = np.array
TODOS = {}


def bicho(nome):
    def deco(f):
        TODOS[nome] = f
        return f
    return deco


class Corpo(Escultura):
    """Escultura presa ao esqueleto."""

    def __init__(self, rugas=0.0):
        self.glb, self.P, J = esqueleto_vazio()
        super().__init__(J, rugas)

    def em(self, osso):
        self.osso = self.ossos[osso]
        return self.P[osso]

    def peca(self, osso):
        """Outra escultura, dura, presa a um osso só (escudo, por exemplo)."""
        p = Escultura(self.ossos)
        p.osso = self.ossos[osso]
        self.pecas = getattr(self, "pecas", []) + [p]
        return p

    def gravar(self, nome, maciez=0.018):
        g = self.glb.g
        g["meshes"].append({"name": nome, "primitives": [self.primitiva(self.glb, True, maciez)] + [p.primitiva(self.glb, True) for p in getattr(self, "pecas", [])]})
        for n in g["nodes"]:
            if "mesh" in n:
                n["mesh"] = 0
                n["name"] = nome + "_corpo"
        g["nodes"][g["scenes"][0]["nodes"][0]]["name"] = nome
        self.glb.gravar(DESTINO / (nome + ".glb"))
        print(f"  {nome}: {len(self.F)} triângulos, {len(self.M)} massas")


def soltar(nome, e):
    """Peça sem esqueleto, no próprio eixo."""
    g = Glb()
    g.g["meshes"].append({"name": nome, "primitives": [e.primitiva(g)]})
    g.g["nodes"].append({"name": nome + "_mesh", "mesh": 0})
    g.gravar(DESTINO / (nome + ".glb"))
    print(f"  {nome}: {len(e.F)} triângulos")


# ------------------------------------------------------------------ anatomia

def cranio(e, c, k=1.0, giro=None, osso="osso", olho=None, dente="dente", boca=0.0):
    """Crânio de frente para +Z. `boca` abre a mandíbula."""
    g = np.eye(3) if giro is None else giro
    c = V(c, float)
    antes, e.chato = e.chato, 0.0
    q = lambda x, y, z: c + g @ (V([x, y, z], float) * k)
    e.bola(osso, q(0, 0.105, -0.012), V([0.080, 0.086, 0.100]) * k, g, 0.0)
    e.bola(osso, q(0, 0.115, 0.045), V([0.066, 0.058, 0.052]) * k, g, 0.03 * k)
    for s in (-1, 1):
        e.cone(osso, q(s * 0.012, 0.088, 0.088), q(s * 0.062, 0.090, 0.058), 0.014 * k, 0.012 * k, 0.018 * k)     # arcada
        e.cone(osso, q(s * 0.064, 0.044, 0.048), q(s * 0.030, 0.030, 0.082), 0.014 * k, 0.012 * k, 0.018 * k)     # maçã
        e.cone(osso, q(s * 0.074, 0.05, 0.0), q(s * 0.064, 0.044, 0.048), 0.010 * k, 0.012 * k, 0.012 * k)
    e.cone(osso, q(0, 0.082, 0.086), q(0, 0.050, 0.098), 0.012 * k, 0.010 * k, 0.012 * k)
    e.caixa(osso, q(0, 0.020, 0.070), V([0.072, 0.05, 0.062]) * k, g, 0.02 * k, 0.02 * k)
    for s in (-1, 1):
        e.bola("fundo", q(s * 0.035, 0.066, 0.094), V([0.0235, 0.022, 0.036]) * k, g @ rot(z=-s * 12), 0.006 * k, True)
        e.bola("fundo", q(s * 0.0085, 0.032, 0.108), V([0.0085, 0.017, 0.022]) * k, g @ rot(z=-s * 14), 0.004 * k, True)
        e.bola("fundo", q(s * 0.075, 0.075, 0.02), V([0.02, 0.028, 0.03]) * k, g, 0.02 * k, True)
        if olho:
            e.bola(olho, q(s * 0.035, 0.066, 0.076), 0.0115 * k, None, 0.0)
    m = g @ rot(x=boca * 28)
    w = lambda x, y, z: q(0, 0.03, -0.01) + m @ (V([x, y, z], float) * k)
    for s in (-1, 1):
        e.cone(osso, w(s * 0.066, 0.0, 0.0), w(s * 0.060, -0.060, 0.012), 0.013 * k, 0.012 * k, 0.012 * k)
        e.cone(osso, w(s * 0.060, -0.060, 0.012), w(s * 0.022, -0.078, 0.088), 0.012 * k, 0.014 * k, 0.012 * k)
    e.cone(osso, w(-0.022, -0.078, 0.088), w(0.022, -0.078, 0.088), 0.015 * k, 0.015 * k, 0.01 * k)
    for i in range(6):
        x = (i - 2.5) * 0.0125
        z = 0.103 - abs(i - 2.5) ** 2 * 0.0022
        e.caixa(dente, q(x, -0.008, z), V([0.0105, 0.022, 0.012]) * k, g, 0.003 * k, 0.0)
        e.caixa(dente, w(x, -0.056, z + 0.004), V([0.0105, 0.020, 0.012]) * k, m, 0.003 * k, 0.0)
    e.chato = antes


def mao(e, mat, lado, r=0.011, garra=None, palma=0.02, esqueleto=False, alonga=1.0):
    P = e.P
    h = e.em(lado + "Hand")
    for f in ("Index", "Middle", "Ring", "Pinky", "Thumb"):
        n = lado + "Hand" + f
        e.em(lado + "Hand")
        if esqueleto:
            e.cone(mat, h, P[n + "1"], 0.008, 0.009, 0.006)
        elif f != "Thumb":
            e.cone(mat, h, P[n + "1"], palma, palma * 0.72, 0.022, 0.7, (0, 0, 1))
        for i, j in ((1, 2), (2, 3)):
            a, b = P[n + str(i)], P[n + str(j)]
            e.em(n + str(i))
            e.cone(mat, a, b, r, r * 0.92, 0.008, )
        d = P[n + "3"] - P[n + "2"]
        d = d / np.linalg.norm(d)
        e.em(n + "3")
        if garra:
            e.cone(garra, P[n + "3"], P[n + "3"] + d * 0.055 * alonga, r * 0.95, 0.003, 0.005)
        else:
            e.cone(mat, P[n + "3"], P[n + "3"] + d * 0.022, r * 0.92, r * 0.7, 0.006)


def carne(e, m, g=1.0, musculo=1.0, bracos=True, pernas=True, pescoco=True, pe=None, barriga=0.0):
    """Corpo humano com músculos. g = grossura."""
    P = e.P
    pe = pe or m
    q = e.em("Hips")
    e.bola(m, q + [0, -0.01, 0], (0.150 * g, 0.105, 0.100 * g), None, 0.05)
    a = e.em("Spine")
    e.bola(m, a + [0, 0.03, 0.01], (0.118 * g, 0.12, 0.085 * g), None, 0.06)
    if barriga:
        e.bola(m, a + [0, 0.0, 0.07 * barriga], (0.17 * g, 0.17, 0.13 * barriga * g), None, 0.07)
    b = e.em("Spine1")
    e.bola(m, b + [0, 0.06, 0.012], (0.148 * g, 0.13, 0.098 * g), None, 0.06)
    c = e.em("Spine2")
    e.bola(m, c + [0, 0.015, 0.012], (0.175 * g, 0.135, 0.110 * g), None, 0.05)
    for s in (-1, 1):
        e.bola(m, c + [s * 0.078 * g, 0.018, 0.090 * g], (0.080 * g, 0.058, 0.034 * g * musculo), rot(z=s * 14), 0.022)
        e.bola(m, c + [s * 0.085 * g, 0.01, -0.075 * g], (0.075 * g, 0.10, 0.045 * g), rot(z=-s * 12), 0.03)
        for i in range(3):
            e.em("Spine1" if i < 2 else "Spine")
            e.bola(m, b + [s * 0.036 * g, 0.055 - i * 0.062, (0.098 - 0.006 * i) * g], (0.033 * g, 0.026, 0.016 * musculo), None, 0.014)
        e.em("Hips")
        e.bola(m, q + [s * 0.07 * g, -0.05, -0.065], (0.082 * g, 0.085, 0.065), None, 0.04)
    n = e.em("Neck")
    if pescoco:
        e.cone(m, n - [0, 0.05, 0], P["Head"] + [0, 0.03, -0.02], 0.062 * g ** 0.5, 0.055 * g ** 0.5, 0.04)
    for lado, s in LADOS:
        o = e.em(lado + "Shoulder")
        e.cone(m, n + [s * 0.02, 0.0, -0.01], P[lado + "Arm"] + [0, 0.01, 0], 0.052 * g, 0.055 * g, 0.05)
        if bracos:
            a, b, h = e.em(lado + "Arm"), P[lado + "ForeArm"], P[lado + "Hand"]
            d = (b - a); f = h - b
            e.bola(m, a + d * 0.10 + [s * 0.01, 0.0, 0], (0.066 * g, 0.075 * g, 0.066 * g), None, 0.035)
            e.cone(m, a, b, 0.052 * g, 0.040 * g, 0.03)
            e.bola(m, a + d * 0.52 + [0, 0.004, 0.022], (0.045 * g, 0.04 * g, 0.032 * g * musculo), rot(z=s * -38), 0.02)
            e.bola(m, a + d * 0.45 + [0, 0.0, -0.022], (0.05 * g, 0.04 * g, 0.03 * g * musculo), rot(z=s * -38), 0.02)
            e.em(lado + "ForeArm")
            e.cone(m, b, h, 0.040 * g, 0.027 * g, 0.022)
            e.bola(m, b + f * 0.25, (0.07 * g, 0.045 * g, 0.044 * g), rot(z=s * -32), 0.022)
        if pernas:
            a, b, h = e.em(lado + "UpLeg"), P[lado + "Leg"], P[lado + "Foot"]
            d = b - a
            e.cone(m, a - [0, 0.0, 0], b, 0.088 * g, 0.056 * g, 0.04)
            e.bola(m, a + d * 0.42 + [0, 0, 0.03], (0.062 * g, 0.16, 0.05 * g), None, 0.03)
            e.em(lado + "Leg")
            e.bola(m, b + [0, 0.0, 0.026], (0.044 * g, 0.048, 0.034), None, 0.016)
            e.cone(m, b, h, 0.052 * g, 0.034 * g, 0.03)
            e.bola(m, b + (h - b) * 0.30 + [0, 0, -0.030], (0.050 * g, 0.115, 0.045 * g), None, 0.025)
            pezinho(e, pe, lado, g)


def pezinho(e, m, lado, g=1.0, bota=False):
    f = e.em(lado + "Foot"); t = e.P[lado + "ToeBase"]
    k = 1.18 if bota else 1.0
    e.bola(m, f + [0, -0.012, -0.022], (0.038 * g * k, 0.045 * k, 0.05 * k), None, 0.02)
    e.cone(m, f + [0, -0.015, 0.0], t + [0, 0.024, 0.0], 0.036 * g * k, 0.030 * k, 0.03, 1.3, (1, 0, 0))
    e.em(lado + "ToeBase")
    if bota:
        e.cone(m, t + [0, 0.026, -0.01], t + [0, 0.022, 0.07], 0.036 * k, 0.030 * k, 0.02, 1.35, (1, 0, 0))
    else:
        for i in range(5):
            x = (i - 2) * 0.016
            e.cone(m, t + [x, 0.020, 0.0], t + [x * 1.15, 0.013, 0.062 - abs(i - 1.2) * 0.008], 0.013, 0.010, 0.012)


def ossos_do_corpo(e, m="osso", mole="tendao", costelas=7):
    """Esqueleto de verdade: bacia, vértebras, costelas, escápulas, membros."""
    P = e.P
    q = e.em("Hips")
    for s in (-1, 1):
        e.bola(m, q + [s * 0.078, 0.022, -0.012], (0.066, 0.075, 0.024), rot(y=s * 32, z=s * 20), 0.012)
        e.cone(m, q + [s * 0.115, 0.075, 0.018], q + [s * 0.05, 0.085, -0.055], 0.013, 0.013, 0.014)
        e.cone(m, q + [s * 0.05, -0.055, 0.03], q + [s * 0.012, -0.05, 0.055], 0.014, 0.013, 0.012)
        e.bola("fundo", q + [s * 0.05, -0.03, 0.03], (0.020, 0.022, 0.05), None, 0.008, True)
    e.bola(m, q + [0, 0.0, -0.055], (0.042, 0.07, 0.024), rot(x=-14), 0.02)
    for a, b, n in (("Spine", "Spine1", 3), ("Spine1", "Spine2", 3), ("Spine2", "Neck", 4), ("Neck", "Head", 2)):
        A = e.em(a); B = P[b]
        f = V([0, 0, -0.028 if a != "Neck" else -0.012])
        e.cone(m, A + f, B + (f if b != "Neck" else V([0, 0, -0.012])), 0.0165, 0.0165, 0.006)
        for i in range(n):
            c = A + (B - A) * ((i + 0.4) / n) + [0, 0, -0.028 if a != "Neck" else -0.012]
            e.bola(m, c, (0.027, 0.019, 0.024), None, 0.006)
            e.cone(m, c, c + [0, -0.012, -0.036], 0.010, 0.006, 0.006)
            for s in (-1, 1):
                e.cone(m, c, c + [s * 0.034, 0.002, -0.010], 0.009, 0.006, 0.006)
    n = P["Neck"]
    for i in range(costelas):
        t = i / (costelas - 1)
        e.em("Spine2" if i < 4 else "Spine1")
        y = n[1] - 0.045 - i * 0.043
        l = 0.085 + 0.075 * math.sin(math.pi * min(1, t * 0.72 + 0.16))
        z = 0.080 + 0.045 * math.sin(math.pi * min(1, t * 0.6 + 0.2))
        fim = 2.72 if i < 5 else (2.25 if i == 5 else 1.75)
        for s in (-1, 1):
            pts = []
            for a in np.linspace(0.12, fim, 8):
                pts.append(V([s * math.sin(a) * l, y + 0.016 - 0.062 * (a / math.pi) ** 1.1 + 0.02 * max(0, a - 2.1), n[2] + 0.024 - math.cos(a) * z]))
            e.tubo(m, pts, np.linspace(0.0115, 0.0095, 8), 0.004, achata=1.0)
    e.em("Spine2")
    e.tubo(m, [n + [0, -0.045, 0.085], n + [0, -0.12, 0.118], n + [0, -0.215, 0.132]], [0.018, 0.016, 0.011], 0.012, achata=0.6)
    for lado, s in LADOS:
        a, o = e.em(lado + "Shoulder"), P[lado + "Arm"]
        e.tubo(m, [n + [s * 0.018, -0.04, 0.088], (a + o) / 2 + [0, 0.038, 0.055], o + [0, 0.022, 0.012]], [0.012, 0.011, 0.013], 0.008)
        e.bola(m, a + [s * 0.052, -0.052, -0.082], (0.050, 0.072, 0.010), rot(y=s * 18, z=s * 14), 0.008)
        e.cone(m, a + [s * 0.02, -0.02, -0.092], o + [0, 0.018, -0.022], 0.010, 0.013, 0.01)
        b, h = P[lado + "ForeArm"], P[lado + "Hand"]
        e.em(lado + "Arm")
        d = b - o
        e.bola(m, o, 0.030, None, 0.012)
        e.tubo(m, [o, o + d * 0.2, o + d * 0.8, b], [0.022, 0.0155, 0.0155, 0.021], 0.012)
        for z in (-0.016, 0.016): e.bola(m, b + [0, 0, z], 0.019, None, 0.01)
        e.em(lado + "ForeArm")
        f = h - b
        for z, r in ((0.014, 0.0125), (-0.013, 0.0115)):
            e.tubo(m, [b + [0, 0, z * 0.6], b + f * 0.5 + [0, 0, z * 1.3], h + [0, 0, z * 0.8]], [0.016, r, 0.014], 0.006)
        e.bola(m, h, (0.022, 0.020, 0.024), None, 0.01)
        mao(e, m, lado, 0.0095, None, esqueleto=True)
        a, b, h = P[lado + "UpLeg"], P[lado + "Leg"], P[lado + "Foot"]
        e.em(lado + "UpLeg")
        d = b - a
        e.bola(m, a + [-s * 0.012, 0.012, 0], 0.034, None, 0.014)
        e.bola(m, a + [s * 0.026, 0.0, 0], 0.028, None, 0.014)
        e.tubo(m, [a, a + d * 0.16, a + d * 0.55 + [0, 0, 0.012], a + d * 0.88, b], [0.030, 0.022, 0.0195, 0.022, 0.028], 0.014)
        for x in (-0.019, 0.019): e.bola(m, b + [x, 0.006, -0.004], (0.022, 0.026, 0.030), None, 0.012)
        e.em(lado + "Leg")
        e.bola(m, b + [0, 0.004, 0.034], (0.021, 0.024, 0.012), None, 0.006)
        e.tubo(m, [b + [0, -0.03, 0], b + (h - b) * 0.18, b + (h - b) * 0.8, h], [0.030, 0.020, 0.0155, 0.022], 0.012)
        e.tubo(m, [b + [s * 0.026, -0.05, -0.012], (b + h) / 2 + [s * 0.032, 0, -0.012], h + [s * 0.020, 0, -0.004]], [0.013, 0.0085, 0.013], 0.006)
        f, t = e.em(lado + "Foot"), P[lado + "ToeBase"]
        e.bola(m, f + [0, -0.022, -0.040], (0.021, 0.024, 0.032), None, 0.012)
        for i in range(5):
            x = (i - 2) * 0.0145
            e.cone(m, f + [x * 0.5, -0.014, 0.008], t + [x, 0.018, 0.0], 0.0125, 0.0095, 0.008)
        e.em(lado + "ToeBase")
        for i in range(5):
            x = (i - 2) * 0.0145
            e.cone(m, t + [x, 0.018, 0.0], t + [x * 1.2, 0.011, 0.055 - abs(i - 1.2) * 0.008], 0.0095, 0.0075, 0.004)


OSSO = tinta("b9a67e", "5b4628", "ddd0a8", ("4a3a22", 15, 0.18, 0.6), 11, 0.75, 0.08, (34, (1, 0.25, 1), 0.10), gasto=0.55, sujo=1.0)
OSSO_VELHO = tinta("957e58", "3f2f1c", "c2ad80", ("33412c", 11, 0.10, 0.5), 10, 0.8, 0.09, (34, (1, 0.25, 1), 0.12), 5, gasto=0.5, sujo=1.0)
DENTE = tinta("d6c79c", "8a7446", "efe6c6", sujo=0.7)
FUNDO = liso("0b0705")
FERRO = tinta("6b6d6c", "2c2d2e", "b4b6b2", ("6e3a1c", 9, 0.08, 0.75), 13, 0.6, 0.10, (60, (1, 0.12, 1), 0.10), 3, gasto=0.9, sujo=0.9, pinga=("4a2412", 16, 0.22, 0.6))
FERRO_PRETO = tinta("3b3a3b", "161516", "8d8a86", ("6b2f14", 9, 0.12, 0.7), 13, 0.6, 0.10, None, 4, gasto=0.85, sujo=0.9, pinga=("421c0c", 16, 0.25, 0.5))
LATAO = tinta("9c7331", "4b3110", "e2bd6a", ("3e5a48", 12, 0.16, 0.6), 12, 0.6, 0.08, None, 6, gasto=0.9, sujo=0.9)
COURO = tinta("553720", "26170c", "8d6238", ("1c120a", 10, 0.16, 0.6), 10, 0.7, 0.12, None, 7, gasto=0.7, sujo=0.9)
MADEIRA = tinta("5a3d22", "28190c", "8f6a3e", None, 8, 0.5, 0.08, (26, (0.12, 1, 1), 0.34), 8, gasto=0.6, sujo=0.8)
def pano(base, escuro, claro, mancha=None, semente=11):
    return tinta(base, escuro, claro, mancha, 7, 0.6, 0.16, (70, (1, 0.06, 1), 0.16), semente, gasto=0.4, sujo=1.0, pinga=("120c0a", 13, 0.2, 0.45))
VERMELHO = pano("6a2024", "2c0b10", "9c4038", ("24090a", 8, 0.12, 0.6))
NEGRO = pano("2c2732", "100d14", "524a5a", ("4a4038", 9, 0.2, 0.4))
FRIO = liso("8ff5e6")
QUENTE = liso("ffb347")
BASE_OSSO = {"osso": OSSO, "velho": OSSO_VELHO, "dente": DENTE, "fundo": FUNDO, "ferro": FERRO, "latao": LATAO, "couro": COURO, "madeira": MADEIRA, "vermelho": VERMELHO, "negro": NEGRO, "frio": FRIO, "quente": QUENTE}
PO = V([0.20, 0.15, 0.10])


def trapo(e, m, q, larg=0.13, alt=0.42, frente=True, semente=0):
    """Tanga rasgada: faixas de comprimentos diferentes."""
    r = np.random.default_rng(semente)
    for z, s in ((0.088, 1), (-0.098, -1)):
        for i in range(5):
            x = (i - 2) * larg * 0.42
            h = alt * r.uniform(0.55, 1.0) * (1 - 0.12 * abs(i - 2))
            e.tubo(m, [q + [x, 0.0, z * 0.92], q + [x * 1.05, -h * 0.5, z * 1.12], q + [x * 1.1 + r.uniform(-.01, .01), -h, z * 1.18]], [0.036, 0.033, 0.018], 0.02, achata=0.34)


# ------------------------------------------------------------------ Ossário

@bicho("ossada")
def _():
    e = Corpo()
    ossos_do_corpo(e)
    q = e.em("Hips")
    trapo(e, "vermelho", q + [0, 0.0, 0], semente=3)
    e.tubo("couro", [q + V([math.sin(a) * 0.142, 0.012 + 0.012 * math.sin(a * 3), math.cos(a) * 0.098 - 0.005]) for a in np.linspace(0, math.tau, 13)], [0.020] * 13, 0.008, achata=0.7, eixo_achata=(0, 0, 1))
    e.caixa("latao", q + [0, 0.012, 0.102], (0.05, 0.045, 0.02), None, 0.008)
    # Trapo de pano num ombro só.
    o = e.em("LeftArm"); n = e.P["Neck"]
    e.em("Spine2")
    e.tubo("vermelho", [n + [0.13, 0.035, 0.03], n + [0.05, -0.10, 0.128], n + [-0.07, -0.25, 0.12]], [0.045, 0.035, 0.018], 0.02, achata=0.4)
    cranio(e, e.em("Head") + [0, -0.005, 0.0], 1.22, None, "osso", "frio", boca=0.45)
    e.esculpir(3000, 0.0062); e.pintar(BASE_OSSO, 256, ("frio",), PO); e.gravar("ossada", 0.010)


@bicho("arqueiro")
def _():
    e = Corpo()
    ossos_do_corpo(e, "velho", costelas=7)
    q = e.em("Hips")
    trapo(e, "negro", q, semente=8, alt=0.5)
    c = e.em("Head") + [0, -0.005, 0]
    cranio(e, c, 1.16, None, "velho", "frio", boca=0.25)
    # Capuz: casca aberta na frente, com caimento nos ombros.
    e.bola("negro", c + [0, 0.125, -0.028], (0.128, 0.148, 0.145), None, 0.02)
    e.cone("negro", c + [0, 0.22, -0.08], c + [0, 0.17, -0.19], 0.055, 0.018, 0.05)
    e.bola("negro", c + [0, 0.10, 0.10], (0.090, 0.128, 0.115), None, 0.02, True)
    cranio(e, c, 1.10, None, "velho", "frio", boca=0.25)
    e.em("Neck")
    e.cone("negro", c + [0, -0.03, -0.045], c + [0, -0.12, -0.035], 0.105, 0.175, 0.05, 0.72)
    for s in (-1, 1): e.cone("negro", c + [s * 0.10, -0.09, 0.0], c + [s * 0.20, -0.17, -0.02], 0.075, 0.055, 0.05, 0.7)
    e.bola("negro", c + [0, -0.075, 0.09], (0.05, 0.10, 0.07), None, 0.03, True)
    P = e.em("Spine2")
    a, b = P + [-0.12, -0.20, -0.17], P + [0.10, 0.20, -0.19]
    e.cone("couro", a, b, 0.052, 0.064, 0.004)
    for t in (0.12, 0.88): e.cone("latao", a + (b - a) * (t - 0.03), a + (b - a) * (t + 0.03), 0.060 + 0.010 * t, 0.060 + 0.010 * t, 0.002)
    d = (b - a) / np.linalg.norm(b - a)
    for i in range(5):
        o = b + V([math.sin(i * 1.3), 0, math.cos(i * 1.3)]) * 0.030
        e.cone("madeira", o, o + d * 0.17, 0.007, 0.007, 0.0)
        e.cone("vermelho", o + d * 0.10, o + d * 0.17, 0.018, 0.012, 0.002, 0.35, (math.cos(i), 0, math.sin(i)))
    e.tubo("couro", [P + [0.16, 0.10, -0.09], P + [0.10, 0.06, 0.13], P + [-0.02, -0.08, 0.145], P + [-0.15, -0.22, 0.03]], [0.014] * 4, 0.004, achata=0.6)
    e.esculpir(3200, 0.0064); e.pintar(BASE_OSSO, 256, ("frio",), PO); e.gravar("arqueiro", 0.010)


def placa(e, m, lado, s, k=1.0):
    P = e.P
    a, b = e.em(lado + "ForeArm"), P[lado + "Hand"]; d = b - a
    e.cone(m, a + d * 0.12, a + d * 0.86, 0.062 * k, 0.046 * k, 0.004)
    e.cone(m, a + d * 0.80, a + d * 0.90, 0.050 * k, 0.066 * k, 0.006)
    e.bola(m, a + [0, 0, -0.02], 0.056 * k, None, 0.006)
    a, b = e.em(lado + "Arm"), P[lado + "ForeArm"]; d = b - a
    e.cone(m, a + d * 0.35, a + d * 0.82, 0.058 * k, 0.050 * k, 0.004)
    for i in range(3):
        e.bola(m, a + d * (0.02 + 0.13 * i) + [s * 0.012, 0.028 - 0.010 * i, 0], V([0.098 - 0.012 * i, 0.072 - 0.006 * i, 0.100 - 0.010 * i]) * k, rot(z=s * -30), 0.003)
    a, b = e.em(lado + "UpLeg"), P[lado + "Leg"]; d = b - a
    e.cone(m, a + d * 0.28 + [0, 0, 0.01], a + d * 0.86 + [0, 0, 0.01], 0.092 * k, 0.068 * k, 0.004)
    a, b = e.em(lado + "Leg"), P[lado + "Foot"]; d = b - a
    e.bola(m, a + [0, 0.01, 0.034], V([0.062, 0.066, 0.052]) * k, None, 0.004)
    e.cone(m, a + [0, 0.02, 0.05], a + [0, 0.0, 0.104], 0.026, 0.008, 0.012)
    e.cone(m, a + d * 0.14, a + d * 0.90, 0.068 * k, 0.050 * k, 0.004)
    e.cone(m, a + d * 0.16 + [0, 0, 0.055], a + d * 0.85 + [0, 0, 0.045], 0.012, 0.008, 0.02)
    f, t = e.em(lado + "Foot"), P[lado + "ToeBase"]
    e.cone(m, f + [0, -0.005, -0.01], t + [0, 0.028, 0.0], 0.052 * k, 0.040, 0.01, 1.15, (1, 0, 0))
    e.em(lado + "ToeBase"); e.cone(m, t + [0, 0.028, 0.0], t + [0, 0.018, 0.085], 0.040, 0.016, 0.01, 1.4, (1, 0, 0))


@bicho("cavaleiro")
def _():
    e = Corpo()
    ossos_do_corpo(e, "velho", costelas=4)
    P = e.P
    q = e.em("Hips")
    e.saia("vermelho", q + [0, -0.44, 0.0], 0.42, 0.24, 0.16, 7, 0.020, 0.78, 0.4)
    e.saia("fundo", q + [0, -0.46, 0.0], 0.40, 0.212, 0.13, 7, 0.020, 0.78, 0.4, tira=True)
    for i in range(3):
        e.saia("ferro", q + [0, -0.12 - 0.052 * i, 0.0], 0.075, 0.222 + 0.012 * i, 0.190 + 0.016 * i, 0, 0.0, 0.80, k=0.003)
    e.tubo("couro", [q + V([math.sin(a) * 0.180, 0.0, math.cos(a) * 0.140]) for a in np.linspace(0, math.tau, 13)], [0.022] * 13, 0.004)
    e.caixa("latao", q + [0, 0.0, 0.148], (0.06, 0.055, 0.03), None, 0.01)
    c = e.em("Spine2")
    e.em("Spine1"); e.bola("ferro", P["Spine1"] + [0, 0.02, 0.01], (0.175, 0.16, 0.135), None, 0.02)
    e.em("Spine2"); e.bola("ferro", c + [0, 0.0, 0.016], (0.215, 0.175, 0.158), None, 0.03)
    e.cone("ferro", c + [0, 0.10, 0.145], P["Spine"] + [0, 0.02, 0.135], 0.022, 0.012, 0.045)
    for y in (-0.085, 0.085): e.tubo("latao", [c + V([math.sin(a) * 0.206, y, math.cos(a) * 0.156 + 0.016]) for a in np.linspace(-1.5, 1.5, 9)], [0.0085] * 9, 0.003)
    e.cone("ferro", c + [0, 0.11, 0.0], P["Neck"] + [0, 0.045, 0], 0.13, 0.095, 0.015, 0.85)
    e.bola("fundo", P["Neck"] + [0, 0.07, 0], (0.075, 0.05, 0.070), None, 0.004, True)
    for lado, s in LADOS: placa(e, "ferro", lado, s)
    h = e.em("Head") + [0, -0.005, 0.0]
    cranio(e, h, 1.12, None, "velho", "quente", boca=0.2)
    # Elmo fechado, com viseira em cruz e penacho.
    e.bola("ferro", h + [0, 0.125, -0.005], (0.116, 0.150, 0.136), None, 0.0)
    e.cone("ferro", h + [0, 0.10, 0.0], h + [0, -0.02, 0.008], 0.115, 0.108, 0.02, 1.12)
    e.cone("ferro", h + [0, 0.24, 0.05], h + [0, -0.03, 0.125], 0.012, 0.016, 0.03)
    for s in (-1, 1): e.caixa("fundo", h + [s * 0.048, 0.085, 0.13], (0.072, 0.017, 0.10), rot(y=s * 22), 0.004, 0.0, tira=True)
    for s in (-1, 1): e.bola("quente", h + [s * 0.045, 0.085, 0.092], 0.012)
    for i in range(4):
        for s in (-1, 1): e.bola("fundo", h + [s * (0.028 + 0.018 * (i % 2)), 0.032 - 0.019 * i, 0.135], (0.0055, 0.0055, 0.035), None, 0.0, True)
    e.tubo("latao", [h + V([math.sin(a) * 0.119, 0.118, math.cos(a) * 0.139 - 0.004]) for a in np.linspace(0, math.tau, 15)], [0.0075] * 15, 0.002)
    e.tubo("vermelho", [h + [0, 0.262, 0.07], h + [0, 0.325, 0.0], h + [0, 0.315, -0.11], h + [0, 0.20, -0.205], h + [0, 0.06, -0.23]], [0.018, 0.036, 0.044, 0.036, 0.012], 0.02, achata=0.42, eixo_achata=(1, 0, 0))
    # Escudo comprido no antebraço esquerdo.
    a, b = e.em("LeftForeArm"), P["LeftHand"]
    k = a + (b - a) * 0.70 + V([0.045, 0.035, 0.095]); g = rot(x=0, y=20, z=-32)
    t = lambda x, y, z=0: k + g @ V([x, y, z], float)
    x = e.peca("LeftForeArm")
    for i in range(7):      # tábuas curvas, com ponta embaixo
        u = i - 3
        alto = 0.30 + 0.018 * (3 - abs(u)); baixo = -0.44 + 0.050 * abs(u) ** 1.35
        x.caixa("madeira", t(u * 0.070, (alto + baixo) / 2, -0.007 * u * u), (0.067, alto - baixo, 0.034), g @ rot(y=u * 9), 0.008)
    borda = [(-0.245, 0.29), (0, 0.365), (0.245, 0.29), (0.245, -0.14), (0.0, -0.455), (-0.245, -0.14), (-0.245, 0.29)]
    for (x0, y0), (x1, y1) in zip(borda, borda[1:]):
        for q0, q1 in ((0, .5), (.5, 1)):
            f0 = lambda w: t(x0 + (x1 - x0) * w, y0 + (y1 - y0) * w, 0.006 - 0.007 * ((x0 + (x1 - x0) * w) / 0.070) ** 2)
            x.cone("ferro", f0(q0), f0(q1), 0.022, 0.022, 0.004)
    x.caixa("ferro", t(0, -0.03, 0.020), (0.055, 0.76, 0.020), g, 0.006); 
    for u in (-1, 1): x.caixa("ferro", t(u * 0.115, 0.08, 0.006), (0.24, 0.050, 0.020), g @ rot(y=u * 14), 0.006)
    x.bola("latao", t(0, 0.08, 0.030), (0.070, 0.070, 0.046), g, 0.003); x.cone("latao", t(0, 0.08, 0.06), t(0, 0.08, 0.10), 0.018, 0.005, 0.01)
    for u in (-1, 1):
        for w in (0.21, -0.06): x.bola("latao", t(u * 0.13, w, 0.004), (0.014, 0.014, 0.014), g)
    x.esculpir(700, 0.0070); x.pintar(BASE_OSSO, 128)
    e.esculpir(3600, 0.0072); e.pintar(BASE_OSSO, 256, ("quente",), PO); e.gravar("cavaleiro", 0.012)


def manto(e, m, barra, topo, dobras=11, amp=0.03, dentro="fundo", ombro=0.0):
    P = e.P
    q = e.em("Hips")
    e.saia(m, (q[0], 0.015, q[2]), q[1] + 0.08, barra, topo, dobras, amp, 0.88, 0.7, 0.75)
    e.saia(dentro, (q[0], -0.01, q[2]), 0.18, barra * 0.90, barra * 0.80, dobras, amp, 0.88, 0.7, 0.75, 0.0, True)
    a = e.em("Spine1")
    e.cone(m, q + [0, 0.06, 0], P["Spine2"] + [0, 0.0, 0.0], topo * 0.96, topo * 1.04, 0.05, 0.72)
    e.em("Spine2")
    e.bola(m, P["Spine2"] + [0, 0.02, 0.0], (topo * 1.12, 0.15, topo * 0.80), None, 0.05)
    for lado, s in LADOS:
        e.em(lado + "Shoulder")
        e.cone(m, P["Neck"] + [s * 0.02, -0.01, 0], P[lado + "Arm"], 0.07 + ombro, 0.072 + ombro, 0.05)


def manga(e, m, lado, s, r=0.066, boca=0.125, dentro="fundo", cai=0.12):
    P = e.P
    a, b, h = e.em(lado + "Arm"), P[lado + "ForeArm"], P[lado + "Hand"]
    e.cone(m, a, b, r, r * 0.92, 0.04)
    e.em(lado + "ForeArm")
    fim = b + (h - b) * 0.95
    e.cone(m, b, fim, r * 0.92, boca * 0.72, 0.03, 0.8)
    e.cone(m, b + (h - b) * 0.45, fim + [0, -cai, 0], r * 0.6, boca * 0.55, 0.05, 0.55)
    d = (h - b) / np.linalg.norm(h - b)
    e.cone(dentro, fim - d * 0.05, fim + d * 0.12, boca * 0.50, boca * 0.75, 0.008, 0.8, tira=True)
    e.cone(m if False else "velho", b + (h - b) * 0.5, h, 0.018, 0.016, 0.004)


@bicho("carpideira")
def _():
    e = Corpo()
    P = e.P
    manto(e, "negro", 0.40, 0.165, 12, 0.032)
    for lado, s in LADOS:
        manga(e, "negro", lado, s, 0.058, 0.13)
        mao(e, "velho", lado, 0.0105, "fundo", esqueleto=True, alonga=1.1)
    h = e.em("Head") + [0, -0.01, 0.01]
    cranio(e, h, 1.12, None, "osso", "frio", boca=1.0)
    # Véu comprido, aberto no rosto, com franjas molhadas de choro.
    e.bola("vermelho", h + [0, 0.115, -0.03], (0.126, 0.152, 0.142), None, 0.0)
    e.cone("vermelho", h + [0, 0.06, -0.05], h + [0, -0.26, -0.095], 0.128, 0.185, 0.05, 0.62)
    for s in (-1, 1): e.tubo("vermelho", [h + [s * 0.105, 0.09, 0.055], h + [s * 0.125, -0.08, 0.075], h + [s * 0.15, -0.28, 0.085], h + [s * 0.13, -0.44, 0.10]], [0.036, 0.044, 0.040, 0.012], 0.04, achata=0.6)
    e.bola("fundo", h + [0, 0.045, 0.125], (0.088, 0.138, 0.115), None, 0.012, True)
    cranio(e, h, 1.06, None, "osso", "frio", boca=1.0)
    e.tubo("latao", [h + V([math.sin(a) * 0.128, 0.150 + 0.018 * math.cos(a), math.cos(a) * 0.135 - 0.028]) for a in np.linspace(-1.9, 1.9, 11)], [0.009] * 11, 0.002)
    # Colar de ossinhos.
    e.em("Spine2")
    for i in range(9):
        a = (i - 4) * 0.24
        c = P["Neck"] + V([math.sin(a) * 0.145, -0.125 - 0.05 * math.cos(a * 1.4), math.cos(a) * 0.150 + 0.0])
        e.cone("osso", c, c + [0, -0.05, 0.008], 0.013, 0.009, 0.002)
    e.esculpir(2800, 0.0072); e.pintar({**BASE_OSSO, "vermelho": pano("57434a", "21151a", "8d7a7c", ("2a1216", 9, 0.05, 0.6), 21)}, 256, ("frio",), PO); e.gravar("carpideira", 0.014)


@bicho("prioresa")
def _():
    e = Corpo()
    P = e.P
    manto(e, "vermelho", 0.50, 0.185, 13, 0.040, ombro=0.015)
    q = e.em("Hips")
    e.saia("negro", (q[0], 0.06, q[2] - 0.02), q[1] - 0.02, 0.535, 0.20, 13, 0.040, 0.86, 0.7, 0.75)       # sobremanto aberto na frente
    e.caixa("fundo", (0, 0.45, 0.42), (0.40, 1.3, 0.62), None, 0.08, 0.02, tira=True)
    e.saia("vermelho", (q[0], 0.02, q[2]), q[1] + 0.06, 0.45, 0.185, 13, 0.038, 0.88, 0.7, 0.75)
    e.tubo("latao", [q + V([math.sin(a) * 0.208, 0.03, math.cos(a) * 0.162]) for a in np.linspace(0, math.tau, 15)], [0.022] * 15, 0.004)
    for k in range(5):
        a = (k - 2) * 0.62
        cranio(e, q + V([math.sin(a) * 0.235, -0.135 - 0.02 * abs(k - 2), math.cos(a) * 0.205]), 0.52, rot(y=math.degrees(a)), "osso", None)
    e.caixa("latao", q + [0, 0.03, 0.172], (0.09, 0.08, 0.03), None, 0.014)
    # Caixa de costelas por fora do pano.
    n = e.em("Spine2") * 0 + P["Neck"]
    for i in range(5):
        y = n[1] - 0.09 - i * 0.046
        for s in (-1, 1):
            e.tubo("osso", [V([s * math.sin(a) * (0.165 - 0.004 * i), y - 0.05 * (a / math.pi), n[2] + 0.02 - math.cos(a) * (0.150 - 0.003 * i)]) for a in np.linspace(1.1, 2.85, 7)], [0.0135] * 6 + [0.010], 0.006)
    e.tubo("osso", [n + [0, -0.10, 0.158], n + [0, -0.32, 0.150]], [0.018, 0.013], 0.01, achata=0.6)
    for lado, s in LADOS:
        manga(e, "vermelho", lado, s, 0.072, 0.18, cai=0.17)
        mao(e, "osso", lado, 0.0115, "fundo", esqueleto=True, alonga=1.5)
        o = e.em(lado + "Shoulder")
        e.bola("osso", P[lado + "Arm"] + [s * 0.01, 0.05, 0.0], (0.10, 0.055, 0.095), rot(z=-s * 20), 0.01)
        for i in range(4):
            c = o + V([s * (0.07 + 0.055 * i), 0.115 - 0.016 * i, -0.02 + 0.03 * (i % 2)])
            alto = 0.13 + 0.045 * ((i * 7) % 3)
            e.cone("cera", c, c + [0, alto, 0], 0.024, 0.019, 0.02)
            e.tubo("cera", [c + [0.017, alto * 0.9, 0.008], c + [0.028, alto * 0.35, 0.012]], [0.007, 0.011], 0.008)
            e.cone("quente", c + [0, alto + 0.012, 0], c + [0, alto + 0.062, 0], 0.012, 0.003, 0.004)
    h = e.em("Head") + [0, 0.0, 0.01]
    e.bola("negro", h + [0, 0.115, -0.04], (0.135, 0.155, 0.145), None, 0.0)
    e.cone("negro", h + [0, 0.06, -0.06], h + [0, -0.22, -0.10], 0.135, 0.19, 0.05, 0.6)
    e.bola("fundo", h + [0, 0.05, 0.12], (0.100, 0.150, 0.125), None, 0.012, True)
    cranio(e, h, 1.26, None, "osso", "quente", boca=0.55)
    e.tubo("latao", [h + V([math.sin(a) * 0.137, 0.175, math.cos(a) * 0.145 - 0.032]) for a in np.linspace(0, math.tau, 17)], [0.017] * 17, 0.004, achata=0.8)
    e.bola("quente", h + [0, 0.182, 0.120], (0.018, 0.022, 0.014))
    for i in range(11):     # coroa de dedos e fêmures
        a = math.tau * i / 11
        o = h + V([math.sin(a) * 0.137, 0.185, math.cos(a) * 0.145 - 0.032])
        d = V([math.sin(a) * 0.30, 1.0, math.cos(a) * 0.30]); d /= np.linalg.norm(d)
        l = 0.20 + 0.10 * (i % 2 == 0) + 0.06 * max(0, math.cos(a))
        e.tubo("osso", [o, o + d * l * 0.2, o + d * l * 0.82, o + d * l], [0.017, 0.0105, 0.0105, 0.015], 0.006)
        for u in (-1, 1): e.bola("osso", o + d * (l + 0.006) + V([math.cos(a), 0, -math.sin(a)]) * u * 0.011, 0.0125, None, 0.006)
    e.esculpir(4800, 0.0078)
    e.pintar({**BASE_OSSO, "vermelho": pano("7a1f24", "2e080d", "b04a3c", ("1c0506", 8, 0.14, 0.6), 31), "cera": tinta("d9c48c", "8f7540", "f4e8c0", sujo=0.6)}, 512, ("quente",), PO)
    e.gravar("prioresa", 0.014)


# ------------------------------------------------------------------ Fornalhas

BRASA = brasa()
CARVAO = tinta("2a2322", "0f0b0b", "5b4d46", ("7d6f66", 14, 0.18, 0.45), 14, 0.8, 0.16, None, 4, gasto=0.8, sujo=0.9)
FOGO = {"brasa": BRASA, "carvao": CARVAO, "fundo": FUNDO, "quente": QUENTE, "claro": liso("ffe9a8"), "ferro": FERRO, "preto": FERRO_PRETO, "latao": LATAO, "couro": COURO, "madeira": MADEIRA, "dente": DENTE,
        "avental": tinta("6b4526", "2b190c", "a37542", ("160d08", 7, 0.05, 0.75), 8, 0.7, 0.12, None, 17, gasto=0.7, sujo=1.0, pinga=("0f0906", 11, 0.12, 0.7)),
        "pele": tinta("7a4234", "3a1713", "b0705a", ("1e0e0c", 9, 0.02, 0.8), 9, 0.7, 0.10, None, 19, gasto=0.3, sujo=1.0, pinga=("150a08", 12, 0.12, 0.6)),
        "chama": lambda t: mistura(mistura(np.broadcast_to(rgb("a81c04"), (len(t.p), 3)), rgb("ff6a14"), 0.62 + t.ruido(10, 4, 4) * 1.5), rgb("ffd873"), t.ruido(17, 3, 9) * 2.6 - 0.35),
        "racha": brasa(largura=0.055, escala=8)}
CINZA = V([0.10, 0.075, 0.07])


@bicho("fuligem")
def _():
    # Queimado magro, pele rachada, costelas aparecendo e a boca acesa.
    e = Corpo(0.004)
    P = e.P
    carne(e, "racha", 0.86, 1.25)
    c = P["Spine2"]
    for i in range(5):
        for s in (-1, 1):
            e.em("Spine1" if i > 2 else "Spine2")
            y = c[1] + 0.03 - i * 0.045
            e.tubo("carvao", [V([s * math.sin(a) * (0.142 - 0.004 * i), y - 0.05 * a / 3, c[2] + 0.012 - math.cos(a) * 0.104]) for a in np.linspace(1.0, 2.6, 5)], [0.012] * 5, 0.010)
    e.em("Spine1"); e.bola("fundo", P["Spine1"] + [0, -0.055, 0.115], (0.07, 0.06, 0.05), None, 0.02, True)
    e.em("Spine1"); e.bola("chama", P["Spine1"] + [0, -0.04, 0.045], (0.06, 0.055, 0.045), None, 0.0)
    for lado, s in LADOS:
        mao(e, "carvao", lado, 0.0125, "carvao", 0.022, alonga=1.2)
        e.em(lado + "Arm"); e.bola("carvao", P[lado + "Arm"] + [s * 0.01, 0.03, 0], (0.068, 0.045, 0.066), None, 0.012)
        for i in range(3): e.cone("carvao", P[lado + "Arm"] + [s * (0.0 + 0.025 * i), 0.05, -0.02], P[lado + "Arm"] + [s * (0.02 + 0.04 * i), 0.115 - 0.015 * i, -0.05], 0.016, 0.004, 0.012)
    h = e.em("Head") + [0, 0.0, 0.005]
    e.bola("carvao", h + [0, 0.11, -0.01], (0.088, 0.108, 0.104), None, 0.03)
    e.cone("carvao", h + [0, 0.05, 0.03], h + [0, -0.045, 0.062], 0.066, 0.040, 0.04)
    for s in (-1, 1):
        e.cone("carvao", h + [s * 0.012, 0.115, 0.088], h + [s * 0.064, 0.125, 0.052], 0.016, 0.014, 0.02)
        e.bola("fundo", h + [s * 0.036, 0.088, 0.094], (0.022, 0.018, 0.030), rot(z=-s * 14), 0.006, True)
        e.bola("quente", h + [s * 0.036, 0.087, 0.078], 0.012)
    e.bola("fundo", h + [0, 0.0, 0.092], (0.034, 0.040, 0.050), None, 0.008, True)
    e.bola("chama", h + [0, 0.002, 0.056], (0.028, 0.032, 0.020))
    for i in range(5):
        a = (i - 2) * 0.5
        e.cone("carvao", h + V([math.sin(a) * 0.06, 0.19, -0.02]), h + V([math.sin(a) * 0.105, 0.26 - 0.02 * abs(i - 2), -0.07]), 0.018, 0.003, 0.014)
    e.esculpir(2600, 0.0075); e.pintar(FOGO, 256, ("racha", "quente", "chama"), CINZA); e.gravar("fuligem")


@bicho("fundido")
def _():
    # Pilha de lava endurecida: blocos escuros flutuando sobre um miolo aceso.
    e = Corpo(0.007)
    P = e.P
    r = np.random.default_rng(4)
    def bloco(osso, c, t, giro=(0, 0, 0), m="carvao"):
        e.em(osso); e.caixa(m, c, t, rot(*(V(giro) + r.uniform(-9, 9, 3))), min(t) * 0.24, 0.010, r.uniform(0.80, 0.98))
    e.em("Hips"); e.bola("chama", P["Hips"], (0.17, 0.15, 0.14), None, 0.05)
    e.em("Spine1"); e.bola("chama", P["Spine1"], (0.18, 0.19, 0.155), None, 0.06)
    e.em("Spine2"); e.bola("chama", P["Spine2"] + [0, 0.05, 0], (0.27, 0.19, 0.185), None, 0.06)
    c = P["Spine2"]
    for x, y, z, t, g in [(-0.15, 0.09, 0.13, (0.27, 0.24, 0.15), (-8, -16, 6)), (0.15, 0.08, 0.13, (0.26, 0.25, 0.15), (-8, 16, -6)), (0.0, -0.09, 0.145, (0.21, 0.15, 0.12), (0, 0, 0)), (-0.17, -0.09, 0.07, (0.14, 0.17, 0.19), (0, -20, 0)), (0.17, -0.09, 0.07, (0.14, 0.17, 0.19), (0, 20, 0)),
                          (0, 0.08, -0.17, (0.42, 0.34, 0.18), (6, 0, 0)), (0.0, 0.25, -0.09, (0.30, 0.13, 0.22), (14, 0, 0)), (-0.13, 0.30, -0.17, (0.12, 0.24, 0.12), (-26, 0, 12)), (0.12, 0.33, -0.17, (0.13, 0.30, 0.13), (-22, 0, -10)), (0.0, 0.28, -0.22, (0.10, 0.20, 0.10), (-34, 0, 0))]:
        bloco("Spine2", c + [x, y, z], t, g)
    for x, y, z, t in [(0, 0.0, 0.12, (0.20, 0.13, 0.12)), (-0.14, 0, 0.03, (0.12, 0.16, 0.18)), (0.14, 0, 0.03, (0.12, 0.16, 0.18)), (0, 0.0, -0.13, (0.24, 0.17, 0.10))]: bloco("Spine1", P["Spine1"] + [x, y - 0.05, z], t)
    for x, y, z, t in [(0, -0.05, 0.10, (0.19, 0.17, 0.13)), (-0.14, -0.02, 0.0, (0.15, 0.18, 0.22)), (0.14, -0.02, 0.0, (0.15, 0.18, 0.22)), (0, 0.0, -0.10, (0.22, 0.19, 0.12))]: bloco("Hips", P["Hips"] + [x, y, z], t)
    h = e.em("Head") + [0, 0.0, 0.06]
    e.bola("chama", h + [0, 0.05, 0], (0.10, 0.10, 0.10), None, 0.03)
    bloco("Head", h + [0, 0.115, 0.0], (0.24, 0.11, 0.23)); bloco("Head", h + [0, -0.035, 0.03], (0.20, 0.075, 0.19)); bloco("Head", h + [0, 0.05, -0.08], (0.23, 0.17, 0.10))
    for s in (-1, 1): e.bola("claro", h + [s * 0.052, 0.045, 0.092], (0.026, 0.016, 0.02))
    for lado, s in LADOS:
        a, b, m = P[lado + "Arm"], P[lado + "ForeArm"], P[lado + "Hand"]
        e.em(lado + "Arm"); e.cone("chama", a, b, 0.10, 0.08, 0.04)
        bloco(lado + "Arm", a + [s * 0.05, 0.05, 0.0], (0.30, 0.25, 0.28), (0, 0, -s * 24)); bloco(lado + "Arm", a + [s * 0.03, 0.17, -0.04], (0.14, 0.18, 0.14), (0, 0, -s * 20)); bloco(lado + "Arm", a + (b - a) * 0.62, (0.17, 0.17, 0.19), (0, 0, -s * 40))
        e.em(lado + "ForeArm"); e.cone("chama", b, m, 0.085, 0.09, 0.04)
        bloco(lado + "ForeArm", b + (m - b) * 0.30, (0.20, 0.17, 0.21), (0, 0, -s * 32)); bloco(lado + "ForeArm", b + (m - b) * 0.78, (0.23, 0.19, 0.24), (0, 0, -s * 32))
        d = (m - b) / np.linalg.norm(m - b)
        e.em(lado + "Hand"); e.bola("chama", m + d * 0.08, 0.10, None, 0.03)
        for z in (-0.085, 0.0, 0.085): bloco(lado + "Hand", m + d * 0.15 + [0, 0, z], (0.12, 0.17, 0.078), (0, 0, -s * 40 + 90))
        bloco(lado + "Hand", m + d * 0.05 + [0, 0.03, 0.12], (0.09, 0.15, 0.08), (0, 0, -s * 30))
        a, b, m = P[lado + "UpLeg"], P[lado + "Leg"], P[lado + "Foot"]
        e.em(lado + "UpLeg"); e.cone("chama", a, b, 0.11, 0.08, 0.04)
        bloco(lado + "UpLeg", a + (b - a) * 0.28, (0.22, 0.21, 0.23)); bloco(lado + "UpLeg", a + (b - a) * 0.68, (0.19, 0.17, 0.21))
        e.em(lado + "Leg"); e.cone("chama", b, m, 0.085, 0.08, 0.04)
        bloco(lado + "Leg", b + [0, 0, 0.05], (0.15, 0.13, 0.13)); bloco(lado + "Leg", b + (m - b) * 0.42, (0.20, 0.20, 0.22)); bloco(lado + "Leg", b + (m - b) * 0.85, (0.22, 0.14, 0.24))
        bloco(lado + "Foot", m + [0, 0.0, 0.07], (0.23, 0.13, 0.32), (0, s * 8, 0))
    e.esculpir(3400, 0.0095); e.pintar({**FOGO, "carvao": tinta("2b2220", "100b0a", "6b5a50", ("8a3a14", 12, 0.20, 0.5), 11, 0.9, 0.14, None, 4, gasto=1.0, sujo=1.0)}, 256, ("chama", "claro"), CINZA); e.gravar("fundido", 0.012)


def mascara(e, h, k=1.0):
    q = lambda x, y, z: h + V([x, y, z], float) * k
    e.bola("preto", q(0, 0.12, -0.005), V([0.118, 0.150, 0.138]) * k, None, 0.0)
    e.cone("preto", q(0, 0.12, 0.0), q(0, -0.035, 0.012), 0.116 * k, 0.098 * k, 0.03 * k, 1.1)
    e.caixa("preto", q(0, 0.055, 0.115), V([0.175, 0.235, 0.05]) * k, rot(x=5), 0.022 * k, 0.02 * k, 1.06)
    e.caixa("fundo", q(0, 0.105, 0.145), V([0.142, 0.026, 0.05]) * k, None, 0.006 * k, 0.0, tira=True)
    e.caixa("chama", q(0, 0.105, 0.118), V([0.142, 0.032, 0.02]) * k, None, 0.004)
    for i in range(5):
        e.caixa("fundo", q((i - 2) * 0.026, 0.005, 0.145), V([0.011, 0.075, 0.05]) * k, None, 0.004 * k, 0.0, tira=True)
    e.caixa("chama", q(0, 0.005, 0.116), V([0.12, 0.072, 0.02]) * k, None, 0.004)
    for x in (-0.078, 0.078):
        for y in (-0.045, 0.06, 0.15): e.bola("latao", q(x, y, 0.139), 0.0085 * k, None, 0.002)
    e.cone("preto", q(0, 0.265, 0.02), q(0, 0.14, 0.135), 0.011 * k, 0.014 * k, 0.016)


@bicho("ferreiro")
def _():
    e = Corpo(0.002)
    P = e.P
    carne(e, "pele", 1.20, 1.15, barriga=1.0, pe="couro")
    q = e.em("Hips")
    # Avental de couro grosso, com bolsos, e calça.
    for lado, s in LADOS:
        a, b, m = P[lado + "UpLeg"], P[lado + "Leg"], P[lado + "Foot"]
        e.em(lado + "UpLeg"); e.cone("couro", a, b, 0.118, 0.090, 0.03)
        e.em(lado + "Leg"); e.cone("couro", b, b + (m - b) * 0.55, 0.090, 0.082, 0.03); e.cone("preto", b + (m - b) * 0.50, m, 0.088, 0.072, 0.005)
        pezinho(e, "preto", lado, 1.25, True)
        a, b, m = P[lado + "Arm"], P[lado + "ForeArm"], P[lado + "Hand"]
        e.em(lado + "ForeArm"); e.cone("couro", b + (m - b) * 0.28, m, 0.066, 0.052, 0.004); e.cone("couro", b + (m - b) * 0.22, b + (m - b) * 0.34, 0.080, 0.074, 0.006)
        for t in (0.5, 0.75): e.cone("latao", b + (m - b) * t, b + (m - b) * (t + 0.05), 0.066 - t * 0.012, 0.065 - t * 0.012, 0.002)
        mao(e, "couro", lado, 0.0185, None, 0.034)
    e.em("Spine"); e.bola("avental", P["Spine"] + [0, -0.01, 0.055], (0.215, 0.20, 0.170), None, 0.01)
    e.em("Spine2"); e.caixa("avental", P["Spine2"] + [0, -0.04, 0.115], (0.27, 0.30, 0.06), rot(x=4), 0.025, 0.04, 0.82)
    e.em("Hips"); e.saia("avental", q + [0, -0.52, 0.02], 0.50, 0.250, 0.215, 8, 0.014, 0.84, 0.3)
    e.caixa("fundo", q + [0, -0.35, -0.25], (0.34, 0.75, 0.36), None, 0.04, 0.01, tira=True)
    for lado, s in LADOS:
        e.em(lado + "UpLeg"); e.cone("couro", P[lado + "UpLeg"] + [0, 0.02, -0.02], P[lado + "Leg"], 0.115, 0.090, 0.03)
        e.em("Spine2"); e.tubo("couro", [P["Spine2"] + [s * 0.11, 0.09, 0.145], P["Neck"] + [s * 0.115, 0.02, 0.0], P["Spine2"] + [s * 0.06, 0.0, -0.15]], [0.020] * 3, 0.006, achata=0.6)
        e.em("Hips"); e.caixa("couro", q + [s * 0.12, -0.12, 0.205], (0.12, 0.12, 0.035), rot(y=s * 22), 0.012, 0.004)
        e.cone("ferro", q + [s * 0.12, -0.04, 0.215], q + [s * 0.13, 0.04, 0.215], 0.012, 0.018, 0.003)
    e.tubo("couro", [q + V([math.sin(a) * 0.232, 0.02, math.cos(a) * 0.205 + 0.015]) for a in np.linspace(0, math.tau, 15)], [0.026] * 15, 0.004)
    e.caixa("latao", q + [0, 0.02, 0.232], (0.09, 0.07, 0.03), None, 0.012)
    e.em("Head"); mascara(e, P["Head"] + [0, 0.0, 0.0], 1.04)
    e.esculpir(3200, 0.0080); e.pintar(FOGO, 256, ("chama",), CINZA); e.gravar("ferreiro")


@bicho("forneiro")
def _():
    e = Corpo(0.003)
    P = e.P
    carne(e, "racha", 1.42, 1.25, barriga=0.8)
    q, a, c, n = P["Hips"], P["Spine1"], P["Spine2"], P["Neck"]
    # A barriga é a porta do forno.
    e.em("Spine1")
    e.bola("preto", a + [0, -0.01, 0.03], (0.275, 0.225, 0.205), None, 0.01)
    e.cone("preto", a + [0, -0.03, 0.12], a + [0, -0.03, 0.245], 0.185, 0.172, 0.012)
    e.cone("fundo", a + [0, -0.03, 0.16], a + [0, -0.03, 0.42], 0.140, 0.140, 0.0, tira=True)
    e.cone("chama", a + [0, -0.03, 0.10], a + [0, -0.03, 0.125], 0.150, 0.150)
    for x in (-0.105, -0.053, 0.0, 0.053, 0.105): e.cone("ferro", a + [x, -0.17 + abs(x) * 0.35, 0.272], a + [x, 0.11 - abs(x) * 0.35, 0.272], 0.0125, 0.0125, 0.004)
    e.cone("ferro", a + [-0.145, -0.03, 0.276], a + [0.145, -0.03, 0.276], 0.013, 0.013, 0.004)
    for i in range(12):
        t = math.tau * i / 12
        e.bola("latao", a + [math.sin(t) * 0.186, -0.03 + math.cos(t) * 0.186, 0.268], 0.017, None, 0.004)
    e.em("Spine2")
    e.bola("preto", c + [0, 0.06, -0.01], (0.285, 0.155, 0.205), None, 0.02)
    for s in (-1, 1): e.tubo("ferro", [c + [s * 0.20, 0.10, 0.12], c + [s * 0.14, 0.02, 0.19], a + [s * 0.13, 0.12, 0.215]], [0.026, 0.024, 0.022], 0.008, achata=0.6)
    e.em("Hips")
    e.saia("couro", q + [0, -0.46, 0.0], 0.46, 0.30, 0.245, 9, 0.022, 0.86)
    e.saia("fundo", q + [0, -0.50, 0.0], 0.40, 0.272, 0.215, 9, 0.022, 0.86, tira=True)
    for i in range(7):
        t = (i - 3) * 0.40
        e.caixa("preto", q + V([math.sin(t) * 0.282, -0.15 - 0.03 * (i % 2), math.cos(t) * 0.245]), (0.105, 0.25, 0.025), rot(x=-6, y=math.degrees(t)), 0.012, 0.0, 1.1)
        e.bola("latao", q + V([math.sin(t) * 0.290, -0.06, math.cos(t) * 0.255]), 0.013)
    e.tubo("ferro", [q + V([math.sin(t) * 0.278, 0.0, math.cos(t) * 0.236]) for t in np.linspace(0, math.tau, 17)], [0.030] * 17, 0.006)
    # Chaminés nas costas.
    e.em("Spine2")
    for s, alto in ((-1, 0.62), (1, 0.50)):
        o = c + V([s * 0.15, 0.08, -0.17]); d = V([s * 0.10, 1.0, -0.16]); d /= np.linalg.norm(d)
        e.cone("ferro", o, o + d * alto, 0.080, 0.066, 0.01); e.cone("preto", o + d * (alto - 0.06), o + d * alto, 0.086, 0.090, 0.004)
        for t in (0.35, 0.6): e.cone("latao", o + d * alto * t, o + d * (alto * t + 0.03), 0.082, 0.080, 0.002)
        e.cone("fundo", o + d * (alto - 0.10), o + d * (alto + 0.12), 0.052, 0.058, 0.0, tira=True); e.cone("chama", o + d * (alto - 0.14), o + d * (alto - 0.07), 0.05, 0.045)
    for lado, s in LADOS:
        o, b, m = e.em(lado + "Arm"), P[lado + "ForeArm"], P[lado + "Hand"]
        for i in range(3): e.bola("preto", o + (b - o) * (0.02 + 0.17 * i) + [s * 0.02, 0.055 - 0.02 * i, 0], (0.165 - 0.02 * i, 0.105 - 0.01 * i, 0.165 - 0.018 * i), rot(z=-s * 30), 0.004)
        for i in range(3):
            t = (i - 1) * 0.7
            e.cone("ferro", o + V([s * (0.03 + 0.06 * i), 0.13 - 0.02 * i, 0.0]), o + V([s * (0.06 + 0.11 * i), 0.27 - 0.045 * i, -0.01]), 0.036, 0.004, 0.01)
        e.em(lado + "ForeArm")
        e.cone("ferro", b + (m - b) * 0.10, m, 0.098, 0.082, 0.004); e.cone("preto", b + (m - b) * 0.80, m, 0.098, 0.106, 0.006)
        for t in (0.25, 0.5): e.cone("latao", b + (m - b) * t, b + (m - b) * (t + 0.05), 0.102 - 0.01 * t, 0.101 - 0.01 * t, 0.002)
        for i in range(3): e.cone("ferro", b + (m - b) * (0.2 + 0.22 * i) + [0, 0.07, -0.03], b + (m - b) * (0.12 + 0.22 * i) + [s * 0.0, 0.17, -0.07], 0.022, 0.003, 0.006)
        mao(e, "preto", lado, 0.023, None, 0.042)
        a2, b2, m2 = e.em(lado + "Leg"), P[lado + "Leg"], P[lado + "Foot"]
        e.cone("preto", b2 + (m2 - b2) * 0.12, m2, 0.092, 0.080, 0.005); e.bola("ferro", b2 + [0, 0.02, 0.05], (0.082, 0.085, 0.065), None, 0.005)
        pezinho(e, "preto", lado, 1.45, True)
    h = e.em("Head") + [0, 0.0, 0.03]
    mascara(e, h, 1.24)
    for s in (-1, 1): e.tubo("osso", [h + [s * 0.12, 0.20, 0.0], h + [s * 0.24, 0.25, 0.02], h + [s * 0.33, 0.36, 0.05], h + [s * 0.33, 0.52, 0.11]], [0.050, 0.043, 0.032, 0.005], 0.012)
    e.em("Spine2")
    for i in range(9):      # corrente no pescoço
        t = (i - 4) * 0.33
        e.bola("ferro", n + V([math.sin(t) * 0.19, -0.06 - 0.075 * math.cos(t), math.cos(t) * 0.185 + 0.02]), (0.026, 0.020, 0.014), rot(y=math.degrees(t), z=90 * (i % 2)), 0.002)
    e.esculpir(5200, 0.0092); e.pintar({**FOGO, "osso": tinta("4a3a2e", "1c130e", "9c8468", None, 8, 0.6, 0.1, (18, (1, 1, 1), 0.2), gasto=0.8)}, 512, ("racha", "chama"), CINZA); e.gravar("forneiro")


if __name__ == "__main__":
    for nome in sys.argv[1:] or TODOS:
        TODOS[nome]()
