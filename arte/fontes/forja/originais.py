"""Os cinco monstros das Cisternas, esculpidos por cima do esqueleto e das
animações que cada um já tinha (base/<nome>.glb). A cabeça é uma peça à parte,
com textura própria, para o rosto ter detalhe.

python3 originais.py            faz todos
python3 originais.py afogado    faz só um
"""
import math
import sys

import numpy as np

from bichos import COURO, DENTE, FERRO, FERRO_PRETO, FUNDO, LATAO, MADEIRA, OSSO, PO, Corpo, pano
from criaturas import LADOS, esqueleto_vazio
from escultor import Escultura, _amostra, liso, mistura, rgb, tinta
from malha import RAIZ, eixo, rot

DESTINO = RAIZ / "jogo/assets/originais"
V = np.array
TODOS = {}


def monstro(nome):
    def deco(f):
        TODOS[nome] = f
        return f
    return deco


def suave(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


class Monstro(Corpo):
    def __init__(self, nome, rugas=0.0):
        self.glb, self.P, J = esqueleto_vazio(nome)
        Escultura.__init__(self, J, rugas)
        self.nome = nome
        self.saiotes = {}     # material -> até onde (y) o pano ainda é só do quadril

    def solta(self):
        """Peça que também segue vários ossos, mas não gruda no corpo (mãos perto da roupa)."""
        p = self.peca("Hips"); p.P = self.P
        def em(osso):
            p.osso = self.ossos[osso]
            return self.P[osso]
        p.em = em
        p.disco = lambda *a, **o: Monstro.disco(p, *a, **o)
        return p

    def disco(self, m, a, b, ra, rb=None, k=0.002, tira=False):
        """Peça torneada de pontas retas: aro, tampa, cano curto."""
        antes, self.chato = self.chato, 9.0
        self.cone(m, a, b, ra, rb, k, tira=tira)
        self.chato = antes

    def cabeca(self, rugas=0.0):
        """Peça da cabeça; devolve a peça e o ponto do osso."""
        p = self.peca("Head")
        p.rugas = rugas
        return p, self.P["Head"]

    def pesar(self, maciez):
        w = super().pesar(maciez)
        if not self.saiotes:
            return w
        # Pano comprido: preso no quadril em cima, acompanha as coxas embaixo.
        P, J = self.P, self.ossos
        _, dono = _amostra(self._M, self.V, self.rugas)
        mats = np.array(self.mats)[dono]
        for m, (alto, baixo, forca) in self.saiotes.items():
            q = mats == m
            v = self.V[q]
            k = suave(alto, baixo, v[:, 1]) * forca
            lx = suave(-0.10, 0.10, v[:, 0] - P["Hips"][0])
            z = np.zeros((q.sum(), w.shape[1]))
            z[:, J["Hips"]] = 1 - k
            z[:, J["LeftUpLeg"]] = k * lx
            z[:, J["RightUpLeg"]] = k * (1 - lx)
            w[q] = z
        return w

    def salvar(self, maciez=0.018):
        import bichos
        antes, bichos.DESTINO = bichos.DESTINO, DESTINO
        self.gravar(self.nome, maciez)
        bichos.DESTINO = antes
        print("    cabeça:", sum(len(p.F) for p in getattr(self, "pecas", [])))


def sobre(e, pontos, fora=0.004):
    """Leva pontos para a superfície do que já foi esculpido (cinta, corda, costura)."""
    M = V(e.M); p = V(pontos, float)
    for _ in range(14):
        d, _q = _amostra(M, p, 0.0)
        g = np.stack([_amostra(M, p + h, 0.0)[0] - _amostra(M, p - h, 0.0)[0] for h in np.eye(3) * 0.004], 1)
        g /= np.maximum(np.linalg.norm(g, axis=1, keepdims=True), 1e-9)
        p = p - g * np.clip(d - fora, -0.05, 0.05)[:, None] * 0.9
    return p, g


def linha(pontos, n):
    """Reparte uma linha quebrada em n pontos."""
    p = V(pontos, float); l = np.r_[0, np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=1))]
    return np.stack([np.interp(np.linspace(0, l[-1], n), l, p[:, i]) for i in range(3)], 1)


def cinta(e, m, pontos, larg=0.020, n=9, fora=0.004, achata=0.40, k=0.003, volta=False):
    """Tira chata colada no corpo, passando pelos pontos."""
    if volta: pontos = list(pontos) + [pontos[0]]
    p, g = sobre(e, linha(pontos, n), fora)
    if volta: p[-1] = p[0]
    antes, e.chato = e.chato, 0.0
    for i in range(n - 1): e.cone(m, p[i], p[i + 1], larg, larg, k, achata, g[i] + g[i + 1])
    e.chato = antes
    return p, g


# ------------------------------------------------------------------ músculos

def musculo(e, m, a, b, t0, t1, rl, rf, fora=(0, 0, 0), k=0.02):
    """Barriga de músculo ao longo de a-b, entre as frações t0 e t1."""
    a, b = V(a, float), V(b, float)
    g, n = eixo(a, b)
    e.bola(m, a + (b - a) * (t0 + t1) / 2 + fora, (rl, n * (t1 - t0) / 2, rf), g, k)


def braco(e, m, lado, s, ombro=0.066, bi=0.050, cot=0.038, ante=0.046, pulso=0.026, forca=1.0, k=0.022):
    P = e.P
    a, b, h = e.em(lado + "Arm"), P[lado + "ForeArm"], P[lado + "Hand"]
    e.cone(m, a, b, bi * 0.84, cot * 0.92, k * 1.4)
    musculo(e, m, a, b, -0.16, 0.42, ombro, ombro * 0.98, (s * ombro * 0.16, ombro * 0.12, 0), k * 1.5)
    musculo(e, m, a, b, 0.26, 0.92, bi * 0.72, bi * 0.62, (0, 0, bi * 0.46 * forca), k)
    musculo(e, m, a, b, 0.16, 0.84, bi * 0.78, bi * 0.62, (0, 0, -bi * 0.46 * forca), k)
    e.em(lado + "ForeArm")
    e.cone(m, b, h, cot * 0.94, pulso, k)
    musculo(e, m, b, h, -0.06, 0.62, ante, ante * 0.84, (0, 0, ante * 0.20 * forca), k)
    musculo(e, m, b, h, 0.02, 0.56, ante * 0.66, ante * 0.60, (0, -ante * 0.2, -ante * 0.42 * forca), k)
    e.bola(m, b + [s * 0.004, 0.0, -cot * 0.62], cot * 0.60, None, k * 0.6)


def perna(e, m, lado, s, coxa=0.090, joelho=0.052, pant=0.054, torn=0.034, forca=1.0, k=0.03):
    P = e.P
    a, b, h = e.em(lado + "UpLeg"), P[lado + "Leg"], P[lado + "Foot"]
    e.cone(m, a, b, coxa * 0.94, joelho, k * 1.2)
    musculo(e, m, a, b, 0.05, 0.92, coxa * 0.58, coxa * 0.52, (s * coxa * 0.22, 0, coxa * 0.42 * forca), k * 0.7)
    musculo(e, m, a, b, 0.30, 0.96, coxa * 0.44, coxa * 0.40, (-s * coxa * 0.28, 0, coxa * 0.40 * forca), k * 0.6)
    musculo(e, m, a, b, 0.08, 0.90, coxa * 0.70, coxa * 0.52, (0, 0, -coxa * 0.36 * forca), k * 0.8)
    e.em(lado + "Leg")
    e.bola(m, b + [0, 0.004, joelho * 0.50], (joelho * 0.76, joelho * 0.90, joelho * 0.58), None, k * 0.5)
    e.cone(m, b, h, joelho * 0.94, torn, k)
    musculo(e, m, b, h, 0.04, 0.60, pant, pant * 0.84, (0, 0, -pant * 0.52 * forca), k * 0.8)
    e.cone(m, b + (h - b) * 0.12 + [0, 0, joelho * 0.52], h + [0, 0, torn * 0.42], joelho * 0.30, torn * 0.45, k * 0.7)
    for x in (-1, 1): e.bola(m, h + [x * torn * 0.80, 0.012 - 0.006 * x * s, 0], torn * 0.46, None, k * 0.4)


def pe(e, m, lado, k=1.0, unha=None):
    P = e.P
    f, t = e.em(lado + "Foot"), P[lado + "ToeBase"]
    chao = max(0.0, min(f[1], t[1]))
    e.bola(m, V([f[0], chao + 0.036 * k, f[2] - 0.030 * k]), (0.034 * k, 0.038 * k, 0.044 * k), None, 0.02)
    e.cone(m, f, V([f[0], chao + 0.040 * k, f[2] - 0.022 * k]), 0.032 * k, 0.036 * k, 0.02)
    e.cone(m, f + [0, -0.004, 0.004], V([t[0], chao + 0.026 * k, t[2]]), 0.034 * k, 0.026 * k, 0.03, 1.3, (1, 0, 0))
    e.em(lado + "ToeBase")
    s = 1 if lado == "Left" else -1
    for i in range(5):      # o dedão fica do lado de dentro
        x = s * (i - 1.7) * 0.0185 * k
        r = (0.0165 if i == 0 else 0.0125) * k
        c = V([t[0] + x, chao + r, t[2]]); d = c + [x * 0.12, 0, (0.062 - 0.010 * i) * k]
        e.cone(m, c + [0, 0.008 * k, -0.02 * k], d, r, r * 0.88, 0.010)
        if unha: e.bola(unha, d + [0, r * 0.45, r * 0.55], (r * 0.62, r * 0.42, r * 0.66), None, 0.001)


def bota(e, m, sola, lado, k=1.0, cano=0.5, raio=0.062):
    """Bota de trabalho com sola, biqueira e cano."""
    P = e.P
    b, f, t = P[lado + "Leg"], e.em(lado + "Foot"), P[lado + "ToeBase"]
    chao = max(0.0, min(f[1], t[1])) + 0.004
    e.em(lado + "Leg"); alto = f + (b - f) * cano
    e.cone(m, f + [0, 0.0, -0.004], alto, raio * 0.80, raio, 0.012)
    e.cone(m, alto - (b - f) * 0.05, alto + (b - f) * 0.03, raio * 1.10, raio * 1.13, 0.006)
    for i in (0.25, 0.55): e.cone(m, f + (alto - f) * i, f + (alto - f) * (i + 0.05), raio * 0.92, raio * 0.94, 0.012)
    e.em(lado + "Foot")
    e.bola(m, V([f[0], chao + 0.050 * k, f[2] - 0.012]), (0.046 * k, 0.050 * k, 0.062 * k), None, 0.02)
    e.cone(m, f + [0, 0.0, 0.01], V([t[0], chao + 0.046 * k, t[2]]), 0.050 * k, 0.040 * k, 0.02, 1.18, (1, 0, 0))
    e.cone(sola, V([f[0], chao + 0.012 * k, f[2] - 0.020]), V([t[0], chao + 0.012 * k, t[2]]), 0.054 * k, 0.052 * k, 0.003, 0.30, (0, 1, 0))
    e.em(lado + "ToeBase")
    e.bola(m, V([t[0], chao + 0.040 * k, t[2] + 0.044 * k]), (0.050 * k, 0.038 * k, 0.064 * k), None, 0.02)
    e.cone(sola, V([t[0], chao + 0.012 * k, t[2]]), V([t[0], chao + 0.012 * k, t[2] + 0.056 * k]), 0.053 * k, 0.054 * k, 0.003, 0.30, (0, 1, 0))


def garra(e, m, unha, lado, r=0.013, palma=0.024, longa=0.06, k=0.010, aberta=1.0):
    """Mão de cinco dedos (com um osso por dedo) e unhas compridas."""
    P = e.P
    h = e.em(lado + "Hand")
    juntas = [P[lado + "Hand" + f + "1"] for f in ("Index", "Middle", "Ring", "Pinky")]
    meio = sum(juntas) / 4
    e.cone(m, h, h + (meio - h) * 0.55, palma * 0.95, palma, 0.016)
    for q in juntas: e.cone(m, h + (q - h) * 0.25, q, palma * 0.70, r * 1.18, 0.016)
    for f in ("Index", "Middle", "Ring", "Pinky", "Thumb"):
        n = lado + "Hand" + f
        u = r * (1.12 if f == "Thumb" else 0.90 if f == "Pinky" else 1.0)
        if f == "Thumb":
            e.em(lado + "Hand"); e.cone(m, h + (P[n + "1"] - h) * 0.3, P[n + "1"], palma * 0.72, u * 1.15, 0.016)
        p1, p2, p3 = P[n + "1"], P[n + "2"], P[n + "3"]
        e.em(n + "1"); e.bola(m, p1, u * 1.22, None, k * 0.6); e.cone(m, p1, p2, u * 0.92, u * 0.84, k)
        e.em(n + "2"); e.bola(m, p2, u * 1.12, None, k * 0.6); e.cone(m, p2, p3, u * 0.86, u * 0.80, k)
        d = (p3 - p2) / np.linalg.norm(p3 - p2)
        e.em(n + "3"); e.bola(m, p3, u * 1.02, None, k * 0.6); e.cone(m, p3, p3 + d * u * 1.9, u * 0.82, u * 0.74, k)
        o = p3 + d * u * 1.7
        cai = V([0, -0.35, 0.0]) + V([0, 0, 0.30])
        if longa: e.tubo(unha, [o, o + d * longa * 0.5, o + (d + cai * 0.45) * longa], [u * 0.66, u * 0.52, 0.0022], 0.002)


