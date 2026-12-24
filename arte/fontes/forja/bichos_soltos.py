"""Bichos movidos por código (sanguessuga, brasa, mímico, caranguejo, tecelã) em
peças soltas, mais o artilheiro e o mercador, que usam o esqueleto.

python3 bichos_soltos.py [nomes]
"""
import math
import sys

import numpy as np

from bichos import (BASE_OSSO, CARVAO, CINZA, COURO, FERRO, FERRO_PRETO, FOGO, FUNDO, LATAO, MADEIRA, NEGRO, PO, TODOS, Corpo, bicho, carne, cranio, mao, mascara, ossos_do_corpo, pano, pezinho, soltar)
from criaturas import LADOS
from escultor import Escultura, liso, mistura, rgb, tinta
from malha import rot

V = np.array
TODOS.clear()
SANGUE = tinta("7d2430", "34080f", "c8606a", ("e0a08c", 13, 0.24, 0.5), 9, 0.8, 0.08, (22, (1, 1, 0.3), 0.18), 5, gasto=0.7, sujo=1.0)
VENTRE = tinta("c79a84", "6b3b34", "ecd0b8", None, 10, 0.6, 0.08, None, 6, sujo=0.9)
CASCO = tinta("41625c", "142723", "8fb8a4", ("6f7f3a", 9, 0.12, 0.7), 11, 0.8, 0.10, None, 8, gasto=1.0, sujo=1.0)
CASCO_CLARO = tinta("b39a78", "5b4630", "e6d6b0", ("41625c", 12, 0.10, 0.5), 11, 0.7, 0.08, None, 9, gasto=0.7, sujo=0.9)
VIVO = {"sangue": SANGUE, "ventre": VENTRE, "casco": CASCO, "claro": CASCO_CLARO, **{k: BASE_OSSO[k] for k in ("osso", "velho", "dente", "fundo", "frio", "quente", "negro", "vermelho", "latao", "couro", "madeira", "ferro")},
        "olho": tinta("d8d2b0", "8a3a2a", "fff6d8", None, 20, 0.5), "lingua": tinta("a8323c", "4c0c14", "e8808a", None, 14, 0.8, 0.1, (40, (1, 1, 0.3), 0.2), gasto=0.8, sujo=1.0)}


@bicho("sanguessuga")
def _():
    e = Escultura(rugas=0.004)
    e.cone("sangue", (0, 0, -0.18), (0, 0.01, 0.10), 0.115, 0.150, 0.0, 0.82, (0, 1, 0))
    for i in range(3): e.cone("sangue", (0, 0.0, -0.12 + 0.085 * i), (0, 0.0, -0.10 + 0.085 * i), 0.155 + 0.008 * i, 0.155 + 0.008 * i, 0.03, 0.82, (0, 1, 0))
    e.cone("sangue", (0, 0.01, 0.10), (0, 0.02, 0.19), 0.150, 0.128, 0.03, 0.9, (0, 1, 0))
    e.bola("ventre", (0, -0.075, -0.02), (0.085, 0.055, 0.17), None, 0.02)
    e.cone("fundo", (0, 0.02, 0.16), (0, 0.02, 0.32), 0.085, 0.118, 0.012, 0.9, (0, 1, 0), tira=True)
    for anel, (n, r, z, l) in enumerate(((11, 0.106, 0.205, 0.055), (8, 0.078, 0.165, 0.045))):
        for i in range(n):
            a = math.tau * i / n + anel * 0.3
            e.cone("dente", (math.cos(a) * r, 0.02 + math.sin(a) * r * 0.9, z), (math.cos(a) * r * 0.45, 0.02 + math.sin(a) * r * 0.42, z + l * 0.45), 0.014, 0.002, 0.004)
    for s in (-1, 1):
        for i in range(2): e.bola("olho", (s * (0.075 + 0.03 * i), 0.115 - 0.03 * i, 0.115 - 0.05 * i), 0.019, None, 0.004); e.bola("fundo", (s * (0.080 + 0.03 * i), 0.122 - 0.03 * i, 0.129 - 0.05 * i), 0.010)
    e.esculpir(900, 0.006); e.pintar(VIVO, 128); soltar("sanguessuga_cabeca", e)
    e = Escultura(rugas=0.004)
    e.bola("sangue", (0, 0, 0), (0.150, 0.122, 0.135))
    for z in (-0.06, 0.0, 0.06): e.cone("sangue", (0, 0, z - 0.004), (0, 0, z + 0.004), 0.142 - abs(z) * 0.5, 0.142 - abs(z) * 0.5, 0.02, 0.82, (0, 1, 0))
    e.bola("ventre", (0, -0.065, 0), (0.085, 0.052, 0.10), None, 0.02)
    for s in (-1, 1): e.cone("sangue", (s * 0.13, -0.03, 0), (s * 0.185, -0.075, -0.02), 0.022, 0.008, 0.02)
    e.esculpir(420, 0.006); e.pintar(VIVO, 128); soltar("sanguessuga_gomo", e)


