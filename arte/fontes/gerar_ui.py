"""Desenha a moldura da interface: placa de pedra com cantoneira de ferro, botões,
vãos dos itens, cochos das barras. Tudo em pixel, no dobro do tamanho.
uso: python3 gerar_ui.py    (escreve em jogo/assets/ui/moldura)"""
import os
import numpy as np
from PIL import Image

SAIDA = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../jogo/assets/ui/moldura")
os.makedirs(SAIDA, exist_ok=True)
rng = np.random.default_rng(1997)

PRETO = (9, 9, 8)
FERRO = [(34, 31, 28), (57, 52, 46), (82, 75, 65), (121, 111, 94)]
PEDRA = [(26, 27, 25), (29, 30, 27), (32, 33, 30), (37, 37, 33)]


def salva(nome, a, vezes=2):
    im = Image.fromarray(a.astype(np.uint8), "RGBA")
    im.resize((im.width * vezes, im.height * vezes), Image.NEAREST).save(os.path.join(SAIDA, nome + ".png"))


def tela(w, h, cor=(0, 0, 0, 0)):
    a = np.zeros((h, w, 4), np.uint8)
    a[:] = cor
    return a


def rect(a, x0, y0, x1, y1, cor, alfa=255):
    a[y0:y1, x0:x1] = (*cor, alfa)


