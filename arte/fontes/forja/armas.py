"""As armas únicas dos guardas, esculpidas. Empunhadura na origem, ponta para +Y,
fio para +X, em metros. Rode: python3 armas.py [nomes]
"""
import math
import sys

import numpy as np

from bichos import BASE_OSSO, FOGO, cranio
from escultor import Escultura, tinta
from malha import RAIZ, Glb, rot
from objetos import MOVEL

V = np.array
SAIDA = RAIZ / "jogo/assets/armas"
TINTAS = {**MOVEL,
          "aco": tinta("8d9599", "3d4448", "dfe6e8", ("5a3a28", 9, 0.30, 0.45), 14, 0.5, 0.06, (40, (0.2, 1, 0.2), 0.25), 3, gasto=1.3, sujo=0.8),
          "fio": tinta("c3cbce", "80898d", "ffffff", None, 16, 0.4, 0.04, (50, (1, 0.2, 1), 0.2), 4, gasto=1.0, sujo=0.3),
          "escuro": tinta("3b3a3f", "17161a", "7f7e86", ("5c2f1a", 8, 0.28, 0.5), 12, 0.6, 0.08, None, 5, gasto=1.2, sujo=0.9),
          "tira": tinta("5a3a24", "24140a", "96693f", None, 18, 0.7, 0.1, (60, (1, 0.2, 1), 0.3), 6, gasto=0.6, sujo=0.9)}
TODAS = {}


def arma(nome, tri=1600, passo=0.0055, luzes=()):
    def deco(f):
        def faz():
            e = Escultura(); e.chato = 2.0
            f(e, np.random.default_rng(3))
            e.esculpir(tri, passo); e.pintar(TINTAS, 256, luzes, None)
            g = Glb()
            g.g["meshes"].append({"name": nome, "primitives": [e.primitiva(g)]}); g.g["nodes"].append({"name": nome, "mesh": 0})
            g.gravar(SAIDA / (nome + ".glb"))
            print(f"  {nome}: {len(e.f)} triângulos")
        TODAS[nome] = faz
        return f
    return deco


def punho(e, y0, y1, r=0.019, m="tira", voltas=9):
    e.cone(m, (0, y0, 0), (0, y1, 0), r, r)
    for i in range(voltas): y = y0 + (y1 - y0) * (i + 0.5) / voltas; e.cone(m, (0, y - 0.005, 0), (0.004, y + 0.005, 0), r * 1.16, r * 1.16, 0.003)


@arma("maca_carcereiro")
def _(e, r):
    e.cone("escuro", (0, -0.20, 0), (0, 0.55, 0), 0.016, 0.019); punho(e, -0.14, 0.12)
    e.cone("escuro", (0, -0.235, 0), (0, -0.20, 0), 0.032, 0.026, 0.006); e.cone("latao", (0, 0.13, 0), (0, 0.155, 0), 0.034, 0.034, 0.003); e.cone("latao", (0, 0.44, 0), (0, 0.47, 0), 0.034, 0.038, 0.003)
    e.bola("aco", (0, 0.60, 0), (0.082, 0.095, 0.082))
    for y in (0.545, 0.655): e.cone("escuro", (0, y - 0.008, 0), (0, y + 0.008, 0), 0.080, 0.080, 0.003)
    for k, y in enumerate((0.555, 0.605, 0.655)):
        for i in range(6):
            a = math.tau * (i + k * 0.5) / 6; d = V([math.cos(a), (y - 0.605) * 5, math.sin(a)]); d /= np.linalg.norm(d); c = V([0, y, 0])
            e.cone("aco", c + d * 0.065, c + d * 0.150, 0.021, 0.002, 0.004)
            if r.uniform() < 0.6: e.cone("sangue", c + d * 0.112, c + d * 0.146, 0.010, 0.003, 0.002)
    e.cone("aco", (0, 0.68, 0), (0, 0.80, 0), 0.030, 0.002, 0.006)
    for i in range(5): t = i / 4; e.tubo("ferro", [(0.03 + 0.012 * (i % 2), -0.21 - 0.040 * i, 0.0), (0.03 + 0.012 * (i % 2), -0.245 - 0.040 * i, 0.012 * (i % 2))], [0.011, 0.011], 0.002)