@bicho("brasa")
def _():
    e = Escultura(rugas=0.006)
    e.bola("chama", (0, 0.02, -0.02), (0.125, 0.135, 0.135))
    cranio(e, V([0, -0.08, 0.0]), 1.75, None, "racha", "claro", "dente", boca=0.8)
    for i in range(7):
        a = (i - 3) * 0.42
        e.tubo("carvao", [(math.sin(a) * 0.12, 0.20 - abs(i - 3) * 0.012, -0.03), (math.sin(a) * 0.19, 0.29 - abs(i - 3) * 0.02, -0.10), (math.sin(a) * 0.20, 0.38 - abs(i - 3) * 0.03, -0.20)], [0.030, 0.020, 0.003], 0.02)
    e.esculpir(1500, 0.0075); e.pintar({**FOGO, "dente": FOGO["claro"]}, 256, ("racha", "claro", "chama", "dente"), None); soltar("brasa_nucleo", e)
    e = Escultura(rugas=0.01)
    e.caixa("racha", (0, 0, 0), (0.085, 0.15, 0.07), rot(12, 20, 15), 0.02, 0.0, 0.5)
    e.esculpir(90, 0.007); e.pintar(FOGO, 64, ("racha",)); soltar("brasa_caco", e)


@bicho("osso_voador")
def _():
    e = Escultura()
    e.tubo("osso", [(0, 0, -0.17), (0, 0, -0.10), (0, 0.006, 0.09), (0, 0, 0.16)], [0.026, 0.018, 0.018, 0.026], 0.015)
    for z in (-0.18, 0.17):
        for s in (-1, 1): e.bola("osso", (s * 0.022, 0, z), 0.030, None, 0.014)
    e.cone("osso", (0, 0, 0.18), (0.01, 0.0, 0.30), 0.022, 0.002, 0.01)
    e.esculpir(220, 0.0055); e.pintar(BASE_OSSO, 64); soltar("osso_voador", e)


