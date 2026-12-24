"""Pinta as texturas das regiões a partir do relevo: cada pedra tem altura, quina
gasta, lasca e rachadura; a cor, a sujeira e o mapa de normais saem daí.
Tudo repete sem emenda. Rode: python3 texturas.py

Paredes e pisos (LARGAS) cobrem 4 m em 512 px e são presas ao mundo pelo jogo
(Visuals); os demais materiais cobrem 2 m em 256 px.
"""
import math
import zlib

import numpy as np
from PIL import Image
from scipy import ndimage
from scipy.spatial import cKDTree

from malha import TEXTURAS

LARGAS = ("cis_parede", "cis_piso", "cis_fundo", "oss_parede", "oss_piso", "oss_fundo", "for_parede", "for_piso")


def rng(nome):
    return np.random.default_rng(zlib.crc32(nome.encode()))


def cor(h):
    return np.array([int(h[i:i + 2], 16) for i in (0, 2, 4)]) / 255


def mix(a, b, k):
    k = np.clip(k, 0, 1)
    return a * (1 - k[..., None]) + b * k[..., None]


def degrau(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


class Tela:
    """Um quadrado que repete, com `lado` metros."""

    def __init__(self, nome, n=512, lado=4.0):
        self.nome, self.n, self.lado, self.r = nome, n, lado, rng(nome)
        self.y, self.x = np.mgrid[0:n, 0:n] * (lado / n)
        self.px = lado / n

    def ruido(self, por_metro, oitavas=1, estica=(1, 1)):
        """De -1 a 1. `estica` (y, x) alonga: (0.1, 1) vira escorrido."""
        t = np.zeros((self.n, self.n)); soma = 0
        for o in range(oitavas):
            ey, ex = (max(1, min(self.n, int(round(por_metro * self.lado * e * 2 ** o)))) for e in estica)
            g = self.r.uniform(-1, 1, (ey, ex))
            def eixo(k):
                u = np.arange(self.n) * k / self.n
                i = u.astype(int); f = u - i
                return i, (i + 1) % k, f * f * (3 - 2 * f)
            iy, jy, fy = eixo(ey); ix, jx, fx = eixo(ex)
            a = g[np.ix_(iy, ix)] * (1 - fx) + g[np.ix_(iy, jx)] * fx
            b = g[np.ix_(jy, ix)] * (1 - fx) + g[np.ix_(jy, jx)] * fx
            p = 0.55 ** o
            t += (a * (1 - fy[:, None]) + b * fy[:, None]) * p; soma += p
        return t / soma * 1.35

    def grao(self, k=1.0):
        return self.r.uniform(-k, k, (self.n, self.n))

    def borra(self, a, metros):
        return ndimage.gaussian_filter(a, metros / self.px, mode="wrap")

    def torto(self, metros, por_metro=3):
        """Coordenadas entortadas: nenhuma linha de pedra é reta."""
        return (self.y + self.ruido(por_metro, 2) * metros) % self.lado, (self.x + self.ruido(por_metro, 2) * metros) % self.lado

    def rachas(self, por_metro, largura):
        """Linhas finas quebradas, de 0 a 1."""
        a = np.abs(self.ruido(por_metro, 3)); onde = degrau(0.1, 0.5, self.ruido(por_metro * 0.5, 1))
        return np.clip(1 - a / largura, 0, 1) * onde

    # ------------------------------------------------ desenhos de pedra

    def fiadas(self, alturas, larguras, torto=0.012):
        """Fileiras de blocos de tamanhos variados. Devolve (id, distância à borda, u, v) por ponto."""
        y, x = self.torto(torto)
        r = self.r
        hs = []
        while sum(hs) < self.lado - min(alturas) * 0.5:
            hs.append(r.choice(alturas))
        hs = np.array(hs) * self.lado / sum(hs)
        yb = np.concatenate([[0], np.cumsum(hs)])
        qual = np.zeros_like(x, int); borda = np.zeros_like(x); u = np.zeros_like(x); v = np.zeros_like(x)
        n = 0
        for i in range(len(hs)):
            m = (y >= yb[i]) & (y < yb[i + 1] + 1e-9)
            ws = []
            while sum(ws) < self.lado - min(larguras) * 0.5:
                ws.append(r.choice(larguras) * r.uniform(0.85, 1.15))
            ws = np.array(ws) * self.lado / sum(ws)
            xb = np.concatenate([[0], np.cumsum(ws)]) ; fase = r.uniform(0, self.lado)
            xx = (x[m] + fase) % self.lado
            k = np.clip(np.searchsorted(xb, xx, side="right") - 1, 0, len(ws) - 1)
            dx = np.minimum(xx - xb[k], xb[k + 1] - xx); dy = np.minimum(y[m] - yb[i], yb[i + 1] - y[m])
            quina = 0.035       # cantos arredondados
            a, b = np.maximum(quina - dx, 0), np.maximum(quina - dy, 0)
            borda[m] = np.where((a > 0) & (b > 0), quina - np.hypot(a, b), np.minimum(dx, dy))
            qual[m] = n + k; u[m] = (xx - xb[k]) / ws[k] - 0.5; v[m] = (y[m] - yb[i]) / hs[i] - 0.5
            n += len(ws)
        return qual, borda, u, v, n

    def lajes(self, quantas, torto=0.015):
        """Lajes irregulares (Voronoi que repete)."""
        y, x = self.torto(torto)
        c = int(round(math.sqrt(quantas))); q = self.lado / c
        p = np.array([((i + 0.5 + (0.25 if j % 2 else -0.25) * 0.8 + self.r.uniform(-0.22, 0.22)) * q, (j + 0.5 + self.r.uniform(-0.22, 0.22)) * q) for i in range(c) for j in range(c)]) % self.lado
        copias = np.concatenate([p + np.array([a, b]) * self.lado for a in (-1, 0, 1) for b in (-1, 0, 1)])
        d, i = cKDTree(copias).query(np.stack([y, x], -1).reshape(-1, 2), k=2)
        a, b = copias[i[:, 0]], copias[i[:, 1]]
        borda = (d[:, 1] ** 2 - d[:, 0] ** 2) / (2 * np.linalg.norm(a - b, axis=1))
        pt = np.stack([y, x], -1).reshape(-1, 2) - a
        f = (self.n, self.n)
        return (i[:, 0] % len(p)).reshape(f), borda.reshape(f), (pt[:, 1] / q).reshape(f), (pt[:, 0] / q).reshape(f), len(p)

    def pedras(self, desenho, junta=0.014, fundo=0.030, quina=0.030, tomba=0.010, bruto=0.006, lascas=0.35, rachas=0.5):
        """Relevo (em metros) de um desenho de pedras."""
        qual, borda, u, v, n = desenho
        r = self.r
        perfil = degrau(junta, junta + quina, borda + self.ruido(14, 2) * 0.006)
        h = perfil * fundo
        h += perfil * (r.uniform(-1, 1, n)[qual] * tomba + (r.uniform(-1, 1, n)[qual] * u + r.uniform(-1, 1, n)[qual] * v) * tomba * 1.6)
        h += perfil * (self.ruido(9, 3) * bruto + self.ruido(40, 2) * bruto * 0.5)
        # Lascas: comem a quina de algumas pedras.
        l = degrau(0.25, 0.55, self.ruido(5, 2)) * degrau(junta + 0.07, junta + 0.01, borda) * (r.uniform(0, 1, n)[qual] < lascas)
        h -= l * fundo * 0.6 * perfil
        k = self.rachas(3, 0.05) * (r.uniform(0, 1, n)[qual] < rachas) * perfil
        h -= k * 0.010
        h += (1 - perfil) * self.ruido(30, 2) * 0.003
        return h, perfil, qual, n, k

    # ------------------------------------------------ do relevo à cor

    def sombra(self, h):
        """Oclusão: quanto o ponto está abaixo da vizinhança (0 a 1, 1 = aberto)."""
        a = np.zeros_like(h)
        for raio, peso in ((0.015, 0.45), (0.05, 0.35), (0.14, 0.2)):
            a += np.clip((self.borra(h, raio) - h) / (raio * 0.32), -1, 1) * peso
        return a      # positivo = buraco, negativo = quina

    def grava(self, img, h, forca=1.0, luz=0.10, ao=0.75, quina=0.5, contraste=1.0):
        s = self.sombra(h)
        gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) / (2 * self.px); gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) / (2 * self.px)
        img = img * (1 - np.clip(s, 0, 1) * ao)[..., None]
        img = img + (img * 0.9 + 0.05) * (np.clip(-s, 0, 1) * quina)[..., None]
        img = img * (1 + np.clip(gy * luz * 2.2 + gx * luz, -0.35, 0.35))[..., None]
        img = np.clip((img - 0.2) * contraste + 0.2, 0, 1)
        TEXTURAS.mkdir(parents=True, exist_ok=True)
        Image.fromarray(np.round(np.round(img * 63) / 63 * 255).astype(np.uint8)).save(TEXTURAS / (self.nome + ".png"))
        if forca > 0:
            nx, ny, nz = -gx * forca, gy * forca, np.ones_like(h)
            t = np.sqrt(nx * nx + ny * ny + 1)
            m = np.stack([nx / t, ny / t, nz / t], -1) * 0.5 + 0.5
            Image.fromarray(np.round(m * 255).astype(np.uint8)).save(TEXTURAS / (self.nome + "_relevo.png"))

    def tons(self, cores, qual, n, varia=0.16):
        """Uma cor da paleta para cada pedra, com brilho próprio."""
        p = np.array([cor(c) for c in cores])
        k = self.r.integers(0, len(p), n); b = 1 + self.r.uniform(-varia, varia, n)
        return p[k][qual] * b[qual][..., None]

    def mancha(self, img, tom, por_metro, a, b, forca=0.6, estica=(1, 1), onde=1.0):
        return mix(img, cor(tom), degrau(a, b, self.ruido(por_metro, 3, estica)) * forca * onde)


