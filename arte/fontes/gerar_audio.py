"""Sons originais do jogo, feitos por síntese: nenhuma gravação externa.
Rode: python3 gerar_audio.py  (precisa de numpy)
"""
import wave
import zlib
from pathlib import Path

import numpy as np

SAIDA = Path(__file__).resolve().parents[2] / "jogo/assets/audio"
SAIDA.mkdir(parents=True, exist_ok=True)
F = 22050
T = 2 * np.pi


def r(nome):
    return np.random.default_rng(zlib.crc32(nome.encode()))


def tempo(d):
    return np.arange(int(d * F)) / F


def filtra(x, baixo=0.0, alto=F / 2, volta=False):
    """Passa-faixa suave por FFT. Com `volta`, o som emenda no próprio começo."""
    n = len(x)
    m = n if volta else n + F // 4
    e = np.fft.rfft(x, m)
    f = np.fft.rfftfreq(m, 1 / F)
    g = 1 / (1 + (f / max(alto, 1)) ** 6)
    if baixo:
        g *= 1 - 1 / (1 + (f / baixo) ** 6)
    return np.fft.irfft(e * g, m)[:n]


def ruido(g, n):
    return g.uniform(-1, 1, n)


def env(t, ataque, queda):
    return np.minimum(1, t / ataque) * np.exp(-t / queda)


def desliza(t, f0, f1, d):
    f = f1 + (f0 - f1) * np.exp(-t / d)
    return np.sin(T * np.cumsum(f) / F)


def metal(t, base, parciais, queda):
    return sum(np.sin(T * base * p * t + i) * np.exp(-t * (1 + i * 0.6) / queda) / (1 + i * 0.5) for i, p in enumerate(parciais))


def sala(x, atraso=0.045, vezes=4, perda=0.42):
    """Eco curto de pedra."""
    d = int(atraso * F)
    y = np.concatenate([x, np.zeros(d * vezes)])
    s = y.copy()
    for k in range(1, vezes + 1):
        s[d * k:] += y[:len(y) - d * k] * perda ** k
    return s


