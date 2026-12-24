"""Paredes, pisos, portais e armadilhas das três regiões: o pano é uma face lisa
com a textura presa ao mundo, e o que salta dele é esculpido.
Rode depois de texturas.py: python3 cenario.py [nomes]
"""
import math
import sys

import numpy as np

from bichos import cranio
from escultor import Escultura
from malha import SAIDA, Glb, Malha, rot
from objetos import MOVEL

V = np.array
H = 2.3        # altura da parede na câmera isométrica
TETO = 4.4     # altura do teto na terceira pessoa
LUZ = {"for_brasa": 1.0, "for_lava": 1.0, "for_carvao": 0.9, "com_runas": 0.55}
PEDRA = {"cisternas": "umida", "ossario": "seca", "fornalhas": "basalto"}
PANO = {"cisternas": ("cis_parede", "cis_bloco"), "ossario": ("oss_parede", "oss_bloco"), "fornalhas": ("for_parede", "for_ferro")}
CHAO = {"cisternas": (0.07, 0.10, 0.08), "ossario": (0.13, 0.10, 0.06), "fornalhas": (0.07, 0.05, 0.05), "": (0.10, 0.09, 0.08)}
TODAS = {}


def peca(nome, pasta="", tri=600, passo=0.012, tam=256, luzes=(), rugas=0.0, chato=2.4, semente=1):
    """f(m, e, r, pedra): m é a malha lisa, e é a escultura; qualquer uma pode ficar vazia."""
    def deco(f):
        def faz():
            m = Malha(semente=semente)
            e = Escultura(rugas=rugas); e.chato = chato
            f(m, e, np.random.default_rng(semente), PEDRA.get(pasta, "pedra"))
            g = Glb(); g.subir = "../" if pasta else ""
            prims = g.primitivas(m, LUZ); n = m.triangulos()
            if e.M:
                e.esculpir(tri, passo); e.pintar(MOVEL, tam, luzes, V(CHAO[pasta])); prims.append(e.primitiva(g)); n += len(e.f)
            g.g["meshes"].append({"name": nome, "primitives": prims})
            g.g["nodes"].append({"name": nome + "_mesh", "mesh": 0})
            g.gravar(SAIDA / pasta / (nome + ".glb"))
            print(f"  {pasta + '/' if pasta else ''}{nome}: {n} triângulos")
        TODAS[(pasta + "/" if pasta else "") + nome] = faz
        return f
    return deco


def pano(m, pasta, buraco=None):
    """Pano de parede de 2 m com rodapé e coroamento; escurece perto do chão."""
    tijolo, bloco = PANO[pasta]
    for a, b, ca, cb in [(0, 0.55, 0.5, 0.88), (0.55, 1.6, 0.88, 1.0), (1.6, H, 1.0, 0.92)]:
        for z, s in ((0.14, 1), (-0.14, -1)):
            m.poligono(tijolo, [(-s, a, z), (s, a, z), (s, b, z), (-s, b, z)], cores=[(ca,) * 3, (ca,) * 3, (cb,) * 3, (cb,) * 3])
    for s in (1, -1):       # rodapé e coroamento chanfrados
        for p, c0, c1 in (([(0, 0.21), (0.21, 0.21)], 0.45, 0.85), ([(0.21, 0.21), (0.27, 0.14)], 1.1, 1.0), ([(H - 0.13, 0.14), (H - 0.10, 0.20)], 0.45, 0.5), ([(H - 0.10, 0.20), (H, 0.20)], 1.0, 1.05)):
            (y0, z0), (y1, z1) = p
            m.poligono(bloco, [(-s, y0, s * z0), (s, y0, s * z0), (s, y1, s * z1), (-s, y1, s * z1)], uv=V([(-0.5, -y0 / 2), (0.5, -y0 / 2), (0.5, -y1 / 2 - 0.02), (-0.5, -y1 / 2 - 0.02)]), cores=[(c0,) * 3] * 2 + [(c1,) * 3] * 2)
    m.poligono(bloco, [(-1, H, 0.2), (1, H, 0.2), (1, H, -0.2), (-1, H, -0.2)], cor=(0.8,) * 3)
    for x in (-1, 1): m.caixa(bloco, (x * 0.999, H / 2, 0), (0.002, H, 0.28), cor=(0.6,) * 3, faces="xX")