def granito(w, h, tons, pesos):
    """Mancha de pedra que se repete sem emenda."""
    f = np.zeros((h, w))
    for passo, forca in ((8, 0.22), (4, 0.3), (2, 0.45)):
        g = rng.random((max(1, h // passo), max(1, w // passo)))
        f += np.kron(g, np.ones((passo, passo)))[:h, :w] * forca
    f += rng.random((h, w)) * 0.5
    corte = np.quantile(f, np.cumsum(pesos)[:-1])
    return np.array(tons)[np.digitize(f, corte)]


def janela():
    m, c = 9, 32
    n = c + 2 * m
    a = tela(n, n, (*PRETO, 255))
    dentro = granito(c, c, PEDRA, [0.46, 0.34, 0.16, 0.04])
    # Rachaduras finas.
    for _ in range(2):
        x, y = rng.integers(0, c, 2)
        for _ in range(9):
            dentro[y % c, x % c] = (17, 18, 16)
            x += 1; y += rng.integers(-1, 2)
    cheio = np.tile(dentro, (3, 3, 1))[c - m:c - m + n, c - m:c - m + n]
    a[2:-2, 2:-2, :3] = cheio[2:-2, 2:-2]
    # Aro de ferro: 4 pixels, luz de cima à esquerda.
    for i, t in ((1, 2), (2, 1), (3, 1), (4, 0)):
        a[i, i:n - i] = (*FERRO[t], 255); a[i:n - i, i] = (*FERRO[t], 255)
        b = {1: 0, 2: 1, 3: 1, 4: 0}[i]
        a[n - 1 - i, i:n - i] = (*FERRO[b], 255); a[i:n - i, n - 1 - i] = (*FERRO[b], 255)
    a[5, 5:n - 5] = (*PRETO, 255); a[5:n - 5, 5] = (*PRETO, 255)
    # Cantoneiras com rebite.
    for ox in (0, 1):
        for oy in (0, 1):
            q = np.zeros((m, m, 4), np.uint8); q[:] = (*FERRO[1], 255)
            q[0, :] = q[:, 0] = (*PRETO, 255); q[-1, :] = q[:, -1] = (*PRETO, 255)
            q[1, 1:-1] = q[1:-1, 1] = (*FERRO[2], 255)
            q[-2, 2:-1] = q[2:-1, -2] = (*FERRO[0], 255)
            q[3:6, 3:6] = (*FERRO[2], 255); q[3, 3] = q[3, 4] = q[4, 3] = (*FERRO[3], 255)
            q[5, 5] = q[5, 4] = q[4, 5] = (*FERRO[0], 255)
            a[oy * (n - m):oy * (n - m) + m, ox * (n - m):ox * (n - m) + m] = q
    salva("janela", a)


def placa(nome, tons, luz, sombra, afunda=False, borda=PRETO):
    w, h, m = 32, 16, 3
    a = tela(w, h, (*borda, 255))
    g = granito(32, 16, tons, [0.5, 0.35, 0.15])
    a[1:-1, 1:-1, :3] = g[1:-1, 1:-1]
    if afunda:
        luz, sombra = sombra, luz
    a[1, 1:-1] = a[1:-1, 1] = (*luz, 255)
    a[-2, 1:-1] = a[1:-1, -2] = (*sombra, 255)
    for x, y in ((0, 0), (w - 1, 0), (0, h - 1), (w - 1, h - 1)):
        a[y, x] = 0
    salva(nome, a)


def vao(nome, aro, fundo=(14, 14, 13), alfa=225):
    n = 24
    a = tela(n, n)
    rect(a, 0, 0, n, n, PRETO)
    rect(a, 1, 1, n - 1, n - 1, aro[1])
    a[1, 1:-1] = a[1:-1, 1] = (*aro[0], 255)
    a[-2, 1:-1] = a[1:-1, -2] = (*aro[2], 255)
    rect(a, 3, 3, n - 3, n - 3, PRETO)
    rect(a, 4, 4, n - 3, n - 3, fundo, alfa)
    salva(nome, a)


def cocho():
    w, h = 24, 12
    a = tela(w, h, (*PRETO, 255))
    a[1, 1:-1] = (*FERRO[2], 255); a[-2, 1:-1] = (*FERRO[0], 255)
    a[2:-2, 1] = (*FERRO[2], 255); a[2:-2, -2] = (*FERRO[0], 255)
    rect(a, 2, 2, w - 2, h - 2, PRETO)
    rect(a, 2, 3, w - 2, h - 2, (20, 18, 16))
    # Pontas mais grossas, com um pino.
    for x in (0, w - 4):
        rect(a, x, 0, x + 4, h, PRETO); rect(a, x + 1, 1, x + 3, h - 1, FERRO[1])
        a[1, x + 1:x + 3] = (*FERRO[2], 255); a[h - 2, x + 1:x + 3] = (*FERRO[0], 255)
        a[h // 2 - 1, x + 1] = (*FERRO[3], 255)
    salva("cocho", a)


def enchimento(nome, tons):
    """Líquido da barra: quatro faixas e umas bolhas que se repetem de lado a lado."""
    w, h = 32, 8
    a = tela(w, h, (*tons[1], 255))
    a[0] = (*tons[3], 255); a[1] = (*tons[2], 255); a[2] = (*tons[2], 255)
    a[5] = (*tons[1], 255); a[6] = a[7] = (*tons[0], 255)
    for _ in range(9):
        x, y = rng.integers(0, w), rng.integers(1, 6)
        a[y, x] = (*tons[min(3, 1 + int(rng.integers(0, 3)))], 255)
        a[y, (x + 1) % w] = (*tons[2], 255)
    salva(nome, a)


def risco():
    a = tela(32, 2, (*PRETO, 255)); a[1] = (*FERRO[1], 255)
    salva("risco", a)


janela()
placa("placa", [(50, 47, 41), (57, 53, 46), (64, 59, 51)], (92, 85, 72), (31, 29, 25))
placa("placa_clara", [(74, 63, 48), (84, 71, 53), (94, 79, 58)], (150, 120, 78), (43, 35, 26))
placa("placa_funda", [(40, 36, 30), (46, 41, 34), (52, 46, 37)], (108, 84, 52), (22, 20, 17), afunda=True)
placa("placa_morta", [(31, 31, 28), (34, 34, 30), (37, 37, 33)], (46, 45, 40), (22, 22, 20))
placa("placa_presa", [(92, 48, 26), (104, 55, 29), (116, 62, 33)], (178, 104, 56), (52, 26, 15))
vao("vao", [FERRO[2], FERRO[1], FERRO[0]])
vao("vao_claro", [FERRO[3], FERRO[2], FERRO[1]], (30, 28, 24))
vao("vao_uso", [(214, 138, 66), (168, 92, 40), (104, 54, 25)], (32, 22, 15))
cocho()
enchimento("vida", [(74, 14, 14), (118, 22, 20), (158, 36, 28), (206, 82, 58)])
enchimento("sangrando", [(50, 8, 20), (86, 12, 30), (124, 20, 40), (176, 48, 64)])
enchimento("folego", [(35, 58, 44), (56, 88, 62), (84, 122, 80), (136, 172, 112)])
enchimento("fome", [(74, 48, 20), (112, 76, 32), (146, 104, 46), (190, 150, 82)])
enchimento("rastro", [(120, 96, 60), (150, 122, 78), (176, 146, 96), (206, 178, 124)])
risco()
print("ok", sorted(os.listdir(SAIDA)))