def rosto(e, c, k=1.0, pele="pele", g=None, boca=1.0, olho="olho", labio="labio", dente="dente", magro=0.0, orelha=True, nariz=1.0, queixo=1.0, torta=0.0, rasgada=False):
    """Cabeça de gente morta, de frente para +Z; `boca` abre a mandíbula."""
    g = np.eye(3) if g is None else g
    c = V(c, float)
    q = lambda x, y, z: c + g @ (V([x, y, z], float) * k)
    R = lambda *r: V(r) * k
    e.bola(pele, q(0, 0.128, -0.018), R(0.080, 0.088, 0.098), g, 0.0)
    e.bola(pele, q(0, 0.128, 0.034), R(0.068, 0.062, 0.058), g, 0.03 * k)            # testa
    e.bola(pele, q(0, 0.058, 0.030), R(0.058 - 0.008 * magro, 0.070, 0.056), g, 0.03 * k)
    e.cone(pele, q(0, 0.05, -0.045), q(0, -0.06, -0.055), 0.052 * k, 0.050 * k, 0.03 * k)
    for s in (-1, 1):
        e.cone(pele, q(s * 0.010, 0.108, 0.086), q(s * 0.058, 0.104, 0.060), 0.0145 * k, 0.012 * k, 0.014 * k)      # sobrancelha
        e.cone(pele, q(s * 0.060, 0.058, 0.044), q(s * 0.030, 0.046, 0.076), (0.013 + 0.002 * magro) * k, 0.011 * k, 0.014 * k)   # maçã
        e.cone(pele, q(s * 0.072, 0.062, 0.0), q(s * 0.060, 0.058, 0.044), 0.009 * k, 0.011 * k, 0.012 * k)
        if magro: e.bola("fundo2", q(s * 0.058, 0.012, 0.046), R(0.018, 0.028, 0.026) * magro, g, 0.016 * k, True)
        if orelha:
            e.bola(pele, q(s * 0.082, 0.072, -0.010), R(0.009, 0.026, 0.018), g @ rot(y=-s * 24), 0.008 * k)
            e.bola("fundo2", q(s * 0.092, 0.072, -0.002), R(0.008, 0.014, 0.009), g, 0.004 * k, True)
    e.tubo(pele, [q(0, 0.104, 0.086), q(0, 0.078, 0.100 + 0.004 * nariz), q(0, 0.056, 0.106 + 0.010 * nariz)], [0.0085 * k, 0.009 * k, 0.0125 * k * nariz], 0.010 * k)
    for s in (-1, 1): e.bola(pele, q(s * 0.012, 0.052, 0.100 + 0.004 * nariz), R(0.009, 0.008, 0.010), g, 0.007 * k)
    for s in (-1, 1):
        e.bola("fundo2", q(s * 0.0075, 0.045, 0.108 + 0.004 * nariz), R(0.0042, 0.006, 0.006), g, 0.002 * k, True)
        e.bola("fundo2", q(s * 0.034, 0.083, 0.090), R(0.0215, 0.0165, 0.022), g @ rot(z=-s * 10), 0.008 * k, True)
        e.bola(olho, q(s * 0.034, 0.083, 0.0685), 0.0158 * k, None, 0.0)
        e.tubo(pele, [q(s * 0.014, 0.088, 0.0815), q(s * 0.034, 0.0975, 0.0855), q(s * 0.054, 0.088, 0.072)], [0.0055 * k, 0.0068 * k, 0.0055 * k], 0.004 * k)      # pálpebras
        e.tubo(pele, [q(s * 0.014, 0.080, 0.0815), q(s * 0.034, 0.0675, 0.0845), q(s * 0.054, 0.079, 0.071)], [0.0050 * k, 0.0062 * k, 0.0050 * k], 0.006 * k)
    # Mandíbula: gira perto da orelha.
    m = g @ rot(x=boca * 24, z=torta * 10)
    w = lambda x, y, z: q(torta * 0.006, 0.040, -0.004) + m @ (V([x, y, z], float) * k)
    for s in (-1, 1):
        e.cone(pele, w(s * 0.062, 0.0, 0.002), w(s * 0.054, -0.058, 0.014), 0.0150 * k, 0.0145 * k, 0.022 * k)
        e.cone(pele, w(s * 0.054, -0.058, 0.014), w(s * 0.020, -0.076, 0.080), 0.0145 * k, 0.0155 * k * queixo, 0.018 * k)
        # Bochecha esticada entre a maçã e o queixo.
        if not rasgada: e.cone(pele, q(s * 0.056, 0.040, 0.044), w(s * 0.046, -0.050, 0.040), 0.0095 * k, 0.0105 * k, 0.014 * k)
    e.cone(pele, w(-0.018, -0.078, 0.082), w(0.018, -0.078, 0.082), 0.0175 * k * queixo, 0.0175 * k * queixo, 0.014 * k)
    e.bola(pele, w(0, -0.066, 0.036), R(0.046, 0.018, 0.046), m, 0.016 * k)
    # Vão da boca, gengiva, dentes, língua e lábios.
    fundo = (q(0, 0.022, 0.085) + w(0, -0.052, 0.085)) / 2
    alto = np.linalg.norm(q(0, 0.022, 0.085) - w(0, -0.052, 0.085)) / 2
    e.bola("goela", fundo - g @ R(0, 0, 0.018), (0.034 * k, max(alto, 0.006 * k), 0.050 * k), g, 0.004 * k, True)
    e.tubo(labio, [q(-0.035, 0.012, 0.066), q(-0.019, 0.024, 0.083), q(0, 0.0265, 0.088), q(0.019, 0.024, 0.083), q(0.035, 0.012, 0.066)], [0.0046 * k, 0.0058 * k, 0.0062 * k, 0.0058 * k, 0.0046 * k], 0.006 * k)
    e.tubo(labio, [w(-0.034, -0.038, 0.064), w(-0.019, -0.054, 0.086), w(0, -0.0565, 0.091), w(0.019, -0.054, 0.086), w(0.034, -0.038, 0.064)], [0.0050 * k, 0.0068 * k, 0.0074 * k, 0.0068 * k, 0.0050 * k], 0.006 * k)
    if rasgada:      # bochechas rasgadas até a orelha: carne viva, fiapos e os dentes de trás
        for s in (-1, 1):
            e.bola("goela", (q(s * 0.060, 0.024, 0.040) + w(s * 0.052, -0.040, 0.040)) / 2, (0.026 * k, max(alto * 0.80, 0.01), 0.040 * k), g, 0.004 * k, True)
            e.tubo(labio, [q(s * 0.035, 0.012, 0.066), q(s * 0.054, 0.024, 0.044), q(s * 0.066, 0.022, 0.014)], [0.0040 * k, 0.0046 * k, 0.0036 * k], 0.005 * k)
            e.tubo(labio, [w(s * 0.034, -0.038, 0.064), w(s * 0.049, -0.040, 0.040), w(s * 0.060, -0.014, 0.012)], [0.0040 * k, 0.0046 * k, 0.0036 * k], 0.005 * k)
            for i in range(4):
                z = 0.056 - 0.012 * i; x = s * (0.036 + 0.0045 * i)
                e.cone(dente, q(x, 0.022, z), q(x, 0.002, z + 0.002), 0.0048 * k, 0.0022 * k, 0.001); e.cone(dente, w(x * 0.95, -0.050, z), w(x * 0.95, -0.026, z + 0.002), 0.0048 * k, 0.0022 * k, 0.001)
            for i in range(2): e.tubo(labio, [q(s * (0.050 + 0.008 * i), 0.026, 0.046 - 0.020 * i), (q(s * 0.055, 0.02, 0.040 - 0.018 * i) + w(s * 0.052, -0.040, 0.046 - 0.018 * i)) / 2, w(s * (0.047 + 0.006 * i), -0.042, 0.040 - 0.016 * i)], [0.0042 * k, 0.0022 * k, 0.0042 * k], 0.003 * k)
    if boca > 0.3: e.bola("lingua", w(0, -0.050, 0.052), R(0.021, 0.010, 0.036), m, 0.004 * k)
    for i in range(8):
        x = (i - 3.5) * 0.0082
        z = 0.0800 - abs(i - 3.5) ** 2 * 0.0014
        falta = (i * 7 + int(c[1] * 100)) % 5 == 0
        if not falta: e.caixa(dente, q(x, 0.0125, z), R(0.0070, 0.015, 0.007), g, 0.002 * k, 0.0, 0.9)
        if (i * 3 + 1) % 7: e.caixa(dente, w(x, -0.0435, z + 0.002), R(0.0068, 0.014, 0.007), m, 0.002 * k, 0.0)
    return q, w


# ------------------------------------------------------------------ tintas

def pele(base, escuro, claro, veia, livor, semente=1, veias=0.55, brilho=0.35, poro=0.10):
    """Pele morta: nuvens, veias por baixo, sangue parado nas partes de baixo, brilho de molhado."""
    b, es, cl, ve, li = (rgb(c) for c in (base, escuro, claro, veia, livor))
    def f(t):
        a = t.ruido(6, 4, semente)
        c = np.broadcast_to(b, (len(t.p), 3))
        c = mistura(c, es, np.clip(-a * 1.8, 0, 1) * 0.75)
        c = mistura(c, cl, np.clip(a * 1.8, 0, 1) * 0.65)
        m = t.ruido(4.2, 3, semente + 3)
        c = mistura(c, li, np.clip((m - 0.02) * 3.2, 0, 1) * 0.62)
        r1 = np.abs(t.ruido(9, 3, semente + 5)); r2 = np.abs(t.ruido(19, 2, semente + 7))
        v = np.clip(1 - r1 / 0.030, 0, 1) + 0.6 * np.clip(1 - r2 / 0.040, 0, 1)
        c = mistura(c, ve, np.clip(v, 0, 1) * veias * np.clip(0.55 + t.ruido(3, 2, semente + 8) * 1.8, 0, 1))
        c = mistura(c, es * 0.45, (1 - t.ao) ** 1.5 * 0.95)
        c = mistura(c, cl * 1.15, np.clip(t.quina, 0, 1) ** 1.4 * brilho)
        # Molhado: riscos claros virados para cima e escorridos.
        g = t.esticado(26, (1, 0.14, 1), 2, semente + 11)
        c = mistura(c, np.clip(cl * 1.35, 0, 1), np.clip((g - 0.34) * 5, 0, 1) * brilho * 0.55 * np.clip(0.4 + t.n[:, 1], 0, 1))
        return c * (1 + poro * t.ruido(70, 2, semente + 2) + poro * 0.8 * t.ruido(150, 1, semente + 6))[:, None]
    return f


def lona(base, escuro, claro, semente=1, lama="2a2417", remendo=None):
    """Pano grosso de trabalho: trama, desbotado nas dobras altas, barra encharcada."""
    f = pano(base, escuro, claro, (lama, 5, 0.06, 0.65), semente)
    b, cl = rgb(escuro), rgb(claro)
    def g(t):
        c = f(t)
        tr = np.sin(t.p[:, 1] * 620) * np.sin((t.p[:, 0] + t.p[:, 2]) * 620)
        c = c * (1 + 0.07 * tr)[:, None]
        d = t.esticado(11, (1, 0.35, 1), 3, semente + 21)
        c = mistura(c, cl, np.clip((d - 0.12) * 3, 0, 1) * 0.35 * t.ao)
        return mistura(c, b * 0.7, np.clip((-d - 0.15) * 3, 0, 1) * 0.55)
    return g


ALGA = tinta("34451f", "10180a", "64783a", ("2b2412", 14, 0.02, 0.7), 16, 0.9, 0.16, (55, (1, 0.12, 1), 0.36), 23, gasto=0.45, sujo=1.1)
CASCO = tinta("65685c", "24271f", "95967f", ("34432a", 24, 0.02, 0.7), 22, 0.8, 0.14, None, 25, gasto=0.5, sujo=1.1)
UNHA = tinta("6b5c3e", "241a0e", "b7a679", None, 30, 0.7, 0.1, (60, (1, 0.2, 1), 0.2), 26, gasto=0.7, sujo=1.0)
CORDA = tinta("6b5836", "2a1f10", "988255", ("2c2413", 12, 0.04, 0.6), 20, 0.7, 0.14, (90, (1, 1, 1), 0.40), 27, gasto=0.4, sujo=1.2)
SOLA = tinta("241c16", "0c0907", "4a3c30", None, 14, 0.6, 0.12, None, 28, gasto=0.8, sujo=1.0)
GOELA = tinta("3a1214", "120405", "6b2526", None, 20, 0.6, 0.1, None, 29, gasto=0.3, sujo=1.0)
LABIO = tinta("5d4a48", "2a1b1c", "8d716a", None, 24, 0.7, 0.12, None, 30, gasto=0.5, sujo=1.0)
LINGUA = tinta("5b2a33", "2a0f16", "94545a", None, 24, 0.6, 0.12, None, 31, gasto=0.5, sujo=0.9)
COMUM = {"dente": tinta("b9a873", "5e4a26", "ded2a2", None, 40, 0.8, 0.08, None, 32, gasto=0.7, sujo=1.0), "fundo": FUNDO, "fundo2": liso("140d0b"), "goela": GOELA, "labio": LABIO, "lingua": LINGUA, "alga": ALGA, "casco": CASCO, "unha": UNHA,
         "corda": CORDA, "sola": SOLA, "ferro": tinta("5c5e5d", "242526", "8f918c", ("64351b", 9, 0.06, 0.75), 13, 0.6, 0.12, (60, (1, 0.12, 1), 0.10), 3, gasto=0.50, sujo=1.0, pinga=("40200f", 16, 0.20, 0.6)), "preto": FERRO_PRETO, "latao": LATAO, "couro": COURO, "madeira": MADEIRA, "osso": OSSO}
TIRA = tinta("4a3220", "1c1009", "75543a", ("20160d", 14, 0.06, 0.6), 18, 0.7, 0.12, None, 33, gasto=0.35, sujo=1.0)
COMUM["tira"] = TIRA
LODO = V([0.10, 0.11, 0.08])


def leitoso(cor="cfd6c4", borda="5c6a5c", k=1.0):
    """Olho coberto por uma névoa: quase sem pupila."""
    a, b = rgb(cor), rgb(borda)
    def f(t):
        z = np.clip((t.n[:, 2] - 0.55) / 0.42, 0, 1)
        c = mistura(np.broadcast_to(b, (len(t.p), 3)), a, z ** 0.8)
        return mistura(c, b * 0.8, np.clip((t.n[:, 2] - 0.975) * 60, 0, 1) * 0.55) * k
    return f


def apaga(e, k):
    """Baixa o brilho do que acende (olho embaçado não é lanterna)."""
    if e.luz is not None:
        e.luz = (e.luz * k).astype(np.uint8)