for pasta in PANO:
    @peca("parede_a", pasta)
    def _(m, e, r, p, pasta=pasta): pano(m, pasta)

    @peca("parede_alta", pasta)
    def _(m, e, r, p, pasta=pasta):
        # Segundo lance, só na terceira pessoa; some no escuro lá em cima.
        tijolo, bloco = PANO[pasta]
        for z, s in ((0.14, 1), (-0.14, -1)):
            m.poligono(tijolo, [(-s, H, z), (s, H, z), (s, TETO, z), (-s, TETO, z)], cores=[(0.88,) * 3] * 2 + [(0.25,) * 3] * 2)
        m.caixa(bloco, (-1, (H + TETO) / 2, 0), (0.3, TETO - H, 0.5), cor=(0.35,) * 3, chao=2.2, faces="xXzZ")

    for i, v in enumerate("abc"):
        @peca("piso_" + v, pasta, 260, 0.010, 128, semente=10 + i)
        def _(m, e, r, p, pasta=pasta, v=v):
            tex = {"cisternas": "cis_piso", "ossario": "oss_piso", "fornalhas": "for_piso"}[pasta]
            chapa = pasta == "fornalhas" and v == "c"
            t = 0.55 if chapa else 1.0
            m.poligono("for_chapa" if chapa else tex, [(-0.5, 0, 0.5), (0.5, 0, 0.5), (0.5, 0, -0.5), (-0.5, 0, -0.5)], uv=V([(x / 2 + 0.25, z / 2 + 0.25) for x, z in ((-0.5, 0.5), (0.5, 0.5), (0.5, -0.5), (-0.5, -0.5))]), cor=(0.8 if chapa else 1.0,) * 3)
            if v != "c": return
            if pasta == "ossario":
                e.tubo("velho", [(-0.24, 0.02, -0.12), (-0.16, 0.02, -0.08), (0.14, 0.02, 0.09), (0.22, 0.02, 0.14)], [0.032, 0.018, 0.018, 0.034], 0.012); e.tubo("osso", [(0.05, 0.015, -0.25), (0.16, 0.02, -0.18)], [0.018, 0.014], 0.01)
            if pasta == "cisternas":
                for _ in range(5): q = r.uniform(0.03, 0.075); e.caixa(p, (r.uniform(-.35, .35), q * 0.2, r.uniform(-.35, .35)), (q * 1.5, q, q * 1.2), rot(*r.uniform(-30, 30, 3)), q * 0.2)

    @peca("piso_fundo", pasta)
    def _(m, e, r, p, pasta=pasta):
        m.poligono({"cisternas": "cis_fundo", "ossario": "oss_fundo", "fornalhas": "for_piso"}[pasta], [(-0.5, -0.02, 0.5), (0.5, -0.02, 0.5), (0.5, -0.02, -0.5), (-0.5, -0.02, -0.5)], cor=(0.9 if pasta != "fornalhas" else 0.5,) * 3)

    @peca("arco", pasta, 1500, 0.017, 256, rugas=0.006, semente=16)
    def _(m, e, r, p, pasta=pasta):
        # Portal de 4 m (duas casas) entre a sala e o corredor.
        L = 2.0
        fino = {"cisternas": "clara", "ossario": "clara", "fornalhas": "ferro"}[pasta]
        for s in (-1, 1):
            e.caixa(p, (s * (L - 0.14), 1.0, 0), (0.28, 1.9, 0.46), None, 0.01)
            for i in range(4): e.caixa(p, (s * (L - 0.14 + 0.012 * (-1) ** i), 0.50 + 0.385 * i, 0), (0.36, 0.37, 0.58), rot(y=r.uniform(-1.5, 1.5)), 0.030)
            e.caixa(fino, (s * (L - 0.16), 0.15, 0), (0.48, 0.30, 0.68), None, 0.030); e.caixa(fino, (s * (L - 0.20), 1.96, 0), (0.54, 0.15, 0.66), None, 0.030)
            if pasta == "ossario":
                for z, g in ((0.30, 0), (-0.30, 180)): cranio(e, V([s * 1.82, 1.52, z]), 1.7, rot(y=g), "osso", None, boca=0.4)
            if pasta == "cisternas": [e.tubo("folha", [(s * (1.70 - 0.05 * k), 1.90, 0.31), (s * (1.70 - 0.05 * k), 1.60, 0.31), (s * (1.68 - 0.05 * k), 1.35 - 0.12 * k, 0.30)], [0.045, 0.032, 0.008], 0.03) for k in range(3)]
        n = 11
        for i in range(n):
            a = math.pi * (i + 0.5) / n; R = L - 0.12
            tg = math.degrees(math.atan2(0.62 * math.cos(a), -math.sin(a) * R)) + 180
            meio = i == n // 2
            larg = math.hypot(0.62 * math.cos(a), math.sin(a) * R) * math.pi / n * 1.0
            e.caixa(fino if meio else p, (math.cos(a) * R, 1.98 + math.sin(a) * 0.62, 0), (max(0.16, larg), 0.46 if meio else 0.33, 0.62 if meio else 0.52), rot(z=tg), 0.028)
        for i in range(n * 2):  # miolo, para não ver através das juntas
            a = math.pi * (i + 0.5) / (n * 2); e.bola(p, (math.cos(a) * (L - 0.12), 1.98 + math.sin(a) * 0.62, 0), (0.16, 0.13, 0.21), None, 0.0)
        if pasta == "ossario": [cranio(e, V([0, 2.50, z]), 2.0, rot(y=g), "osso", None, boca=0.8) for z, g in ((0.30, 0), (-0.30, 180))]
        if pasta == "fornalhas": [e.bola("latao", (s * (L - 0.16), y, z * 0.35), 0.028, None, 0.004) for s in (-1, 1) for y in (0.08, 0.22) for z in (-1, 1)]


