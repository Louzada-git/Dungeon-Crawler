"""Monta as peças de cenário das três regiões e as peças comuns.
Rode depois de texturas.py: python3 cenario.py
"""
import math

import numpy as np

from malha import Malha, gravar_peca, rot

H = 2.3        # altura da parede na câmera isométrica
TETO = 4.4     # altura do teto na terceira pessoa
total = 0
LUZ = {"for_brasa": 1.0, "for_lava": 1.0, "for_carvao": 0.9, "com_runas": 0.55}


def faz(nome, pasta="", semente=1):
    def deco(f):
        global total
        m = Malha(semente=semente)
        f(m)
        n = gravar_peca(nome, m, LUZ, pasta)
        total += 1
        print(f"  {pasta + '/' if pasta else ''}{nome}: {n} triângulos")
        return f
    return deco


def parede_base(m, tijolo, bloco, sujo=0.45):
    """Pano de parede de 2 m com rodapé e coroamento; escurece perto do chão."""
    faixas = [(0, 0.55, sujo, 0.85), (0.55, 1.6, 0.85, 1.0), (1.6, H, 1.0, 0.9)]
    for a, b, ca, cb in faixas:
        for z, s in ((0.14, 1), (-0.14, -1)):
            p = [(-s, a, z), (s, a, z), (s, b, z), (-s, b, z)]
            m.poligono(tijolo, p, uv=np.array([((x * s + 1) / 2, -y / 2) for x, y, _ in p]), cores=[(ca,) * 3, (ca,) * 3, (cb,) * 3, (cb,) * 3])
    m.caixa(bloco, (0, 0.13, 0), (2, 0.26, 0.42), chao=0.45, afina=1.0, cor=(0.8,) * 3, faces="YzZ")
    m.caixa(bloco, (0, H - 0.05, 0), (2, 0.14, 0.40), cor=(1.05, 1.05, 1.05), faces="yYzZ")
    for x in (-1, 1):
        m.caixa(bloco, (x * 0.999, H / 2, 0), (0.002, H, 0.28), cor=(0.6,) * 3, faces="xX")


def parede_alta(m, tijolo, bloco, costela=True):
    """Segundo lance da parede, só na terceira pessoa; some no escuro lá em cima."""
    for z, s in ((0.14, 1), (-0.14, -1)):
        p = [(-s, H, z), (s, H, z), (s, TETO, z), (-s, TETO, z)]
        m.poligono(tijolo, p, uv=np.array([((x * s + 1) / 2, -y / 2) for x, y, _ in p]), cores=[(0.85,) * 3, (0.85,) * 3, (0.25,) * 3, (0.25,) * 3])
    if costela:
        m.caixa(bloco, (-1, (H + TETO) / 2, 0), (0.3, TETO - H, 0.5), cor=(0.35,) * 3, chao=2.2, faces="xXzZ")


def pilar(m, bloco, capitel, lados=8):
    m.caixa(bloco, (0, 0.14, 0), (0.8, 0.28, 0.8), chao=0.5, faces="xXYzZ")
    m.torno(bloco, [(0.32, 0.28), (0.27, 0.5), (0.25, 1.9), (0.3, 2.05)], lados, chao=0.6, tampa=False)
    m.caixa(capitel, (0, 2.17, 0), (0.7, 0.26, 0.7), faces="xXyYzZ")


