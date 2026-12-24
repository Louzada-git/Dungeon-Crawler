"""Pinta as texturas das regiões: pequenas, sem emenda e com poucas cores, para
combinar com o filtro PSX. Rode: python3 texturas.py
"""
import math
import zlib

import numpy as np
from PIL import Image

from malha import TEXTURAS

N = 128


def rng(nome):
    return np.random.default_rng(zlib.crc32(nome.encode()))


def ruido(r, escala, n=N):
    """Ruído suave que repete nas bordas; valores de -1 a 1."""
    g = r.uniform(-1, 1, (escala, escala))
    x = np.arange(n) * escala / n
    i = x.astype(int); f = x - i; f = f * f * (3 - 2 * f)
    j = (i + 1) % escala
    a = g[np.ix_(i, i)] * (1 - f) + g[np.ix_(i, j)] * f
    b = g[np.ix_(j, i)] * (1 - f) + g[np.ix_(j, j)] * f
    return a * (1 - f[:, None]) + b * f[:, None]


def nuvem(r, n=N):
    return ruido(r, 4, n) * 0.5 + ruido(r, 9, n) * 0.3 + ruido(r, 21, n) * 0.2


def grava(nome, img, niveis=28):
    img = np.clip(img, 0, 1)
    img = np.round(img * niveis) / niveis
    TEXTURAS.mkdir(parents=True, exist_ok=True)
    Image.fromarray((img * 255).astype(np.uint8)).save(TEXTURAS / (nome + ".png"))


def cor(hexa):
    return np.array([int(hexa[i:i + 2], 16) for i in (0, 2, 4)]) / 255


def pinta(tom, base):
    """Tom (-1..1) vira cor: sombra puxa para o frio e luz para o quente."""
    b = cor(base)
    t = tom[..., None]
    sombra = b * np.array([0.30, 0.34, 0.42])
    luz = np.clip(b * np.array([1.55, 1.48, 1.32]), 0, 1)
    return np.where(t < 0, b + (b - sombra) * t, b + (luz - b) * t)


def tijolos(nome, base, fileiras=5, colunas=2, junta=2.2, varia=0.22, gasto=0.35, limo=None, junta_cor=None):
    r = rng(nome)
    y, x = np.mgrid[0:N, 0:N].astype(float)
    x = (x + nuvem(r) * 1.6) % N; y = (y + nuvem(r) * 1.6) % N
    fh = N / fileiras; lw = N / colunas
    fil = np.floor(y / fh).astype(int) % fileiras
    desl = np.array([(0.5 if i % 2 else 0.0) + r.uniform(-0.12, 0.12) for i in range(fileiras)])
    px = (x + desl[fil] * lw) % N
    col = np.floor(px / lw).astype(int) % colunas
    dx = px % lw; dy = y % fh
    borda = np.minimum(np.minimum(dx, lw - dx), np.minimum(dy, fh - dy))
    tijolo = r.uniform(-1, 1, (fileiras, colunas))[fil, col]
    tom = tijolo * varia + nuvem(r) * gasto + r.uniform(-1, 1, (N, N)) * 0.09
    # Chanfro: luz em cima e à esquerda, sombra embaixo e à direita.
    chanfro = 5.0
    tom += np.clip(1 - (dy - junta) / chanfro, 0, 1) * 0.34 + np.clip(1 - (dx - junta) / chanfro, 0, 1) * 0.16
    tom -= np.clip(1 - (fh - dy - junta) / chanfro, 0, 1) * 0.40 + np.clip(1 - (lw - dx - junta) / chanfro, 0, 1) * 0.22
    # Lascas
    tom -= (ruido(r, 26) > 0.62) * 0.28
    img = pinta(np.clip(tom, -1, 1), base)
    jc = cor(junta_cor) if junta_cor else cor(base) * 0.30
    img = np.where((borda < junta)[..., None], jc * (1 + 0.3 * nuvem(r))[..., None], img)
    if limo:
        m = np.clip((ruido(r, 5) * 0.6 + ruido(r, 14) * 0.5 - 0.12) * 3, 0, 1) * 0.75
        img = img * (1 - m[..., None]) + cor(limo) * (0.8 + 0.5 * r.uniform(-1, 1, (N, N)))[..., None] * m[..., None]
    grava(nome, img)