# ------------------------------------------------------------------ As Cisternas

@peca("parede_b", "cisternas", 420, rugas=0.007)
def _(m, e, r, p):
    # Contraforte de pedra solta.
    pano(m, "cisternas")
    e.caixa(p, (0, 0.16, 0.27), (0.94, 0.32, 0.52), None, 0.035)
    for i in range(4): e.caixa(p, (0.012 * (-1) ** i, 0.52 + 0.385 * i, 0.22 - 0.022 * i), (0.70 - 0.04 * i, 0.37, 0.40 - 0.03 * i), rot(y=r.uniform(-2, 2)), 0.032)
    e.caixa(p, (0, 1.95, 0.16), (0.72, 0.16, 0.36), rot(x=18), 0.03)

@peca("parede_c", "cisternas", 900, luzes=())
def _(m, e, r, p):
    # Boca de esgoto escorrendo.
    pano(m, "cisternas")
    for i in range(12): a = math.tau * i / 12; e.caixa(p, (math.cos(a) * 0.44, 1.15 + math.sin(a) * 0.44, 0.17), (0.19, 0.215, 0.20), rot(z=math.degrees(a)), 0.026)
    e.cone("fundo", (0, 1.15, 0.10), (0, 1.15, 0.155), 0.38, 0.38); e.cone("ferro", (0, 1.15, 0.16), (0, 1.15, 0.27), 0.365, 0.365, 0.004); e.cone("fundo", (0, 1.15, 0.157), (0, 1.15, 0.40), 0.32, 0.32, 0.0, tira=True)
    for x in (-0.18, -0.06, 0.06, 0.18): h = math.sqrt(0.33 ** 2 - x * x); e.cone("ferro", (x, 1.15 - h, 0.235), (x, 1.15 + h, 0.235), 0.019, 0.019, 0.004)
    e.tubo("folha", [(0.02, 0.92, 0.20), (0.02, 0.80, 0.285), (0.03, 0.60, 0.205), (0.01, 0.35, 0.19), (0.02, 0.03, 0.26)], [0.10, 0.12, 0.10, 0.14, 0.22], 0.05, achata=0.42)
    e.tubo("folha", [(-0.14, 0.80, 0.265), (-0.15, 0.60, 0.17), (-0.16, 0.44, 0.165)], [0.05, 0.045, 0.012], 0.05, achata=0.5)