def grava(nome, x, pico=0.8, suave=True):
    if suave:
        k = min(len(x) // 2, 80)
        x[:k] *= np.linspace(0, 1, k)
        x[-k * 4:] *= np.linspace(1, 0, k * 4)
    x = x / max(1e-6, np.abs(x).max()) * pico
    with wave.open(str(SAIDA / (nome + ".wav")), "wb") as f:
        f.setnchannels(1); f.setsampwidth(2); f.setframerate(F)
        f.writeframes((x * 32767).astype("<i2").tobytes())


t = tempo(0.16); g = r("step")
grava("step", filtra(ruido(g, len(t)), 60, 900) * env(t, .002, .028) + desliza(t, 120, 55, .03) * env(t, .002, .03) * .5, .5)
t = tempo(0.28); g = r("swing"); v = np.sin(np.pi * t / t[-1]) ** 2
grava("swing", filtra(ruido(g, len(t)), 500, 2600) * v ** 2, .45)
t = tempo(0.3); g = r("hit")
grava("hit", sala(filtra(ruido(g, len(t)), 90, 1500) * env(t, .001, .035) + desliza(t, 210, 60, .04) * env(t, .001, .07) * 1.1 + filtra(ruido(g, len(t)), 1800, 5000) * env(t, .001, .012) * .5, .03, 3, .25), .85)
t = tempo(0.34); g = r("hurt")
grava("hurt", desliza(t, 190, 95, .12) * env(t, .008, .10) * (1 + .5 * np.sin(T * 38 * t)) + filtra(ruido(g, len(t)), 200, 1400) * env(t, .004, .06) * .6, .7)
t = tempo(0.45)
grava("loot", metal(t, 880, [1, 1.5, 2.76], .12) * .5 + np.roll(metal(t, 1320, [1, 2.1], .1), int(.07 * F)) * (t > .07) * .5, .45)
t = tempo(0.12); g = r("clique")
grava("clique", metal(t, 1900, [1, 1.7, 2.9], .02) + filtra(ruido(g, len(t)), 1500, 6000) * env(t, .001, .008), .5)
t = tempo(0.45); g = r("lamina")
grava("lamina", sala(metal(t, 1450, [1, 1.41, 2.2, 3.1], .09) * .6 + filtra(ruido(g, len(t)), 2000, 8000) * env(t, .004, .05), .04, 3, .3), .6)
t = tempo(0.9); g = r("fogo")
grava("fogo", filtra(ruido(g, len(t)), 80, 1100) * env(t, .05, .28) * (1 + .5 * filtra(ruido(g, len(t)), 0, 25) * 6), .7)
t = tempo(1.0); g = r("grade"); x = np.zeros(len(t))
for i in range(9):
    a = int((.02 + .055 * i) * F); q = tempo(.3)[:len(t) - a]
    x[a:a + len(q)] += metal(q, 240 + 23 * (i % 3), [1, 2.32, 3.9, 5.1], .05) * .5
a = int(.55 * F); q = tempo(.42)[:len(t) - a]; x[a:a + len(q)] += metal(q, 130, [1, 2.4, 3.7], .16) * 1.4 + filtra(ruido(g, len(q)), 60, 900) * env(q, .001, .05) * 1.6
grava("grade", sala(x), .85)
t = tempo(1.3); g = r("pedra")
grava("pedra", filtra(ruido(g, len(t)), 40, 420) * np.sin(np.pi * t / t[-1]) * (1 + .7 * np.sign(np.sin(T * 13 * t + 3 * np.sin(T * 2 * t)))), .7)
t = tempo(0.5); g = r("quebra"); x = filtra(ruido(g, len(t)), 300, 3500) * env(t, .001, .04)
for i in range(10):
    a = int(g.uniform(.01, .22) * F); q = tempo(.09); x[a:a + len(q)] += filtra(ruido(g, len(q)), g.uniform(400, 1500), 5000) * env(q, .001, .014) * g.uniform(.3, .9)
grava("quebra", x, .7)
t = tempo(1.3); g = r("estouro")
grava("estouro", sala(desliza(t, 130, 28, .12) * env(t, .002, .32) * 1.2 + filtra(ruido(g, len(t)), 30, 700) * env(t, .002, .22) * 1.3 + filtra(ruido(g, len(t)), 900, 4000) * env(t, .001, .03), .07, 4, .4), .95)
t = tempo(1.7); g = r("rugido"); f = 62 + 26 * np.exp(-((t - .35) / .3) ** 2) - 10 * t; fase = T * np.cumsum(f * (1 + .04 * filtra(ruido(g, len(t)), 0, 30) * 8)) / F
voz = sum(np.sin(fase * k) / k for k in range(1, 14))
grava("rugido", sala(filtra(np.tanh(voz * 1.8) + .5 * filtra(ruido(g, len(t)), 100, 900), 50, 950) * np.minimum(1, t / .12) * np.exp(-np.maximum(0, t - .7) / .32), .09, 4, .4), .9)
# Golpes: o ar cortado por arma leve e pesada, o aparo perfeito, a carne e o peso.
t = tempo(0.17); g = r("corte_leve"); v = np.sin(np.pi * (t / t[-1]) ** .7) ** 2
grava("corte_leve", filtra(ruido(g, len(t)), 1300, 5200) * v ** 2 + filtra(ruido(g, len(t)), 3000, 8000) * v ** 5 * .35, .42)
t = tempo(0.42); g = r("corte_pesado"); v = np.sin(np.pi * (t / t[-1]) ** .8) ** 2
grava("corte_pesado", filtra(ruido(g, len(t)), 140, 1100) * v ** 2 + filtra(ruido(g, len(t)), 700, 2400) * v ** 5 * .5 + desliza(t, 95, 60, .2) * v ** 3 * .12, .6)
t = tempo(0.8); g = r("aparo")
grava("aparo", sala(metal(t, 1180, [1, 1.51, 2.37, 3.42, 4.6], .22) + metal(t, 592, [1, 2.76], .10) * .6 + filtra(ruido(g, len(t)), 2200, 8500) * env(t, .0008, .014) * 1.6, .05, 4, .32), .8)
t = tempo(0.24); g = r("carne")
grava("carne", filtra(ruido(g, len(t)), 180, 1900) * env(t, .002, .03) + filtra(ruido(g, len(t)), 900, 3200) * env(np.maximum(0, t - .025), .004, .03) * (t > .025) * .5, .6)
t = tempo(0.34); g = r("baque")
grava("baque", desliza(t, 120, 38, .05) * env(t, .001, .11) + filtra(ruido(g, len(t)), 40, 420) * env(t, .001, .05) * .8, .85)
t = tempo(0.45); g = r("chiado")
grava("chiado", filtra(ruido(g, len(t)), 1600, 6000) * np.sin(np.pi * t / t[-1]) * (1 + .6 * np.sin(T * 31 * t)), .45)
t = tempo(0.8); g = r("ossos"); x = np.zeros(len(t))
for i in range(15):
    a = int(g.uniform(0, .5) ** 1.3 * F); q = tempo(.12); b = g.uniform(500, 1500); x[a:a + len(q)] += (np.sin(T * b * q) + .5 * np.sin(T * b * 2.7 * q)) * env(q, .0008, .014) * g.uniform(.4, 1)
grava("ossos", sala(x, .03, 3, .25), .7)
t = tempo(0.6); g = r("escudo")
grava("escudo", sala(metal(t, 520, [1, 1.58, 2.31, 3.6, 4.9], .10) + filtra(ruido(g, len(t)), 700, 5000) * env(t, .001, .015) * 1.3, .04, 3, .3), .75)
t = tempo(2.2)
grava("sino", metal(t, 392, [.5, 1, 1.19, 1.5, 2, 2.74, 3.76], .55), .6)
t = tempo(1.9); g = r("lamento"); f = 440 + 90 * np.sin(np.pi * t / 1.9) - 60 * t + 9 * np.sin(T * 5.2 * t); fase = T * np.cumsum(f) / F
grava("lamento", sala((np.sin(fase) + .4 * np.sin(2 * fase) + .22 * np.sin(3.01 * fase) + filtra(ruido(g, len(t)), 400, 1600) * .5) * np.sin(np.pi * t / t[-1]) ** 1.2, .11, 5, .5), .6)
t = tempo(2.6); x = np.zeros(len(t))
for i, n in enumerate([293.7, 349.2, 440, 587.3, 698.5]):
    a = int(.13 * i * F); q = t[:len(t) - a]; x[a:] += metal(q, n, [1, 2.0, 3.01], .7) * .5
grava("reliquia", sala(x, .12, 4, .45), .65)
t = tempo(1.8); g = r("fonte"); x = filtra(ruido(g, len(t)), 400, 2200) * np.sin(np.pi * t / t[-1]) * .25
for i in range(16):
    a = int(g.uniform(0, 1.4) * F); q = tempo(.2); b = g.uniform(600, 1500); x[a:a + len(q)] += np.sin(T * (b * q + 1800 * q ** 2)) * env(q, .004, .04) * g.uniform(.2, .6)
grava("fonte", sala(x, .09, 4, .4), .55)


# Ambientes: 24 s que emendam (tudo é periódico nesse tempo).
D = 24.0
t = tempo(D)
n = len(t)


def onda(f, fase=0.0):
    return np.sin(T * round(f * D) / D * t + fase)


def gota(g, quantas, x, forca):
    for _ in range(quantas):
        a = int(g.uniform(0, D) * F); q = tempo(1.3); b = g.uniform(700, 1700)
        s = np.sin(T * (b * q + 420 * q ** 2)) * env(q, .002, .05)
        s = sala(s, g.uniform(.13, .22), 5, .5) * g.uniform(.3, 1) * forca
        x[(a + np.arange(len(s))) % n] += s


g = r("ambiente_cisternas")
x = filtra(ruido(g, n), 60, 420, True) * .5 * (1 + .4 * onda(.12)) + filtra(ruido(g, n), 500, 1500, True) * .10 * (1 + .6 * onda(.21, 1))
x += onda(55) * .10 * (1 + .5 * onda(.08)) + onda(82.5, 1) * .05 + onda(55.4) * .08
gota(g, 26, x, .32)
grava("ambiente_cisternas", x, .5, False)

g = r("ambiente_ossario")
vento = filtra(ruido(g, n), 180, 700, True) * (.35 + .3 * onda(.125) + .2 * onda(.29, 2))
x = vento + filtra(ruido(g, n), 30, 120, True) * .8
for f, k in [(110, .07), (130.8, .05), (164.8, .045), (220, .025)]:   # coro longe, em lá menor
    x += (onda(f) + onda(f * 1.004, 1) + onda(f * 2, 2) * .3) * k * (1 + .7 * onda(.0833, f)) * .8
for _ in range(9):
    a = int(g.uniform(0, D) * F); q = tempo(.4); b = g.uniform(500, 1100); s = sala(np.sin(T * b * q) * env(q, .001, .016), .17, 5, .5) * .22; x[(a + np.arange(len(s))) % n] += s
grava("ambiente_ossario", x, .5, False)

g = r("ambiente_fornalhas")
x = filtra(ruido(g, n), 25, 160, True) * 1.3 * (1 + .35 * onda(.25)) + filtra(ruido(g, n), 200, 900, True) * .16 * (1 + .5 * onda(.5, 1))
x += np.tanh(onda(41.25) * 1.5) * .16 + onda(61.9) * .08 + onda(43.7) * .08
for i in range(8):   # o martelo, a cada 3 s
    a = int((i * 3 + .4) * F); q = tempo(1.6)
    s = sala(metal(q, 174, [1, 2.4, 3.8, 5.3], .28) * .30 + desliza(q, 90, 34, .06) * env(q, .002, .2) * .7, .19, 5, .5) * (.8 if i % 2 else 1.0); x[(a + np.arange(len(s))) % n] += s
for _ in range(60):
    a = int(g.uniform(0, D) * F); q = tempo(.03); x[(a + np.arange(len(q))) % n] += filtra(ruido(g, len(q)), 1500, 6000) * env(q, .001, .005) * g.uniform(.1, .5)
grava("ambiente_fornalhas", x, .5, False)
print("sons:", len(list(SAIDA.glob("*.wav"))))