def lajes(nome, base, pedras=9, junta=2.6, varia=0.25, gasto=0.3, junta_cor=None, mancha=None, brilho_junta=None):
    """Lajes irregulares (Voronoi sem emenda)."""
    r = rng(nome)
    y, x = np.mgrid[0:N, 0:N].astype(float)
    lado = int(math.ceil(math.sqrt(pedras)))
    pts = np.array([((i + 0.5 + r.uniform(-0.32, 0.32)) * N / lado, (j + 0.5 + r.uniform(-0.32, 0.32)) * N / lado) for i in range(lado) for j in range(lado)])
    d = []
    for px, py in pts:
        ax = np.abs(x - px); ay = np.abs(y - py)
        d.append(np.maximum(np.minimum(ax, N - ax), np.minimum(ay, N - ay)) * 0.65 + np.hypot(np.minimum(ax, N - ax), np.minimum(ay, N - ay)) * 0.35)
    d = np.array(d); o = np.argsort(d, 0)
    d1 = np.take_along_axis(d, o[:1], 0)[0]; d2 = np.take_along_axis(d, o[1:2], 0)[0]
    borda = (d2 - d1)
    tom = r.uniform(-1, 1, len(pts))[o[0]] * varia + nuvem(r) * gasto + r.uniform(-1, 1, (N, N)) * 0.08
    gy, gx = np.gradient(np.minimum(borda, 9))
    tom += (gy * 0.32 + gx * 0.16) * (borda < 9)
    tom -= (ruido(r, 30) > 0.66) * 0.25
    img = pinta(np.clip(tom, -1, 1), base)
    if mancha:
        m = np.clip((nuvem(r) - 0.05) * 3.5, 0, 1) * 0.6
        img = img * (1 - m[..., None]) + cor(mancha) * m[..., None]
    jm = np.clip((junta - borda) / 1.2 + 0.5, 0, 1)[..., None]
    jc = cor(junta_cor) if junta_cor else cor(base) * 0.28
    img = img * (1 - jm) + jc * jm
    grava(nome, img)
    if brilho_junta:
        q = np.clip(1 - borda / 4.0, 0, 1) * np.clip(nuvem(r) * 2.2 + 0.35, 0, 1)
        grava(nome + "_luz", cor(brilho_junta) * q[..., None])


