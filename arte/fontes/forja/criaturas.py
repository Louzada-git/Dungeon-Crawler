"""Bichos novos. Os de duas pernas usam o esqueleto e as animações do afogado
(Mixamo): cada peça fica presa a um osso só, então andam, golpeiam e morrem com
as mesmas animações, e a hitbox do jogo funciona sem mudança.
Rode depois de texturas.py: python3 criaturas.py
"""
import math

import numpy as np

from malha import RAIZ, SAIDA, Glb, Malha, gravar_peca, rot

BASE = RAIZ / "jogo/assets/originais/afogado.glb"
LUZ = {"for_brasa": 1.0, "for_lava": 1.0, "for_carvao": 0.9, "com_runas": 0.6}


def osso_curto(nome):
    return nome.replace("mixamorig_", "")


def esqueleto_vazio():
    """O glb do afogado sem a pele e a textura: só ossos e animações."""
    velho = Glb(BASE)
    novo = Glb()
    g = velho.g
    novo.g["nodes"] = [dict(n) for n in g["nodes"]]
    novo.g["scenes"] = g["scenes"]
    novo.g["scene"] = g.get("scene", 0)
    trocados = {}
    def copia(i):
        if i not in trocados:
            a = dict(g["accessors"][i])
            v = g["bufferViews"][a["bufferView"]]
            ini = v.get("byteOffset", 0)
            a["bufferView"] = novo.visao(bytes(velho.b[ini:ini + v["byteLength"]]))
            novo.g["accessors"].append(a)
            trocados[i] = len(novo.g["accessors"]) - 1
        return trocados[i]
    novo.g["animations"] = [{"name": a["name"], "channels": a["channels"], "samplers": [{**s, "input": copia(s["input"]), "output": copia(s["output"])} for s in a["samplers"]]} for a in g["animations"]]
    pele = dict(g["skins"][0])
    inv = velho.ler(pele["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1)
    pele["inverseBindMatrices"] = copia(pele["inverseBindMatrices"])
    novo.g["skins"] = [pele]
    P, J = {}, {}
    for i, j in enumerate(pele["joints"]):
        x, y, z = np.linalg.inv(inv[i])[:3, 3]
        n = osso_curto(g["nodes"][j]["name"])
        P[n] = np.array([y, z, x])   # lado, altura, frente
        J[n] = i
    return novo, P, J


class Corpo(Malha):
    def __init__(self, semente=1):
        super().__init__(semente=semente)
        self.glb, self.P, self.J = esqueleto_vazio()

    def em(self, osso):
        self.osso = self.J[osso]
        return self.P[osso]

    def gravar(self, nome):
        # Do espaço das peças (lado, altura, frente) para o do esqueleto (frente, lado, altura).
        for d in self.partes.values():
            for k in ("p", "n"):
                a = np.array(d[k])
                d[k] = list(a[:, [2, 0, 1]])
        g = self.glb.g
        g["meshes"].append({"name": nome, "primitives": self.glb.primitivas(self, LUZ, juntas=True)})
        for n in g["nodes"]:
            if "mesh" in n:
                n["mesh"] = 0
                n["name"] = nome + "_corpo"
        g["nodes"][g["scenes"][0]["nodes"][0]]["name"] = nome
        self.glb.gravar(SAIDA / "bichos" / (nome + ".glb"))
        print(f"  {nome}: {self.triangulos()} triângulos")


LADOS = [("Left", 1), ("Right", -1)]


def cranio(m, c, k=1.0, mat="oss_osso", olhos="com_escuro", giro=None):
    g = giro if giro is not None else np.eye(3)
    q = lambda *v: np.asarray(c) + g @ (np.array(v, float) * k)
    m.pedra(mat, q(0, 0.10, 0.0), (0.105 * k, 0.115 * k, 0.13 * k), giro=g, rugoso=0.04)
    m.caixa(mat, q(0, 0.02, 0.07), (0.13 * k, 0.09 * k, 0.10 * k), g, afina=1.12)
    m.caixa(mat, q(0, -0.05, 0.065), (0.10 * k, 0.05 * k, 0.095 * k), g, cor=(0.75,) * 3)
    for s in (-1, 1):
        m.caixa("com_escuro", q(s * 0.042, 0.08, 0.11), (0.055 * k, 0.055 * k, 0.03 * k), g)
        if olhos != "com_escuro":
            m.caixa(olhos, q(s * 0.042, 0.08, 0.125), (0.022 * k, 0.022 * k, 0.012 * k), g)
    m.caixa("com_escuro", q(0, 0.025, 0.122), (0.024 * k, 0.034 * k, 0.012 * k), g)
    m.caixa("com_escuro", q(0, -0.024, 0.105), (0.09 * k, 0.014 * k, 0.03 * k), g)


def membro(m, a, b, r, meio=None, mat="oss_osso", lados=5, cor=(1, 1, 1), r1=None):
    P = m.em(a)
    m.haste(mat, P, m.P[b], r, r1 if r1 is not None else r, lados, cor, meio=meio)


def ossada(m, mat="oss_osso", olhos="com_runas", saia="oss_pano", caveira=True):
    q = m.em("Hips")
    for s in (-1, 1):
        m.pedra(mat, q + [s * 0.085, -0.01, 0], (0.085, 0.10, 0.05), giro=rot(z=s * 25), rugoso=0.1)
    m.caixa(mat, q + [0, -0.01, -0.03], (0.09, 0.13, 0.06))
    if saia:
        for s, z in ((0, 0.09), (0, -0.09)):
            m.caixa(saia, q + [s, -0.22, z], (0.24, 0.42, 0.015), torto=0.02)
        m.torno("com_couro", [(0.16, 0.0), (0.16, 0.05)], 8, q + [0, -0.03, 0], achata=0.7, tampa=False)
    for a, b in (("Spine", "Spine1"), ("Spine1", "Spine2"), ("Spine2", "Neck"), ("Neck", "Head")):
        P0 = m.em(a); P1 = m.P[b]
        for t in (0.15, 0.5, 0.85):
            m.caixa(mat, P0 + (P1 - P0) * t + [0, 0, -0.03], (0.055, 0.04, 0.055), afina=0.8)
    # Costelas: arcos que fecham no esterno.
    m.em("Spine2")
    topo = m.P["Neck"]
    for i in range(6):
        y = topo[1] - 0.05 - i * 0.052
        larg = [0.11, 0.145, 0.16, 0.165, 0.155, 0.135][i]
        prof = [0.09, 0.115, 0.125, 0.13, 0.12, 0.10][i]
        z = topo[2] + 0.02
        for s in (-1, 1):
            pts = [(s * math.sin(a) * larg, y - 0.035 * math.sin(a / 2) * 1.2, z + 0.02 - math.cos(a) * prof) for a in (0.15, 1.0, 1.9, 2.75 if i < 4 else 2.3)]
            for a, b in zip(pts, pts[1:]):
                m.haste(mat, a, b, 0.017, 0.015, 4, tampa=False)
    m.caixa(mat, (0, topo[1] - 0.15, topo[2] + 0.145), (0.045, 0.2, 0.022))
    for lado, s in LADOS:
        a = m.em(lado + "Shoulder"); b = m.P[lado + "Arm"]
        m.haste(mat, a, b, 0.022, 0.02, 4)
        m.pedra(mat, b, 0.045, rugoso=0.05, detalhe=0)
        membro(m, lado + "Arm", lado + "ForeArm", 0.036, 0.02, mat)
        membro(m, lado + "ForeArm", lado + "Hand", 0.03, 0.017, mat)
        h = m.em(lado + "Hand")
        for f in ("Index", "Middle", "Ring", "Pinky"):
            for n in (1, 2):
                m.em(lado + "Hand" + f + str(n))
                a, b = m.P[lado + "Hand" + f + str(n)], m.P[lado + "Hand" + f + str(n + 1)]
                m.haste(mat, a, b, 0.012, 0.010, 4)
            m.em(lado + "Hand")
            m.haste(mat, h, m.P[lado + "Hand" + f + "1"], 0.011, 0.011, 4, tampa=False)
        membro(m, lado + "UpLeg", lado + "Leg", 0.048, 0.026, mat)
        membro(m, lado + "Leg", lado + "Foot", 0.04, 0.021, mat)
        f = m.em(lado + "Foot"); t = m.P[lado + "ToeBase"]
        m.haste(mat, f, t + [0, 0.02, 0.06], 0.035, 0.03, 5, achata=1.0)
    if caveira:
        cranio(m, m.em("Head") + [0, 0.02, 0.0], 1.05, mat, olhos)


def capuz(m, mat, c, k=1.0, alto=0.3):
    m.torno(mat, [(0.20 * k, -0.16 * k), (0.165 * k, 0.05 * k), (0.15 * k, 0.17 * k), (0.07 * k, alto * k), (0, (alto + 0.05) * k)], 8, np.asarray(c) + [0, 0, -0.03], tampa=False, chao=0.6)
    m.caixa("com_escuro", np.asarray(c) + [0, 0.04 * k, 0.125 * k], (0.19 * k, 0.22 * k, 0.03 * k))


def manto(m, mat, topo=0.24, barra=0.42, chao=0.35):
    """Saia comprida presa ao quadril e tronco coberto."""
    q = m.em("Hips")
    m.torno(mat, [(barra, 0.06), (barra * 0.86, 0.35), (topo * 1.05, q[1] - 0.05), (topo * 0.9, q[1] + 0.12)], 10, (q[0], 0, q[2]), chao=chao, tampa=False)
    P = m.em("Spine1")
    n = m.P["Neck"]
    m.torno(mat, [(topo * 0.88, q[1] + 0.08), (topo * 1.05, n[1] - 0.16), (topo * 0.62, n[1] + 0.02)], 9, (P[0], 0, P[2]), achata=0.8, tampa=True)


def manga(m, mat, lado, r0=0.085, r1=0.13):
    membro(m, lado + "Arm", lado + "ForeArm", r0, mat=mat, lados=7)
    membro(m, lado + "ForeArm", lado + "Hand", r0 * 0.9, mat=mat, lados=7, r1=r1)


# ------------------------------------------------------------------ Ossário

m = Corpo(1); ossada(m); m.gravar("ossada")

m = Corpo(2)
ossada(m, "oss_osso_velho", saia="oss_pano_negro", caveira=False)
c = m.em("Head") + [0, 0.02, 0]
cranio(m, c, 1.0, "oss_osso_velho", "com_runas")
m.torno("oss_pano_negro", [(0.19, -0.12), (0.165, 0.08), (0.14, 0.2), (0.06, 0.29), (0, 0.32)], 8, c + [0, 0, -0.06], tampa=False)
P = m.em("Spine2")
m.haste("com_couro", P + [-0.12, -0.18, -0.16], P + [0.1, 0.24, -0.17], 0.06, 0.07, 6)
for i in range(4):
    m.haste("com_madeira", P + [0.08 + 0.02 * i, 0.2, -0.16 - 0.015 * (i % 2)], P + [0.13 + 0.02 * i, 0.34, -0.17], 0.008, 0.008, 3)
m.gravar("arqueiro")

m = Corpo(3)
ossada(m, "oss_osso_velho", saia="oss_pano", caveira=False)
c = m.em("Head") + [0, 0.02, 0]
cranio(m, c, 1.0, "oss_osso_velho", "for_carvao")
m.torno("com_ferro", [(0.15, 0.06), (0.155, 0.14), (0.12, 0.24), (0.03, 0.30)], 8, c, tampa=True)
m.caixa("com_ferro", c + [0, 0.05, 0.15], (0.035, 0.2, 0.03))
for s in (-1, 1): m.caixa("com_ferro", c + [s * 0.125, 0.0, 0.03], (0.03, 0.2, 0.16))
m.caixa("oss_pano", c + [0, 0.33, -0.03], (0.025, 0.12, 0.28), afina=0.7)
P = m.em("Spine2"); n = m.P["Neck"]
m.torno("com_ferro", [(0.17, -0.30), (0.215, -0.06), (0.2, 0.08), (0.12, 0.14)], 8, P + [0, 0.02, 0.01], achata=0.82, tampa=False, chao=0.7)
q = m.em("Hips")
m.torno("com_ferro", [(0.24, -0.22), (0.19, 0.06)], 8, q, achata=0.8, tampa=False, chao=0.7)
for lado, s in LADOS:
    m.em(lado + "Arm"); a = m.P[lado + "Arm"]
    m.pedra("com_ferro", a + [s * 0.02, 0.03, 0], (0.12, 0.10, 0.12), rugoso=0.04)
    a, b = m.em(lado + "ForeArm"), m.P[lado + "Hand"]
    m.haste("com_ferro", a + (b - a) * 0.2, a + (b - a) * 0.9, 0.06, 0.05, 6)
    a, b = m.em(lado + "Leg"), m.P[lado + "Foot"]
    m.haste("com_ferro", a + (b - a) * 0.1, a + (b - a) * 0.9, 0.075, 0.055, 6)
# Escudo no antebraço esquerdo, virado para a frente do golpe.
a, b = m.em("LeftForeArm"), m.P["LeftHand"]
c = a + (b - a) * 0.75 + np.array([0.05, 0.03, 0.09])
g = rot(x=0, y=20, z=-32)
m.caixa("com_madeira_escura", c, (0.5, 0.62, 0.045), g)
for u in (-1, 1):
    m.caixa("com_ferro", c + g @ np.array([u * 0.25, 0, 0]), (0.05, 0.66, 0.07), g)
    m.caixa("com_ferro", c + g @ np.array([0, u * 0.31, 0]), (0.54, 0.05, 0.07), g)
m.pedra("com_ferro", c + g @ np.array([0, 0, 0.04]), (0.09, 0.09, 0.05), giro=g, rugoso=0.03)
m.gravar("cavaleiro")

m = Corpo(4)
manto(m, "oss_pano_negro", 0.21, 0.40)
for lado, s in LADOS:
    manga(m, "oss_pano_negro", lado)
    h = m.em(lado + "Hand")
    for f in ("Index", "Middle", "Ring", "Pinky"):
        m.haste("oss_osso", h, m.P[lado + "Hand" + f + "2"], 0.016, 0.01, 4)
c = m.em("Head") + [0, 0.02, 0]
cranio(m, c, 0.95, "oss_osso", "com_runas")
m.torno("oss_pano", [(0.23, -0.34), (0.2, -0.05), (0.17, 0.12), (0.10, 0.23), (0, 0.27)], 9, c + [0, 0, -0.06], tampa=False, chao=0.5)
m.gravar("carpideira")

m = Corpo(5)
manto(m, "oss_pano", 0.24, 0.52, 0.3)
q = m.em("Hips"); m.torno("for_latao", [(0.25, 0), (0.25, 0.07)], 10, q, achata=0.85, tampa=False)
for k in range(5):
    m.em("Hips"); a = math.tau * k / 5 + 0.3
    cranio(m, q + [math.sin(a) * 0.27, -0.14, math.cos(a) * 0.24], 0.7, "oss_osso", giro=rot(y=math.degrees(a)))
P = m.em("Spine2"); n = m.P["Neck"]
m.torno("oss_femures", [(0.27, -0.02), (0.30, 0.1), (0.16, 0.16)], 9, P, achata=0.8, tampa=False)
for lado, s in LADOS:
    manga(m, "oss_pano", lado, 0.09, 0.19)
    h = m.em(lado + "Hand")
    for f in ("Index", "Middle", "Ring", "Pinky"):
        m.haste("oss_osso", h, m.P[lado + "Hand" + f + "3"], 0.018, 0.008, 4)
    a = m.em(lado + "Shoulder")
    for i in range(3):
        o = a + [s * (0.05 + 0.07 * i), 0.10 - 0.02 * i, -0.01]
        m.haste("oss_cera", o, o + [0, 0.12 + 0.03 * (i % 2), 0], 0.024, 0.02, 5)
        m.haste("for_brasa", o + [0, 0.13 + 0.03 * (i % 2), 0], o + [0, 0.20 + 0.03 * (i % 2), 0], 0.018, 0.0, 4)
c = m.em("Head") + [0, 0.02, 0]
cranio(m, c, 1.12, "oss_osso", "for_brasa")
m.torno("oss_pano_negro", [(0.22, -0.28), (0.19, 0.0), (0.18, 0.13)], 9, c + [0, 0, -0.07], tampa=False, chao=0.5)
for i in range(9):   # coroa de fêmures
    a = math.tau * i / 9
    o = c + [math.sin(a) * 0.13, 0.17, math.cos(a) * 0.13 - 0.02]
    m.haste("oss_osso", o, o + [math.sin(a) * 0.09, 0.27 + 0.07 * (i % 2), math.cos(a) * 0.09], 0.026, 0.02, 5, meio=0.013)
m.torno("for_latao", [(0.155, 0.15), (0.165, 0.2)], 10, c + [0, 0, -0.02], tampa=False)
m.gravar("prioresa")

# ------------------------------------------------------------------ Fornalhas

def queimado(m, pele="bic_carvao", quente="for_carvao", gordo=1.0, cabeca=True, olhos="for_brasa"):
    q = m.em("Hips")
    m.pedra(pele, q + [0, 0, 0], (0.17 * gordo, 0.13, 0.12 * gordo), rugoso=0.12)
    m.em("Spine"); m.pedra(quente, m.P["Spine1"], (0.15 * gordo, 0.17, 0.115 * gordo), rugoso=0.12)
    m.em("Spine2"); m.pedra(pele, m.P["Spine2"] + [0, 0.04, 0], (0.215 * gordo, 0.18, 0.14 * gordo), rugoso=0.12)
    m.haste(pele, m.P["Neck"] - [0, 0.04, 0], m.P["Head"], 0.07 * gordo, 0.06, 6)
    for lado, s in LADOS:
        m.em(lado + "Arm"); m.pedra(pele, m.P[lado + "Arm"], 0.085 * gordo, rugoso=0.12, detalhe=0)
        membro(m, lado + "Arm", lado + "ForeArm", 0.075 * gordo, mat=pele, lados=6, r1=0.055 * gordo)
        membro(m, lado + "ForeArm", lado + "Hand", 0.062 * gordo, mat=quente, lados=6, r1=0.045 * gordo)
        h = m.em(lado + "Hand"); m.pedra(pele, (h + m.P[lado + "HandMiddle1"]) / 2, (0.05, 0.075, 0.05), rugoso=0.1, detalhe=0)
        for f in ("Index", "Middle", "Ring", "Pinky"):
            m.haste(pele, m.P[lado + "Hand" + f + "1"], m.P[lado + "Hand" + f + "3"], 0.018, 0.008, 4)
        membro(m, lado + "UpLeg", lado + "Leg", 0.10 * gordo, mat=pele, lados=6, r1=0.066 * gordo)
        membro(m, lado + "Leg", lado + "Foot", 0.07 * gordo, mat=quente, lados=6, r1=0.048 * gordo)
        f = m.em(lado + "Foot"); t = m.P[lado + "ToeBase"]
        m.haste(pele, f - [0, 0.01, 0.03], t + [0, 0.035, 0.08], 0.055, 0.045, 5)
    if cabeca:
        c = m.em("Head") + [0, 0.1, 0]
        m.pedra(pele, c, (0.105, 0.135, 0.12), rugoso=0.1)
        for s in (-1, 1): m.caixa(olhos, c + [s * 0.042, 0.015, 0.1], (0.036, 0.024, 0.03))
        m.caixa(olhos, c + [0, -0.065, 0.095], (0.07, 0.03, 0.03))

m = Corpo(6); queimado(m); m.gravar("fuligem")

m = Corpo(7)
def rocha(osso, c, r, mat="for_carvao", **k):
    m.em(osso); m.pedra(mat, c, r, rugoso=0.22, detalhe=k.get("d", 1), cor=(0.95,) * 3)
q = m.P["Hips"]
rocha("Hips", q, (0.25, 0.2, 0.2)); rocha("Spine1", m.P["Spine1"], (0.2, 0.18, 0.17), "for_brasa")
rocha("Spine2", m.P["Spine2"] + [0, 0.05, -0.02], (0.38, 0.28, 0.26))
rocha("Head", m.P["Head"] + [0, 0.05, 0.05], (0.13, 0.13, 0.14))
for s in (-1, 1): m.caixa("for_brasa", m.P["Head"] + [s * 0.05, 0.07, 0.17], (0.05, 0.03, 0.04))
for lado, s in LADOS:
    a, b, h = (m.P[lado + x] for x in ("Arm", "ForeArm", "Hand"))
    rocha(lado + "Arm", a + [s * 0.04, 0.05, 0], (0.2, 0.19, 0.19)); rocha(lado + "Arm", (a + b) / 2, (0.11, 0.13, 0.11), "for_brasa", d=0)
    rocha(lado + "ForeArm", (b + h) / 2, (0.15, 0.17, 0.15)); rocha(lado + "Hand", h + (h - b) * 0.35, (0.16, 0.16, 0.16), "for_carvao")
    a, b, h = (m.P[lado + x] for x in ("UpLeg", "Leg", "Foot"))
    rocha(lado + "UpLeg", (a + b) / 2, (0.15, 0.25, 0.15)); rocha(lado + "Leg", b, (0.10, 0.1, 0.1), "for_brasa", d=0)
    rocha(lado + "Leg", (b + h) / 2, (0.13, 0.21, 0.13)); rocha(lado + "Foot", h + [0, 0.02, 0.06], (0.13, 0.08, 0.2))
m.gravar("fundido")

def mascara(m, c, k=1.0):
    m.torno("for_ferro", [(0.13 * k, -0.12 * k), (0.15 * k, 0.05 * k), (0.12 * k, 0.2 * k), (0.05 * k, 0.25 * k)], 8, c, tampa=True, chao=0.8)
    m.caixa("for_ferro", np.asarray(c) + [0, 0.0, 0.12 * k], (0.2 * k, 0.27 * k, 0.06 * k), afina=0.9)
    m.caixa("for_brasa", np.asarray(c) + [0, 0.055 * k, 0.153 * k], (0.15 * k, 0.026 * k, 0.012 * k))
    for i in range(3): m.caixa("for_brasa", np.asarray(c) + [(i - 1) * 0.04 * k, -0.06 * k, 0.153 * k], (0.014 * k, 0.07 * k, 0.012 * k))

m = Corpo(8)
queimado(m, "com_couro", "bic_carvao", 1.25, cabeca=False)
mascara(m, m.em("Head") + [0, 0.08, 0])
q = m.em("Hips"); m.caixa("com_couro", q + [0, -0.18, 0.17], (0.4, 0.62, 0.02), cor=(1.3,) * 3, torto=0.015)
P = m.em("Spine2"); m.caixa("com_couro", P + [0, -0.06, 0.18], (0.34, 0.42, 0.03), cor=(1.3,) * 3)
for lado, s in LADOS:
    a, b = m.em(lado + "ForeArm"), m.P[lado + "Hand"]
    m.haste("for_ferro", a + (b - a) * 0.3, b, 0.09, 0.075, 7)
m.gravar("ferreiro")

m = Corpo(9)
queimado(m, "bic_carvao", "for_carvao", 1.45, cabeca=False)
c = m.em("Head") + [0, 0.08, 0.02]
mascara(m, c, 1.15)
for s in (-1, 1):
    a = c + np.array([s * 0.13, 0.12, 0]); b = c + np.array([s * 0.33, 0.24, 0.05]); d = c + np.array([s * 0.36, 0.5, 0.12])
    m.haste("for_ferro", a, b, 0.06, 0.045, 6); m.haste("for_ferro", b, d, 0.045, 0.0, 6)
# A barriga é a boca da fornalha.
P = m.em("Spine1") + [0, 0.02, 0.02]
m.torno("for_ferro", [(0.27, -0.2), (0.31, -0.05), (0.31, 0.12), (0.26, 0.22)], 10, P, achata=0.86, tampa=False)
m.caixa("for_lava", P + [0, 0.01, 0.25], (0.36, 0.28, 0.05))
for x in (-0.14, -0.05, 0.05, 0.14): m.caixa("for_ferro", P + [x, 0.01, 0.285], (0.03, 0.32, 0.03))
for y in (-0.15, 0.17): m.caixa("for_ferro", P + [0, y, 0.275], (0.44, 0.05, 0.07))
P = m.em("Spine2")
for s in (-1, 1):
    a = P + np.array([s * 0.15, 0.0, -0.2])
    m.haste("for_chapa", a, a + [s * 0.05, 0.55, -0.08], 0.09, 0.075, 7); m.haste("for_brasa", a + [s * 0.05, 0.55, -0.08], a + [s * 0.05, 0.57, -0.08], 0.06, 0.06, 7)
for lado, s in LADOS:
    a = m.em(lado + "Arm"); m.pedra("for_ferro", a + [s * 0.03, 0.06, 0], (0.19, 0.15, 0.18), rugoso=0.06)
    for i in range(3): m.haste("for_ferro", a + [s * (0.03 + 0.06 * (i - 1)), 0.17, 0], a + [s * (0.05 + 0.10 * (i - 1)), 0.32, 0], 0.035, 0.0, 4)
    a, b = m.em(lado + "ForeArm"), m.P[lado + "Hand"]
    m.haste("for_chapa", a + (b - a) * 0.15, b, 0.125, 0.10, 8)
m.gravar("forneiro")

# ------------------------------------------------------------------ Bichos sem esqueleto (animados no jogo)

m = Malha(semente=1)
m.torno("bic_sangue", [(0.10, -0.2), (0.16, -0.02), (0.15, 0.10), (0.11, 0.16)], 8, (0, 0, 0), rot(x=90), achata=0.8, chao=0.8)
m.torno("bic_ventre", [(0.115, 0.15), (0.12, 0.18), (0.075, 0.19)], 8, (0, 0, 0), rot(x=90), achata=0.8, tampa=False)
m.torno("com_escuro", [(0.08, 0.165), (0.08, 0.17)], 8, (0, 0, 0), rot(x=90), achata=0.8)
for i in range(8):
    a = math.tau * i / 8
    m.haste("bic_dente", (math.cos(a) * 0.09, math.sin(a) * 0.075, 0.17), (math.cos(a) * 0.045, math.sin(a) * 0.035, 0.22), 0.016, 0.0, 3)
gravar_peca("sanguessuga_cabeca", m, LUZ, "bichos")
m = Malha(semente=2)
m.torno("bic_sangue", [(0.08, -0.13), (0.15, -0.05), (0.155, 0.05), (0.09, 0.13)], 8, (0, 0, 0), rot(x=90), achata=0.75)
m.caixa("bic_ventre", (0, -0.085, 0), (0.14, 0.05, 0.2))
gravar_peca("sanguessuga_gomo", m, LUZ, "bichos")
m = Malha(semente=3)
m.pedra("for_lava", (0, 0, 0), 0.16, rugoso=0.12)
cranio(m, (0, -0.06, 0.03), 1.45, "bic_carvao", "for_brasa")
gravar_peca("brasa_nucleo", m, LUZ, "bichos")
m = Malha(semente=4)
m.pedra("for_carvao", (0, 0, 0), (0.05, 0.09, 0.05), rugoso=0.3, detalhe=0)
gravar_peca("brasa_caco", m, LUZ, "bichos")
m = Malha(semente=5)
m.haste("oss_osso", (0, 0, -0.18), (0, 0, 0.16), 0.045, 0.045, 5, meio=0.022)
gravar_peca("osso_voador", m, LUZ, "bichos")
print("bichos prontos")