@arma("malho_capataz", 1900, 0.0075)
def _(e, r):
    e.cone("ey", (0, -0.12, 0), (0, 1.0, 0), 0.024, 0.030); punho(e, -0.06, 0.20, 0.027); punho(e, 0.42, 0.62, 0.029, voltas=7); e.cone("ferro", (0, -0.16, 0), (0, -0.11, 0), 0.036, 0.034, 0.004)
    for s in (-1, 1):
        e.cone("escuro", (s * 0.05, 0.88, 0), (s * 0.255, 0.88, 0), 0.115, 0.135, 0.01); e.cone("aco", (s * 0.255, 0.88, 0), (s * 0.300, 0.88, 0), 0.150, 0.146, 0.004)
        for i in range(8): a = math.tau * i / 8; e.bola("latao", (s * 0.235, 0.88 + math.cos(a) * 0.140, math.sin(a) * 0.140), 0.016, None, 0.002)
        for i in range(3): e.cone("fundo", (s * 0.302, 0.83 + 0.05 * i, r.uniform(-.09, .09)), (s * 0.302, 0.80 + 0.07 * i, r.uniform(-.09, .09)), 0.006, 0.004, 0.003, tira=True)
    e.caixa("escuro", (0, 0.88, 0), (0.17, 0.20, 0.17), None, 0.02, 0.01); e.cone("latao", (0, 0.765, 0), (0, 0.790, 0), 0.050, 0.058, 0.004); e.cone("ferro", (0, 0.97, 0), (0, 1.03, 0), 0.045, 0.020, 0.006)
    for s in (-1, 1): e.cone("latao", (0, 0.88, s * 0.075), (0, 0.88, s * 0.098), 0.060, 0.056, 0.003); cranio(e, V([0, 0.845, s * 0.075]), 0.42, rot(y=0 if s > 0 else 180), "latao", None, "latao")


@arma("montante_abade", 1500, 0.0052, ("runa",))
def _(e, r):
    punho(e, -0.13, 0.17, 0.0175, voltas=13); e.bola("latao", (0, -0.17, 0), (0.036, 0.036, 0.026), None, 0.006); e.caixa("rubi", (0, -0.17, 0.024), (0.026, 0.026, 0.014), rot(z=45), 0.004)
    e.tubo("latao", [(-0.21, 0.225, 0), (-0.10, 0.195, 0), (0, 0.190, 0), (0.10, 0.195, 0), (0.21, 0.225, 0)], [0.022, 0.017, 0.023, 0.017, 0.022], 0.006)
    e.caixa("aco", (0, 0.72, 0), (0.094, 1.02, 0.0165), None, 0.004, 0.0, 0.70); e.caixa("fio", (0, 0.72, 0), (0.112, 1.02, 0.0065), None, 0.002, 0.0, 0.70); e.caixa("fio", (0, 1.225, 0), (0.056, 0.056, 0.0085), rot(z=45), 0.002)
    e.caixa("fundo", (0, 0.55, 0.0105), (0.020, 0.56, 0.008), None, 0.003, tira=True); e.caixa("fundo", (0, 0.55, -0.0105), (0.020, 0.56, 0.008), None, 0.003, tira=True)
    for s in (-1, 1):
        for i in range(8):
            y = 0.32 + 0.066 * i; e.caixa("runa", (0, y, s * 0.0070), (0.011, 0.034, 0.004), None, 0.001)
            if i % 2: e.caixa("runa", (0, y + 0.004, s * 0.0070), (0.016, 0.007, 0.004), None, 0.001)
    e.cone("latao", (-0.052, 0.255, 0), (0.052, 0.255, 0), 0.016, 0.016, 0.006)