@bicho("mimico")
def _():
    # O baú de sempre, só que com gengiva.
    from objetos import MOVEL, bau_corpo, bau_tampa
    T = {**VIVO, **MOVEL}
    e = Escultura(); e.chato = 1.0; bau_corpo(e)
    e.caixa("fundo", (0, 0.42, 0), (0.80, 0.26, 0.42), None, 0.04, 0.004, tira=True)
    e.caixa("lingua", (0, 0.30, 0), (0.78, 0.08, 0.40), None, 0.03, 0.02)
    for i in range(9):
        x = (i - 4) * 0.098
        e.cone("dente", (x, 0.40, 0.232), (x * 1.02, 0.545 - 0.03 * (i % 2), 0.262), 0.032, 0.003, 0.006)
        e.cone("dente", (x, 0.40, -0.215), (x, 0.49, -0.21), 0.026, 0.003, 0.006)
    for s in (-1, 1):
        for i in range(3): e.cone("dente", (s * 0.44, 0.40, (i - 1) * 0.13), (s * 0.455, 0.51, (i - 1) * 0.13), 0.028, 0.003, 0.006)
        for z in (-0.17, 0.17): e.tubo("velho", [(s * 0.36, 0.06, z), (s * 0.50, 0.04, z * 1.4), (s * 0.55, -0.08, z * 1.5)], [0.045, 0.036, 0.012], 0.02)
    e.esculpir(1500, 0.0085); e.pintar(T, 256, (), PO); soltar("mimico_corpo", e)
    e = Escultura(); bau_tampa(e)
    e.caixa("fundo", (0, 0.03, 0.23), (0.80, 0.16, 0.42), None, 0.05, 0.004, tira=True)
    e.bola("lingua", (0, 0.10, 0.22), (0.36, 0.05, 0.18), None, 0.02)
    for i in range(8):
        x = (i - 3.5) * 0.105
        e.cone("dente", (x, 0.045, 0.455), (x, -0.105 + 0.03 * (i % 2), 0.475), 0.034, 0.003, 0.006)
    for s, r in ((-1, 0.062), (1, 0.078)):
        e.bola("lingua", (s * 0.20, 0.13, 0.40), r * 1.25, None, 0.02); e.bola("olho", (s * 0.20, 0.135, 0.435), r); e.bola("fundo", (s * 0.19, 0.135, 0.435 + r * 0.86), (r * 0.26, r * 0.62, r * 0.25))
    e.esculpir(1100, 0.0085); e.pintar(T, 256); soltar("mimico_tampa", e)
    e = Escultura(rugas=0.004)
    e.tubo("lingua", [(0, 0, 0), (0, 0.05, 0.25), (0, 0.02, 0.52), (0, -0.05, 0.75), (0, -0.02, 0.95)], [0.085, 0.080, 0.062, 0.048, 0.016], 0.03, achata=0.5, eixo_achata=(0, 1, 0))
    for i in range(6): e.bola("ventre", ((-1) ** i * 0.03, 0.055 - 0.012 * i, 0.12 + 0.12 * i), 0.016, None, 0.01)
    e.esculpir(420, 0.0075); e.pintar(VIVO, 128); soltar("mimico_lingua", e)