def fios(e, m, r, base, n, comp, larg=0.011, raio=0.03, para=(0, 0, 0), k=0.006, folha=0.5):
    """Tufo de alga: fitas que caem do ponto `base`, cada uma do seu tamanho."""
    for i in range(n):
        o = V(base) + V([r.uniform(-1, 1) * raio, r.uniform(-0.4, 0.4) * raio, r.uniform(-1, 1) * raio])
        l = comp * r.uniform(0.55, 1.0); dx, dz = r.uniform(-0.12, 0.12, 2) * l
        p = [o, o + V([dx * 0.3, -l * 0.35, dz * 0.3]) + V(para) * 0.4, o + V([dx, -l * 0.7, dz]) + V(para) * 0.8, o + V([dx * 0.6, -l, dz * 1.2]) + V(para)]
        a = r.uniform(0, math.pi)
        e.tubo(m, p, [larg, larg * 0.95, larg * 0.8, larg * 0.25], k, achata=folha, eixo_achata=(math.sin(a), 0, math.cos(a)))


def cracas(e, m, r, centros, raio=0.014, olha=(0, 0, 0)):
    for c, n in centros:
        n = V(n, float); n /= np.linalg.norm(n); q = raio * r.uniform(0.7, 1.35)
        c = V(c, float)
        e.cone(m, c - n * q * 0.3, c + n * q * 0.9, q, q * 0.62, 0.003); e.cone("fundo", c + n * q * 0.55, c + n * q * 1.8, q * 0.36, q * 0.42, 0.001, tira=True)


# ------------------------------------------------------------------ afogado

def farrapo(e, m, p, d, fora, r, larg, comp, k=0.016):
    """Barra rasgada: pontas de pano de comprimentos diferentes."""
    for i in range(len(p)):
        l = comp * r.uniform(0.35, 1.0)
        e.cone(m, p[i] - d * larg * 0.5, p[i] + d * l + fora[i] * l * 0.12, larg, larg * 0.22, k, 0.42, fora[i])


def roda(c, d, raio, n, fase=0.0, esmaga=1.0):
    """Pontos em volta do eixo d, e para onde cada um olha."""
    c, d = V(c, float), V(d, float); g, _n = eixo((0, 0, 0), d)
    o = [g @ V([math.sin(t), 0, math.cos(t) * esmaga]) for t in np.linspace(0, math.tau, n, endpoint=False) + fase]
    return [c + x * raio for x in o], o


@monstro("afogado")
def _():
    e = Monstro("afogado", 0.0022)
    P, r = e.P, np.random.default_rng(12)
    q, a, b, c, n = P["Hips"], P["Spine"], P["Spine1"], P["Spine2"], P["Neck"]
    # Roupa de operário das cisternas: primeiro o pano, depois os rasgos, depois a pele.
    e.em("Hips"); e.bola("lona", q + [0, 0.0, 0.0], (0.186, 0.125, 0.146), None, 0.04)
    for lado, s in LADOS:
        o, j, f = P[lado + "UpLeg"], P[lado + "Leg"], P[lado + "Foot"]
        d = (j - o) / np.linalg.norm(j - o)
        e.em(lado + "UpLeg"); e.cone("lona", o + [0, 0.02, 0], j, 0.124, 0.092, 0.05)
        for i, y in enumerate((0.18, 0.42, 0.72, 0.95)):      # dobras tortas, só na frente ou só atrás
            z = 1 if i % 2 else -1; m0 = o + (j - o) * y; l = 0.112 - 0.022 * y
            e.tubo("lona", [m0 + V([math.sin(t) * l, 0.05 * t * s, math.cos(t) * l * z]) for t in np.linspace(-1.0, 1.2, 5)], [0.006, 0.013, 0.015, 0.012, 0.005], 0.035)
        e.em(lado + "Leg"); d = (f - j) / np.linalg.norm(f - j)
        fim = 0.66 if s > 0 else 0.18
        e.cone("lona", j, j + (f - j) * fim, 0.092, 0.088 if s > 0 else 0.096, 0.03)
        m0 = j + (f - j) * fim
        farrapo(e, "lona", *(lambda x: (x[0], d, x[1]))(roda(m0, d, 0.076, 9)), r, 0.026, 0.15 if s < 0 else 0.10)
        e.cone("avesso", m0 - d * 0.02, m0 + d * 0.22, 0.066, 0.088, 0.004, tira=True)
    # Camisa: sobra a metade esquerda, rasgada na barriga e nas costas.
    e.em("Spine2")
    e.bola("camisa", c + [0.02, 0.01, 0.0], (0.226, 0.160, 0.160), None, 0.04)
    e.em("Spine1"); e.bola("camisa", b + [0.015, -0.02, 0.03], (0.200, 0.190, 0.178), None, 0.05)
    e.em("LeftArm"); la, lb = P["LeftArm"], P["LeftForeArm"]; d = (lb - la) / np.linalg.norm(lb - la)
    e.cone("camisa", la - [0.05, 0, 0], la + (lb - la) * 0.60, 0.098, 0.086, 0.05)
    x, o = roda(la + (lb - la) * 0.60, d, 0.072, 8); farrapo(e, "camisa", x, d, o, r, 0.026, 0.11)
    e.cone("avesso", la + (lb - la) * 0.58, lb, 0.066, 0.086, 0.004, tira=True)
    e.em("Spine2"); e.bola("avesso", c + [-0.200, 0.0, 0.02], (0.190, 0.290, 0.34), rot(z=-20), 0.010, True)
    e.em("Spine1")
    e.bola("avesso", b + [-0.03, -0.09, 0.22], (0.130, 0.150, 0.150), rot(z=24), 0.008, True)
    e.bola("avesso", b + [0.10, -0.02, -0.20], (0.030, 0.085, 0.09), rot(z=-24), 0.006, True)
    e.bola("avesso", b + [0.055, 0.02, -0.20], (0.018, 0.060, 0.09), rot(z=-20), 0.006, True)
    # Corpo inchado de água.
    e.em("Hips"); e.bola("pele", q + [0, 0.01, 0], (0.158, 0.105, 0.112), None, 0.05)
    e.em("Spine"); e.bola("pele", a + [0, 0.03, 0.060], (0.186, 0.172, 0.170), None, 0.06)
    e.bola("pele", a + [0, -0.030, 0.118], (0.138, 0.098, 0.112), None, 0.05)
    e.bola("goela", a + [0, -0.005, 0.244], (0.010, 0.014, 0.020), None, 0.014, True)
    e.em("Spine1"); e.bola("pele", b + [0, 0.05, 0.015], (0.176, 0.150, 0.136), None, 0.06)
    e.em("Spine2"); e.bola("pele", c + [0, 0.015, 0.0], (0.194, 0.140, 0.136), None, 0.05)
    for lado, s in LADOS:
        e.em("Spine2")
        e.bola("pele", c + [s * 0.082, 0.004, 0.092], (0.082, 0.052, 0.034), rot(z=s * 12), 0.03)
        e.bola("pele", c + [s * 0.094, -0.01, -0.080], (0.082, 0.112, 0.048), rot(z=-s * 14), 0.03)
        for i in range(4):      # costelas por baixo da pele esticada
            y = c[1] - 0.050 - 0.038 * i
            e.tubo("pele", [V([s * math.sin(t) * 0.180, y - 0.035 * t / 3, c[2] + 0.010 - math.cos(t) * 0.140]) for t in np.linspace(1.0, 2.3, 5)], [0.012] * 5, 0.016)
        e.em(lado + "Shoulder")
        e.cone("pele", n + [s * 0.03, 0.005, -0.015], P[lado + "Arm"] + [0, 0.012, -0.01], 0.054, 0.060, 0.05)
        e.tubo("pele", [n + [s * 0.020, -0.040, 0.066], (P[lado + "Shoulder"] + P[lado + "Arm"]) / 2 + [0, 0.014, 0.048], P[lado + "Arm"] + [0, 0.018, 0.020]], [0.012, 0.010, 0.012], 0.024)
        braco(e, "pele", lado, s, 0.076, 0.062, 0.046, 0.057, 0.034, 0.85, 0.026)
        garra(e, "pele", "unha", lado, 0.0150, 0.030, 0.036)
        perna(e, "pele", lado, s, 0.098, 0.058, 0.068, 0.044, 0.9)
        # Bolsas de água no antebraço e pulso dobrado de tão mole.
        f, h = P[lado + "ForeArm"], P[lado + "Hand"]
        e.em(lado + "ForeArm"); e.bola("pele", f + (h - f) * 0.30 + [0, -0.032, 0], (0.078, 0.040, 0.042), rot(z=-s * 32), 0.03)
        for i in range(3): e.cone("pele", h + (f - h) * (0.04 + 0.08 * i), h + (f - h) * (0.055 + 0.08 * i), 0.037 + 0.002 * i, 0.037 + 0.002 * i, 0.010)
    pe(e, "pele", "Right", 1.12, "unha"); bota(e, "couro", "sola", "Left", 1.10, 0.36, 0.072)
    e.em("Neck"); e.cone("pele", n - [0, 0.05, 0], P["Head"] + [0, 0.045, -0.030], 0.070, 0.062, 0.04)
    for s in (-1, 1): e.cone("pele", n + [s * 0.016, -0.035, 0.070], P["Head"] + [s * 0.052, 0.03, -0.02], 0.012, 0.014, 0.018)
    # Suspensório, corda na cintura e nó.
    e.em("Spine2"); cinta(e, "tira", [a + [0.10, 0.02, 0.20], b + [0.105, 0.0, 0.19], c + [0.110, 0.02, 0.16], c + [0.105, 0.15, 0.0], c + [0.07, 0.0, -0.17], b + [0.02, -0.02, -0.17], a + [-0.03, 0.0, -0.15]], 0.019, 15, 0.003)
    e.em("Hips")
    for y, w in ((0.030, 0.0165), (0.062, 0.0150)): cinta(e, "corda", [q + V([math.sin(t) * 0.20, y - 0.020 * math.cos(t), math.cos(t) * 0.17]) for t in np.linspace(0, math.tau, 14, endpoint=False)], w, 23, 0.006, 0.9, volta=True)
    (o,), _g = sobre(e, [q + [-0.06, 0.035, 0.24]], 0.006)
    e.bola("corda", o, (0.032, 0.028, 0.024), None, 0.006)
    e.tubo("corda", [o, o + [-0.020, -0.08, 0.012], o + [-0.012, -0.22, -0.004]], [0.014, 0.013, 0.016], 0.004)
    e.tubo("corda", [o, o + [0.022, -0.07, 0.014], o + [0.012, -0.15, 0.004]], [0.013, 0.012, 0.015], 0.004)
    # Algas e cracas.
    e.em("Spine2")
    fios(e, "alga", r, P["RightArm"] + [0.05, 0.075, 0.02], 9, 0.34, 0.0125, 0.060, (-0.01, 0, 0.07))
    fios(e, "alga", r, c + [-0.05, 0.13, 0.09], 6, 0.26, 0.012, 0.06, (0, 0, 0.055)); fios(e, "alga", r, c + [-0.09, 0.12, -0.10], 7, 0.40, 0.013, 0.07, (0, 0, -0.045))
    e.em("Hips"); fios(e, "alga", r, q + [0.13, 0.03, 0.13], 6, 0.30, 0.012, 0.05, (0.015, 0, 0.02)); fios(e, "alga", r, q + [-0.12, 0.02, -0.13], 6, 0.34, 0.012, 0.05, (0, 0, -0.03))
    e.em("RightArm"); ra = P["RightArm"]
    x, g = sobre(e, [ra + V(o) for o in [(-0.02, 0.09, 0.035), (-0.055, 0.08, 0.045), (-0.045, 0.09, 0.008), (-0.09, 0.05, 0.025), (-0.075, 0.06, 0.06), (-0.02, 0.09, -0.02), (-0.06, 0.08, -0.03), (-0.11, 0.03, 0.0), (0.015, 0.09, 0.05), (-0.12, -0.01, 0.045)]], 0.0)
    cracas(e, "casco", r, list(zip(x, g)), 0.0165)
    e.em("RightForeArm"); f, h = P["RightForeArm"], P["RightHand"]
    cinta(e, "alga", [f + (h - f) * t + eixo(f, h)[0] @ V([math.sin(t * 17) * 0.06, 0, math.cos(t * 17) * 0.06]) for t in np.linspace(0.1, 0.80, 18)], 0.013, 18, 0.003, 0.5)
    # Cabeça: mandíbula caída, olhos leitosos, alga no lugar do cabelo.
    x, h = e.cabeca(0.0016)
    fq, fw = rosto(x, h + V([0, 0.0, 0.012]), 1.16, boca=1.45, magro=0.35, torta=0.8, nariz=0.9)
    x.cone("pele", h + [0, 0.02, -0.035], n + [0, 0.02, 0.0], 0.064, 0.056, 0.03)
    for s in (-1, 1): x.bola("pele", fw(s * 0.040, -0.074, 0.038), (0.032, 0.028, 0.038), None, 0.02)
    for i in range(26):      # mechas coladas no crânio, umas curtas, outras até o ombro
        t = (i / 25 - 0.5) * 4.7 + math.pi + r.uniform(-0.08, 0.08); w = r.uniform(0.006, 0.0125)
        alto = 0.150 + 0.010 * math.cos(t * 3)
        p0 = [fq(math.sin(t) * u, y, -0.020 + math.cos(t) * u * 1.15) for u, y in ((0.020, 0.218), (0.060, 0.200), (0.082, alto), (0.086, 0.105))]
        pt, _g = sobre(x, p0, w * 0.35); fim = pt[-1]
        l = r.choice([0.02, 0.05, 0.09, 0.17]) * r.uniform(0.7, 1.2)
        fora = V([math.sin(t), 0, math.cos(t)])
        x.tubo("alga", [*pt, fim + fora * 0.006 + V([r.uniform(-.015, .015), -l * 0.6, 0]), fim + fora * 0.004 + V([r.uniform(-.02, .02), -l, 0])], [w * 0.7, w, w, w * 0.95, w * 0.7, 0.002], 0.004, achata=0.6, eixo_achata=(math.sin(t), 0.2, math.cos(t)))
    for u, l in ((-0.052, 0.17), (-0.030, 0.07), (0.044, 0.11)):      # sobre a testa
        pt, _g = sobre(x, [fq(u * 0.6, 0.212, 0.02), fq(u, 0.175, 0.075), fq(u * 1.2, 0.130, 0.100)], 0.003)
        x.tubo("alga", [*pt, pt[-1] + V([u * 0.12, -l * 0.6, 0.004]), pt[-1] + V([u * 0.05, -l, -0.004])], [0.007, 0.009, 0.009, 0.007, 0.002], 0.002, achata=0.55)
    x.tubo("alga", [fw(0.010, -0.052, 0.06), fw(0.014, -0.066, 0.108), fw(0.016, -0.12, 0.106), fw(0.010, -0.19, 0.095)], [0.009, 0.010, 0.008, 0.002], 0.002, achata=0.5)
    pt, g = sobre(x, [fq(-0.08, 0.130, 0.045), fq(-0.085, 0.108, 0.030), fq(-0.07, 0.148, 0.055), fq(0.06, 0.17, 0.06), fq(-0.08, 0.035, 0.03)], 0.0)
    cracas(x, "casco", r, list(zip(pt, g)), 0.0115)
    t = {**COMUM, "pele": pele("7c8f70", "3f5240", "b0bd96", "2c4a4c", "56585a", 3), "lona": lona("4a5a5e", "1c2628", "7d8f92", 5), "camisa": lona("857d63", "39352a", "b5aa8c", 9, "3a3f22"), "avesso": lona("2e2a22", "14110d", "4a4436", 10), "olho": leitoso()}
    t["labio"] = tinta("4f5a50", "242c28", "84907c", None, 24, 0.7, 0.12, None, 30, gasto=0.5, sujo=1.0)
    x.esculpir(1700, 0.0036); x.pintar(t, 256, ("olho",)); apaga(x, 0.45)
    e.esculpir(5600, 0.0062); e.pintar(t, 512, (), LODO); e.salvar(0.016)