@peca("parede_d", "cisternas", 900)
def _(m, e, r, p):
    # Nicho com grade e uma mão que nunca saiu.
    pano(m, "cisternas")
    e.caixa("fundo", (0, 1.2, 0.145), (0.94, 1.06, 0.03))
    for s in (-1, 1):
        for i in range(3): e.caixa(p, (s * 0.54, 0.82 + 0.38 * i, 0.20), (0.18, 0.365, 0.20), None, 0.026)
    e.caixa(p, (0, 0.60, 0.23), (1.30, 0.15, 0.28), None, 0.03)
    for i in range(5): e.caixa(p, (-0.48 + 0.24 * i, 1.83 + 0.04 * (2 - abs(i - 2)), 0.21), (0.232, 0.22, 0.22), rot(z=(2 - i) * 5), 0.026)
    for x in (-0.30, -0.10, 0.10, 0.30): e.cone("ferro", (x, 0.64, 0.21), (x * (1.0 if x != 0.10 else 1.6), 1.78, 0.21), 0.022, 0.022, 0.003)
    e.cone("ferro", (-0.46, 1.25, 0.21), (0.46, 1.25, 0.21), 0.024, 0.024, 0.004)
    e.tubo("velho", [(0.20, 0.70, 0.16), (0.21, 0.72, 0.27), (0.20, 0.60, 0.385), (0.20, 0.45, 0.395)], [0.022, 0.018, 0.020, 0.016], 0.01)
    for i in range(4): e.tubo("velho", [(0.175 + 0.018 * i, 0.45, 0.395), (0.165 + 0.024 * i, 0.385, 0.405), (0.165 + 0.024 * i, 0.335, 0.39)], [0.010, 0.008, 0.005], 0.004)

@peca("parede_e", "cisternas", 900)
def _(m, e, r, p):
    # Canos com um registro.
    pano(m, "cisternas")
    for y, k in ((1.62, 0.085), (0.52, 0.115)):
        e.cone("ferro", (-1.0, y, 0.27), (1.0, y, 0.27), k, k)
        for x in (-0.72, 0.0, 0.72): e.cone("ferro", (x - 0.03, y, 0.27), (x + 0.03, y, 0.27), k * 1.3, k * 1.3, 0.006)
        for x in (-0.38, 0.38): e.caixa("ferro", (x, y, 0.20), (0.06, k * 2.3, 0.16), None, 0.008)
    e.cone("ferro", (0.42, 0.52, 0.27), (0.42, 1.62, 0.27), 0.062, 0.062, 0.02); e.cone("ferro", (0.42, 1.0, 0.27), (0.42, 1.14, 0.27), 0.088, 0.088, 0.006); e.cone("ferro", (0.42, 1.07, 0.30), (0.42, 1.07, 0.46), 0.022, 0.022)
    e.tubo("vermelho", [(0.42 + math.cos(a) * 0.15, 1.07 + math.sin(a) * 0.15, 0.45) for a in np.linspace(0, math.tau, 13)], [0.017] * 13, 0.003)
    for a in range(4): e.cone("vermelho", (0.42, 1.07, 0.45), (0.42 + math.cos(a * 1.571) * 0.15, 1.07 + math.sin(a * 1.571) * 0.15, 0.45), 0.012, 0.012, 0.004)
    e.tubo("folha", [(-0.72, 0.44, 0.36), (-0.70, 0.24, 0.30), (-0.70, 0.02, 0.32)], [0.05, 0.06, 0.16], 0.05, achata=0.5)


# ------------------------------------------------------------------ O Ossário