@bicho("caranguejo")
def _():
    # Couraça larga coberta de limo e cracas: de frente quase nada entra.
    e = Escultura(rugas=0.005)
    e.bola("casco", (0, 0.36, -0.02), (0.46, 0.22, 0.36))
    e.bola("casco", (0, 0.30, 0.10), (0.42, 0.15, 0.30), None, 0.04)
    e.cone("casco", (-0.36, 0.40, 0.20), (0.36, 0.40, 0.20), 0.055, 0.055, 0.05, 0.6, (0, 1, 0))
    for i in range(9):
        x = (i - 4) * 0.095
        e.cone("casco", (x, 0.42, 0.24 - abs(i - 4) * 0.022), (x * 1.15, 0.47, 0.345 - abs(i - 4) * 0.035), 0.036, 0.004, 0.02)
    e.bola("claro", (0, 0.20, 0.03), (0.33, 0.11, 0.26), None, 0.02)
    for i, (x, z, r) in enumerate([(-0.22, -0.12, .055), (-0.10, -0.20, .04), (0.20, -0.05, .062), (0.10, -0.22, .035), (0.27, -0.17, .04), (-0.30, 0.04, .035)]):
        y = 0.36 + 0.22 * math.sqrt(max(0, 1 - (x / .46) ** 2 - ((z + .02) / .36) ** 2))
        e.cone("claro", (x, y - 0.02, z), (x * 1.08, y + r * 0.9, z * 1.06), r, r * 0.55, 0.008); e.bola("fundo", (x * 1.08, y + r * 1.25, z * 1.06), r * 0.42, None, 0.004, True)
    for s in (-1, 1):
        e.tubo("claro", [(s * 0.10, 0.36, 0.30), (s * 0.13, 0.46, 0.37), (s * 0.13, 0.52, 0.38)], [0.026, 0.020, 0.022], 0.01)
        e.bola("frio", (s * 0.13, 0.545, 0.385), 0.036, None, 0.004); e.caixa("fundo", (s * 0.13, 0.545, 0.418), (0.012, 0.045, 0.02), None, 0.004)
        for i in range(3): e.tubo("claro", [(s * (0.03 + 0.04 * i), 0.25, 0.30), (s * (0.045 + 0.045 * i), 0.20, 0.36), (s * (0.02 + 0.03 * i), 0.15, 0.37)], [0.022, 0.016, 0.006], 0.01)
        for i in range(3): e.bola("claro", (s * 0.33, 0.24, 0.10 - 0.15 * i), 0.055, None, 0.02)
    e.esculpir(1700, 0.0095); e.pintar(VIVO, 256, ("frio",), V([0.10, 0.14, 0.12])); soltar("caranguejo_corpo", e)
    e = Escultura(rugas=0.004)      # perna: do quadril (origem) para +Z, com joelho alto
    e.tubo("casco", [(0, 0, 0), (0, 0.10, 0.16), (0, 0.13, 0.27)], [0.040, 0.048, 0.034], 0.012)
    e.tubo("casco", [(0, 0.13, 0.27), (0, -0.02, 0.40), (0, -0.23, 0.47)], [0.038, 0.030, 0.007], 0.012)
    for i in range(3): e.cone("claro", (0, 0.13 - 0.10 * i, 0.31 + 0.055 * i), (0, 0.17 - 0.10 * i, 0.36 + 0.055 * i), 0.012, 0.002, 0.006)
    e.esculpir(300, 0.0075); e.pintar(VIVO, 128); soltar("caranguejo_perna", e)
    for nome, k in (("caranguejo_garra", 1.0), ("caranguejo_pinca", 0.0)):
        e = Escultura(rugas=0.004)
        if k:       # braço e palma, com o dedo fixo
            e.tubo("casco", [(0, 0, 0), (0, 0.02, 0.17), (0, 0.0, 0.26)], [0.050, 0.055, 0.050], 0.02)
            e.bola("casco", (0, 0.0, 0.40), (0.105, 0.155, 0.185), None, 0.03)
            e.tubo("claro", [(0, -0.07, 0.50), (0, -0.085, 0.66), (0, -0.03, 0.80)], [0.066, 0.050, 0.010], 0.03)
            for i in range(4): e.bola("dente", (0, -0.030 - 0.004 * i, 0.55 + 0.055 * i), 0.020, None, 0.008)
            for i in range(4): e.cone("casco", (0, 0.13 - 0.01 * i, 0.32 + 0.05 * i), (0, 0.185 - 0.012 * i, 0.31 + 0.055 * i), 0.024, 0.003, 0.012)
        else:
            e.tubo("claro", [(0, 0, 0), (0, 0.05, 0.12), (0, 0.0, 0.30)], [0.055, 0.045, 0.009], 0.02)
            for i in range(4): e.bola("dente", (0, 0.008, 0.06 + 0.055 * i), 0.018, None, 0.008)
        e.esculpir(500 if k else 200, 0.0075); e.pintar(VIVO, 128); soltar(nome, e)