# ------------------------------------------------------------------ mãos de um osso só

def mao_fechada(e, m, lado, r=0.0125, palma=0.030, unha=None, longa=0.05, fecha=0.0, dorso=None):
    """Mão dos esqueletos que têm um dedo só: os quatro dedos seguem o Index.
    `fecha` curva os dedos para dentro (1 = punho em volta de um cabo)."""
    P = e.P; s = 1 if lado == "Left" else -1
    h, i1 = P[lado + "Hand"], P[lado + "HandIndex1"]
    d = (i1 - h) / np.linalg.norm(i1 - h)
    u = V([0, 0, 1.0]) - d * d[2]; u /= np.linalg.norm(u)      # para onde os dedos se abrem (frente)
    v = np.cross(d, u); v = v if v[0] * -s > 0 else -v          # para dentro, onde fica a palma
    comp = np.linalg.norm(i1 - h)
    e.em(lado + "Hand")
    centro = h + d * comp * 0.55
    e.bola(m, centro, (palma * 0.56, comp * 0.62, palma * 1.18), np.stack([v, d, u], 1), 0.018)
    if dorso: e.bola(dorso, centro - v * palma * 0.30, (palma * 0.50, comp * 0.52, palma * 1.16), np.stack([v, d, u], 1), 0.004)
    for i in range(4):
        x = (1.5 - i) * r * 2.05
        esc = (0.94, 1.0, 0.95, 0.80)[i]
        base = h + d * comp * (1.02 - 0.05 * abs(i - 1.2)) + u * x
        ang = [0.12 + fecha * 1.15, 0.42 + fecha * 2.55, 0.75 + fecha * 3.6]
        l = [0.046 * esc, 0.034 * esc, 0.026 * esc]
        p = [base]
        for w, a in zip(l, ang): p.append(p[-1] + (d * math.cos(a) + v * math.sin(a) + u * (x * 0.6 if not fecha else 0)) * w * r / 0.0125)
        e.em(lado + "HandIndex1"); e.bola(m, p[0], r * 1.18, None, 0.008); e.cone(m, p[0] - d * 0.02, p[1], r * 1.05, r, 0.008)
        e.em(lado + "HandIndex2"); e.bola(m, p[1], r * 1.08, None, 0.005); e.cone(m, p[1], p[2], r * 0.98, r * 0.92, 0.006)
        e.em(lado + "HandIndex3"); e.bola(m, p[2], r * 1.0, None, 0.004); e.cone(m, p[2], p[3], r * 0.92, r * 0.80, 0.005)
        if unha:
            f = (p[3] - p[2]) / np.linalg.norm(p[3] - p[2])
            e.cone(unha, p[2] + (p[3] - p[2]) * 0.35, p[3] + f * 0.004, r * 1.12, r * 0.98, 0.002)
            e.tubo(unha, [p[3], p[3] + f * longa * 0.5, p[3] + (f + v * 0.25) * longa], [r * 0.94, r * 0.66, 0.0024], 0.002)
    e.em(lado + "Hand")
    a0 = h + d * comp * 0.25 + u * palma * 0.8
    a1 = a0 + (d * 0.55 + u * 0.75 + v * 0.35) * 0.040 * r / 0.0125
    a2 = a1 + ((d * 0.9 + v * 0.45 + u * 0.25) if not fecha else (v * 0.95 + d * 0.35 - u * 0.15)) * 0.034 * r / 0.0125
    a3 = a2 + ((d * 0.95 + v * 0.35) if not fecha else (v * 0.75 - u * 0.75 + d * 0.1)) * 0.026 * r / 0.0125
    e.cone(m, a0, a1, r * 1.35, r * 1.12, 0.012); e.cone(m, a1, a2, r * 1.08, r, 0.006); e.cone(m, a2, a3, r * 0.98, r * 0.84, 0.005)
    if unha:
        f = (a3 - a2) / np.linalg.norm(a3 - a2); e.tubo(unha, [a2 + (a3 - a2) * 0.5, a3, a3 + f * longa * 0.7], [r * 1.06, r * 0.90, 0.0024], 0.002)


def corrente(e, m, p, olha, elo=0.034, fio=0.0058, k=0.001):
    """Elos ao longo dos pontos p: um deitado, um de pé."""
    for i in range(len(p) - 1):
        d = p[i + 1] - p[i]; n = np.linalg.norm(d); d = d / n; c = (p[i] + p[i + 1]) / 2
        o = V(olha[i]) - d * (V(olha[i]) @ d); o /= np.linalg.norm(o); l = np.cross(d, o)
        if i % 2: l = o
        h, w = n * 0.66, elo * 0.36
        a = [c + d * h + l * w * 0.4, c + d * h * 0.55 + l * w, c - d * h * 0.55 + l * w, c - d * h + l * w * 0.4, c - d * h - l * w * 0.4, c - d * h * 0.55 - l * w, c + d * h * 0.55 - l * w, c + d * h - l * w * 0.4]
        for j in range(8): e.cone(m, a[j], a[(j + 1) % 8], fio, fio, k)


def costura(e, m, p, g, larg=0.016, fio=0.0035, k=0.001):
    """Pontos de linha grossa atravessados num corte."""
    for i in range(len(p)):
        d = p[min(i + 1, len(p) - 1)] - p[max(0, i - 1)]; d /= np.linalg.norm(d); l = np.cross(d, g[i]); t = 0.25 * (-1) ** i
        x, _g = sobre(e, [p[i] + (l + d * t) * larg * v for v in (-1, -0.4, 0.4, 1)], fio * 0.5)
        e.tubo(m, list(x), [fio * 1.2, fio, fio, fio * 1.2], k)


def aba(e, m, dentro, base, alto, r0, r1, corte, dobras=8, amp=0.014, achata=0.84, fase=0.3, parede=0.022, curva=0.8):
    """Saia de couro oca; `corte` = (centro, tamanho, giro) das caixas que abrem a peça."""
    e.saia(m, base, alto, r0, r1, dobras, amp, achata, fase, curva)
    e.saia(dentro, V(base, float) - [0, 0.03, 0], alto * 0.97, r0 - parede, r1 - parede, dobras, amp, achata, fase, curva, 0.0, tira=True)
    for c, t, g in corte: e.caixa(dentro, c, t, g, 0.02, 0.006, tira=True)


# ------------------------------------------------------------------ carcereiro

def chave(e, m, o, d, l, frente, r=0.0095):
    """Chave antiga pendurada em o, apontando para d."""
    d = V(d, float); d /= np.linalg.norm(d); w = np.cross(d, frente); w /= np.linalg.norm(w)
    c = o + d * 0.030
    a = [c + (d * math.cos(t) + w * math.sin(t)) * 0.027 for t in np.linspace(0, math.tau, 9)]
    e.tubo(m, a, [r * 0.86] * 9, 0.002)
    e.cone(m, c + d * 0.026, c + d * l, r, r * 0.94, 0.003); e.cone(m, c + d * 0.045, c + d * 0.056, r * 1.6, r * 1.6, 0.002)
    for y, z in ((0.90, 0.036), (0.76, 0.030)): e.caixa(m, c + d * l * y + w * z * 0.5, (z, 0.017, 0.010), np.stack([w, d, np.cross(w, d)], 1), 0.002, 0.001)
    e.caixa(m, c + d * l * 0.83 + w * 0.030, (0.009, 0.036, 0.010), np.stack([w, d, np.cross(w, d)], 1), 0.002, 0.001)