@peca("parede_b", "ossario", 1900, 0.0125, rugas=0.004)
def _(m, e, r, p):
    # Prateleiras de crânios de ponta a ponta.
    pano(m, "ossario")
    y0, y1 = 0.60, 1.86
    m.poligono("oss_cranios", [(-1, y0, 0.155), (1, y0, 0.155), (1, y1, 0.155), (-1, y1, 0.155)], uv=V([(0, -y0 / 2), (1, -y0 / 2), (1, -y1 / 2), (0, -y1 / 2)]), cor=(0.55,) * 3)
    m.poligono("oss_femures", [(-1, 0.21, 0.24), (1, 0.21, 0.24), (1, 0.55, 0.24), (-1, 0.55, 0.24)], uv=V([(0, -0.1), (1, -0.1), (1, -0.27), (0, -0.27)]), cor=(0.8,) * 3)
    for y in (0.57, 1.20, 1.88): e.caixa(p, (0, y, 0.24), (1.998, 0.085, 0.24), None, 0.016)
    for y in (0.60, 1.23):
        for i in range(6):
            if r.uniform() < 0.12: continue
            cranio(e, V([-0.83 + 0.332 * i + r.uniform(-.02, .02), y + 0.085, 0.23]), 1.75 * r.uniform(0.93, 1.05), rot(x=r.uniform(-4, 8), y=r.uniform(-22, 22), z=r.uniform(-7, 7)), r.choice(["osso", "velho"]), None)

@peca("parede_c", "ossario", 1500, 0.0125, rugas=0.004)
def _(m, e, r, p):
    # Dois nichos de sepultura com mortos enfaixados.
    pano(m, "ossario")
    for k, y in enumerate((0.36, 1.18)):
        e.caixa("fundo", (0, y + 0.32, 0.145), (1.62, 0.66, 0.03)); e.caixa(p, (0, y - 0.02, 0.27), (1.86, 0.10, 0.32), None, 0.022)
        s = 1 if k else -1
        e.cone("linho", (-0.66 * s, y + 0.12, 0.27), (-0.1 * s, y + 0.15, 0.27), 0.060, 0.105, 0.02); e.cone("linho", (-0.1 * s, y + 0.15, 0.27), (0.42 * s, y + 0.16, 0.27), 0.105, 0.125, 0.03); e.bola("linho", (0.64 * s, y + 0.15, 0.27), (0.115, 0.090, 0.090), None, 0.03)
        for i in range(8): x = (-0.6 + 0.14 * i) * s; e.cone("juta", (x, y + 0.13, 0.27), (x + 0.02 * s, y + 0.135, 0.27), 0.074 + 0.0075 * i + 0.002, 0.075 + 0.0075 * i, 0.004)
        if k: e.tubo("velho", [(0.05, y + 0.12, 0.36), (0.08, y - 0.05, 0.45), (0.09, y - 0.25, 0.45)], [0.022, 0.018, 0.016], 0.01); [e.tubo("velho", [(0.065 + 0.018 * i, y - 0.25, 0.45), (0.055 + 0.022 * i, y - 0.34, 0.455)], [0.010, 0.005], 0.004) for i in range(4)]
    for x in (-0.88, 0.88): [e.caixa(p, (x, 0.50 + 0.45 * i, 0.22), (0.16, 0.44, 0.20), None, 0.024) for i in range(4)]
    e.caixa(p, (0, 1.95, 0.23), (1.94, 0.16, 0.24), None, 0.026)

@peca("parede_d", "ossario", 1900, 0.0115, rugas=0.003)
def _(m, e, r, p):
    # Coluna de fêmures com um crânio no alto.
    pano(m, "ossario")
    e.caixa(p, (0, 0.15, 0.28), (0.80, 0.30, 0.46), None, 0.03); e.caixa(p, (0, 0.95, 0.20), (0.50, 1.4, 0.20)); e.caixa(p, (0, 1.70, 0.27), (0.70, 0.13, 0.40), None, 0.024)
    for i in range(7):
        x = -0.225 + 0.075 * i
        for y0, y1 in ((0.31, 0.95), (0.99, 1.62)): e.tubo("osso" if (i + int(y0 * 3)) % 3 else "velho", [(x, y0, 0.32), (x, y0 + 0.08, 0.32), (x, y1 - 0.08, 0.32), (x, y1, 0.32)], [0.040, 0.026, 0.026, 0.042], 0.012)
    e.caixa(p, (0, 0.97, 0.31), (0.60, 0.05, 0.12), None, 0.012); cranio(e, V([0, 1.78, 0.27]), 2.35, rot(x=6), "osso", None, boca=0.7)
    for s in (-1, 1): e.tubo("velho", [(s * 0.22, 1.80, 0.30), (s * 0.36, 1.96, 0.28), (s * 0.40, 2.12, 0.27)], [0.035, 0.022, 0.034], 0.012)