@bicho("tecela")
def _():
    # Aranha feita de restos: um crânio grande de cara, costelas de abdome.
    e = Escultura(rugas=0.003)
    e.bola("negro", (0, 0.0, -0.36), (0.25, 0.23, 0.30))
    e.cone("negro", (0, 0.0, -0.10), (0, 0.0, 0.05), 0.13, 0.12, 0.05)
    for i in range(6):
        z = -0.58 + 0.085 * i; r = 0.255 * math.sqrt(max(0.05, 1 - ((z + 0.36) / 0.31) ** 2)) + 0.012
        for s in (-1, 1): e.tubo("osso", [(s * math.sin(a) * r, math.cos(a) * r * 0.93, z + 0.03 * a) for a in np.linspace(0.05, 2.3, 7)], [0.017] * 6 + [0.008], 0.008)
    for i in range(7): e.bola("osso", (0, 0.235 - 0.012 * abs(i - 2) ** 1.4, -0.60 + 0.085 * i), (0.034, 0.030, 0.034), None, 0.012); e.cone("osso", (0, 0.24 - 0.012 * abs(i - 2) ** 1.4, -0.60 + 0.085 * i), (0, 0.32 - 0.02 * abs(i - 2), -0.63 + 0.085 * i), 0.015, 0.003, 0.01)
    e.cone("velho", (0, -0.04, -0.62), (0, -0.09, -0.75), 0.05, 0.016, 0.02)
    cranio(e, V([0, -0.12, 0.13]), 1.95, rot(x=8), "osso", None, "dente", boca=0.7)
    for s in (-1, 1):
        for i in range(2): e.bola("sanguineo", (s * (0.066 - 0.0 * i), 0.022 + 0.0 * i, 0.278), 0.020)
        for i, (x, y) in enumerate(((0.040, 0.118), (0.088, 0.105), (0.028, 0.160))): e.bola("fundo", (s * x, y, 0.300 - x * 0.45 - (y - .1) * .6), 0.017, None, 0.004, True); e.bola("sanguineo", (s * x, y, 0.288 - x * 0.45 - (y - .1) * .6), 0.011)
        e.tubo("velho", [(s * 0.07, -0.13, 0.24), (s * 0.10, -0.19, 0.33), (s * 0.05, -0.29, 0.37)], [0.034, 0.028, 0.004], 0.012)
    e.esculpir(2600, 0.0085); e.pintar({**VIVO, "sanguineo": liso("ff4a3a")}, 256, ("sanguineo",)); soltar("tecela_corpo", e)
    for nome, pts, raios in (("tecela_coxa", [(0, 0, 0), (0, 0, 0.05), (0, 0.01, 0.33), (0, 0, 0.40)], [0.030, 0.019, 0.017, 0.028]), ("tecela_canela", [(0, 0, 0), (0, 0, 0.05), (0, 0.012, 0.36), (0, 0, 0.60)], [0.028, 0.017, 0.014, 0.003])):
        e = Escultura()
        e.tubo("osso", pts, raios, 0.014)
        for s in (-1, 1): e.bola("osso", (s * 0.018, 0, 0.0), 0.024, None, 0.012)
        e.tubo("negro", [(0, -0.018, 0.03), (0, -0.030, 0.17), (0, -0.016, 0.32)], [0.012, 0.018, 0.008], 0.008)
        e.esculpir(200, 0.006); e.pintar(BASE_OSSO, 64); soltar(nome, e)
    e = Escultura()
    e.bola("teia", (0, 0, 0), (0.09, 0.08, 0.10))
    for i in range(7): a = i * 2.4; e.cone("teia", (0, 0, 0), (math.sin(a) * 0.15, math.cos(a) * 0.12, math.sin(a * 1.7) * 0.13), 0.030, 0.006, 0.03)
    e.esculpir(260, 0.0075); e.pintar({"teia": tinta("d8d8cc", "8f9088", "ffffff", sujo=0.6)}, 64); soltar("teia_bola", e)