# -------------------------------------------------------------------- paredes

def parede(nome, cores, junta_cor, alturas, larguras, limo=None, fuligem=None, escorre=None, lado=4.0, n=512, brasas=False, **o):
    t = Tela(nome, n, lado)
    h, perfil, qual, q, k = t.pedras(t.fiadas(alturas, larguras), **o)
    img = t.tons(cores, qual, q)
    img = img * (1 + t.ruido(6, 4) * 0.20 + t.ruido(48, 2) * 0.10 + t.grao(0.05))[..., None]
    veio = np.sin((t.y * 60 + t.ruido(4, 3) * 9)) * 0.5 + 0.5
    img = img * (1 - 0.10 * veio * (t.r.uniform(0, 1, q)[qual] < 0.4))[..., None]
    img = mix(img, cor(junta_cor) * (1 + t.ruido(20, 2) * 0.35)[..., None], 1 - perfil)
    img = mix(img, img * 0.25, k)
    if escorre:
        img = t.mancha(img, escorre, 5, 0.1, 0.75, 0.62, (0.10, 1.6))
    if limo:
        b = degrau(0.0, 0.5, t.ruido(1.6, 4) + (1 - perfil) * 0.45 - np.clip(h, 0, 1) * 4)
        folhas = t.ruido(26, 2)
        img = mix(img, cor(limo) * (0.85 + folhas * 0.45)[..., None], b * 0.80)
        h = h + b * (0.006 + folhas * 0.004)
    if fuligem:
        img = t.mancha(img, fuligem, 1.4, 0.0, 0.7, 0.7)
    t.grava(img, h)