@peca("parede_e", "ossario", 900, 0.012, luzes=("chaminha",), rugas=0.004)
def _(m, e, r, p):
    # Altar pequeno de parede, com velas.
    pano(m, "ossario")
    e.caixa("fundo", (0, 1.42, 0.145), (0.56, 0.72, 0.03)); e.cone("fundo", (0, 1.76, 0.13), (0, 1.76, 0.16), 0.28, 0.28)
    for s in (-1, 1): e.caixa(p, (s * 0.35, 1.40, 0.20), (0.15, 0.70, 0.18), None, 0.022)
    for i in range(7): a = math.pi * (i + 0.5) / 7; e.caixa(p, (math.cos(a) * 0.35, 1.76 + math.sin(a) * 0.35, 0.20), (0.16, 0.155, 0.18), rot(z=math.degrees(a)), 0.020)
    e.caixa(p, (0, 1.02, 0.29), (0.98, 0.10, 0.34), None, 0.024); e.caixa(p, (0, 0.90, 0.22), (0.70, 0.16, 0.18), None, 0.03)
    cranio(e, V([0, 1.09, 0.27]), 1.9, None, "osso", None, boca=0.5)
    for x, h in ((-0.34, 0.17), (-0.24, 0.10), (0.27, 0.13), (0.37, 0.20), (0.18, 0.07)):
        e.cone("cera", (x, 1.06, 0.36), (x, 1.07 + h, 0.36), 0.040, 0.028, 0.02); e.cone("fundo", (x, 1.07 + h, 0.36), (x, 1.10 + h, 0.36), 0.005, 0.005); e.tubo("chaminha", [(x, 1.11 + h, 0.36), (x, 1.14 + h, 0.36), (x, 1.19 + h, 0.36)], [0.011, 0.017, 0.002], 0.008); e.cone("cera", (x, 1.05, 0.44), (x, 0.96 - h * 0.6, 0.466), 0.020, 0.008, 0.02)


# ------------------------------------------------------------------ As Fornalhas

@peca("parede_b", "fornalhas", 700)
def _(m, e, r, p):
    # Chapas rebitadas e vigas.
    pano(m, "fornalhas")
    m.poligono("for_chapa", [(-1, 0.24, 0.18), (1, 0.24, 0.18), (1, 2.0, 0.18), (-1, 2.0, 0.18)], uv=V([(0, -0.12), (1, -0.12), (1, -1.0), (0, -1.0)]), cores=[(0.55,) * 3] * 2 + [(1,) * 3] * 2)
    e.caixa("ferro", (0, 2.03, 0.23), (1.998, 0.05, 0.24), None, 0.01); e.caixa("ferro", (0, 2.10, 0.21), (1.998, 0.12, 0.10), None, 0.01)
    for x in (-0.94,): e.caixa("ferro", (x, 1.1, 0.23), (0.05, 1.96, 0.22), None, 0.008); e.caixa("ferro", (x, 1.1, 0.33), (0.17, 1.96, 0.035), None, 0.008); [e.bola("latao", (x + s * 0.05, 0.3 + 0.26 * i, 0.35), 0.017, None, 0.002) for i in range(7) for s in (-1, 1)]
    e.caixa("ferro", (0.05, 1.12, 0.21), (2.05, 0.09, 0.05), rot(z=38), 0.008)

@peca("parede_c", "fornalhas", 1200, luzes=("chama", "racha"))
def _(m, e, r, p):
    # Boca de fornalha acesa.
    pano(m, "fornalhas")
    e.caixa("chama", (0, 0.80, 0.150), (1.02, 0.94, 0.02))
    for s in (-1, 1): e.caixa("ferro", (s * 0.60, 0.82, 0.25), (0.22, 1.30, 0.26), None, 0.02); [e.bola("latao", (s * 0.60, 0.30 + 0.26 * i, 0.385), 0.024, None, 0.003) for i in range(5)]
    e.caixa("ferro", (0, 0.26, 0.29), (1.42, 0.16, 0.36), None, 0.02); e.caixa("ferro", (0, 1.40, 0.27), (1.44, 0.24, 0.32), None, 0.024); cranio(e, V([0, 1.33, 0.40]), 1.6, None, "preto", "claro", "preto", boca=0.6)
    for x in (-0.36, -0.18, 0.0, 0.18, 0.36): e.cone("preto", (x, 0.32, 0.30), (x, 1.30, 0.30), 0.024, 0.024, 0.003)
    for i in range(12): q = r.uniform(.09, .16); e.caixa("racha", (r.uniform(-.42, .42), 0.38 + r.uniform(0, .10), 0.21), (q, q * .9, q * .7), rot(*r.uniform(-40, 40, 3)), q * .2)
    e.cone("ferro", (0, 1.50, 0.27), (0, 2.28, 0.27), 0.165, 0.165); [e.cone("ferro", (0, y, 0.27), (0, y + 0.05, 0.27), 0.195, 0.195, 0.004) for y in (1.60, 2.05)]