@monstro("carcereiro")
def _():
    e = Monstro("carcereiro", 0.0014)
    P, r = e.P, np.random.default_rng(5)
    q, a, b, c, n, h = (P[o] for o in ("Hips", "Spine", "Spine1", "Spine2", "Neck", "Head"))
    # Avental de couro: peitilho e saia, abertos atrás.
    e.em("Hips"); aba(e, "abas", "avesso", q + [0, -0.70, 0.012], 0.74, 0.275, 0.196, [((0, 0.72, -0.30), (0.46, 0.95, 0.46), None), ((0.02, 0.40, 0.33), (0.022, 0.38, 0.36), rot(z=4))], 9, 0.020, 0.84)
    for i in range(7): x = (i - 3) * 0.085; e.cone("avesso", (x, q[1] - 0.72, 0.0), (x + 0.02, q[1] - 0.66 + 0.04 * (i % 3), 0.45), 0.034, 0.030, 0.012, tira=True)
    e.em("Spine"); e.bola("avental", a + [0, 0.0, 0.028], (0.206, 0.190, 0.172), None, 0.03)
    e.em("Spine1"); e.bola("avental", b + [0, 0.03, 0.035], (0.196, 0.180, 0.168), None, 0.04)
    e.em("Spine2"); e.bola("avental", c + [0, -0.03, 0.045], (0.176, 0.150, 0.150), None, 0.04)
    e.em("Spine2"); e.caixa("avesso", c + [0, 0.150, 0.10], (0.60, 0.16, 0.5), rot(x=-8), 0.03, 0.006, tira=True)
    for s in (-1, 1): e.caixa("avesso", c + [s * 0.225, 0.02, 0.05], (0.20, 0.32, 0.5), rot(z=s * 14), 0.03, 0.006, tira=True)
    e.em("Spine1"); e.caixa("avesso", b + [0, 0.02, -0.21], (0.6, 0.75, 0.32), None, 0.03, 0.006, tira=True)
    # Calça.
    e.em("Hips"); e.bola("calca", q + [0, -0.01, 0], (0.170, 0.110, 0.118), None, 0.05)
    for lado, s in LADOS:
        o, j, f = P[lado + "UpLeg"], P[lado + "Leg"], P[lado + "Foot"]
        e.em(lado + "UpLeg"); e.bola("calca", o + [0, 0.01, -0.03], (0.098, 0.13, 0.10), None, 0.05); e.cone("calca", o, j, 0.106, 0.078, 0.04)
        for i, y in enumerate((0.45, 0.80, 0.95)):
            z = 1 if i % 2 else -1; m0 = o + (j - o) * y; l = 0.092 - 0.018 * y
            e.tubo("calca", [m0 + V([math.sin(t) * l, 0.05 * t * s, math.cos(t) * l * z]) for t in np.linspace(-1.0, 1.2, 5)], [0.006, 0.012, 0.014, 0.011, 0.005], 0.03)
        e.em(lado + "Leg"); e.cone("calca", j, j + (f - j) * 0.62, 0.080, 0.078, 0.03)
        e.bola("calca", j + (f - j) * 0.56, (0.084, 0.030, 0.084), None, 0.02)
        bota(e, "bota", "sola", lado, 1.12, 0.46, 0.070)
        for y in (0.20, 0.40):
            m0 = f + (j - f) * y; e.em(lado + "Leg"); cinta(e, "tira", roda(m0, j - f, 0.10, 8)[0], 0.013, 11, 0.003, 0.5, volta=True); e.bola("ferro", m0 + [s * 0.03, 0, 0.074], (0.014, 0.015, 0.008), None, 0.001)
    # Tronco de carrasco.
    e.em("Spine"); e.bola("pele", a + [0, 0.02, 0.0], (0.160, 0.150, 0.125), None, 0.05)
    e.em("Spine1"); e.bola("pele", b + [0, 0.04, 0.0], (0.178, 0.150, 0.132), None, 0.05)
    e.em("Spine2"); e.bola("pele", c + [0, 0.02, -0.004], (0.202, 0.135, 0.138), None, 0.05)
    for lado, s in LADOS:
        e.em("Spine2")
        e.bola("pele", c + [s * 0.088, 0.030, 0.098], (0.090, 0.066, 0.046), rot(z=s * 14), 0.020)
        e.bola("pele", c + [s * 0.108, -0.02, -0.078], (0.086, 0.125, 0.055), rot(z=-s * 16), 0.03)
        e.bola("pele", c + [s * 0.070, 0.075, -0.098], (0.070, 0.055, 0.042), rot(z=s * 20), 0.025)
        e.em(lado + "Shoulder")
        e.cone("pele", n + [s * 0.035, 0.022, -0.02], P[lado + "Arm"] + [s * 0.01, 0.040, -0.01], 0.064, 0.062, 0.05)
        e.tubo("pele", [n + [s * 0.022, -0.030, 0.076], (P[lado + "Shoulder"] + P[lado + "Arm"]) / 2 + [s * 0.02, 0.022, 0.060], P[lado + "Arm"] + [s * 0.02, 0.030, 0.030]], [0.013, 0.011, 0.012], 0.022)
        braco(e, "pele", lado, s, 0.092, 0.074, 0.052, 0.068, 0.036, 1.15, 0.022)
    e.em("Neck"); e.cone("pele", n - [0, 0.05, 0], h + [0, 0.05, -0.02], 0.082, 0.072, 0.04)
    mao_fechada(e, "pele", "Left", 0.0145, 0.036, None)
    mao_fechada(e, "pele", "Right", 0.0145, 0.036, "ferro", 0.070)
    # Ombreira de couro com ilhoses no lado esquerdo e bracelete.
    o, j, m0 = P["LeftArm"], P["LeftForeArm"], P["LeftHand"]
    e.em("LeftArm")
    for i in range(3): e.bola("couro", o + (j - o) * (0.02 + 0.17 * i) + [0.022, 0.034 - 0.012 * i, 0], (0.108 - 0.010 * i, 0.072 - 0.006 * i, 0.112 - 0.010 * i), rot(z=-34), 0.003)
    for i in range(5): x, _g = sobre(e, [o + V([0.10, 0.05, -0.08 + 0.04 * i])], 0.001); e.bola("latao", x[0], 0.009, None, 0.001)
    e.em("LeftForeArm"); e.cone("couro", j + (m0 - j) * 0.30, j + (m0 - j) * 0.92, 0.072, 0.047, 0.003)
    for y in (0.38, 0.60, 0.82): m1 = j + (m0 - j) * y; cinta(e, "tira", roda(m1, m0 - j, 0.10, 8)[0], 0.010, 11, 0.002, 0.5, volta=True); e.bola("latao", m1 + [0.030, 0, 0.066 - 0.018 * y], (0.011, 0.013, 0.008), None, 0.001)
    # Cinto, tiras do avental, cutelo nas costas da cintura.
    e.em("Hips")
    cinta(e, "tira", [q + V([math.sin(t) * 0.25, 0.045 - 0.03 * math.cos(t), math.cos(t) * 0.22]) for t in np.linspace(0, math.tau, 14, endpoint=False)], 0.030, 23, 0.005, 0.40, volta=True)
    (o,), _g = sobre(e, [q + [0.0, 0.020, 0.30]], 0.006); e.caixa("ferro", o, (0.088, 0.078, 0.020), None, 0.012, 0.001); e.caixa("fundo", o + [0, 0, 0.012], (0.050, 0.042, 0.020), None, 0.006, 0.0, tira=True); e.cone("ferro", o + [-0.03, 0, 0.004], o + [0.03, 0, 0.004], 0.0065, 0.0065, 0.001)
    e.em("Spine2")
    for s in (-1, 1):
        p, _g = cinta(e, "tira", [c + [s * 0.105, 0.055, 0.17], n + [s * 0.115, 0.05, 0.03], n + [s * 0.10, -0.02, -0.12], c + [-s * 0.02, -0.06, -0.17], b + [-s * 0.13, -0.09, -0.13]], 0.019, 13, 0.003, 0.42)
        e.caixa("latao", p[0] + [0, -0.012, 0.004], (0.042, 0.036, 0.014), None, 0.006, 0.001)
    # Costuras e remendo do avental.
    e.em("Spine1"); p, g = sobre(e, linha([b + [0.06, 0.10, 0.25], b + [0.10, 0.02, 0.25], b + [0.09, -0.09, 0.25]], 7), 0.0); costura(e, "linha", p, g, 0.015, 0.0036)
    e.em("Hips"); p, g = sobre(e, linha([q + [-0.10, -0.12, 0.30], q + [-0.055, -0.20, 0.32], q + [-0.09, -0.31, 0.33]], 7), 0.0); costura(e, "linha", p, g, 0.016, 0.0038)
    # Capuz de saco: duas pontas, furos rasgados, boca costurada, corda no pescoço.
    x, _h = e.cabeca(0.0018)
    f = lambda u, v, w: h + V([u, v, w], float) * 1.10
    x.bola("saco", f(0, 0.110, 0.0), V([0.098, 0.128, 0.118]) * 1.1, None, 0.0)
    x.bola("saco", f(0, 0.035, 0.030), V([0.082, 0.085, 0.085]) * 1.1, None, 0.05)
    x.caixa("saco", f(0, 0.205, -0.008), V([0.150, 0.060, 0.110]) * 1.1, None, 0.03, 0.05)
    for s in (-1, 1): x.tubo("saco", [f(s * 0.055, 0.205, -0.01), f(s * 0.108, 0.255, -0.015), f(s * 0.140, 0.268, -0.022)], [0.045, 0.024, 0.008], 0.035, achata=0.6)
    x.cone("saco", f(0, 0.0, 0.0), f(0, -0.075, -0.005), 0.094, 0.082, 0.03)
    x.cone("saco", f(0, -0.085, -0.005), f(0, -0.150, 0.002), 0.086, 0.142, 0.010, 0.86)
    for i in range(9):      # dobras presas pela corda
        t = math.tau * i / 9 + 0.2; z = V([math.sin(t), 0, math.cos(t)])
        x.tubo("saco", [f(0, 0.045, 0.0) + z * 0.100, f(0, -0.04, 0.0) + z * 0.098, f(0, -0.085, 0) + z * 0.086, f(0, -0.155, 0) + z * r.uniform(0.135, 0.155)], [0.006, 0.013, 0.010, 0.016], 0.018)
    for i in range(12): t = math.tau * i / 12; z = V([math.sin(t), 0, math.cos(t)]); x.cone("saco", f(0, -0.140, 0) + z * 0.132, f(0, -0.150 - r.uniform(0.02, 0.055), 0) + z * 0.150, 0.026, 0.006, 0.012, 0.45, z)
    x.tubo("saco", [f(-0.05, 0.165, 0.09), f(0.0, 0.150, 0.112), f(0.055, 0.170, 0.085)], [0.008, 0.012, 0.008], 0.02)
    x.tubo("saco", [f(-0.012, 0.12, 0.110), f(0.0, 0.085, 0.124), f(0.006, 0.058, 0.120)], [0.010, 0.015, 0.017], 0.02)      # nariz por baixo do pano
    for s in (-1, 1): x.tubo("saco", [f(s * 0.075, 0.095, 0.070), f(s * 0.045, 0.045, 0.100), f(s * 0.055, 0.0, 0.085)], [0.008, 0.012, 0.008], 0.022)
    for s, g0, tam in ((-1, 10, 1.0), (1, -16, 1.25)):
        x.bola("fundo", f(s * 0.040, 0.105, 0.112), V([0.0235, 0.0185, 0.040]) * tam, rot(z=g0), 0.006, True)
        x.bola("olho", f(s * 0.040, 0.104, 0.0745), 0.0150, None, 0.0)
        for i in range(5): t = -0.9 + i * 0.45; x.cone("saco", f(s * 0.040, 0.105, 0.104) + V([math.sin(t) * 0.027, math.cos(t) * 0.021, 0]) * tam, f(s * 0.040, 0.105, 0.100) + V([math.sin(t) * 0.022, math.cos(t) * 0.004 - 0.004, 0]) * tam, 0.0050, 0.0016, 0.003)
    p, g = sobre(x, linha([f(-0.056, 0.012, 0.13), f(-0.02, 0.026, 0.14), f(0.02, 0.020, 0.14), f(0.060, 0.000, 0.13)], 6), 0.0)
    x.tubo("fundo", list(p), [0.0040] * 6, 0.002, tira=True); costura(x, "linha", p, g, 0.015, 0.0034)
    for y, w in ((-0.078, 0.0125), (-0.099, 0.0115)): cinta(x, "corda", roda(f(0, y, 0), (0, 1, 0), 0.14, 10)[0], w, 17, 0.004, 0.9, volta=True)
    x.tubo("corda", [f(0.03, -0.088, 0.100), f(0.045, -0.15, 0.135), f(0.050, -0.245, 0.150)], [0.013, 0.010, 0.013], 0.003); x.tubo("corda", [f(0.03, -0.088, 0.100), f(0.012, -0.14, 0.140), f(0.004, -0.200, 0.152)], [0.013, 0.010, 0.012], 0.003); x.bola("corda", f(0.03, -0.088, 0.104), (0.022, 0.020, 0.018), None, 0.004)
    # Molho de chaves no quadril.
    y = e.peca("Hips"); (o,), (g,) = sobre(e, [q + [0.17, 0.0, 0.28]], 0.026); o = o + V([0.0, -0.112, 0.0]); g = V([g[0], 0, g[2]]); g /= np.linalg.norm(g); l = np.cross([0, 1, 0], g)
    y.tubo("ferro", [o + (V([0, 1, 0]) * math.cos(t) + l * math.sin(t)) * 0.100 for t in np.linspace(0, math.tau, 19)], [0.0110] * 19, 0.001)
    y.cone("tira", o + [0, 0.125, 0] - g * 0.012, o + [0, 0.080, 0], 0.017, 0.017, 0.002, 0.45, g)
    for i in range(7):
        t = (i - 3) * 0.36; p0 = o + (V([0, -1, 0]) * math.cos(t) + l * math.sin(t)) * 0.094 + g * (0.014 * (-1) ** i)
        chave(y, ("latao", "ferro", "preto")[i % 3], p0, V([0, -1, 0]) + l * math.sin(t) * 0.55 + g * 0.10 * (-1) ** i, (0.165, 0.205, 0.180, 0.240, 0.165, 0.210, 0.155)[i], g, 0.0115)
    # Corrente enrolada no braço da garra, presa a uma algema.
    z = e.peca("RightForeArm"); j, m0 = P["RightForeArm"], P["RightHand"]; gx = eixo(j, m0)[0]; N = 34
    p, g = sobre(e, [j + (m0 - j) * (0.26 + 0.58 * i / (N - 1)) + gx @ V([math.sin(i * 0.70) * 0.09, 0, math.cos(i * 0.70) * 0.09]) for i in range(N)], 0.0050)
    corrente(z, "ferro", p, g, 0.036, 0.0062)
    z.cone("preto", j + (m0 - j) * 0.90, j + (m0 - j) * 0.99, 0.047, 0.047, 0.002); z.bola("ferro", j + (m0 - j) * 0.945 + [0, 0, 0.048], (0.014, 0.018, 0.014), None, 0.002)
    couro = tinta("4a2f1d", "1b0f08", "7d5636", ("230a07", 6, 0.04, 0.8), 8, 0.75, 0.13, None, 17, gasto=0.55, sujo=1.0, pinga=("1a0705", 9, 0.10, 0.75))
    t = {**COMUM, "avental": couro, "abas": couro, "avesso": tinta("1d130c", "0b0705", "33241a", sujo=0.8), "calca": lona("3a3631", "171512", "5f5a50", 6), "bota": tinta("2e241d", "110c09", "5a4838", None, 12, 0.7, 0.12, None, 9, gasto=0.6, sujo=1.0), "pele": pele("a08672", "553c33", "cbb29a", "4a4a5a", "7a4a44", 8, 0.40, 0.30),
         "saco": lona("9a8258", "4a3a22", "cdb688", 14, "3a1f14"), "linha": tinta("1b1512", "0a0706", "3a3028"), "olho": leitoso("e8d8a0", "7a3a20", 1.0), "couro": tinta("452c1b", "190e07", "72502f", None, 10, 0.7, 0.12, None, 7, gasto=0.5, sujo=1.0)}
    e.saiotes = {"abas": (q[1] - 0.02, q[1] - 0.45, 0.85)}
    y.esculpir(560, 0.0042); y.pintar(t, 128)
    z.esculpir(700, 0.0036); z.pintar(t, 128)
    x.esculpir(950, 0.0042); x.pintar(t, 256, ("olho",)); apaga(x, 0.5)
    e.esculpir(3700, 0.0062); e.pintar(t, 512, (), LODO); e.salvar(0.016)


# ------------------------------------------------------------------ carnical