def piso(nome, cores, junta_cor, quantas, mancha=None, poca=None, terra=None, brasa=None, **o):
    t = Tela(nome)
    h, perfil, qual, q, k = t.pedras(t.lajes(quantas), **{"junta": 0.007, "quina": 0.024, "fundo": 0.022, **o})
    gasto = degrau(0.0, 0.7, t.ruido(1.2, 3))        # caminho pisado: liso e claro
    img = t.tons(cores, qual, q, 0.14) * (1 + t.ruido(5, 4) * 0.20 + t.ruido(50, 2) * 0.09 + t.grao(0.05) + gasto * 0.10)[..., None]
    img = mix(img, cor(junta_cor) * (1 + t.ruido(22, 2) * 0.35)[..., None], 1 - perfil)
    img = mix(img, img * 0.25, k)
    if mancha:
        img = t.mancha(img, mancha, 1.7, 0.05, 0.7, 0.65)
    if terra:       # terra que entrou por cima das lajes
        b = degrau(0.15, 0.55, t.ruido(1.1, 4) + (1 - perfil) * 0.5)
        img = mix(img, cor(terra) * (1 + t.ruido(34, 3) * 0.35)[..., None], b * 0.9); h = h * (1 - b * 0.8) + b * (0.030 + t.ruido(26, 3) * 0.004)
    if poca:
        b = degrau(0.25, 0.55, t.ruido(0.9, 3) - h * 6)
        img = mix(img, cor(poca), b * 0.7); h = np.where(b > 0.6, np.maximum(h, 0.020), h)
    if brasa:
        q2 = np.clip(1 - perfil * 1.4, 0, 1) * degrau(0.15, 0.6, t.ruido(1.3, 2))
        img = mix(img, cor(brasa), q2 * 0.85)
    t.grava(img, h, luz=0.06)