@bicho("artilheiro")
def _():
    # Carrega um morteiro nas costas e barriga de pólvora na cintura.
    e = Corpo(0.002)
    P = e.P
    carne(e, "pele", 0.98, 1.0, pe="couro")
    e.chato = 0.8
    q, c, n = P["Hips"], P["Spine2"], P["Neck"]
    for lado, s in LADOS:
        a, b, m = P[lado + "UpLeg"], P[lado + "Leg"], P[lado + "Foot"]
        e.em(lado + "UpLeg"); e.cone("trapo", a, b, 0.108, 0.080, 0.03); e.em(lado + "Leg"); e.cone("trapo", b, b + (m - b) * 0.6, 0.080, 0.070, 0.03); e.cone("couro", b + (m - b) * 0.5, m, 0.066, 0.056, 0.006)
        for t in (0.58, 0.72, 0.86): e.cone("negro", b + (m - b) * t, b + (m - b) * (t + 0.04), 0.068 - 0.012 * (t - .5), 0.068 - 0.012 * (t - .5), 0.004)
        pezinho(e, "couro", lado, 1.1, True)
        a, b, m = P[lado + "Arm"], P[lado + "ForeArm"], P[lado + "Hand"]
        e.em(lado + "ForeArm"); e.cone("couro", b + (m - b) * 0.35, m, 0.056, 0.044, 0.004); mao(e, "couro", lado, 0.016, None, 0.029)
    e.em("Spine2"); e.bola("trapo", c + [0, 0.01, 0.0], (0.195, 0.16, 0.135), None, 0.02); e.em("Spine1"); e.bola("trapo", P["Spine1"], (0.165, 0.17, 0.125), None, 0.04)
    e.em("Hips"); e.saia("trapo", q + [0, -0.20, 0], 0.24, 0.215, 0.165, 9, 0.016, 0.8)
    for s in (-1, 1): e.em("Spine2"); e.tubo("couro", [c + [s * 0.10, 0.12, 0.05], c + [s * -0.02, 0.0, 0.142], P["Spine"] + [s * -0.14, 0.02, 0.06]], [0.022] * 3, 0.004, achata=0.6)
    e.em("Hips")
    for i in range(6):
        t = (i - 2.5) * 0.55
        o = q + V([math.sin(t) * 0.185, -0.02, math.cos(t) * 0.150])
        e.cone("latao" if i % 2 else "madeira", o + [0, -0.055, 0], o + [0, 0.040, 0], 0.028, 0.026, 0.002); e.cone("ferro", o + [0, 0.04, 0], o + [0, 0.055, 0], 0.018, 0.012, 0.002)
    e.em("Spine2")
    o = c + V([0.02, -0.12, -0.20]); d = V([-0.10, 1.0, 0.16]); d /= np.linalg.norm(d)
    e.cone("preto", o, o + d * 0.62, 0.118, 0.105, 0.0); e.bola("preto", o, 0.130, None, 0.01)
    for t, r in ((0.10, 0.130), (0.34, 0.124), (0.58, 0.128)): e.cone("latao", o + d * t, o + d * (t + 0.035), r, r, 0.003)
    e.cone("fundo", o + d * 0.42, o + d * 0.80, 0.078, 0.084, 0.0, tira=True); e.cone("chama", o + d * 0.36, o + d * 0.44, 0.07, 0.07)
    for s in (-1, 1): e.cone("couro", c + [s * 0.12, 0.08, -0.08], o + d * 0.30 + [s * 0.10, 0, 0], 0.022, 0.022, 0.006)
    h = e.em("Head") + [0, 0.0, 0.0]
    # Máscara de bico, com óculos redondos.
    e.bola("couro", h + [0, 0.115, -0.01], (0.112, 0.135, 0.125), None, 0.02); e.cone("couro", h + [0, 0.05, 0.07], h + [0, -0.045, 0.235], 0.062, 0.014, 0.03)
    for s in (-1, 1): e.cone("latao", h + [s * 0.045, 0.105, 0.085], h + [s * 0.050, 0.108, 0.128], 0.036, 0.036, 0.004); e.cone("chama", h + [s * 0.050, 0.108, 0.120], h + [s * 0.0505, 0.108, 0.133], 0.026, 0.026)
    e.cone("preto", h + [0, 0.18, -0.01], h + [0, 0.20, -0.01], 0.175, 0.170, 0.006, 1.0); e.bola("preto", h + [0, 0.20, -0.01], (0.118, 0.10, 0.122), None, 0.012)
    e.esculpir(3400, 0.0078); e.pintar({**FOGO, "trapo": pano("4c4236", "1d1713", "86755e", ("1a0f0a", 7, 0.05, 0.7), 23), "negro": NEGRO}, 256, ("chama",), CINZA); e.gravar("artilheiro")