def arco(m, bloco, detalhe, largura=4.0):
    """Portal de 4 m (duas casas) entre a sala e o corredor."""
    for s in (-1, 1):
        m.caixa(bloco, (s * (largura / 2 - 0.14), 0.95, 0), (0.34, 1.9, 0.56), chao=0.5, faces="xXzZ")
        m.caixa(detalhe, (s * (largura / 2 - 0.16), 0.14, 0), (0.46, 0.28, 0.66), chao=0.5, faces="xXYzZ")
        m.caixa(detalhe, (s * (largura / 2 - 0.2), 1.95, 0), (0.5, 0.16, 0.64), faces="xXyYzZ")
    n = 9
    for i in range(n):
        a = math.pi * (i + 0.5) / n
        r = largura / 2 - 0.12
        c = (math.cos(a) * r, 1.95 + math.sin(a) * 0.62, 0)
        incl = math.degrees(math.atan2(0.62 * math.cos(a), -math.sin(a) * r))
        m.caixa(detalhe if i == n // 2 else bloco, c, (math.pi * r / n * 0.86 if 1 < i < n - 2 else 0.5, 0.34 if i != n // 2 else 0.46, 0.5), rot(z=incl + 180), cor=(m.rng.uniform(0.8, 1.05),) * 3)


def piso(m, tex, fundo, relevo=0.02):
    """Laje de 1 m: quatro cantos com alturas quase iguais e um tom próprio."""
    t = m.rng.uniform(0.9, 1.06)
    ox, oz = m.rng.integers(0, 2, 2) * 0.5
    p = [(-0.5, 0, 0.5), (0.5, 0, 0.5), (0.5, 0, -0.5), (-0.5, 0, -0.5)]
    m.poligono(tex, p, uv=np.array([(x / 2 + 0.25 + ox, z / 2 + 0.25 + oz) for x, _, z in p]), cor=(t,) * 3)


def chama(m, x, y, z, k=1.0):
    m.torno("for_brasa", [(0.0, 0), (0.035 * k, 0.05 * k), (0.02 * k, 0.11 * k), (0, 0.17 * k)], 5, (x, y, z), cor=(1, 1, 1))


def cranio(m, c, k=1.0, giro=None, mat="oss_osso"):
    """Crânio com olhos fundos, virado para +Z."""
    g = giro if giro is not None else np.eye(3)
    c = np.asarray(c, float)
    q = lambda *v: c + g @ (np.array(v, float) * k)
    m.pedra(mat, q(0, 0.03, -0.015), (0.105 * k, 0.11 * k, 0.125 * k), giro=g, rugoso=0.04)
    m.caixa(mat, q(0, -0.045, 0.05), (0.13 * k, 0.09 * k, 0.11 * k), g, afina=1.15)
    m.caixa(mat, q(0, -0.105, 0.05), (0.10 * k, 0.045 * k, 0.095 * k), g, cor=(0.8,) * 3)
    for s in (-1, 1):
        m.caixa("com_escuro", q(s * 0.042, 0.015, 0.096), (0.05 * k, 0.048 * k, 0.03 * k), g)
    m.caixa("com_escuro", q(0, -0.035, 0.105), (0.022 * k, 0.03 * k, 0.012 * k), g)
    m.caixa("com_escuro", q(0, -0.084, 0.09), (0.09 * k, 0.012 * k, 0.03 * k), g)


def femur(m, a, b, k=1.0, mat="oss_osso", cor=(1, 1, 1)):
    a, b = np.asarray(a, float), np.asarray(b, float)
    m.haste(mat, a, b, 0.042 * k, 0.042 * k, 5, cor, meio=0.022 * k)


# ------------------------------------------------------------------ As Cisternas

@faz("parede_a", "cisternas", 1)
def _(m): parede_base(m, "cis_parede", "cis_bloco")

@faz("parede_b", "cisternas", 2)
def _(m):
    parede_base(m, "cis_parede", "cis_bloco")
    m.caixa("cis_bloco", (0, 1.05, 0.2), (0.62, 2.1, 0.34), afina=0.86, chao=0.45)
    m.caixa("cis_bloco", (0, 0.16, 0.26), (0.86, 0.32, 0.52), chao=0.45)

@faz("parede_c", "cisternas", 3)
def _(m):
    # Boca de esgoto escorrendo.
    parede_base(m, "cis_parede", "cis_bloco")
    m.torno("com_ferro", [(0.36, 0), (0.36, 0.22), (0.27, 0.22), (0.27, 0.02)], 10, (0, 1.12, 0.13), rot(x=90), tampa=False)
    m.torno("com_escuro", [(0.28, 0), (0.28, 0.01)], 10, (0, 1.12, 0.15), rot(x=90))
    for x in (-0.13, 0, 0.13):
        m.caixa("com_ferro", (x, 1.12, 0.31), (0.035, 0.54, 0.035))
    m.poligono("cis_limo", [(-0.2, 0.2, 0.225), (0.24, 0.2, 0.225), (0.12, 0.9, 0.16), (-0.12, 0.9, 0.16)], cor=(0.8, 0.9, 0.8))

@faz("parede_d", "cisternas", 4)
def _(m):
    # Nicho com grade.
    parede_base(m, "cis_parede", "cis_bloco")
    m.caixa("com_escuro", (0, 1.2, 0.15), (0.9, 1.0, 0.02))
    for x, y, w, h in ((-0.5, 1.2, 0.12, 1.2), (0.5, 1.2, 0.12, 1.2), (0, 0.66, 1.12, 0.12), (0, 1.76, 1.12, 0.14)):
        m.caixa("cis_bloco", (x, y, 0.2), (w, h, 0.18))
    for x in (-0.27, -0.09, 0.09, 0.27):
        m.caixa("com_ferro", (x, 1.2, 0.2), (0.04, 1.0, 0.04))
    m.caixa("com_ferro", (0, 1.25, 0.2), (0.9, 0.05, 0.05))

@faz("parede_alta", "cisternas", 5)
def _(m): parede_alta(m, "cis_parede", "cis_bloco")

for i, v in enumerate("abc"):
    @faz("piso_" + v, "cisternas", 10 + i)
    def _(m): piso(m, "cis_piso", "cis_fundo")

@faz("piso_fundo", "cisternas", 14)
def _(m):
    p = [(-0.5, -0.02, 0.5), (0.5, -0.02, 0.5), (0.5, -0.02, -0.5), (-0.5, -0.02, -0.5)]
    m.poligono("cis_fundo", p, cor=(0.9,) * 3)

@faz("pilar", "cisternas", 15)
def _(m): pilar(m, "cis_bloco", "cis_bloco")

@faz("arco", "cisternas", 16)
def _(m): arco(m, "cis_bloco", "cis_bloco")

@faz("canos", "cisternas", 17)
def _(m):
    for i, (x, y) in enumerate([(-0.28, 0.16), (0.06, 0.16), (0.38, 0.16), (-0.1, 0.44), (0.22, 0.44)]):
        c = (m.rng.uniform(0.7, 1.05),) * 3
        g = rot(x=90)
        o = (x, y, -0.62 + 0.05 * (i % 3))
        m.torno("com_ferro", [(0.15, 0), (0.15, 1.2), (0.11, 1.2), (0.11, 0.0)], 8, o, g, c, tampa=False)
        m.torno("com_ferro", [(0.18, 1.1), (0.18, 1.2)], 8, o, g, c)
        m.torno("com_escuro", [(0.115, 1.17), (0.115, 1.18)], 8, o, g)

@faz("cogumelos", "cisternas", 18)
def _(m):
    # Cogumelos de luz: a única lâmpada que os afogados não apagam.
    m.pedra("cis_bloco", (0, 0.05, 0), (0.42, 0.14, 0.36), (0.6,) * 3)
    for x, z, h, r in [(-0.12, 0.05, 0.55, 0.2), (0.14, -0.06, 0.38, 0.16), (0.05, 0.18, 0.24, 0.12), (-0.24, -0.14, 0.3, 0.12), (0.28, 0.14, 0.18, 0.09)]:
        m.haste("bic_dente", (x, 0.05, z), (x * 1.15, h, z * 1.15), 0.045, 0.03, 5)
        m.torno("com_runas", [(r, 0), (r * 0.92, r * 0.35), (r * 0.5, r * 0.75), (0, r * 0.85)], 7, (x * 1.15, h - 0.03, z * 1.15), cor=(0.75, 1, 0.95), densidade=0.4)

@faz("estatua", "cisternas", 19)
def _(m):
    # Aguadeira de pedra sem rosto.
    m.caixa("cis_bloco", (0, 0.2, 0), (0.8, 0.4, 0.8), chao=0.5)
    m.torno("com_pedra", [(0.3, 0.4), (0.24, 0.9), (0.19, 1.25), (0.26, 1.55), (0.2, 1.68), (0.08, 1.74)], 8, chao=0.6)
    m.pedra("com_pedra", (0, 1.88, 0), (0.13, 0.16, 0.14), rugoso=0.06)
    m.torno("com_pedra", [(0.1, 0), (0.2, 0.14), (0.17, 0.32), (0.1, 0.4), (0.13, 0.46)], 8, (0, 1.05, 0.3), rot(x=28))
    for s in (-1, 1):
        m.haste("com_pedra", (s * 0.25, 1.52, 0), (s * 0.18, 1.2, 0.26), 0.075, 0.06, 6)

@faz("carroca", "cisternas", 20)
def _(m):
    m.caixa("com_madeira_escura", (0, 0.5, 0), (0.8, 0.08, 1.1))
    for s in (-1, 1):
        m.caixa("com_madeira", (s * 0.4, 0.66, 0), (0.06, 0.28, 1.1))
        m.torno("com_madeira_escura", [(0.3, -0.04), (0.3, 0.04)], 10, (s * 0.5, 0.3, 0.1), rot(z=90))
        m.torno("com_ferro", [(0.08, -0.07), (0.08, 0.07)], 6, (s * 0.5, 0.3, 0.1), rot(z=90))
        m.haste("com_madeira", (s * 0.3, 0.5, 0.5), (s * 0.3, 0.12, 1.0), 0.04, 0.035, 5)
    m.pedra("cis_bloco", (0.1, 0.62, -0.2), 0.2); m.pedra("cis_bloco", (-0.16, 0.6, 0.12), 0.16)

# ------------------------------------------------------------------ O Ossário

@faz("parede_a", "ossario", 1)
def _(m): parede_base(m, "oss_parede", "oss_bloco")

@faz("parede_b", "ossario", 2)
def _(m):
    # Prateleira de crânios de ponta a ponta.
    parede_base(m, "oss_parede", "oss_bloco")
    p = [(-1, 0.55, 0.2), (1, 0.55, 0.2), (1, 1.75, 0.2), (-1, 1.75, 0.2)]
    m.poligono("oss_cranios", p, uv=np.array([((x + 1) / 2, -y / 2) for x, y, _ in p]), cor=(0.95,) * 3)
    p = [(-1, 0.26, 0.21), (1, 0.26, 0.21), (1, 0.5, 0.21), (-1, 0.5, 0.21)]
    m.poligono("oss_femures", p, uv=np.array([((x + 1) / 2, -y / 2) for x, y, _ in p]), cor=(0.7,) * 3)
    for y in (0.53, 1.79):
        m.caixa("oss_bloco", (0, y, 0.2), (2, 0.09, 0.2), faces="yYzZ")

@faz("parede_c", "ossario", 3)
def _(m):
    # Dois nichos de sepultura com mortos enfaixados.
    parede_base(m, "oss_parede", "oss_bloco")
    for y in (0.42, 1.24):
        m.caixa("com_escuro", (0, y + 0.3, 0.15), (1.6, 0.6, 0.02))
        m.caixa("oss_bloco", (0, y - 0.02, 0.24), (1.76, 0.1, 0.28))
        m.haste("oss_pano", (-0.68, y + 0.13, 0.24), (0.42, y + 0.15, 0.24), 0.08, 0.14, 6, cor=(1.1, 0.95, 0.8))
        m.pedra("oss_osso", (0.6, y + 0.15, 0.25), (0.13, 0.12, 0.11), rugoso=0.05)
    for x in (-0.86, 0.86):
        m.caixa("oss_bloco", (x, 1.1, 0.2), (0.14, 1.6, 0.18))
    m.caixa("oss_bloco", (0, 1.92, 0.2), (1.86, 0.14, 0.2))

@faz("parede_d", "ossario", 4)
def _(m):
    # Coluna de fêmures com um crânio no alto.
    parede_base(m, "oss_parede", "oss_bloco")
    m.caixa("oss_femures", (0, 0.95, 0.24), (0.5, 1.5, 0.24), chao=0.5)
    m.caixa("oss_bloco", (0, 0.14, 0.26), (0.72, 0.28, 0.42), chao=0.45)
    m.caixa("oss_bloco", (0, 1.74, 0.25), (0.66, 0.12, 0.36))
    cranio(m, (0, 1.94, 0.3), 1.35)

@faz("parede_alta", "ossario", 5)
def _(m): parede_alta(m, "oss_parede", "oss_bloco")

for i, v in enumerate("abc"):
    @faz("piso_" + v, "ossario", 10 + i)
    def _(m):
        piso(m, "oss_piso", "oss_fundo")
        if v == "c":
            femur(m, (-0.2, 0.03, -0.1), (0.22, 0.03, 0.12), 0.8, "oss_osso_velho")

@faz("piso_fundo", "ossario", 14)
def _(m):
    p = [(-0.5, -0.02, 0.5), (0.5, -0.02, 0.5), (0.5, -0.02, -0.5), (-0.5, -0.02, -0.5)]
    m.poligono("oss_fundo", p)

@faz("ossos_soltos", "ossario", 13)
def _(m):
    # Vala rasa cheia de ossos (atrasa o passo).
    for i in range(9):
        a = m.rng.uniform(0, math.tau); x, z = m.rng.uniform(-0.75, 0.75, 2); d = m.rng.uniform(0.15, 0.3)
        y = m.rng.uniform(0.03, 0.12)
        femur(m, (x - math.cos(a) * d, y, z - math.sin(a) * d), (x + math.cos(a) * d, m.rng.uniform(0.03, 0.14), z + math.sin(a) * d), 1.0, m.rng.choice(["oss_osso", "oss_osso_velho"]))
    for i in range(3):
        cranio(m, (*m.rng.uniform(-0.7, 0.7, 1), 0.1, *m.rng.uniform(-0.7, 0.7, 1)), 0.95, rot(m.rng.uniform(-40, 20), m.rng.uniform(0, 360), m.rng.uniform(-30, 30)))

@faz("pilar", "ossario", 15)
def _(m):
    m.caixa("oss_bloco", (0, 0.14, 0), (0.86, 0.28, 0.86), chao=0.5, faces="xXYzZ")
    m.torno("oss_femures", [(0.32, 0.28), (0.30, 1.0), (0.32, 1.86)], 8, chao=0.55, tampa=False, densidade=1.4)
    m.torno("oss_bloco", [(0.36, 0.95), (0.36, 1.08)], 8)
    m.caixa("oss_bloco", (0, 2.12, 0), (0.78, 0.3, 0.78))
    for a in range(4):
        g = rot(y=90 * a)
        cranio(m, g @ np.array([0, 1.75, 0.34]), 1.1, g)

@faz("arco", "ossario", 16)
def _(m):
    arco(m, "oss_bloco", "oss_bloco")
    for s in (-1, 1):
        cranio(m, (s * 1.8, 1.72, 0.34), 1.3)
        cranio(m, (s * 1.8, 1.72, -0.34), 1.3, rot(y=180))

@faz("sarcofago", "ossario", 17)
def _(m):
    m.caixa("oss_bloco", (0, 0.28, 0), (0.86, 0.56, 1.9), chao=0.5)
    m.caixa("oss_bloco", (0.06, 0.63, 0.04), (0.98, 0.14, 2.0), rot(y=4), afina=0.94)
    m.haste("com_pedra_clara", (0.06, 0.72, 0.72), (0.06, 0.74, -0.35), 0.13, 0.19, 6, achata=1.0)
    m.pedra("com_pedra_clara", (0.06, 0.8, -0.62), (0.12, 0.1, 0.15), rugoso=0.05)

@faz("pilha_ossos", "ossario", 18)
def _(m):
    for i in range(16):
        h = i / 16
        a = m.rng.uniform(0, math.tau); r = (1 - h) * 0.35
        x, z = math.cos(a * 3) * r, math.sin(a * 3) * r
        femur(m, (x - math.cos(a) * 0.24, 0.04 + h * 0.3, z - math.sin(a) * 0.24), (x + math.cos(a) * 0.24, 0.07 + h * 0.3, z + math.sin(a) * 0.24), 1.1, m.rng.choice(["oss_osso", "oss_osso_velho"]))
    for x, y, z, a in [(0, 0.44, 0.02, 10), (0.26, 0.2, 0.2, 40), (-0.25, 0.2, 0.2, -30), (0.1, 0.2, -0.28, 170), (-0.3, 0.12, -0.12, 240)]:
        cranio(m, (x, y, z), 1.1, rot(y=a))

@faz("urna", "ossario", 19)
def _(m):
    m.torno("com_vaso", [(0.13, 0), (0.24, 0.2), (0.25, 0.36), (0.14, 0.52), (0.18, 0.58)], 8, chao=0.6, cor=(0.95, 0.85, 0.7))
    m.torno("oss_osso_velho", [(0.255, 0.27), (0.262, 0.33)], 8, tampa=False)
    m.torno("oss_bloco", [(0.19, 0.58), (0.05, 0.66), (0.05, 0.71), (0, 0.72)], 8)

@faz("velas", "ossario", 20)
def _(m):
    m.pedra("oss_cera", (0, 0.02, 0), (0.3, 0.06, 0.26), rugoso=0.2)
    for x, z, h in [(0, 0, 0.4), (0.13, 0.06, 0.26), (-0.12, 0.09, 0.3), (0.05, -0.13, 0.2), (-0.13, -0.09, 0.15), (0.2, -0.08, 0.13)]:
        m.torno("oss_cera", [(0.045, 0), (0.035, h)], 6, (x, 0, z), chao=0.7)
        chama(m, x, h, z, 0.75)
    cranio(m, (0.05, 0.12, 0.24), 0.9, rot(y=12))

@faz("estatua", "ossario", 21)
def _(m):
    # Penitente encapuzado.
    m.caixa("oss_bloco", (0, 0.2, 0), (0.8, 0.4, 0.8), chao=0.5)
    m.torno("com_pedra_clara", [(0.34, 0.4), (0.27, 1.0), (0.25, 1.4), (0.2, 1.62), (0.17, 1.85), (0.1, 2.02), (0, 2.08)], 8, chao=0.55)
    m.caixa("com_escuro", (0, 1.78, 0.15), (0.17, 0.24, 0.08))
    for s in (-1, 1):
        m.haste("com_pedra_clara", (s * 0.25, 1.4, 0.05), (s * 0.03, 1.18, 0.3), 0.09, 0.05, 6)
    m.haste("com_pedra_clara", (0, 1.16, 0.3), (0, 1.42, 0.27), 0.05, 0.02, 5)

@faz("caixao", "ossario", 22)
def _(m):
    m.caixa("com_madeira_escura", (0, 0.2, 0), (0.62, 0.4, 1.8), afina=1.08, chao=0.6)
    m.caixa("com_madeira", (0.16, 0.43, 0.05), (0.72, 0.06, 1.9), rot(y=9, z=-5))
    m.caixa("com_ferro", (0.16, 0.47, -0.3), (0.06, 0.02, 0.6), rot(y=9, z=-5)); m.caixa("com_ferro", (0.16, 0.47, -0.42), (0.3, 0.02, 0.06), rot(y=9, z=-5))

# ------------------------------------------------------------------ As Fornalhas

@faz("parede_a", "fornalhas", 1)
def _(m): parede_base(m, "for_parede", "for_parede")

@faz("parede_b", "fornalhas", 2)
def _(m):
    # Chapas rebitadas e uma viga.
    parede_base(m, "for_parede", "for_parede")
    p = [(-1, 0.26, 0.18), (1, 0.26, 0.18), (1, 1.98, 0.18), (-1, 1.98, 0.18)]
    m.poligono("for_chapa", p, uv=np.array([((x + 1) / 2, -y / 2) for x, y, _ in p]), cores=[(0.6,) * 3, (0.6,) * 3, (1,) * 3, (1,) * 3])
    m.caixa("for_ferro", (0, 2.02, 0.2), (2, 0.14, 0.2), faces="yYzZ")
    m.caixa("for_ferro", (-0.92, 1.1, 0.24), (0.16, 2.0, 0.16), chao=0.6)

@faz("parede_c", "fornalhas", 3)
def _(m):
    # Boca de fornalha acesa.
    parede_base(m, "for_parede", "for_parede")
    m.caixa("for_brasa", (0, 0.78, 0.16), (1.0, 0.86, 0.02))
    for x, y, w, h in ((-0.58, 0.8, 0.2, 1.3), (0.58, 0.8, 0.2, 1.3), (0, 0.28, 1.3, 0.16), (0, 1.36, 1.36, 0.22)):
        m.caixa("for_ferro", (x, y, 0.24), (w, h, 0.24), chao=0.7)
    for x in (-0.3, -0.1, 0.1, 0.3):
        m.caixa("for_ferro", (x, 0.8, 0.26), (0.06, 0.95, 0.05), cor=(0.5,) * 3)
    m.torno("for_ferro", [(0.16, 0), (0.16, 0.9)], 8, (0, 1.4, 0.26), tampa=False)

@faz("parede_d", "fornalhas", 4)
def _(m):
    # Prismas de basalto.
    parede_base(m, "for_parede", "for_parede")
    for i, x in enumerate((-0.8, -0.42, -0.05, 0.36, 0.76)):
        m.torno("for_parede", [(0.24, 0), (0.24, m.rng.uniform(0.9, 2.0))], 6, (x, 0, 0.18 + 0.06 * (i % 2)), chao=0.45, cor=(m.rng.uniform(0.8, 1.05),) * 3)

@faz("parede_alta", "fornalhas", 5)
def _(m): parede_alta(m, "for_parede", "for_chapa")

for i, v in enumerate("abc"):
    @faz("piso_" + v, "fornalhas", 10 + i)
    def _(m):
        piso(m, "for_chapa" if v == "c" else "for_piso", "for_piso")

@faz("piso_fundo", "fornalhas", 14)
def _(m):
    p = [(-0.5, -0.02, 0.5), (0.5, -0.02, 0.5), (0.5, -0.02, -0.5), (-0.5, -0.02, -0.5)]
    m.poligono("for_piso", p, cor=(0.5,) * 3)

@faz("pilar", "fornalhas", 15)
def _(m):
    m.caixa("for_ferro", (0, 0.14, 0), (0.86, 0.28, 0.86), chao=0.5, faces="xXYzZ")
    m.caixa("for_chapa", (0, 1.15, 0), (0.5, 1.8, 0.5), chao=0.5, faces="xXzZ")
    for x in (-0.27, 0.27):
        for z in (-0.27, 0.27):
            m.caixa("for_ferro", (x, 1.15, z), (0.1, 1.8, 0.1), chao=0.6)
    m.caixa("for_ferro", (0, 2.15, 0), (0.8, 0.3, 0.8))
    m.caixa("for_brasa", (0, 1.15, 0), (0.52, 0.22, 0.52), faces="xXzZ")

@faz("arco", "fornalhas", 16)
def _(m): arco(m, "for_parede", "for_ferro")

@faz("bigorna", "fornalhas", 17)
def _(m):
    m.torno("com_madeira_escura", [(0.3, 0), (0.27, 0.42)], 8, chao=0.6)
    m.caixa("for_ferro", (0, 0.49, 0), (0.3, 0.14, 0.24)); m.caixa("for_ferro", (0, 0.6, 0), (0.18, 0.12, 0.16))
    m.caixa("com_aco", (0, 0.73, 0), (0.56, 0.15, 0.24)); m.haste("com_aco", (0.28, 0.74, 0), (0.56, 0.78, 0), 0.09, 0.01, 6)
    m.caixa("for_carvao", (-0.08, 0.82, 0), (0.26, 0.04, 0.06), rot(y=15))

@faz("carrinho", "fornalhas", 18)
def _(m):
    m.caixa("for_chapa", (0, 0.52, 0), (0.72, 0.5, 1.0), afina=1.2, chao=0.7)
    m.pedra("for_carvao", (0, 0.76, 0), (0.36, 0.16, 0.48), rugoso=0.25)
    for x in (-0.36, 0.36):
        for z in (-0.32, 0.32):
            m.torno("for_ferro", [(0.16, -0.04), (0.16, 0.04)], 8, (x, 0.16, z), rot(z=90))

@faz("caldeira", "fornalhas", 19)
def _(m):
    m.torno("for_chapa", [(0.46, 0.1), (0.5, 0.3), (0.5, 1.25), (0.36, 1.55), (0.14, 1.66)], 10, chao=0.6)
    for y in (0.4, 1.2):
        m.torno("for_latao", [(0.525, y), (0.525, y + 0.08)], 10, tampa=False)
    m.caixa("for_brasa", (0, 0.62, 0.5), (0.34, 0.24, 0.04)); m.caixa("for_ferro", (0, 0.45, 0.52), (0.44, 0.07, 0.08)); m.caixa("for_ferro", (0, 0.79, 0.52), (0.44, 0.07, 0.08))
    m.torno("for_ferro", [(0.12, 1.6), (0.12, 2.2)], 7)
    m.torno("for_latao", [(0.09, 0), (0.09, 0.05)], 8, (0.2, 1.05, 0.46), rot(x=90))

@faz("lingotes", "fornalhas", 20)
def _(m):
    for i, (x, y, z) in enumerate([(-0.2, 0.06, -0.12), (0.12, 0.06, -0.12), (-0.2, 0.06, 0.14), (0.12, 0.06, 0.14), (-0.06, 0.18, 0.0), (0.02, 0.3, 0.02)]):
        m.caixa("for_latao" if i % 3 else "com_aco", (x, y, z), (0.28, 0.12, 0.2), rot(y=90 * (i > 3) + 6 * i), afina=0.8)

@faz("engrenagem", "fornalhas", 21)
def _(m):
    g = rot(x=78)
    o = np.array([0, 0.5, -0.12])
    m.torno("for_ferro", [(0.42, -0.06), (0.42, 0.06)], 12, o, g)
    m.torno("for_latao", [(0.13, -0.1), (0.13, 0.1)], 8, o, g)
    for i in range(10):
        a = math.tau * i / 10
        m.caixa("for_ferro", o + g @ np.array([math.cos(a) * 0.47, 0, math.sin(a) * 0.47]), (0.14, 0.12, 0.12), g @ rot(y=-math.degrees(a)))

@faz("braseiro", "fornalhas", 22)
def _(m):
    for i in range(3):
        a = math.tau * i / 3
        m.haste("for_ferro", (math.cos(a) * 0.32, 0, math.sin(a) * 0.32), (math.cos(a) * 0.12, 0.62, math.sin(a) * 0.12), 0.035, 0.035, 5)
    m.torno("for_ferro", [(0.12, 0.55), (0.34, 0.72), (0.38, 0.86), (0.33, 0.86)], 9, tampa=False)
    m.pedra("for_brasa", (0, 0.82, 0), (0.31, 0.1, 0.31), rugoso=0.25)

# ------------------------------------------------------------------ Comuns

@faz("grade", semente=1)
def _(m):
    # Um módulo de 2 m da grade que sobe na emboscada.
    for i in range(7):
        x = -0.86 + i * 0.286
        m.caixa("com_ferro", (x, 1.0, 0), (0.07, 2.0, 0.07), chao=0.6)
        m.haste("com_ferro", (x, 2.0, 0), (x, 2.26, 0), 0.06, 0.0, 4)
    for y in (0.35, 1.05, 1.75):
        m.caixa("com_ferro", (0, y, 0), (2.0, 0.09, 0.05))

@faz("espinhos_base", semente=2)
def _(m):
    m.caixa("com_ferro", (0, 0.012, 0), (1.7, 0.03, 1.7), cor=(0.55,) * 3, faces="xXYzZ")
    for x in (-0.55, -0.18, 0.18, 0.55):
        for z in (-0.55, -0.18, 0.18, 0.55):
            m.plano("com_escuro", (x, 0.03, z), 0.17, 0.17)

@faz("espinhos", semente=3)
def _(m):
    for x in (-0.55, -0.18, 0.18, 0.55):
        for z in (-0.55, -0.18, 0.18, 0.55):
            m.haste("com_aco", (x, -0.8, z), (x, 0.0, z), 0.055, 0.0, 4)

@faz("jato", semente=4)
def _(m):
    # Bocal de fogo no chão.
    m.caixa("for_ferro", (0, 0.012, 0), (1.5, 0.03, 1.5), cor=(0.6,) * 3, faces="xXYzZ")
    m.torno("for_ferro", [(0.34, 0.02), (0.26, 0.1), (0.2, 0.1)], 8, tampa=False)
    m.torno("for_carvao", [(0.21, 0.07), (0.21, 0.08)], 8)

@faz("altar", semente=5)
def _(m):
    m.caixa("com_pedra", (0, 0.1, 0), (1.5, 0.2, 1.0), chao=0.5)
    m.caixa("com_runas", (0, 0.5, 0), (1.05, 0.62, 0.6), chao=0.7)
    m.caixa("com_pedra", (0, 0.88, 0), (1.36, 0.16, 0.84))
    m.torno("com_sangue", [(0.24, 0.965), (0.2, 0.972)], 9)
    m.poligono("com_sangue", [(-0.12, 0.5, 0.425), (0.1, 0.4, 0.425), (0.14, 0.965, 0.425), (-0.16, 0.965, 0.425)])
    m.haste("com_aco", (0.42, 1.0, 0.18), (0.42, 1.0, -0.14), 0.03, 0.0, 4, achata=0.4); m.haste("com_couro", (0.42, 1.0, 0.18), (0.42, 1.0, 0.3), 0.022, 0.022, 5)

@faz("fonte", semente=6)
def _(m):
    m.torno("com_pedra_clara", [(0.78, 0), (0.74, 0.12), (0.62, 0.16), (0.68, 0.5), (0.58, 0.5), (0.54, 0.3)], 10, chao=0.5, tampa=False)
    m.torno("com_pedra_clara", [(0.16, 0.2), (0.12, 0.8), (0.3, 0.96), (0.26, 0.96)], 8, tampa=False)
    m.pedra("com_pedra_clara", (0, 1.1, 0), 0.13, rugoso=0.08)

@faz("fonte_agua", semente=7)
def _(m):
    m.torno("com_runas", [(0.57, 0.42), (0.57, 0.43)], 10, cor=(0.55, 0.95, 1.0), densidade=0.3)
    m.torno("com_runas", [(0.25, 0.93), (0.25, 0.94)], 8, cor=(0.55, 0.95, 1.0), densidade=0.3)

@faz("relicario", semente=8)
def _(m):
    # Onde o guardião cai, sobe o relicário com as três relíquias.
    m.torno("com_pedra", [(0.8, 0), (0.8, 0.12), (0.62, 0.12), (0.62, 0.24)], 8, chao=0.6, densidade=1.0)
    m.torno("com_runas", [(0.34, 0.24), (0.27, 0.9)], 6)
    m.torno("com_pedra", [(0.42, 0.9), (0.46, 1.04)], 8)
    for i in range(3):
        a = math.tau * i / 3 + math.pi / 2
        x, z = math.cos(a) * 0.24, math.sin(a) * 0.24
        m.pedra("for_latao" if i == 0 else "com_runas" if i == 1 else "com_sangue", (x, 1.15, z), 0.09, rugoso=0.12, detalhe=0)

@faz("lapide", semente=9)
def _(m):
    m.caixa("com_pedra", (0, 0.08, 0), (0.9, 0.16, 0.5), chao=0.6)
    m.caixa("com_runas", (0, 0.72, 0), (0.7, 1.15, 0.18), rot(x=-6), chao=0.7)
    m.caixa("com_pedra", (0, 1.32, -0.06), (0.82, 0.12, 0.26), rot(x=-6))

@faz("descida", semente=10)
def _(m):
    # Portal escuro encostado na parede, com degraus que somem lá dentro.
    for s in (-1, 1):
        m.caixa("com_pedra", (s * 0.86, 1.0, -0.35), (0.3, 2.0, 0.6), chao=0.55)
        m.caixa("com_pedra_clara", (s * 0.86, 0.12, -0.32), (0.42, 0.24, 0.72), chao=0.6)
    m.caixa("com_pedra_clara", (0, 2.1, -0.35), (2.1, 0.3, 0.7))
    m.pedra("com_runas", (0, 2.1, 0.02), (0.18, 0.2, 0.08), rugoso=0.05)
    m.caixa("com_escuro", (0, 1.0, -0.55), (1.45, 2.0, 0.04), faces="Z", cor=(0.4,) * 3)
    for i in range(4):
        k = 0.8 - i * 0.2
        m.caixa("com_pedra", (0, 0.05 - i * 0.012, 0.12 - i * 0.17), (1.44, 0.08, 0.17), cor=(k,) * 3)

@faz("lampiao", semente=11)
def _(m):
    m.torno("com_ferro", [(0.05, 0), (0.05, 0.02)], 6); m.torno("for_brasa", [(0.035, 0.02), (0.035, 0.13)], 6); m.torno("com_ferro", [(0.055, 0.13), (0.02, 0.18)], 6)

@faz("escombros", semente=12)
def _(m):
    for i in range(9):
        a = m.rng.uniform(0, math.tau); r = m.rng.uniform(0, 0.36); s = m.rng.uniform(0.08, 0.22)
        m.pedra("com_pedra", (math.cos(a) * r, s * 0.5, math.sin(a) * r), s, (m.rng.uniform(0.6, 1),) * 3, rugoso=0.25, detalhe=0)

print(total, "peças")