def material(nome, base, tipo, forca=0.35):
    r = rng(nome)
    y, x = np.mgrid[0:N, 0:N].astype(float)
    w = math.tau / N
    t = nuvem(r) * forca + r.uniform(-1, 1, (N, N)) * 0.07
    if tipo == "madeira":
        t += np.sin((x + 5 * np.sin(y * w * 1) + 3 * ruido(r, 7)) * w * 9) * 0.13 + np.where(x % 32 < 1.6, -0.55, 0) + r.uniform(-0.2, 0.2, 4)[(x // 32).astype(int)]
    elif tipo == "metal":
        t += np.where(ruido(r, 24) > 0.5, 0.3, 0) + ruido(r, 60) * 0.12
    elif tipo == "chapa":
        b = np.minimum(np.minimum(x % 64, 64 - x % 64), np.minimum(y % 64, 64 - y % 64))
        t += np.where(b < 2, -0.7, 0) + np.where((b >= 2) & (b < 4), 0.22, 0)
        for cx in (8, 56, 72, 120):
            for cy in (8, 56, 72, 120):
                d = np.hypot(x - cx, y - cy)
                t += np.where(d < 3.4, 0.35 - (y - cy) * 0.14, 0) - np.where((d >= 3.4) & (d < 4.6), 0.4, 0)
    elif tipo == "pano":
        t += np.where((x.astype(int) + y.astype(int)) % 2 == 0, 0.06, -0.06) + np.sin(x * w * 6 + 2 * ruido(r, 5)) * 0.22
    elif tipo == "osso":
        t += np.where(ruido(r, 28) > 0.6, -0.35, 0) + ruido(r, 48) * 0.1 - np.clip(ruido(r, 6) - 0.25, 0, 1) * 0.7
    elif tipo == "carne":
        t += np.abs(ruido(r, 11)) * -0.6 + 0.12
    elif tipo == "pedra":
        t += -np.where(np.abs(ruido(r, 6)) < 0.035, 0.6, 0) - (ruido(r, 30) > 0.6) * 0.25
    img = pinta(np.clip(t, -1, 1), base)
    if tipo in ("metal", "chapa"):
        m = np.clip((ruido(r, 8) - 0.2) * 2.6, 0, 1) * 0.6
        img = img * (1 - m[..., None]) + cor("5a3018") * m[..., None]
    grava(nome, img)


def cranios(nome):
    """Parede de crânios e ossos longos empilhados."""
    r = rng(nome)
    y, x = np.mgrid[0:N, 0:N].astype(float)
    img = np.ones((N, N, 3)) * cor("1a130d")
    osso = cor("b7a47f")
    passo = 32
    for fila in range(4):
        for k in range(-1, 5):
            cx = k * passo + (passo / 2 if fila % 2 else 0) + r.uniform(-1.5, 1.5)
            cy = fila * passo + 15 + r.uniform(-1.5, 1.5)
            tom = r.uniform(0.72, 1.05)
            for ox in (-N, 0, N):
                dx, dy = x - cx - ox, y - cy
                cr = np.hypot(dx / 13.5, (dy + 1.5) / 12.5)
                q = np.hypot(dx / 8.5, (dy - 10) / 5.5)
                m = (cr < 1) | (q < 1)
                luz = np.clip(1.10 - 0.55 * np.minimum(cr, 1) ** 2 - dy * 0.018 - dx * 0.008, 0.3, 1.25) * tom
                img = np.where(m[..., None], osso * luz[..., None], img)
                olho = (np.hypot((np.abs(dx) - 5.4) / 3.7, (dy - 1) / 3.5) < 1) | ((np.abs(dx) < 1.9 - (6.2 - dy) * 0.25) & (dy > 3.5) & (dy < 7.5))
                img = np.where((olho & m)[..., None], cor("150d08"), img)
                dente = (np.abs(dx) < 6) & (dy > 10.5) & (dy < 14) & (np.floor(dx + 60) % 3 == 0)
                img = np.where((dente & m)[..., None], cor("3a2a1a"), img)
    img *= (1 + 0.18 * nuvem(r) + 0.05 * r.uniform(-1, 1, (N, N)))[..., None]
    grava(nome, img)


def ossos_deitados(nome):
    """Pontas de fêmures empilhados, vistas de frente."""
    r = rng(nome)
    y, x = np.mgrid[0:N, 0:N].astype(float)
    img = np.ones((N, N, 3)) * cor("1c140d")
    for fila in range(8):
        for k in range(-1, 9):
            cx = k * 16 + (8 if fila % 2 else 0) + r.uniform(-1, 1); cy = fila * 16 + 8 + r.uniform(-1, 1)
            tom = r.uniform(0.6, 1.0)
            for ox in (-N, 0, N):
                dx, dy = x - cx - ox, y - cy
                d = np.minimum(np.hypot(dx + 2.8, dy), np.hypot(dx - 2.8, dy))
                m = d < 5
                luz = np.clip(1.1 - (d / 5) ** 2 * 0.5 - dy * 0.05, 0.3, 1.2) * tom
                img = np.where(m[..., None], cor("ae9a74") * luz[..., None], img)
    img *= (1 + 0.15 * nuvem(r))[..., None]
    grava(nome, img)


def brasa(nome, escura="1b1210", clara="ff9a2e", quente="ffe08a", densidade=7, largura=0.10):
    """Crosta escura com rachaduras acesas."""
    r = rng(nome)
    c = np.minimum(np.abs(ruido(r, densidade)), np.abs(ruido(r, densidade + 4)) * 1.3)
    k = np.clip(1 - c / largura, 0, 1)
    img = cor(escura) * (1 + 0.6 * nuvem(r) + 0.15 * r.uniform(-1, 1, (N, N)))[..., None]
    img = img * (1 - k[..., None]) + cor(clara) * k[..., None]
    f = np.clip((k - 0.55) * 2.2, 0, 1)[..., None]
    grava(nome, img * (1 - f) + cor(quente) * f)


def lava(nome):
    r = rng(nome)
    v = nuvem(r) + 0.25 * ruido(r, 16)
    k = np.clip(v * 1.1 + 0.55, 0, 1)[..., None]
    img = cor("7a1406") * (1 - k) + cor("ff7a18") * k
    q = np.clip((v - 0.28) * 3, 0, 1)[..., None]
    img = img * (1 - q) + cor("ffd66b") * q
    crosta = np.clip((-v - 0.18) * 5, 0, 1)[..., None]
    grava(nome, img * (1 - crosta) + cor("2a0f0a") * crosta)


def agua(nome, funda, clara):
    r = rng(nome)
    a = np.abs(ruido(r, 6) + 0.5 * ruido(r, 13))
    k = np.clip(1 - a / 0.09, 0, 1)[..., None] * 0.65
    img = cor(funda) * (1 + 0.35 * nuvem(r))[..., None]
    grava(nome, img * (1 - k) + cor(clara) * k)


def runas(nome, fundo, risco):
    r = rng(nome)
    y, x = np.mgrid[0:N, 0:N].astype(float)
    t = nuvem(r) * 0.3 + r.uniform(-1, 1, (N, N)) * 0.07
    img = pinta(t, fundo)
    for ly in range(5):
        for lx in range(6):
            ox, oy = 10 + lx * 19, 14 + ly * 22
            for _ in range(int(r.integers(2, 5))):
                a = np.array([ox + r.integers(0, 3) * 5, oy + r.integers(0, 3) * 6]); b = np.array([ox + r.integers(0, 3) * 5, oy + r.integers(0, 3) * 6])
                ab = b - a; k = max(1, ab @ ab)
                u = np.clip(((x - a[0]) * ab[0] + (y - a[1]) * ab[1]) / k, 0, 1)
                d = np.hypot(x - a[0] - u * ab[0], y - a[1] - u * ab[1])
                img = np.where((d < 1.2)[..., None], cor(risco), img)
    grava(nome, img)


if __name__ == "__main__":
    # As Cisternas: pedra fria e úmida, com limo.
    tijolos("cis_parede", "566663", 5, 2, limo="3c5a34")
    tijolos("cis_bloco", "62706a", 2, 1, varia=0.12, limo="42603a")
    lajes("cis_piso", "5b6864", 9, mancha="3a4f4b")
    lajes("cis_fundo", "33433f", 16, mancha="22342f")
    material("cis_limo", "47632f", "carne", 0.5)
    agua("cis_agua", "1c4a4c", "7fc4b4")
    # O Ossário: terra seca, pedra amarelada e osso.
    tijolos("oss_parede", "7a6549", 6, 3, varia=0.28, gasto=0.42)
    tijolos("oss_bloco", "8a7454", 2, 1, varia=0.12, gasto=0.45)
    lajes("oss_piso", "6b573f", 16, junta=2.0, mancha="4c3a28")
    lajes("oss_fundo", "3d2f22", 25, mancha="241a12")
    cranios("oss_cranios")
    ossos_deitados("oss_femures")
    material("oss_osso", "c2b08a", "osso", 0.3)
    material("oss_osso_velho", "8f7a55", "osso", 0.4)
    material("oss_pano", "4a1f22", "pano", 0.4)
    material("oss_pano_negro", "26202a", "pano", 0.4)
    material("oss_cera", "d8c48e", "carne", 0.15)
    # As Fornalhas: basalto, ferro e fogo.
    tijolos("for_parede", "3f3734", 4, 2, varia=0.25, gasto=0.4, junta_cor="140d0c")
    material("for_chapa", "4d4644", "chapa", 0.3)
    lajes("for_piso", "443b38", 9, junta=2.4, junta_cor="1a0e0b", mancha="2a2220")
    brasa("for_brasa")
    brasa("for_carvao", "171314", "d9480f", "ff9a2e", 9, 0.05)
    lava("for_lava")
    material("for_ferro", "57504e", "metal", 0.35)
    material("for_latao", "a5793a", "metal", 0.35)
    # Comuns
    material("com_madeira", "6a4a2c", "madeira", 0.25)
    material("com_madeira_escura", "3d2a1b", "madeira", 0.25)
    material("com_ferro", "5d6161", "metal", 0.35)
    material("com_aco", "9aa2a4", "metal", 0.25)
    material("com_pedra", "6d6b66", "pedra", 0.4)
    material("com_pedra_clara", "a39c8c", "pedra", 0.35)
    material("com_corda", "7d6840", "pano", 0.2)
    material("com_couro", "4b3222", "carne", 0.3)
    material("com_sangue", "5a1012", "carne", 0.5)
    material("com_vaso", "8a5a3a", "carne", 0.2)
    material("com_escuro", "07090a", "pedra", 0.3)
    runas("com_runas", "4c4f52", "8fe0d0")
    # Bichos
    material("bic_sangue", "6b2430", "carne", 0.6)
    material("bic_ventre", "b08a72", "carne", 0.4)
    material("bic_dente", "d9cfae", "osso", 0.2)
    material("bic_carvao", "221c1c", "pedra", 0.6)
    print("texturas:", len(list(TEXTURAS.glob("*.png"))))