@monstro("carnical")
def _():
    e = Monstro("carnical", 0.0016)
    P, r = e.P, np.random.default_rng(21)
    q, a, b, c, n, h = (P[o] for o in ("Hips", "Spine", "Spine1", "Spine2", "Neck", "Head"))
    # Tanga de mortalha, oca, com a barra em tiras.
    e.em("Hips"); aba(e, "abas", "avesso", q + [0, -0.40, 0.0], 0.44, 0.205, 0.150, [], 7, 0.022, 0.80, 0.9, 0.018)
    for i in range(13):
        t = math.tau * i / 13; z = V([math.sin(t), 0, math.cos(t) * 0.80]); o = q + [0, -0.38, 0] + z * 0.192
        e.cone("abas", o, o + z * 0.03 - [0, r.uniform(0.05, 0.30), 0], 0.036, 0.008, 0.016, 0.40, z)
    for i in range(8):      # rasgos subindo pelo pano
        t = math.tau * (i + 0.35) / 8; z = V([math.sin(t), 0, math.cos(t) * 0.80]); o = q + [0, -0.44, 0] + z * 0.205; e.cone("avesso", o, o + [0, r.uniform(0.08, 0.26), 0] - z * 0.02, 0.026, 0.004, 0.006, tira=True)
    # Corpo seco: bacia aparecendo, barriga funda, costelas e a corcova da coluna.
    e.bola("pele", q + [0, 0.0, 0], (0.118, 0.085, 0.074), None, 0.04)
    for s in (-1, 1): e.tubo("pele", [q + [s * 0.035, -0.055, 0.060], q + [s * 0.105, 0.045, 0.062], q + [s * 0.130, 0.085, 0.012], q + [s * 0.07, 0.085, -0.060]], [0.012, 0.018, 0.018, 0.014], 0.022)
    e.em("Spine"); e.cone("pele", q + [0, 0.05, -0.022], b + [0, 0.0, -0.030], 0.084, 0.092, 0.05, 0.78)
    e.em("Spine1"); e.bola("pele", b + [0, 0.085, -0.010], (0.136, 0.125, 0.104), None, 0.05)
    e.em("Spine2"); e.bola("pele", c + [0, 0.045, -0.022], (0.150, 0.150, 0.122), None, 0.05)
    e.bola("pele", c + [0, 0.115, -0.070], (0.110, 0.100, 0.090), None, 0.06)
    e.em("Spine"); e.bola("pele", a + [0, 0.05, 0.110], (0.085, 0.105, 0.060), None, 0.04, True)
    for lado, s in LADOS:
        for i in range(6):
            e.em("Spine2" if i < 3 else "Spine1"); y = c[1] + 0.085 - 0.046 * i; l = 0.128 + 0.022 * math.sin(i * 0.7); z = 0.102 + 0.014 * math.sin(i * 0.8)
            e.tubo("pele", [V([s * math.sin(t) * l, y - 0.045 * t / 3 + 0.02 * max(0, t - 2.2), c[2] - 0.004 - math.cos(t) * z]) for t in np.linspace(0.5, 2.55 - 0.10 * max(0, i - 3), 8)], [0.0125] * 7 + [0.009], 0.010)
        e.em("Spine2"); e.bola("pele", c + [s * 0.095, 0.045, -0.105], (0.060, 0.085, 0.018), rot(y=s * 22, z=s * 12), 0.014)
        e.cone("pele", c + [s * 0.045, 0.11, -0.115], c + [s * 0.145, 0.095, -0.075], 0.013, 0.013, 0.012)
        e.em(lado + "Shoulder"); e.cone("pele", n + [s * 0.02, -0.025, -0.045], P[lado + "Arm"], 0.040, 0.040, 0.05)
        e.tubo("pele", [n + [s * 0.018, -0.060, 0.052], (P[lado + "Shoulder"] + P[lado + "Arm"]) / 2 + [0, 0.010, 0.058], P[lado + "Arm"] + [0, 0.020, 0.018]], [0.013, 0.0105, 0.014], 0.014)
        braco(e, "pele", lado, s, 0.048, 0.034, 0.031, 0.033, 0.021, 1.2, 0.016)
        garra(e, "podre", "unha", lado, 0.0118, 0.024, 0.115, 0.007)
        perna(e, "pele", lado, s, 0.066, 0.044, 0.040, 0.027, 1.2, 0.022)
        pe(e, "podre", lado, 1.10, "unha")
        # Faixas da mortalha no antebraço e na canela, com a ponta solta.
        f, m0 = P[lado + "ForeArm"], P[lado + "Hand"]; d = (m0 - f) / np.linalg.norm(m0 - f); gx = eixo(f, m0)[0]
        e.em(lado + "ForeArm"); p, _g = cinta(e, "faixa", [f + (m0 - f) * t + gx @ V([math.sin(t * 34) * 0.06, 0, math.cos(t * 34) * 0.06]) for t in np.linspace(0.30, 0.95, 26)], 0.015, 26, 0.002, 0.34)
        e.tubo("faixa", [p[4], p[4] + [0, -0.10, -0.02], p[4] + [0.01 * s, -0.24, -0.015]], [0.016, 0.018, 0.005], 0.003, achata=0.3)
        j, k0 = P[lado + "Leg"], P[lado + "Foot"]; gx = eixo(j, k0)[0]
        if s < 0:
            e.em(lado + "Leg"); p, _g = cinta(e, "faixa", [j + (k0 - j) * t + gx @ V([math.sin(t * 24) * 0.07, 0, math.cos(t * 24) * 0.07]) for t in np.linspace(0.32, 0.92, 22)], 0.019, 22, 0.002, 0.34)
            e.tubo("faixa", [p[8], p[8] + [-0.02, -0.12, 0.02], p[8] + [-0.01, -0.25, 0.03]], [0.018, 0.018, 0.005], 0.003, achata=0.3)
    # Coluna saltada: cada vértebra é um espinho.
    linhas = [q + [0, 0.06, -0.085], a + [0, 0.02, -0.095], b + [0, 0.0, -0.110], c + [0, -0.02, -0.150], c + [0, 0.10, -0.170], n + [0, -0.01, -0.120], n + [0, 0.05, -0.035]]
    p, g = sobre(e, linha(linhas, 15), 0.001)
    for i in range(15):
        y = p[i][1]; e.em("Hips" if y < a[1] else "Spine" if y < b[1] else "Spine1" if y < c[1] - 0.02 else "Spine2" if y < n[1] - 0.02 else "Neck")
        z = 0.55 + 0.45 * math.sin(math.pi * i / 14); u = V([0, -0.25, 0]) + g[i]; u /= np.linalg.norm(u)
        e.bola("pele", p[i], (0.024, 0.017, 0.022), None, 0.010); e.cone("osso", p[i] + u * 0.012, p[i] + u * (0.018 + 0.052 * z), 0.0125, 0.0035, 0.006)
        for s in (-1, 1): e.cone("pele", p[i], p[i] + [s * 0.032, 0.002, 0.004], 0.010, 0.006, 0.009)
    # Xale de mortalha nos ombros, preso no pescoço.
    e.em("Spine2")
    for i in range(15):
        t = math.tau * i / 15; l = r.uniform(0.12, 0.30) * (1.25 if math.cos(t) < 0 else 0.85); u = V([math.sin(t), 0, math.cos(t)])
        p, _g = sobre(e, [n + [0, 0.005, -0.03] + u * [0.075, 0, 0.075], n + [0, -0.045, -0.035] + u * [0.15, 0, 0.115], n + [0, -0.06 - l * 0.55, -0.035] + u * [0.20, 0, 0.16]], 0.010)
        if abs(math.sin(t)) > 0.92: p[2] = p[1] + (p[2] - p[1]) * 0.35
        e.tubo("faixa", [p[0], p[1], p[2], p[2] + u * 0.018 - [0, l * 0.55, 0]], [0.034, 0.042, 0.032, 0.006], 0.012, achata=0.34, eixo_achata=u + [0, 0.6, 0])
    e.em("Neck"); e.cone("pele", n - [0, 0.03, 0.045], h + [0, -0.01, 0.045], 0.046, 0.040, 0.03)
    for s in (-1, 1): e.cone("pele", n + [s * 0.018, -0.055, 0.045], h + [s * 0.040, 0.0, 0.040], 0.0095, 0.010, 0.010)
    # Cabeça esticada para a frente, boca rasgada até a orelha.
    x, _h = e.cabeca(0.0014)
    base = h + V([0, -0.045, 0.085]); g0 = rot(x=-4)
    fq, fw = rosto(x, base, 1.10, g=g0, boca=1.75, magro=1.0, nariz=0.35, queixo=0.85, labio="carne", rasgada=True)
    x.cone("pele", fq(0, 0.03, -0.045), n + [0, 0.035, 0.0], 0.052, 0.044, 0.03)
    for s in (-1, 1):
        x.tubo("pele", [fq(s * 0.076, 0.080, -0.012), fq(s * 0.098, 0.115, -0.034), fq(s * 0.108, 0.158, -0.060)], [0.016, 0.012, 0.0025], 0.008, achata=0.45, eixo_achata=(1, 0, 0.6))
        x.tubo("pele", [fq(s * 0.02, 0.150, 0.086), fq(s * 0.050, 0.165, 0.050), fq(s * 0.055, 0.195, 0.0)], [0.005, 0.0065, 0.004], 0.006)
    for i in range(12):      # cabelo que sobrou
        t = math.pi + (i / 11 - 0.5) * 3.4; u = r.uniform(0.004, 0.007); l = r.uniform(0.06, 0.22)
        p, _g = sobre(x, [fq(math.sin(t) * 0.03, 0.215, -0.02 + math.cos(t) * 0.04), fq(math.sin(t) * 0.075, 0.175, -0.02 + math.cos(t) * 0.09), fq(math.sin(t) * 0.084, 0.11, -0.02 + math.cos(t) * 0.098)], 0.002)
        x.tubo("cabelo", [*p, p[-1] + V([math.sin(t) * 0.02, -l * 0.6, math.cos(t) * 0.02]), p[-1] + V([math.sin(t) * 0.012, -l, math.cos(t) * 0.01])], [u, u, u * 0.9, u * 0.7, 0.0014], 0.002, achata=0.6)
    vela = lona("8f866e", "3a3428", "c3bb9f", 31, "2a1712")
    t = {**COMUM, "pele": pele("857a80", "40343f", "b9aeb0", "3a2f4c", "5c3a44", 11, 0.50, 0.40), "podre": pele("453b42", "181217", "7a6e74", "20182a", "2c1a20", 12, 0.5, 0.35), "faixa": vela, "abas": vela, "avesso": tinta("2a251c", "100e0a", "453d30", sujo=0.9),
         "carne": tinta("4f1e1f", "1d0809", "7f3c36", None, 26, 0.8, 0.14, None, 34, gasto=0.6, sujo=0.9), "cabelo": tinta("2a2522", "0d0b0a", "5a514a", None, 30, 0.6, 0.1, (80, (1, 0.1, 1), 0.4)), "olho": leitoso("f2c25a", "7a2a10", 1.0), "unha": tinta("4a4032", "17110b", "8d7d5e", None, 30, 0.7, 0.1, (60, (1, 0.2, 1), 0.2), 26, gasto=0.7, sujo=1.0)}
    e.saiotes = {"abas": (q[1] + 0.02, q[1] - 0.34, 0.80)}
    x.esculpir(1900, 0.0034); x.pintar(t, 256, ("olho",)); apaga(x, 0.8)
    e.esculpir(5600, 0.0060); e.pintar(t, 512, (), LODO); e.salvar(0.013)


# ------------------------------------------------------------------ inchado