@arma("foice_prioresa", 2000, 0.0068)
def _(e, r):
    p = [(0.0, -0.33, 0), (0.012, 0.05, 0), (-0.010, 0.40, 0), (0.012, 0.75, 0), (-0.01, 1.06, 0)]
    e.tubo("velho", p, [0.022, 0.020, 0.021, 0.021, 0.026], 0.01)
    for y in (-0.14, 0.19, 0.55, 0.88): e.bola("osso", (0.003, y, 0), (0.032, 0.026, 0.032), None, 0.012)
    punho(e, -0.02, 0.10, 0.024, "tira", 6); punho(e, 0.32, 0.46, 0.0255, "tira", 6); e.cone("osso", (0, -0.33, 0), (0, -0.43, 0), 0.026, 0.004, 0.01)
    # Lâmina em meia-lua, para +X.
    arcos = [(math.radians(a), 0.60 - 0.0 * a) for a in np.linspace(98, 12, 13)]
    c = V([-0.03, 0.52, 0]); dentro = [c + V([math.cos(a) * R * 1.12, math.sin(a) * R, 0]) for a, R in arcos]
    for i in range(12):
        l = 0.088 * (1 - (i / 12.5)) ** 0.7 + 0.006; m = (dentro[i] + dentro[i + 1]) / 2; d = dentro[i + 1] - dentro[i]; ang = math.degrees(math.atan2(d[1], d[0])); L = np.linalg.norm(d) * 1.18
        e.caixa("aco", m, (L, l, 0.014), rot(z=ang), 0.003, 0.004); n = V([-d[1], d[0], 0]) / np.linalg.norm(d); e.caixa("fio", m - n * l * 0.55, (L, l * 0.42, 0.0065), rot(z=ang), 0.001, 0.0)
    cranio(e, V([0.0, 1.02, 0.02]), 0.95, None, "osso", "vermelho"); e.cone("osso", (-0.03, 1.10, 0), (-0.16, 1.17, -0.02), 0.024, 0.003, 0.01)
    for i in range(3): e.tubo("linho", [(-0.02 - 0.012 * i, 0.99, 0.03), (-0.05 - 0.02 * i, 0.86, 0.045), (-0.045 - 0.03 * i, 0.72 - 0.05 * i, 0.03)], [0.014, 0.011, 0.003], 0.006, achata=0.4)


@arma("martelo_fornalha", 1800, 0.0062, ("chama", "racha"))
def _(e, r):
    e.cone("escuro", (0, -0.16, 0), (0, 0.80, 0), 0.019, 0.023); punho(e, -0.11, 0.24, 0.022, voltas=12); e.cone("ferro", (0, -0.20, 0), (0, -0.155, 0), 0.034, 0.028, 0.005)
    e.caixa("chama", (0.0, 0.71, 0), (0.20, 0.105, 0.105), None, 0.01)
    for s in (-1, 1):
        e.caixa("escuro", (s * 0.125, 0.71, 0), (0.085, 0.165, 0.165), None, 0.016); e.caixa("aco", (s * 0.178, 0.71, 0), (0.026, 0.185, 0.185), None, 0.010)
        for z in (-1, 1): e.caixa("escuro", (0, 0.71 + 0.055 * s, z * 0.055), (0.20, 0.030, 0.030), None, 0.006); e.bola("latao", (s * 0.125, 0.71 + 0.05 * z, 0.084), 0.012, None, 0.002); e.bola("latao", (s * 0.125, 0.71 + 0.05 * z, -0.084), 0.012, None, 0.002)
        e.cone("racha", (s * 0.188, 0.71, 0), (s * 0.196, 0.71, 0), 0.062, 0.058, 0.002)
    for x in (-0.05, 0.0, 0.05):
        for z in (-0.060, 0.060): e.cone("preto", (x, 0.655, z), (x, 0.765, z), 0.007, 0.007, 0.002)
    e.cone("latao", (0, 0.60, 0), (0, 0.635, 0), 0.032, 0.046, 0.004); e.cone("preto", (0, 0.78, 0), (0, 0.86, 0), 0.036, 0.022, 0.006); e.cone("chama", (0, 0.85, 0), (0, 0.875, 0), 0.016, 0.014)


if __name__ == "__main__":
    for nome in sys.argv[1:] or list(TODAS):
        TODAS[nome]()