@peca("parede_d", "fornalhas", 700, 0.014, luzes=("chama",), rugas=0.006, semente=4)
def _(m, e, r, p):
    # Prismas de basalto que abriram caminho pela parede.
    pano(m, "fornalhas")
    e.caixa("chama", (0, 0.35, 0.15), (1.9, 0.6, 0.02))
    for i, (x, h) in enumerate(zip((-0.86, -0.60, -0.33, -0.05, 0.22, 0.50, 0.80), (1.15, 1.75, 0.80, 2.05, 1.35, 1.80, 0.95))):
        g = rot(y=r.uniform(-9, 9), z=r.uniform(-3, 3)); c = V([x, h / 2, 0.20 + 0.07 * (i % 2)])
        for a in (0, 60, 120): e.caixa(p, c, (0.245, h, 0.141), g @ rot(y=a), 0.012, 0.0)

@peca("parede_e", "fornalhas", 1100)
def _(m, e, r, p):
    # Engrenagens embutidas.
    pano(m, "fornalhas")
    for ox, oy, R, n, z in ((-0.30, 1.22, 0.50, 16, 0.24), (0.52, 0.72, 0.30, 10, 0.24), (0.52, 1.62, 0.22, 8, 0.24)):
        e.cone("ferro", (ox, oy, z - 0.05), (ox, oy, z + 0.05), R, R)
        for i in range(n): a = math.tau * i / n; e.caixa("ferro", (ox + math.cos(a) * (R + 0.025), oy + math.sin(a) * (R + 0.025), z), (0.13, R * 0.20, 0.10), rot(z=math.degrees(a)), 0.012, 0.004)
        k = 5 if R > 0.25 else 0
        for i in range(k): a = math.tau * i / k; e.cone("fundo", (ox + math.cos(a) * R * .58, oy + math.sin(a) * R * .58, z - 0.04), (ox + math.cos(a) * R * .58, oy + math.sin(a) * R * .58, z + 0.2), R * 0.23, R * 0.23, 0.0, tira=True)
        e.cone("latao", (ox, oy, z - 0.05), (ox, oy, z + 0.10), R * 0.24, R * 0.20, 0.004); e.cone("ferro", (ox, oy, 0.1), (ox, oy, z + 0.14), 0.035, 0.035, 0.004)


# ------------------------------------------------------------------ Armadilhas e comuns

@peca("grade", tri=700, passo=0.0125)
def _(m, e, r, p):
    # Um módulo de 2 m da grade que sobe na emboscada.
    for i in range(7):
        x = -0.86 + i * 0.286
        e.caixa("ferro", (x, 1.0, 0), (0.060, 2.0, 0.060), rot(y=45), 0.010); e.cone("ferro", (x, 1.98, 0), (x, 2.04, 0), 0.055, 0.050, 0.004); e.cone("aco" if "aco" in MOVEL else "ferro", (x, 2.03, 0), (x, 2.28, 0), 0.050, 0.003, 0.004)
        for y in (0.35, 1.05, 1.75): e.bola("ferro", (x, y, 0.045), 0.022, None, 0.003); e.bola("ferro", (x, y, -0.045), 0.022, None, 0.003)
    for y in (0.35, 1.05, 1.75): e.caixa("ferro", (0, y, 0), (1.99, 0.085, 0.045), None, 0.010)