@monstro("inchado")
def _():
    e = Monstro("inchado", 0.0035)
    P, r = e.P, np.random.default_rng(33)
    q, a, b, c, n, h = (P[o] for o in ("Hips", "Spine", "Spine1", "Spine2", "Neck", "Head"))
    # Calça que já não fecha: rasgada na coxa, amarrada com corda.
    e.em("Hips"); e.bola("calca", q + [0, -0.03, 0.0], (0.330, 0.200, 0.265), None, 0.06)
    for lado, s in LADOS:
        o, j, f = P[lado + "UpLeg"], P[lado + "Leg"], P[lado + "Foot"]; d = (j - o) / np.linalg.norm(j - o)
        fim = 0.80 if s < 0 else 0.62; m0 = o + (j - o) * fim
        e.em(lado + "UpLeg"); e.cone("calca", o, m0, 0.205, 0.178, 0.06)
        for i, y in enumerate((0.25, 0.48)): m1 = o + (j - o) * y; e.tubo("calca", [m1 + V([math.sin(t) * 0.185, 0.07 * t * s, math.cos(t) * 0.185 * (-1) ** i]) for t in np.linspace(-1, 1.2, 5)], [0.008, 0.018, 0.021, 0.016, 0.006], 0.05)
        x, u = roda(m0, d, 0.160, 10); farrapo(e, "calca", x, d, u, r, 0.048, 0.15, 0.03)
        e.cone("avesso", m0 - d * 0.03, m0 + d * 0.4, 0.150, 0.20, 0.006, tira=True)
    # Barriga enorme caída por cima da corda, dobras de gordura nos lados.
    e.em("Hips"); e.bola("pele", q + [0, 0.0, 0.0], (0.285, 0.170, 0.215), None, 0.08)
    e.em("Spine"); e.bola("pele", a + [0, 0.05, 0.110], (0.385, 0.330, 0.345), None, 0.10)
    e.bola("pele", a + [0.0, -0.095, 0.185], (0.310, 0.205, 0.270), None, 0.09)
    e.bola("pele", a + [-0.20, 0.10, 0.06], (0.20, 0.20, 0.22), None, 0.07)
    e.em("Spine1"); e.bola("pele", b + [0, 0.10, 0.01], (0.340, 0.250, 0.265), None, 0.09)
    e.em("Spine2"); e.bola("pele", c + [0, 0.09, -0.02], (0.365, 0.220, 0.255), None, 0.09)
    e.bola("pele", c + [0.03, 0.215, -0.125], (0.260, 0.160, 0.170), None, 0.09)      # corcova
    for lado, s in LADOS:
        e.em("Spine2"); e.bola("pele", c + [s * 0.160, 0.015, 0.165], (0.150, 0.125, 0.090), rot(z=s * 12), 0.035)      # peito caído
        e.em("Spine1"); e.tubo("pele", [b + [s * 0.24, 0.05, 0.19], b + [s * 0.335, 0.02, 0.03], b + [s * 0.26, 0.05, -0.17]], [0.05, 0.075, 0.05], 0.05)
        e.em("Spine"); e.tubo("pele", [a + [s * 0.27, -0.06, 0.16], a + [s * 0.35, -0.07, 0.02], a + [s * 0.24, -0.04, -0.14]], [0.05, 0.075, 0.05], 0.05)
        e.em(lado + "Shoulder"); e.cone("pele", n + [s * 0.04, 0.03, -0.04], P[lado + "Arm"], 0.150, 0.140, 0.09)
        gg = 1.18 if s < 0 else 1.0      # o braço que bate é maior
        braco(e, "pele", lado, s, 0.165 * gg, 0.135 * gg, 0.098 * gg, 0.125 * gg, 0.078 * gg, 0.7, 0.05)
        A, B, H = P[lado + "Arm"], P[lado + "ForeArm"], P[lado + "Hand"]
        e.em(lado + "ForeArm"); e.bola("pele", B + (H - B) * 0.45 + [0, -0.03, 0], (0.115 * gg, 0.13, 0.115 * gg), eixo(B, H)[0], 0.05)
        e.cone("pele", H - (H - B) * 0.10, H + (H - B) * 0.02, 0.086 * gg, 0.076 * gg, 0.03)
        garra(e, "pele", "unha", lado, 0.034 * gg, 0.066 * gg, 0.030, 0.018)
        perna(e, "pele", lado, s, 0.180, 0.118, 0.128, 0.088, 0.7, 0.05)
        j, f = P[lado + "Leg"], P[lado + "Foot"]; e.em(lado + "Leg")
        e.bola("pele", f + (j - f) * 0.16, (0.112, 0.075, 0.112), None, 0.04); pe(e, "pele", lado, 2.05, "unha")
        # Trapo amarrado no pulso.
        e.em(lado + "ForeArm"); cinta(e, "faixa", [B + (H - B) * y + eixo(B, H)[0] @ V([math.sin(y * 60) * 0.12, 0, math.cos(y * 60) * 0.12]) for y in np.linspace(0.66, 0.90, 14)], 0.030, 14, 0.003, 0.32)
    e.em("Hips"); 
    for y in (0.0, -0.035): cinta(e, "corda", [q + V([math.sin(t) * 0.38, y - 0.030 + 0.03 * math.cos(t) * -1, math.cos(t) * 0.33]) for t in np.linspace(0, math.tau, 16, endpoint=False)], 0.024, 25, 0.004, 0.9, volta=True)
    # Barriga aberta e costurada: corte fundo, beiços inchados e linha grossa.
    e.em("Spine")
    corte = [b + [0.03, 0.13, 0.42], b + [-0.02, 0.0, 0.50], a + [0.02, 0.02, 0.56], a + [-0.03, -0.12, 0.56], a + [0.01, -0.21, 0.50]]
    p, g = sobre(e, linha(corte, 13), 0.0); l = V([1.0, 0, 0])
    e.tubo("pele", [v + l * 0.030 + [0, 0, 0.0] for v in p], [0.016] + [0.026] * 11 + [0.016], 0.030); e.tubo("pele", [v - l * 0.030 for v in p], [0.016] + [0.026] * 11 + [0.016], 0.030)
    e.tubo("ferida", list(p + g * 0.018), [0.006] + [0.017 + 0.007 * math.sin(i * 1.3) for i in range(11)] + [0.006], 0.006, tira=True)
    for i in (3, 4, 8, 9): e.bola("tripa", p[i] + g[i] * 0.006, (0.022, 0.030, 0.020), None, 0.008)
    pp, gg = sobre(e, linha(corte, 9), 0.0); costura(e, "linha", pp, gg, 0.062, 0.0082, 0.002)
    e.em("Spine1"); pp, gg = sobre(e, linha([b + [-0.30, 0.10, 0.30], b + [-0.24, 0.0, 0.40], b + [-0.27, -0.10, 0.42]], 6), 0.0); e.tubo("ferida", list(pp), [0.006] * 6, 0.004, tira=True); costura(e, "linha", pp, gg, 0.036, 0.0065, 0.002)
    # Pústulas em cachos.
    for osso, o, raio, qtd in (("Spine2", c + [0.03, 0.30, -0.24], 0.17, 9), ("Spine2", c + [-0.18, 0.12, 0.27], 0.10, 5), ("RightArm", P["RightArm"] + [-0.05, 0.13, 0.05], 0.13, 8), ("RightForeArm", (P["RightForeArm"] + P["RightHand"]) / 2 + [-0.02, 0.08, 0.10], 0.10, 6),
                               ("LeftArm", P["LeftArm"] + [0.10, 0.10, 0.06], 0.09, 5), ("Spine", a + [0.26, 0.06, 0.34], 0.10, 6), ("LeftLeg", P["LeftLeg"] + [0.03, -0.16, 0.12], 0.09, 5), ("Spine1", b + [0.12, 0.02, -0.30], 0.13, 6)):
        e.em(osso); x, g = sobre(e, V(o, float) + r.uniform(-1, 1, (qtd, 3)) * raio, 0.0)
        for v, w in zip(x, g):
            z = r.uniform(0.016, 0.036); e.bola("inflamada", v - w * z * 0.25, z * 1.35, None, z * 0.9); e.bola("pus", v + w * z * 0.55, z * 0.70, None, z * 0.25)
    # Cabeça afundada na papada, um olho fechado de tão inchado.
    e.em("Neck"); e.cone("pele", n + [0, -0.02, -0.02], h + [0, 0.02, -0.03], 0.200, 0.128, 0.08)
    x, _h = e.cabeca(0.0024); base = h + V([0, 0.0, 0.01]); k = 1.38
    rosto_dele = dict(k=k, boca=1.25, magro=0.0, nariz=1.1, queixo=1.35, torta=-1.3)
    fq, fw = rosto(Escultura(), base, **rosto_dele)      # só para saber onde fica cada coisa
    x.cone("pele", h + [0, 0.05, -0.04], n + [0, 0.06, 0.0], 0.115, 0.165, 0.05)
    for s in (-1, 1): x.bola("pele", fw(s * 0.052, -0.040, 0.026), V([0.036, 0.042, 0.044]) * k, None, 0.03); x.bola("pele", fq(s * 0.050, 0.045, 0.052), V([0.026, 0.024, 0.024]) * k, None, 0.02)
    x.bola("pele", fw(0, -0.098, 0.040), V([0.074, 0.032, 0.056]) * k, None, 0.03); x.bola("pele", fw(0, -0.130, 0.010), V([0.090, 0.036, 0.066]) * k, None, 0.03)
    rosto(x, base, **rosto_dele)
    x.bola("inflamada", fq(-0.036, 0.092, 0.076), V([0.030, 0.026, 0.024]) * k, None, 0.014); x.tubo("fundo", [fq(-0.058, 0.084, 0.088), fq(-0.036, 0.080, 0.104), fq(-0.014, 0.084, 0.100)], [0.002, 0.0034, 0.002], 0.003, tira=True)
    x.bola("pele", fq(-0.045, 0.170, 0.0), V([0.060, 0.052, 0.066]) * k, None, 0.03)      # galo na testa
    pt, g = sobre(x, [fq(u, v, w) for u, v, w in ((-0.05, 0.19, 0.06), (-0.075, 0.165, 0.03), (-0.03, 0.215, 0.02), (0.06, 0.03, 0.08), (0.075, 0.05, 0.05), (0.05, 0.16, 0.08), (-0.07, 0.03, 0.06))], 0.0)
    for v, w in zip(pt, g): z = r.uniform(0.010, 0.018); x.bola("inflamada", v, z * 1.3, None, z); x.bola("pus", v + w * z * 0.7, z * 0.75, None, z * 0.3)
    pp, gg = sobre(x, linha([fq(0.02, 0.20, 0.08), fq(0.055, 0.165, 0.08), fq(0.085, 0.12, 0.05)], 6), 0.0); x.tubo("ferida", list(pp), [0.004] * 6, 0.004, tira=True); costura(x, "linha", pp, gg, 0.020, 0.0042)
    for i in range(9):
        t = math.pi + (i / 8 - 0.5) * 3.0; p, _g = sobre(x, [fq(math.sin(t) * 0.03, 0.215, -0.02 + math.cos(t) * 0.03), fq(math.sin(t) * 0.08, 0.17, -0.02 + math.cos(t) * 0.09), fq(math.sin(t) * 0.09, 0.09, -0.02 + math.cos(t) * 0.10)], 0.002)
        x.tubo("cabelo", list(p), [0.006, 0.008, 0.003], 0.003, achata=0.5)
    t = {**COMUM, "pele": pele("a29a7e", "56503a", "d2c8a6", "46566e", "7d4a5a", 41, 0.80, 0.40, 0.07), "inflamada": tinta("85483e", "452220", "ad7562", None, 20, 0.7, 0.12, None, 42, gasto=0.4, sujo=0.9), "pus": tinta("cdb552", "7d6420", "f0e2a0", None, 26, 0.6, 0.08, None, 43, gasto=0.7, sujo=0.6),
         "ferida": tinta("4a1214", "170304", "7d2a26", None, 22, 0.7, 0.14, None, 44, gasto=0.3, sujo=1.0), "tripa": tinta("8c3a3c", "3e1216", "c97f74", None, 26, 0.7, 0.1, None, 45, gasto=0.8, sujo=0.9), "linha": tinta("6e5f45", "2a2115", "9c8b68", gasto=0.4), "calca": lona("4c4636", "1d1a13", "7a7259", 46), "avesso": tinta("1d1a12", "0b0906", "332d22", sujo=0.8),
         "faixa": lona("847a62", "352f24", "b3a98c", 47, "3a1512"), "cabelo": tinta("2a2522", "0d0b0a", "5a514a", None, 30, 0.6, 0.1, (80, (1, 0.1, 1), 0.4)), "olho": leitoso("e6dcb0", "7a3428", 1.0)}
    x.esculpir(1700, 0.0048); x.pintar(t, 256, ("olho",)); apaga(x, 0.55)
    e.esculpir(5800, 0.0090); e.pintar(t, 512, (), LODO); e.salvar(0.030)


# ------------------------------------------------------------------ capataz