@bicho("mercador")
def _():
    # Encurvado sob uma mochila maior que ele, com lampião e quinquilharias.
    e = Corpo(0.002)
    P = e.P
    e.chato = 0.8
    q, c, n = e.em("Hips"), P["Spine2"], P["Neck"]
    e.saia("manto", (q[0], 0.10, q[2]), q[1] - 0.02, 0.31, 0.185, 10, 0.026, 0.86, 0.2, 0.8); e.saia("fundo", (q[0], 0.07, q[2]), 0.2, 0.275, 0.25, 10, 0.026, 0.86, 0.2, 0.8, 0.0, True)
    e.cone("manto", q + [0, 0.03, 0], c, 0.170, 0.185, 0.05, 0.8); e.em("Spine2"); e.bola("manto", c + [0, 0.03, 0], (0.205, 0.15, 0.150), None, 0.05)
    for lado, s in LADOS:
        a, b, m = P[lado + "Arm"], P[lado + "ForeArm"], P[lado + "Hand"]
        e.em(lado + "Shoulder"); e.cone("manto", n, a, 0.075, 0.075, 0.05); e.em(lado + "Arm"); e.cone("manto", a, b, 0.070, 0.062, 0.04)
        e.em(lado + "ForeArm"); e.cone("manto", b, b + (m - b) * 0.8, 0.062, 0.078, 0.03); e.cone("fundo", b + (m - b) * 0.75, b + (m - b) * 1.0, 0.05, 0.065, 0.0, tira=True); e.cone("negro", b + (m - b) * 0.5, m, 0.036, 0.032); mao(e, "negro", lado, 0.0145, None, 0.026)
        e.em(lado + "Leg"); e.cone("couro", P[lado + "Leg"] - [0, 0.1, 0], P[lado + "Foot"], 0.062, 0.054, 0.0); pezinho(e, "couro", lado, 1.1, True)
    e.em("Hips"); e.tubo("couro", [q + V([math.sin(t) * 0.195, 0.02, math.cos(t) * 0.165]) for t in np.linspace(0, math.tau, 13)], [0.022] * 13, 0.004); e.caixa("latao", q + [0, 0.02, 0.18], (0.06, 0.055, 0.025), None, 0.01)
    for s in (-1, 1): e.bola("couro", q + [s * 0.15, -0.09, 0.12], (0.058, 0.070, 0.048), None, 0.01); e.cone("latao", q + [s * 0.15, -0.045, 0.16], q + [s * 0.15, -0.045, 0.172], 0.014, 0.014)
    h = e.em("Head") + [0, 0.0, 0.0]
    e.bola("manto", h + [0, 0.115, -0.03], (0.118, 0.138, 0.130), None, 0.0); e.bola("manto", h + [0, 0.10, 0.10], (0.086, 0.115, 0.095), None, 0.012, True)
    e.bola("pele", h + [0, 0.085, 0.022], (0.076, 0.095, 0.088), None, 0.0)
    for s in (-1, 1):
        e.bola("fundo", h + [s * 0.031, 0.108, 0.104], (0.022, 0.017, 0.020), None, 0.012, True); e.bola("dente", h + [s * 0.031, 0.106, 0.092], 0.013); e.bola("fundo", h + [s * 0.031, 0.106, 0.103], 0.006)
        e.cone("barba", h + [s * 0.010, 0.124, 0.112], h + [s * 0.058, 0.136, 0.088], 0.013, 0.008, 0.004); e.bola("pele", h + [s * 0.045, 0.070, 0.088], 0.022, None, 0.02)
    e.tubo("pele", [h + [0, 0.112, 0.105], h + [0, 0.080, 0.132], h + [0, 0.062, 0.138]], [0.012, 0.017, 0.022], 0.012)
    e.bola("barba", h + [0, 0.010, 0.078], (0.070, 0.062, 0.050), None, 0.012); e.cone("barba", h + [0, -0.01, 0.092], h + [0, -0.20, 0.135], 0.060, 0.010, 0.03, 0.8)
    for s in (-1, 1): e.cone("barba", h + [s * 0.008, 0.044, 0.128], h + [s * 0.080, 0.012, 0.098], 0.019, 0.006, 0.008)
    e.cone("manto", h + [0, 0.22, -0.07], h + [0, 0.13, -0.24], 0.060, 0.014, 0.05); e.cone("manto", h + [0, -0.03, -0.05], h + [0, -0.12, -0.03], 0.10, 0.165, 0.05, 0.72)
    # Mochila.
    e.em("Spine2"); o = c + V([0, 0.02, -0.30])
    e.bola("couro", o, (0.235, 0.30, 0.17)); e.caixa("couro", o + [0, 0.02, 0.02], (0.40, 0.46, 0.24), None, 0.08, 0.05)
    e.bola("lona", o + [0, 0.27, 0.0], (0.225, 0.10, 0.175), None, 0.03); e.cone("lona", o + [-0.32, 0.40, 0.0], o + [0.32, 0.40, 0.0], 0.078, 0.078, 0.01); e.cone("vermelho", o + [-0.28, -0.30, 0.0], o + [0.28, -0.30, 0.0], 0.062, 0.062, 0.01)
    for x in (-0.12, 0.12): e.tubo("negro", [o + [x, 0.46, 0.08], o + [x, 0.44, -0.10], o + [x, 0.10, -0.215], o + [x, -0.28, -0.12]], [0.014] * 4, 0.003); e.caixa("latao", o + [x, 0.12, -0.215], (0.045, 0.045, 0.02), None, 0.008)
    e.caixa("couro", o + [0, -0.06, -0.17], (0.22, 0.17, 0.08), None, 0.03, 0.012)
    e.cone("ferro", o + [0.27, 0.10, 0.0], o + [0.285, -0.06, 0.02], 0.012, 0.012); e.bola("ferro", o + [0.29, -0.12, 0.02], (0.075, 0.055, 0.075), None, 0.004); e.bola("fundo", o + [0.29, -0.07, 0.02], (0.060, 0.045, 0.060), None, 0.0, True)
    e.tubo("madeira", [o + [-0.27, 0.42, 0.0], o + [-0.30, 0.58, 0.10], o + [-0.30, 0.60, 0.26]], [0.016, 0.014, 0.011], 0.01); l = o + V([-0.30, 0.47, 0.26])
    e.cone("ferro", l + [0, 0.13, 0], l + [0, 0.065, 0], 0.005, 0.005); e.cone("latao", l + [0, 0.065, 0], l + [0, 0.045, 0], 0.012, 0.045, 0.002); e.cone("quente", l + [0, 0.035, 0], l + [0, -0.035, 0], 0.034, 0.034); e.cone("latao", l + [0, -0.045, 0], l + [0, -0.055, 0], 0.045, 0.045, 0.002)
    for t in range(4): e.cone("latao", l + V([math.cos(t * 1.57) * .04, 0.04, math.sin(t * 1.57) * .04]), l + V([math.cos(t * 1.57) * .04, -0.05, math.sin(t * 1.57) * .04]), 0.006, 0.006, 0.002)
    T = {**BASE_OSSO, "manto": pano("5a4a34", "241a10", "97805a", ("2f3a24", 7, 0.12, 0.5), 41), "lona": pano("7c7152", "383018", "b8ab80", None, 42), "pele": tinta("b07c5c", "6b3e2a", "dcae88", None, 14, 0.5, sujo=0.8), "barba": tinta("8f8a80", "47423a", "d6d2c6", None, 12, 0.5, 0.1, (60, (1, 0.12, 1), 0.3), sujo=0.9)}
    e.esculpir(4200, 0.0080); e.pintar(T, 256, ("quente",), PO); e.gravar("mercador")


if __name__ == "__main__":
    for nome in sys.argv[1:] or list(TODOS):
        TODOS[nome]()