@peca("espinhos_base", tri=500, passo=0.0125)
def _(m, e, r, p):
    e.caixa("ferro", (0, 0.0, 0), (1.74, 0.055, 1.74), None, 0.012)
    for x in (-0.55, -0.18, 0.18, 0.55):
        for z in (-0.55, -0.18, 0.18, 0.55): e.cone("ferro", (x, 0.0, z), (x, 0.036, z), 0.105, 0.098, 0.004); e.cone("fundo", (x, 0.012, z), (x, 0.10, z), 0.072, 0.075, 0.0, tira=True)
    for x in (-0.78, 0.78):
        for z in (-0.78, 0.78): e.bola("latao", (x, 0.028, z), 0.032, None, 0.004)
    e.bola("sangue", (0.30, 0.012, -0.12), (0.34, 0.022, 0.22), rot(y=30), 0.01)

@peca("espinhos", tri=640, passo=0.012, tam=128)
def _(m, e, r, p):
    for x in (-0.55, -0.18, 0.18, 0.55):
        for z in (-0.55, -0.18, 0.18, 0.55): e.cone("ferro", (x, -0.80, z), (x, -0.22, z), 0.050, 0.044, 0.0); e.cone("sangue" if r.uniform() < 0.45 else "ferro", (x, -0.24, z), (x, 0.0, z), 0.044, 0.002, 0.004)

@peca("jato", tri=500, passo=0.012, luzes=("racha",))
def _(m, e, r, p):
    # Bocal de fogo no chão.
    e.caixa("ferro", (0, 0.0, 0), (1.52, 0.055, 1.52), None, 0.012); e.cone("ferro", (0, 0.02, 0), (0, 0.085, 0), 0.38, 0.30, 0.01); e.cone("preto", (0, 0.05, 0), (0, 0.13, 0), 0.25, 0.225, 0.008); e.cone("racha", (0, 0.07, 0), (0, 0.30, 0), 0.18, 0.19, 0.0, tira=True)
    for i in range(3): e.caixa("preto", (0, 0.118, 0), (0.42, 0.020, 0.030), rot(y=60 * i), 0.005)
    for i in range(8): a = math.tau * i / 8; e.bola("latao", (math.cos(a) * 0.335, 0.055, math.sin(a) * 0.335), 0.024, None, 0.003); e.cone("carvao", (math.cos(a + .4) * 0.40, 0.024, math.sin(a + .4) * 0.40), (math.cos(a + .4) * 0.68, 0.026, math.sin(a + .4) * 0.68), 0.035, 0.012, 0.01)

@peca("fonte_agua", tri=160, passo=0.014, tam=64, luzes=("agua",))
def _(m, e, r, p):
    e.cone("agua", (0, 0.41, 0), (0, 0.44, 0), 0.60, 0.60); e.cone("agua", (0, 0.985, 0), (0, 1.005, 0), 0.285, 0.285)
    for i in range(4): a = math.tau * i / 4 + 0.785; e.tubo("agua", [(math.cos(a) * .27, 1.005, math.sin(a) * .27), (math.cos(a) * .35, 0.96, math.sin(a) * .35), (math.cos(a) * .39, 0.72, math.sin(a) * .39), (math.cos(a) * .40, 0.43, math.sin(a) * .40)], [0.018, 0.018, 0.013, 0.026], 0.01)

@peca("lampiao", tri=260, passo=0.005, tam=64, luzes=("chaminha",))
def _(m, e, r, p):
    e.cone("latao", (0, 0.0, 0), (0, 0.022, 0), 0.058, 0.054, 0.004); e.cone("chaminha", (0, 0.022, 0), (0, 0.125, 0), 0.036, 0.034); e.cone("latao", (0, 0.125, 0), (0, 0.150, 0), 0.058, 0.040, 0.004); e.cone("latao", (0, 0.148, 0), (0, 0.185, 0), 0.026, 0.012, 0.006)
    for i in range(4): a = i * 1.571; e.cone("ferro", (math.cos(a) * .047, 0.01, math.sin(a) * .047), (math.cos(a) * .047, 0.14, math.sin(a) * .047), 0.006, 0.006, 0.002)


if __name__ == "__main__":
    for nome in sys.argv[1:] or list(TODAS):
        TODAS[nome]()
    print(len(TODAS), "peças")