# ------------------------------------------------------------------ materiais

def material(nome, cores, tipo, forca=1.0):
    t = Tela(nome, 256, 2.0)
    h = t.ruido(12, 3) * 0.003
    a, b = cor(cores[0]), cor(cores[1])
    img = mix(np.broadcast_to(a, (256, 256, 3)), b, t.ruido(5, 4) * 0.5 + 0.5)
    img = img * (1 + t.ruido(40, 2) * 0.10 + t.grao(0.05))[..., None]
    if tipo == "metal":
        martelo = t.ruido(16, 2); h = martelo * 0.004 + t.ruido(50, 1) * 0.001
        f = degrau(0.15, 0.6, t.ruido(3, 4)); img = mix(img, cor(cores[2]) * (1 + t.ruido(30, 2) * 0.4)[..., None], f * 0.75); h -= f * 0.002 * (1 + t.ruido(50))
    elif tipo == "chapa":
        b2 = np.minimum(np.minimum(t.x % 1.0, 1.0 - t.x % 1.0), np.minimum(t.y % 1.0, 1.0 - t.y % 1.0))
        h = degrau(0.008, 0.024, b2) * 0.02 + t.ruido(3, 2) * 0.006 + t.ruido(20, 2) * 0.0015
        for cx in np.arange(0.07, 2, 0.2875 / 2 * 2):
            for cy in (0.07, 0.93, 1.07, 1.93):
                for px, py in ((cx, cy), (cy, cx)):
                    d = np.hypot((t.x - px + 1) % 2 - 1, (t.y - py + 1) % 2 - 1)
                    h += np.sqrt(np.clip(1 - (d / 0.030) ** 2, 0, 1)) * 0.016; img = img * (1 + 0.25 * (d < 0.026))[..., None]
        f = degrau(0.05, 0.6, t.ruido(2.4, 4) + (b2 < 0.05) * 0.35); img = mix(img, cor(cores[2]) * (1 + t.ruido(26, 2) * 0.4)[..., None], f * 0.8)
        img = t.mancha(img, "17100e", 6, 0.1, 0.8, 0.55, (0.12, 1.5))
    elif tipo == "madeira":
        i = (t.x // 0.25).astype(int) % 8; b2 = np.minimum(t.x % 0.25, 0.25 - t.x % 0.25)
        v = np.sin((t.x * 150 + t.ruido(2, 3, (0.4, 2)) * 11 + t.r.uniform(0, 9, 8)[i])); h = degrau(0.003, 0.014, b2) * 0.014 + v * 0.0015
        img = img * (0.88 + 0.12 * v + t.r.uniform(-0.13, 0.13, 8)[i])[..., None]; img = mix(img, img * 0.2, 1 - degrau(0.0, 0.010, b2))
    elif tipo == "pedra":
        k = t.rachas(3, 0.05); h = t.ruido(4, 4) * 0.012 - k * 0.010; img = mix(img, img * 0.3, k)
    elif tipo == "limo":
        g = t.ruido(18, 3); h = g * 0.010; img = img * (1 + g * 0.45)[..., None]
    elif tipo == "escuro":
        h = h * 0; img = np.ones((256, 256, 3)) * a
    t.grava(img, h, forca)


def cranios(nome):
    """Parede de crânios encaixados."""
    t = Tela(nome, 512, 2.0)
    r = t.r
    h = t.ruido(20, 3) * 0.004 - 0.02
    img = np.broadcast_to(cor("1d140c"), (512, 512, 3)).copy()
    passo = 2.0 / 8
    ordem = [(f, c) for f in range(8) for c in range(8)]
    r.shuffle(ordem)
    for f, c in ordem:
        cx = (c + (0.5 if f % 2 else 0)) * passo + r.uniform(-0.012, 0.012); cy = (f + 0.5) * passo + r.uniform(-0.012, 0.012)
        dx0 = (t.x - cx + 1) % 2 - 1; dy0 = (t.y - cy + 1) % 2 - 1
        a = r.uniform(-0.28, 0.28); k = r.uniform(0.94, 1.08) * 0.118
        dx, dy = (dx0 * math.cos(a) + dy0 * math.sin(a)) / k, (-dx0 * math.sin(a) + dy0 * math.cos(a)) / k
        calota = 1 - (dx / 1.0) ** 2 - ((dy + 0.18) / 0.92) ** 2; face = 1 - (dx / 0.66) ** 4 - ((dy - 0.55) / 0.62) ** 4
        alto = np.sqrt(np.clip(np.maximum(calota, 0), 0, 1)) * 0.085; alto = np.maximum(alto, np.sqrt(np.clip(face, 0, 1)) * 0.066)
        m = np.maximum(calota, face) > 0
        olho = 1 - ((np.abs(dx) - 0.37) / 0.255) ** 2 - ((dy - 0.12 + np.abs(dx) * 0.12) / 0.24) ** 2
        nariz = 1 - (dx / (0.05 + 0.13 * np.clip((dy - 0.28) / 0.28, 0, 1))) ** 2 - ((dy - 0.46) / 0.17) ** 2
        fundo = np.clip(np.maximum(olho * 1.6, nariz), 0, 1)
        dente = (np.abs(dx) < 0.45) & (dy > 0.72) & (dy < 1.05); risco = dente & ((np.abs((dx * 7) % 1 - 0.5) > 0.36) | (np.abs(dy - 0.88) < 0.025))
        alto = alto - fundo * 0.05 - risco * 0.012 + r.uniform(-0.006, 0.006)
        sobe = m & (alto > h)
        tom = cor(r.choice(["cdbb92", "b8a47a", "a48f66", "d8caa6"])) * r.uniform(0.85, 1.05)
        pinta = tom * (1 - 0.35 * np.clip(1 - calota, 0, 1))[..., None]; pinta = mix(pinta, cor("120b06"), fundo * 1.3); pinta = mix(pinta, cor("2c1d10"), risco * 0.85)
        img = np.where(sobe[..., None], pinta, img); h = np.where(sobe, alto, h)
    img = img * (1 + t.ruido(7, 4) * 0.22 + t.ruido(50, 2) * 0.10)[..., None]
    img = t.mancha(img, "4a3420", 3, 0.0, 0.7, 0.6); img = mix(img, img * 0.4, t.rachas(6, 0.05))
    t.grava(img * 0.80, h, 0.8, ao=0.9, quina=0.25)


def femures(nome):
    """Pontas de fêmures empilhados, vistas de frente."""
    t = Tela(nome, 512, 2.0)
    r = t.r; h = np.full((512, 512), -0.03); img = np.broadcast_to(cor("1a120b"), (512, 512, 3)).copy(); passo = 2.0 / 16
    for f in range(16):
        for c in range(16):
            cx = (c + (0.5 if f % 2 else 0)) * passo + r.uniform(-0.008, 0.008); cy = (f + 0.5) * passo + r.uniform(-0.008, 0.008); a = r.uniform(-0.6, 0.6)
            dx0 = (t.x - cx + 1) % 2 - 1; dy0 = (t.y - cy + 1) % 2 - 1; dx, dy = dx0 * math.cos(a) + dy0 * math.sin(a), -dx0 * math.sin(a) + dy0 * math.cos(a)
            d = np.minimum(np.hypot(dx + 0.027, dy), np.hypot(dx - 0.027, dy * 1.1)); alto = np.sqrt(np.clip(1 - (d / 0.045) ** 2, 0, 1)) * 0.04 + r.uniform(-0.012, 0.012)
            m = (d < 0.045) & (alto > h); tom = cor(r.choice(["c4b087", "a8946a", "8e7850", "d2c39c"])) * r.uniform(0.8, 1.05)
            img = np.where(m[..., None], tom, img); h = np.where(m, alto, h)
    img = img * (1 + t.ruido(7, 4) * 0.2 + t.ruido(60, 2) * 0.12)[..., None]; img = t.mancha(img, "3c2a18", 3, 0.0, 0.7, 0.6)
    t.grava(img, h, 0.8, ao=0.85)


def brasa(nome, escura, clara, quente, por_metro=4, largura=0.09):
    """Crosta escura com rachaduras acesas."""
    t = Tela(nome, 256, 2.0)
    c = np.minimum(np.abs(t.ruido(por_metro, 2)), np.abs(t.ruido(por_metro * 1.7, 2)) * 1.3)
    k = np.clip(1 - c / largura, 0, 1) * degrau(-0.5, 0.2, t.ruido(2, 2))
    img = np.broadcast_to(cor(escura), (256, 256, 3)) * (1 + t.ruido(10, 3) * 0.5)[..., None]
    img = mix(img, cor(clara) * 0.45, np.clip(1 - c / (largura * 2.6), 0, 1) * 0.5); img = mix(img, cor(clara), k * 1.2); img = mix(img, cor(quente), (k - 0.55) * 2.4)
    t.grava(img, degrau(0, largura * 2, c) * 0.02 + t.ruido(14, 3) * 0.004, 1.0, ao=0.0, quina=0.0)


def lava(nome):
    t = Tela(nome, 256, 4.0)
    v = t.ruido(1.6, 4) + 0.25 * t.ruido(6, 2)
    img = mix(np.broadcast_to(cor("7a1406"), (256, 256, 3)), cor("ff6a14"), v * 1.1 + 0.55); img = mix(img, cor("ffd66b"), (v - 0.3) * 2.6)
    img = mix(img, cor("210b08") * (1 + t.ruido(12, 2) * 0.4)[..., None], (-v - 0.12) * 6)
    t.grava(img, v * 0, 0, 0, 0, 0)


def agua(nome, funda, clara):
    t = Tela(nome, 256, 4.0)
    a = np.minimum(np.abs(t.ruido(1.8, 2)), np.abs(t.ruido(2.7, 2)) * 1.2)
    img = np.broadcast_to(cor(funda), (256, 256, 3)) * (1 + t.ruido(1.5, 3) * 0.35)[..., None]
    img = mix(img, cor(clara), np.clip(1 - a / 0.10, 0, 1) ** 1.6 * 0.6)
    t.grava(img, a * 0, 0, 0, 0, 0)


def runas(nome, fundo, risco):
    t = Tela(nome, 256, 2.0)
    img = np.broadcast_to(cor(fundo), (256, 256, 3)) * (1 + t.ruido(5, 4) * 0.25)[..., None]
    for ly in range(5):
        for lx in range(6):
            for _ in range(int(t.r.integers(2, 5))):
                a, b = (np.array([0.16 + lx * 0.30 + t.r.integers(0, 3) * 0.08, 0.2 + ly * 0.35 + t.r.integers(0, 3) * 0.09]) for _ in "ab"); ab = b - a
                u = np.clip(((t.x - a[0]) * ab[0] + (t.y - a[1]) * ab[1]) / max(1e-4, ab @ ab), 0, 1)
                img = np.where((np.hypot(t.x - a[0] - u * ab[0], t.y - a[1] - u * ab[1]) < 0.016)[..., None], cor(risco), img)
    t.grava(img, t.ruido(5, 3) * 0.006)


if __name__ == "__main__":
    # As Cisternas: pedra fria e úmida, com limo.
    parede("cis_parede", ["65756f", "576660", "71807a", "4d5d5b", "6a7468"], "222c29", [0.26, 0.33, 0.40], [0.42, 0.58, 0.80], limo="46632f", escorre="24302b")
    parede("cis_bloco", ["6c7c75", "5f706a"], "28332f", [0.5], [1.0], limo="4c6a34", escorre="28332f", lado=2.0, n=256, quina=0.02)
    piso("cis_piso", ["66756f", "57655f", "73807a", "4c5a57"], "2a3834", 36, mancha="35493f", poca="1f3331")
    piso("cis_fundo", ["3c4d48", "33433f", "445650"], "111a18", 49, mancha="223630")
    material("cis_limo", ["3d5a28", "62823c"], "limo")
    agua("cis_agua", "1c4a4c", "7fc4b4")
    # O Ossário: terra seca, pedra amarelada e osso.
    parede("oss_parede", ["8c7350", "79623f", "9b8360", "6c5538", "857055"], "2a1d11", [0.20, 0.26, 0.31], [0.30, 0.42, 0.56], escorre="3c2a18", lascas=0.6, rachas=0.7, bruto=0.009, tomba=0.014)
    parede("oss_bloco", ["9a8460", "8a7452"], "33241a", [0.5], [1.0], escorre="4a3520", lado=2.0, n=256, bruto=0.008, lascas=0.7, quina=0.02)
    piso("oss_piso", ["7d6748", "6c573b", "8c7654", "5f4c33"], "30210f", 49, mancha="463320", terra="54402a", lascas=0.6)
    piso("oss_fundo", ["4a3a28", "3f3020", "564430"], "150d07", 64, terra="33261a")
    cranios("oss_cranios")
    femures("oss_femures")
    # As Fornalhas: basalto, ferro e fogo.
    parede("for_parede", ["4d4340", "413835", "594d49", "382f2d"], "120b0a", [0.33, 0.45, 0.55], [0.60, 0.80, 1.05], fuligem="1c1514", escorre="17100f", bruto=0.008, tomba=0.013, rachas=0.8)
    material("for_chapa", ["5b5451", "47413f", "6e3318"], "chapa")
    piso("for_piso", ["50474a", "433a39", "5b504c", "3a3230"], "1c100d", 36, mancha="241b1a", brasa="8a2a0c", rachas=0.8)
    brasa("for_brasa", "1b1210", "ff8a24", "ffe08a", 3, 0.13)
    brasa("for_carvao", "171314", "d9480f", "ff9a2e", 5, 0.05)
    lava("for_lava")
    material("for_ferro", ["625a57", "4b4543", "70361a"], "metal")
    material("for_latao", ["b0833c", "8a6128", "4c5a40"], "metal")
    # Comuns
    material("com_madeira", ["6f4c2b", "8a6238"], "madeira")
    material("com_madeira_escura", ["3d2a1b", "54391f"], "madeira")
    material("com_ferro", ["656a6a", "50555a", "6b3a20"], "metal")
    material("com_aco", ["a3abad", "868e92", "6d5a48"], "metal")
    material("com_pedra", ["74726c", "5f5d58"], "pedra")
    material("com_pedra_clara", ["a89f8c", "8f8674"], "pedra")
    material("com_escuro", ["070809", "070809"], "escuro", 0)
    runas("com_runas", "4c4f52", "8fe0d0")
    print("texturas:", len(list(TEXTURAS.glob("*.png"))))