@monstro("capataz")
def _():
    # Chefe da primeira região: couro grosso, chapa de caldeira, máscara de solda antiga.
    e = Monstro("capataz", 0.0012)
    P, r = e.P, np.random.default_rng(9)
    q, a, b, c, n, h = (P[o] for o in ("Hips", "Spine", "Spine1", "Spine2", "Neck", "Head")); X = q[0]
    # Casaco de couro até o joelho, aberto na frente, com chapas penduradas.
    e.em("Hips"); aba(e, "abas", "avesso", q + [0, -0.58, 0.02], 0.66, 0.285, 0.185, [((X, 0.55, 0.36), (0.15, 0.95, 0.44), None), ((X, 0.55, -0.36), (0.05, 0.62, 0.40), None)], 10, 0.018, 0.86)
    for i in range(9): t = math.tau * (i + 0.5) / 9; e.cone("avesso", (X + math.sin(t) * 0.30, q[1] - 0.60, math.cos(t) * 0.26), (X + math.sin(t) * 0.27, q[1] - 0.52 + 0.03 * (i % 3), math.cos(t) * 0.23), 0.034, 0.010, 0.010, tira=True)
    e.bola("calca", q + [0, -0.02, 0.0], (0.165, 0.115, 0.125), None, 0.05)
    for lado, s in LADOS:
        o, j, f = P[lado + "UpLeg"], P[lado + "Leg"], P[lado + "Foot"]
        e.em(lado + "UpLeg"); e.cone("calca", o, j, 0.112, 0.086, 0.04)
        for i, y in enumerate((0.55, 0.85)): m0 = o + (j - o) * y; e.tubo("calca", [m0 + V([math.sin(t) * 0.090, 0.05 * t * s, math.cos(t) * 0.090 * (-1) ** i]) for t in np.linspace(-1, 1.2, 5)], [0.006, 0.012, 0.014, 0.011, 0.005], 0.03)
        # Perneira de ferro com joelheira, bota ferrada.
        e.em(lado + "Leg"); e.cone("calca", j, f, 0.082, 0.060, 0.03)
        bota(e, "bota", "sola", lado, 1.26, 0.22, 0.080)
        e.cone("preto", j + (f - j) * 0.16, j + (f - j) * 0.84, 0.093, 0.076, 0.003); e.disco("ferro", j + (f - j) * 0.79, j + (f - j) * 0.86, 0.083, 0.088, 0.003); e.disco("ferro", j + (f - j) * 0.14, j + (f - j) * 0.21, 0.101, 0.099, 0.003)
        e.bola("preto", j + [0, 0.012, 0.040], (0.076, 0.082, 0.062), None, 0.004); e.bola("latao", j + [0, 0.012, 0.100], (0.020, 0.020, 0.010), None, 0.001)
        for y in (0.30, 0.50, 0.70): e.bola("latao", j + (f - j) * y + [s * 0.02, 0, 0.084 - 0.010 * y], 0.0095, None, 0.001)
        e.em(lado + "ToeBase"); e.bola("ferro", P[lado + "ToeBase"] + [0, 0.048, 0.064], (0.063, 0.045, 0.060), None, 0.003)
    # Ombreiras primeiro: o vão por dentro delas não pode comer o tronco.
    for lado, s in LADOS:
        A, B, H = P[lado + "Arm"], P[lado + "ForeArm"], P[lado + "Hand"]
        # Ombreira: um pedaço de caldeira, com tampa abaulada e rebites.
        e.em(lado + "Arm"); u = V([s * 0.94, 0.34, 0.0]); u /= np.linalg.norm(u); o = A + [s * 0.012, 0.050, 0.0]
        e.disco("preto", o - u * 0.055, o + u * 0.085, 0.150, 0.150, 0.004); e.bola("preto", o + u * 0.080, (0.060, 0.146, 0.146), eixo((0, 0, 0), u)[0] @ rot(z=90), 0.004)
        e.bola("avesso", o - V([s * 0.02, 0.17, 0.0]), (0.24, 0.115, 0.24), None, 0.004, True)
        for y in (-0.050, 0.074): e.disco("ferro", o + u * (y - 0.011), o + u * (y + 0.011), 0.157, 0.157, 0.002)
        e.bola("avesso", o - V([s * 0.02, 0.19, 0.0]), (0.26, 0.125, 0.26), None, 0.002, True)
        gx = eixo((0, 0, 0), u)[0]
        for i in range(10):
            t = math.tau * i / 10; w = gx @ V([math.sin(t), 0, math.cos(t)])
            if w[1] > -0.25: e.bola("latao", o + u * 0.074 + w * 0.158, 0.0115, None, 0.001); e.bola("latao", o - u * 0.050 + w * 0.158, 0.0115, None, 0.001)
    # Tronco largo: casaco, avental de chapas e cinto de carga.
    e.em("Spine"); e.bola("casaco", a + [0, 0.0, 0.026], (0.205, 0.170, 0.172), None, 0.06)
    e.em("Spine1"); e.bola("casaco", b + [0, 0.03, 0.018], (0.222, 0.165, 0.176), None, 0.06)
    e.em("Spine2"); e.bola("casaco", c + [0, 0.035, 0.008], (0.238, 0.150, 0.170), None, 0.06)
    e.em("Spine2"); e.bola("preto", c + [0, -0.005, 0.050], (0.186, 0.165, 0.160), None, 0.004)
    e.cone("preto", c + [0, 0.12, 0.170], c + [0, -0.13, 0.196], 0.020, 0.014, 0.030)
    for y in (-0.055, 0.055): cinta(e, "ferro", [c + [-0.17, y, 0.13], c + [-0.09, y, 0.22], c + [0.09, y, 0.22], c + [0.17, y, 0.13]], 0.016, 9, 0.001, 0.45)
    p, _g = sobre(e, [c + [x, y, 0.24] for x in (-0.145, -0.075, 0.075, 0.145) for y in (-0.055, 0.055)], 0.007)
    for v in p: e.bola("latao", v, 0.0105, None, 0.001)
    e.em("Spine")
    e.bola("preto", a + [0, 0.035, 0.062], (0.172, 0.125, 0.152), None, 0.004)
    for y in (0.085, 0.015):
        pp, _g = cinta(e, "ferro", [(X - 0.15, a[1] + y, 0.16), (X - 0.08, a[1] + y - 0.006, 0.26), (X + 0.08, a[1] + y - 0.006, 0.26), (X + 0.15, a[1] + y, 0.16)], 0.014, 9, 0.001, 0.45)
        for k in (1, 7): e.bola("latao", pp[k] + [0, 0, 0.007], 0.0095, None, 0.001)
    e.em("Hips"); cinta(e, "tira", [q + V([math.sin(t) * 0.26, 0.040, math.cos(t) * 0.23]) for t in np.linspace(0, math.tau, 14, endpoint=False)], 0.036, 23, 0.004, 0.42, volta=True)
    (o,), _g = sobre(e, [q + [0, 0.04, 0.32]], 0.008); e.caixa("latao", o, (0.112, 0.094, 0.024), None, 0.014, 0.001); e.caixa("preto", o + [0, 0, 0.011], (0.070, 0.054, 0.014), None, 0.008, 0.001)
    for s in (-1, 1):      # chapas do quadril
        for i in range(1):
            t = s * 0.60; (v,), (g,) = sobre(e, [q + V([math.sin(t) * 0.30, -0.10, math.cos(t) * 0.27])], 0.008)
            e.caixa("preto", v + [0, -0.01, 0], (0.112, 0.180, 0.020), rot(y=math.degrees(math.atan2(g[0], g[2])), x=-6), 0.012, 0.001, 1.10); e.bola("latao", v + g * 0.012 + [0, 0.055, 0], 0.011, None, 0.001)
    # Tirante cruzado e apito de latão numa corrente curta.
    e.em("Spine2"); cinta(e, "tira", [q + [0.17, 0.09, 0.17], c + [0.06, -0.03, 0.26], c + [-0.10, 0.10, 0.19], n + [-0.15, 0.04, 0.0], c + [-0.08, 0.02, -0.20], a + [0.10, 0.05, -0.19]], 0.021, 17, 0.004, 0.42)
    for lado, s in LADOS:
        A, B, H = P[lado + "Arm"], P[lado + "ForeArm"], P[lado + "Hand"]
        e.em(lado + "Shoulder"); e.cone("casaco", n + [s * 0.03, 0.01, 0.0], A + [s * 0.02, 0.015, 0], 0.090, 0.098, 0.06)
        e.em(lado + "Arm"); e.cone("casaco", A, B, 0.094, 0.076, 0.04)
        for y in (0.60, 0.78): m0 = A + (B - A) * y; e.tubo("casaco", [m0 + eixo(A, B)[0] @ V([math.sin(t) * 0.076, 0.02 * math.sin(t * 2), math.cos(t) * 0.076]) for t in np.linspace(0, math.tau, 9)], [0.012] * 9, 0.022)
    # Antebraços e mãos à parte: na pose parada encostam na saia do casaco.
    m = e.solta()
    for lado, s in LADOS:
        A, B, H = P[lado + "Arm"], P[lado + "ForeArm"], P[lado + "Hand"]
        m.em(lado + "ForeArm"); m.cone("couro", B + (H - B) * 0.02, H, 0.078, 0.058, 0.012)
        m.cone("preto", B + (H - B) * 0.24, B + (H - B) * 0.88, 0.084, 0.068, 0.003); m.disco("ferro", B + (H - B) * 0.80, B + (H - B) * 0.90, 0.073, 0.079, 0.003); m.disco("ferro", B + (H - B) * 0.20, B + (H - B) * 0.29, 0.092, 0.090, 0.003)
        for y in (0.42, 0.62):
            for t in (0.2, 1.4): m.bola("latao", B + (H - B) * y + V([s * math.sin(t), 0, math.cos(t)]) * (0.086 - 0.012 * y), 0.009, None, 0.001)
        mao_fechada(m, "couro", lado, 0.0170, 0.043, None, fecha=1.0 if s < 0 else 0.35, dorso="preto")
    # Manômetro na ombreira esquerda, cano com registro na direita.
    e.em("LeftArm"); o = P["LeftArm"] + [0.05, 0.085, 0.140]; e.disco("latao", o - [0, 0, 0.03], o + [0, 0, 0.024], 0.050, 0.050, 0.003); e.disco("mostra", o + [0, 0, 0.018], o + [0, 0, 0.027], 0.039, 0.039, 0.001); e.cone("fundo", o + [0, 0, 0.028], o + [0.020, 0.020, 0.028], 0.0055, 0.003, 0.0)
    e.em("RightArm"); o = P["RightArm"] + [-0.055, 0.17, -0.02]; e.tubo("latao", [o + [0, -0.05, 0], o + [0, 0.045, 0], o + [0.03, 0.085, -0.02], o + [0.10, 0.09, -0.10]], [0.026, 0.026, 0.025, 0.024], 0.006); e.disco("ferro", o + [0, 0.0, 0], o + [0, 0.022, 0], 0.036, 0.036, 0.002)
    e.tubo("ferida", [o + [0, 0.020, 0.062] + V([math.sin(t) * 0.044, math.cos(t) * 0.044, 0]) for t in np.linspace(0, math.tau, 11)], [0.0095] * 11, 0.001); e.cone("ferro", o + [0, 0.020, 0.0], o + [0, 0.020, 0.068], 0.011, 0.011, 0.002)
    for t in (0, math.pi / 2): d = V([math.sin(t), math.cos(t), 0]) * 0.042; e.cone("ferida", o + [0, 0.020, 0.062] - d, o + [0, 0.020, 0.062] + d, 0.006, 0.006, 0.001)
    # Tanque de caldeira nas costas, com chaminé curta.
    e.em("Spine2"); o = c + [0, 0.02, -0.215]
    e.disco("preto", o - [0, 0.145, 0], o + [0, 0.115, 0], 0.115, 0.115, 0.003); e.bola("preto", o + [0, 0.112, 0], (0.112, 0.052, 0.112), None, 0.003); e.bola("preto", o - [0, 0.142, 0], (0.112, 0.045, 0.112), None, 0.003)
    for y in (-0.12, -0.01, 0.10): e.disco("latao", o + [0, y - 0.011, 0], o + [0, y + 0.011, 0], 0.121, 0.121, 0.002)
    e.cone("ferro", o + [-0.05, 0.10, -0.01], o + [-0.062, 0.315, -0.045], 0.036, 0.033, 0.006); e.disco("ferro", o + [-0.061, 0.29, -0.041], o + [-0.063, 0.325, -0.047], 0.043, 0.045, 0.003); e.cone("fundo", o + [-0.062, 0.30, -0.043], o + [-0.066, 0.40, -0.06], 0.026, 0.028, 0.0, tira=True)
    for s in (-1, 1): e.tubo("couro", [o + [s * 0.10, 0.08, 0.03], n + [s * 0.12, 0.045, -0.04], c + [s * 0.14, 0.09, 0.14]], [0.022] * 3, 0.004, achata=0.5, eixo_achata=(0, 1, 0.3))
    # Cabeça: capuz de couro e máscara de solda com janela de vidro.
    x, _h = e.cabeca(0.0008); x.disco = lambda *a, **o: Monstro.disco(x, *a, **o); x.chato = 1.6; f = lambda u, v, w: h + V([u, v - 0.012, w + 0.020], float) * 1.12
    G = lambda u, v, w: V([u, v, w]) * 1.12
    x.bola("couro", f(0, 0.105, -0.015), G(0.108, 0.138, 0.128), None, 0.0); x.chato = 0.0; x.cone("couro", f(0, 0.05, -0.02), f(0, -0.09, -0.030), 0.108 * 1.12, 0.128 * 1.12, 0.03)
    x.cone("couro", f(0, -0.09, -0.02), f(0, -0.150, 0.0), 0.140, 0.195, 0.012, 0.80); x.chato = 1.6
    for i in range(8): t = math.pi + (i - 3.5) * 0.52; z = V([math.sin(t), 0, math.cos(t)]); x.tubo("couro", [f(0, 0.10, -0.02) + z * 0.118, f(0, -0.03, -0.025) + z * 0.122, f(0, -0.13, -0.01) + z * 0.170], [0.005, 0.010, 0.013], 0.016)
    # Chapa: testa inclinada, faces dobradas, queixo que desce até o peito.
    x.caixa("preto", f(0, 0.085, 0.080), G(0.205, 0.215, 0.110), rot(x=-3), 0.030, 0.0, 0.90)
    x.caixa("preto", f(0, -0.050, 0.092), G(0.180, 0.145, 0.100), rot(x=9), 0.030, 0.006, 1.10)
    x.cone("preto", f(0, -0.03, 0.118), f(0, -0.118, 0.110), 0.058, 0.040, 0.030)
    x.caixa("ferro", f(0, 0.118, 0.140), G(0.166, 0.092, 0.026), rot(x=-3), 0.010, 0.001); x.caixa("fundo", f(0, 0.118, 0.158), G(0.126, 0.054, 0.040), rot(x=-3), 0.006, 0.0, tira=True)
    x.caixa("vidro", f(0, 0.118, 0.137), G(0.130, 0.058, 0.012), rot(x=-3), 0.002, 0.0); x.cone("ferro", f(0, 0.090, 0.150), f(0, 0.146, 0.147), 0.0052, 0.0052, 0.001)
    for s in (-1, 1):
        x.cone("latao", f(s * 0.094, 0.100, 0.052), f(s * 0.124, 0.100, 0.052), 0.034, 0.030, 0.002); x.cone("ferro", f(s * 0.122, 0.100, 0.052), f(s * 0.133, 0.100, 0.052), 0.015, 0.013, 0.001)      # dobradiças da máscara
        x.disco("latao", f(s * 0.050, -0.052, 0.120), f(s * 0.068, -0.062, 0.170), 0.034, 0.036, 0.003)      # filtros
        x.disco("fundo", f(s * 0.0665, -0.061, 0.164), f(s * 0.072, -0.064, 0.182), 0.026, 0.026, 0.001, tira=True)
        for i in (-1, 0, 1): x.cone("preto", f(s * 0.066 + i * 0.012, -0.090, 0.163), f(s * 0.066 + i * 0.012, -0.036, 0.166), 0.0034, 0.0034, 0.001)
        for y in (0.19, 0.035, -0.02): x.bola("latao", f(s * 0.082, y, 0.132 if y > 0 else 0.136), 0.0088, None, 0.001)
    for i in range(4): x.caixa("fundo", f(0, 0.044 - 0.016 * i, 0.150), G(0.052, 0.0062, 0.040), None, 0.001, 0.0, tira=True)
    x.cone("ferro", f(0, 0.215, 0.11), f(0, 0.245, -0.06), 0.014, 0.012, 0.010); cinta(x, "tira", [f(-0.10, 0.10, 0.06), f(-0.10, 0.12, -0.07), f(0, 0.12, -0.16), f(0.10, 0.12, -0.07), f(0.10, 0.10, 0.06)], 0.015, 11, 0.002, 0.4)
    # Lanterna no cinto e apito: peças à parte, com luz.
    y = e.peca("Hips"); y.chato = 3.0; (o,), (g,) = sobre(e, [q + [0.21, 0.02, 0.24]], 0.052); o = o + V([0.0, -0.13, 0.0])
    y.cone("latao", o - [0, 0.070, 0], o - [0, 0.050, 0], 0.050, 0.047, 0.002); y.cone("latao", o + [0, 0.045, 0], o + [0, 0.088, 0], 0.050, 0.020, 0.002); y.cone("ferro", o + [0, 0.085, 0], o + [0, 0.104, 0], 0.013, 0.013, 0.001)
    y.cone("fogo", o - [0, 0.050, 0], o + [0, 0.045, 0], 0.034, 0.034, 0.0)
    for i in range(6): t = math.tau * i / 6; z = V([math.sin(t), 0, math.cos(t)]) * 0.041; y.cone("latao", o - [0, 0.055, 0] + z, o + [0, 0.050, 0] + z, 0.0058, 0.0058, 0.001)
    y.tubo("ferro", [o + V([math.sin(t) * 0.034, 0.098 + math.cos(t) * 0.034, 0]) for t in np.linspace(-1.9, 1.9, 9)], [0.0050] * 9, 0.001); y.cone("tira", o + [0, 0.13, 0] - g * 0.01, o + [0, 0.165, 0] - g * 0.045, 0.015, 0.015, 0.002, 0.5, g)
    z = e.peca("Spine2"); (o,), _g = sobre(e, [c + [0.055, -0.045, 0.26]], 0.024)
    p, g = sobre(e, linha([n + [0.10, 0.0, 0.10], c + [0.085, 0.05, 0.24], o + [0.012, 0.055, 0.006]], 8), 0.007); corrente(z, "ferro", p, g, 0.022, 0.0040)
    z.cone("latao", o + [0, 0.036, 0], o + [0, -0.040, 0], 0.0145, 0.0150, 0.002); z.cone("latao", o + [0, -0.034, 0], o + [0, -0.052, 0.002], 0.024, 0.022, 0.003); z.bola("latao", o + [0, 0.046, 0], (0.010, 0.010, 0.006), None, 0.002); z.caixa("fundo", o + [0, 0.002, 0.014], (0.020, 0.012, 0.016), None, 0.002, 0.0, tira=True); z.cone("latao", o + [0, 0.018, 0], o + [0, 0.024, 0], 0.0185, 0.0185, 0.001)
    couro = tinta("4b3424", "1a100a", "7d5a3d", ("150d09", 6, 0.04, 0.75), 7, 0.75, 0.13, None, 51, gasto=0.6, sujo=1.0, pinga=("120b08", 9, 0.10, 0.7))
    t = {**COMUM, "casaco": couro, "abas": couro, "couro": tinta("3d2a1d", "150d08", "6d4e35", None, 9, 0.7, 0.13, None, 52, gasto=0.7, sujo=1.0), "avesso": tinta("17100b", "080504", "2c2018", sujo=0.8), "calca": lona("34373a", "131517", "575c60", 53), "bota": tinta("2b231d", "0f0b09", "57483b", None, 12, 0.7, 0.12, None, 9, gasto=0.7, sujo=1.0),
         "ferida": tinta("7d2a1e", "33100b", "b8523c", ("2a120c", 16, 0.12, 0.6), 14, 0.6, 0.1, None, 54, gasto=0.9), "fogo": lambda t: mistura(np.broadcast_to(rgb("ff8a24"), (len(t.p), 3)), rgb("fff0b0"), 0.45 + t.ruido(30, 2, 3) * 1.4),
         "mostra": tinta("b9ad84", "6a5a34", "e0d6ae"),
         "vidro": lambda t: mistura(np.broadcast_to(rgb("c8621a"), (len(t.p), 3)), rgb("ffcf6a"), 0.35 + t.ruido(22, 3, 6) * 1.6)}
    e.saiotes = {"abas": (q[1] - 0.02, q[1] - 0.42, 0.85)}
    y.esculpir(450, 0.0044); y.pintar(t, 128, ("fogo",)); z.esculpir(320, 0.0036); z.pintar(t, 64)
    m.esculpir(1300, 0.0050); m.pintar(t, 256)
    x.esculpir(1000, 0.0042); x.pintar(t, 256, ("vidro",))
    e.esculpir(3700, 0.0062); e.pintar(t, 512, (), LODO); e.salvar(0.016)


if __name__ == "__main__":
    for nome in sys.argv[1:] or TODOS:
        TODOS[nome]()
