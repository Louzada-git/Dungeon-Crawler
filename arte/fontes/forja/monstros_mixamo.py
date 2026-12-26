"""As animações dos monstros de duas pernas e do mercador, tiradas das mesmas
capturas do herói (ver heroi_mixamo.py), cada um com o seu jeito: afogado arrasta
os pés, soldado luta de espada, gigante bate com o corpo todo.

python3 monstros_mixamo.py <pasta dos .npz> [saida/] [--so=afogado,ossada]
  sem a saída, troca as animações dentro dos .glb do jogo e grava data/animacoes.json

Rode depois de criaturas.py ou bichos.py: eles devolvem as animações antigas.
"""
import json
import sys
from pathlib import Path

import numpy as np
from scipy.interpolate import PchipInterpolator
from scipy.spatial.transform import Rotation as R

import acabamento as fim
import bracos as br
import passos as ps
from boneco import Boneco
from heroi_animacoes import TABELA, limpar
from heroi_mixamo import ergue, fecha, leva, recorta, segue, volta_a
from malha import RAIZ
from movimento import OSSOS, UAL, Origem, locais

FPS = fim.FPS
passa = ps.passa

# (origem, clipe, começo, braço no alto, impacto, fim)
DIREITA = ("m", "slash", 2, 11, 18.7, 29)
DIREITA_ALTA = ("m", "slash (2)", 1, 11, 21.0, 29)
VOLTA = ("m", "slash (2)", 28, 32, 37.8, 47)
PESADA = ("v", "Sword_Heavy_Combo", 52, 59, 63.6, 78)
CIMA = ("m", "slash (4)", 32, 37.5, 41.6, 54)
GARRA = ("v", "Zombie_Scratch", 1, 11, 15.6, 27)
JOGA = ("v", "OverhandThrow", 0, 6, 9.0, 22)
LANCA = ("m", "casting (2)", 0, 4, 8.0, 22)
CHAMA = ("m", "power up", 0, 12, 19, 52)

# (origem, clipe, instantes em segundos, quadros): cai logo, sem ficar em pé esperando
DE_JOELHOS = ("m", "death (2)", (0, 0.42, 0.62, 1.35, 1.60), (32, 57, 66, 98, 104))
DE_COSTAS = ("m", "death", (0, 0.32, 0.80, 1.05, 1.50), (24, 36, 57, 62, 69))
DERRUBADO = ("u", "Death01", (0, 0.42, 0.72, 1.60), (7, 19, 28, 57))

# duração e impacto de cada golpe: o jogo conta com eles
TEMPO = {"attack": (1.0, 0.5), "golpe_volta": (1.0, 0.5), "golpe_esquerda": (1.0, 0.5), "pancada": (1.5, 0.48), "disparo": (1.2, 0.5), "conjura": (1.5, 0.5)}
ALTO = 0.17                  # quanto antes do impacto o braço está no alto (enemy.gd RAISED)

ZUMBI = {"idle": ("v", "Zombie_Idle_Loop", 2.4), "guard": ("v", "Zombie_Idle_Loop", 1.6), "walk": ("v", "Zombie_Walk_Fwd_Loop", 1.05), "run": ("u", "Jog_Fwd_Loop", 0.66),
         "attack": GARRA, "golpe_volta": VOLTA, "golpe_esquerda": GARRA, "pancada": CIMA, "die": DE_JOELHOS, "hit": ("m", "impact (3)"), "ergue": (0.35, 0.85), "passo": 0.30}
SOLDADO = {"idle": ("u", "Idle_Loop", 2.4), "guard": ("u", "Sword_Idle", 1.6), "walk": ("u", "Walk_Loop", 1.00), "run": ("u", "Jog_Fwd_Loop", 0.66),
           "attack": DIREITA, "golpe_volta": VOLTA, "golpe_esquerda": DIREITA_ALTA, "pancada": CIMA, "die": DE_COSTAS, "hit": ("m", "impact (3)"), "ergue": (0.2, 0.7), "passo": 0.32}
GIGANTE = {**SOLDADO, "attack": PESADA, "walk": ("u", "Walk_Loop", 1.15), "run": ("u", "Jog_Fwd_Loop", 0.74), "die": DERRUBADO, "passo": 0.36, "pesa": 1.0}

# abre: graus que os braços afastam do corpo; corcunda: graus a mais para a frente; vivo: quanto o corpo balança parado
# punho: a mão que segura a arma; mais: golpes próprios
MONSTROS = {
    "originais/afogado": {**ZUMBI, "vivo": 1.4},
    "originais/carnical": {**ZUMBI, "die": DERRUBADO, "vivo": 1.8, "corcunda": 6, "run": ("u", "Sprint_Loop", 0.60), "passo": 0.40},
    "originais/inchado": {**ZUMBI, "attack": PESADA, "golpe_esquerda": PESADA, "die": DERRUBADO, "abre": 20, "sobe": 8, "vivo": 2.0, "ergue": (0.75, 0.85), "pesa": 0.8},
    "originais/carcereiro": {**GIGANTE, "attack": DIREITA, "abre": 8, "vivo": 1.6, "punho": "Right", "arma": "pesada", "mais": {"conjura": CHAMA}},
    "originais/capataz": {**GIGANTE, "abre": 10, "vivo": 1.5, "punho": "Right", "arma": "pesada", "mais": {"conjura": CHAMA}},
    "regioes/bichos/ossada": {**SOLDADO, "attack": DIREITA_ALTA, "vivo": 1.2, "punho": "Right", "arma": "leve", "corcunda": 5},
    "regioes/bichos/arqueiro": {**SOLDADO, "attack": DIREITA_ALTA, "vivo": 1.1, "punho": "Left", "die": DE_JOELHOS, "mais": {"disparo": "arco"}},
    "regioes/bichos/cavaleiro": {**SOLDADO, "vivo": 1.2, "punho": "Right", "arma": "leve", "escudo": True, "abre": 8, "golpe_esquerda": "escudo", "mais": {"conjura": CHAMA}},
    "regioes/bichos/carpideira": {**SOLDADO, "saia": True, "vivo": 1.6, "walk": ("u", "Walk_Formal_Loop", 1.00), "die": DE_JOELHOS, "attack": GARRA, "corcunda": 6, "mais": {"disparo": LANCA}},
    "regioes/bichos/prioresa": {**SOLDADO, "attack": DIREITA_ALTA, "saia": True, "vivo": 1.5, "walk": ("u", "Walk_Formal_Loop", 1.05), "die": DE_JOELHOS, "punho": "Right", "arma": "pesada", "mais": {"disparo": LANCA, "conjura": CHAMA}},
    "regioes/bichos/fuligem": {**ZUMBI, "die": DERRUBADO, "vivo": 2.0, "run": ("u", "Sprint_Loop", 0.60)},
    "regioes/bichos/fundido": {**GIGANTE, "golpe_esquerda": PESADA, "abre": 12, "vivo": 1.8, "corcunda": 6, "mais": {"conjura": CHAMA}},
    "regioes/bichos/ferreiro": {**GIGANTE, "abre": 6, "vivo": 1.4, "punho": "Right", "arma": "pesada"},
    "regioes/bichos/forneiro": {**GIGANTE, "attack": PESADA, "abre": 12, "vivo": 1.7, "punho": "Right", "arma": "pesada", "mais": {"disparo": LANCA, "conjura": CHAMA}},
    "regioes/bichos/artilheiro": {**GIGANTE, "attack": DIREITA_ALTA, "abre": 8, "vivo": 1.4, "mais": {"disparo": JOGA}},
}
# Onde fica o punho da arma a partir do peito, rumo e elevação da ponta (como LEVA em heroi_mixamo.py).
PORTE = {"leve": {"idle": (-0.29, -0.40, 0.17, -16, -30), "guard": (-0.24, -0.20, 0.32, 4, 34)},
         "pesada": {"idle": (-0.30, -0.34, 0.20, -14, 38), "guard": (-0.28, -0.26, 0.28, -2, 52)}}
MERCADOR = {"ergue": (0.1, 0.5), "vivo": 1.6}
ANDA = {"walk": 1.7, "run": 4.2}        # enemy.gd: metros por segundo do laço na velocidade normal


# ------------------------------------------------------------------ esqueleto

def endireita_maos(b):
    """No capataz o osso da mão está virado ao contrário dos outros e a arma apontava para trás."""
    P0, G0 = b.mundo(*b.repouso()); g = b.glb.g; skin = g["skins"][0]; D = np.diag([-1.0, 1.0, -1.0]); mudou = False
    inv = b.glb.ler(skin["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1).astype(float)
    for l, s in fim.LADOS:
        i = b.no[l + "Hand"]
        fora = G0[i][:, 2] * (-1 if l == "Left" else 1)           # nos outros, daqui sai a palma
        if fora @ [-s, -1.0, 0] > 0: continue
        mudou = True; n = g["nodes"][i]; n["rotation"] = (R.from_quat(n.get("rotation", [0, 0, 0, 1])) * R.from_matrix(D)).as_quat().tolist()
        for f in n.get("children", []):
            m = g["nodes"][f]; m["translation"] = (D @ np.array(m.get("translation", [0, 0, 0]), float)).tolist(); m["rotation"] = (R.from_matrix(D) * R.from_quat(m.get("rotation", [0, 0, 0, 1]))).as_quat().tolist()
        j = skin["joints"].index(i); M = np.eye(4); M[:3, :3] = D; inv[j] = M @ inv[j]; print(f"  mão {l} virada")
    if mudou:
        skin["inverseBindMatrices"] = b.glb.leitor(inv.transpose(0, 2, 1).reshape(-1, 16).astype(np.float32), "MAT4", 5126)
        b.t0 = np.array([n.get("translation", [0, 0, 0]) for n in b.nos], float); b.r0 = R.from_quat([n.get("rotation", [0, 0, 0, 1]) for n in b.nos])


def solta_saia(b):
    """O vestido comprido vinha preso à bacia, duro como um cone: passa a seguir as pernas."""
    P, G = b.mundo(*b.repouso()); juntas = b.glb.g["skins"][0]["joints"]; J = {o: juntas.index(b.no[o]) for o in ("Hips", "LeftUpLeg", "RightUpLeg", "LeftLeg", "RightLeg")}; q = P[b.no["Hips"]]; joelho = P[b.no["LeftLeg"]][1]
    for pr, p in zip(b.glb.g["meshes"][0]["primitives"], b.pele()):
        v = b.veste(p, P, G); pano = (p["w"] * (p["j"] == b.no["Hips"])).sum(1) > 0.98; pano &= v[:, 1] < q[1] - 0.04
        if not pano.any(): continue
        k = 0.86 * passa(q[1] - 0.04 - v[:, 1], 0, 0.30); baixo = 0.75 * passa(joelho + 0.14 - v[:, 1], 0, 0.30); lado = passa(v[:, 0] - q[0], -0.17, 0.17)
        novo = np.stack([1 - k, k * (1 - baixo) * lado, k * (1 - baixo) * (1 - lado), k * baixo * lado, k * baixo * (1 - lado)], 1); ossos = np.array([J[o] for o in ("Hips", "LeftUpLeg", "RightUpLeg", "LeftLeg", "RightLeg")])
        top = np.argsort(-novo, 1)[:, :4]; pw = np.take_along_axis(novo, top, 1); pw /= pw.sum(1, keepdims=True); j, w = p["ji"].copy(), p["w"].copy(); j[pano], w[pano] = ossos[top[pano]], pw[pano]
        pr["attributes"]["JOINTS_0"] = b.glb.leitor(j.astype(np.uint16), "VEC4", 5123); pr["attributes"]["WEIGHTS_0"] = b.glb.leitor(w.astype(np.float32), "VEC4", 5126); print(f"  saia: {int(pano.sum())} pontos")


def torce(b, Q, o, eixo, graus):
    _, G0 = b.mundo(*b.repouso()); i = b.no[o]; e = G0[i].T @ np.array(eixo, float); graus = np.broadcast_to(graus, (len(Q),))
    Q[:, i] = (R.from_quat(Q[:, i]) * R.from_rotvec(np.radians(graus)[:, None] * e)).as_quat()


def jeito(b, T, Q, m, tronco=True):
    """O que é do corpo de cada um: braços afastados da barriga, costas curvas."""
    Q = Q.copy()
    for l, s in fim.LADOS:
        if m.get("abre"): torce(b, Q, l + "Arm", (0, 0, 1.0), s * m["abre"])
    if tronco and m.get("corcunda"):
        torce(b, Q, "Spine1", (1.0, 0, 0), m["corcunda"]); torce(b, Q, "Neck", (1.0, 0, 0), -m["corcunda"] * 0.8)
    return T, segue(Q)


DEDOS = {"garra": (22, 26, 20), "punho": (62, 88, 55), "polegar": (12, 22, 20)}


def dedos(b, Q, m, fecha_mao=1.0):
    r0 = R.from_quat(b.repouso()[1])
    for l, s in (("Right", 1), ("Left", -1)):
        for d in ("Thumb", "Index", "Middle", "Ring", "Pinky"):
            como = DEDOS["polegar" if d == "Thumb" else "punho" if m.get("punho") == l else "garra"]
            for j in range(3):
                i = b.no.get(f"{l}Hand{d}{j + 1}")
                if i is not None: Q[:, i] = (r0[i] * R.from_euler("x", como[j] * s * fecha_mao, degrees=True)).as_quat()


def tudo_no_glb(b, nome, T, Q):
    """Como gravar_no_glb, mas com os ossos que o monstro tem."""
    g = b.glb.g; x = b.glb.leitor((np.arange(len(T)) / FPS).astype(np.float32).reshape(-1, 1), "SCALAR", 5126, True); canais, amostras = [], []
    def poe(no, tipo, dados, forma):
        amostras.append({"input": x, "interpolation": "LINEAR", "output": b.glb.leitor(dados.astype(np.float32), forma, 5126)}); canais.append({"sampler": len(amostras) - 1, "target": {"node": no, "path": tipo}})
    poe(b.no["Hips"], "translation", T, "VEC3")
    for n in OSSOS + [n for n in b.no if "Hand" in n and n[-1] in "123"]: poe(b.no[n], "rotation", Q[:, b.no[n]], "VEC4")
    g["animations"] = [a for a in g["animations"] if a["name"] != nome] + [{"name": nome, "channels": canais, "samplers": amostras}]


# ------------------------------------------------------------------- espelho

def espelha_braco(b, T, Q, de, para):
    """O braço `para` faz, visto no espelho, o que o braço `de` faz em relação ao peito."""
    no = b.no; _, G = fim.mundos(b, T, Q); _, G0 = b.mundo(*b.repouso()); M = np.diag([-1.0, 1, 1]); C = G[:, no["Spine2"]] @ G0[no["Spine2"]].T; novo = {}
    for o in ("Shoulder", "Arm", "ForeArm", "Hand"):
        D = np.swapaxes(C, 1, 2) @ G[:, no[de + o]] @ G0[no[de + o]].T; novo[o] = C @ M @ D @ M @ G0[no[para + o]]
    return novo


def aplica_braco(b, T, Q, lado, novo):
    no = b.no; _, G = fim.mundos(b, T, Q); Q = Q.copy(); pai = G[:, no["Spine2"]]
    for o in ("Shoulder", "Arm", "ForeArm", "Hand"): Q[:, no[lado + o]] = R.from_matrix(np.swapaxes(pai, 1, 2) @ novo[o]).as_quat(); pai = novo[o]
    return segue(Q)


def espelha(b, T, Q):
    """O tronco inteiro no espelho; as pernas quem faz é passos.golpe."""
    e, d = espelha_braco(b, T, Q, "Right", "Left"), espelha_braco(b, T, Q, "Left", "Right"); ang = ps.tronco_de(b, T, Q) * [-1, 1, -1]
    return aplica_braco(b, T, aplica_braco(b, T, Q, "Left", e), "Right", d), ang


# ---------------------------------------------------------------- animações

def laco(b, fontes, de):
    o, clipe, seg = de; T, Q = fecha(*locais(b, *fontes[o].para(b, clipe))); n = int(round(seg * FPS)); return recorta(T, Q, np.linspace(0, len(T) - 1, n + 1))


def empunha(b, T, Q, l):
    """A mão direita leva a arma neste lugar e neste rumo, acompanhando o peito."""
    o, g = leva(b, T, Q, np.array(l[:3]) * b.altura, br.pose(*l[3:5])); B = br.Braco(b, "Right")
    return B.resolve(T, Q, lambda f: B.na_arma(o[:, None], g[:, None], 0.0, f), lambda f: (f / 0.6) ** 2, np.radians(np.linspace(-40, 40, 7)), None, True)[0]


def contem(b, Q, lado, q, quanto):
    """O braço fica perto da pose `q`, sem se soltar do corpo."""
    Q = Q.copy(); quanto = np.broadcast_to(quanto, (len(Q),))
    for o in ("Shoulder", "Arm", "ForeArm", "Hand"):
        i = b.no[lado + o]; a, z = R.from_quat(Q[:, i]), R.from_quat(q[i]); Q[:, i] = (a * R.from_rotvec((a.inv() * z).as_rotvec() * quanto[:, None])).as_quat()
    return segue(Q)


def parada(b, fontes, m, nome):
    T, Q = laco(b, fontes, m[nome]); e = b.altura
    Q = ergue(b, T, Q, *m["ergue"]); T, Q = jeito(b, T, Q, m)
    if nome == "guard":                 # à espreita: mais baixo, braços à frente
        P, G = fim.mundos(b, T, Q); alvo = {l: P[:, b.no[l + "ToeBase"]].copy() for l, _ in fim.LADOS}; giro = {l: G[:, b.no[l + "Foot"]] for l, _ in fim.LADOS}
        if m["idle"][1].startswith("Zombie"):
            T[:, 1] -= 0.05 * e; T, Q = fim.pernas(b, T, Q, alvo, giro, True)
            for l, s in fim.LADOS: torce(b, Q, l + "Arm", (1.0, 0, 0), -42 if l == "Right" else -28); torce(b, Q, l + "ForeArm", (1.0, 0, 0), -34)
    P, G = fim.mundos(b, T, Q); P0, _ = b.mundo(*b.repouso())
    # Os pés pisam no mesmo lugar o laço inteiro.
    alvo = {}; giro = {}
    for l, _ in fim.LADOS:
        i = b.no[l + "ToeBase"]; a = P[:, i].mean(0); a[1] = P0[i][1]; alvo[l] = np.tile(a, (len(T), 1)); f = R.from_matrix(G[:, b.no[l + "Foot"]]).mean().as_matrix(); giro[l] = np.tile(f, (len(T), 1, 1))
    T, Q = fim.pernas(b, T, segue(Q), alvo, giro, True); T, Q = ps.vivo(b, T, Q, m.get("vivo", 1.0) * (0.9 if nome == "guard" else 1.0)); Q = fim.olha(b, T, Q, 0.6)
    return T, empunha(b, T, Q, PORTE[m["arma"]][nome]) if m.get("arma") else Q


def andar(b, fontes, m, nome):
    T, Q = laco(b, fontes, m[nome]); Q = ergue(b, T, Q, *m["ergue"]); T, Q = jeito(b, T, Q, m)
    if m.get("pesa"):                    # quem é pesado cai em cada passo e balança para os lados
        P, _ = fim.mundos(b, T, Q); d = P[:-1, b.no["LeftToeBase"], 2] - P[:-1, b.no["RightToeBase"], 2]; f = np.angle(np.fft.rfft(d)[1]); w = 2 * np.pi * np.arange(len(T)) / (len(T) - 1)
        T = T.copy(); T[:, 1] -= m["pesa"] * b.altura * 0.022 * (1 + np.cos(2 * (w + f) - 0.6)); torce(b, Q, "Spine", (0, 0, 1.0), m["pesa"] * 4.0 * np.sin(w + f)); torce(b, Q, "Spine1", (0, 1.0, 0), -m["pesa"] * 5.0 * np.cos(w + f))
    if m.get("escudo"): Q = contem(b, Q, "Left", m["_paradas"]["guard"][2][0], 0.88)
    if m.get("arma"):                    # a arma vai firme, com um balanço pequeno
        Q = contem(b, Q, "Right", m["_paradas"]["idle" if nome == "walk" else "guard"][2][0], 0.80)
    if m.get("punho") == "Left": Q = contem(b, Q, "Left", m["_paradas"]["idle"][2][0], 0.70)
    if nome == "run":                    # corre rente ao chão, sem saltar
        T = T.copy(); y = T[:, 1]; T[:, 1] = y.min() + (y - y.min()) * 0.38 + 0.02 * b.altura
    # A velocidade do jogo é a do modelo na escala 1.
    return fim.anda(b, T, Q, ANDA[nome])


def tempo(de, dur, onde):
    """Que quadro da captura toca em cada instante: braço no alto pouco antes do impacto."""
    _, _, a, alto, i, z = de; n = int(round(dur * FPS)) + 1; k = np.linspace(0, 1, n); alto_em = onde - ALTO
    return k, PchipInterpolator([0, alto_em * 0.75, alto_em, onde, onde + 0.16, 1], [a, a + (alto - a) * 0.85, alto, i, i + (z - i) * 0.45, z])(k)


def sai_de(T, Q, k, ate, postura):
    """O golpe começa na postura de quem espera."""
    T, Q = volta_a(T[::-1], Q[::-1], k, 1 - ate, postura); return T[::-1], segue(Q[::-1].copy())


def captura(b, fontes, de, dur, onde, espelho=False):
    o, clipe = de[:2]; k, quais = tempo(de, dur, onde); T, Q = locais(b, *fontes[o].para(b, clipe, parado=False)); T, Q = recorta(T, Q, quais); T = T * [0, 1, 0] + b.repouso()[0][b.no["Hips"]] * [1, 0, 1]
    if espelho: Q, ang = espelha(b, T, Q)
    else: ang = ps.tronco_de(b, T, Q)
    return k, T, Q, ang


def mistura_ang(ang, a0, k, onde, cedo=0.22):
    """Os ângulos do peito saem da postura parada e voltam a ela."""
    x = (passa(k, 0, cedo) if cedo else 1) * (1 - passa(k, onde + (1 - onde) * 0.42, 1.0)); a = ang - 360 * np.round((ang[len(ang) // 2] - a0) / 360); return a0 + (a - a0) * x[:, None]


def golpe(b, fontes, m, nome, de, posturas):
    dur, onde = TEMPO[nome]; e = b.altura; esq = nome == "golpe_esquerda"; parado = posturas["guard"]; p1 = (parado[1][0], parado[2][0]); a0 = ps.tronco_de(b, p1[0][None], p1[1][None])[0]
    if de == "arco": return arco(b, m, dur, onde, parado)
    if de == "escudo": return escudo(b, m, dur, onde, parado)
    k, T, Q, ang = captura(b, fontes, de, dur, onde, esq); cedo = 0.0 if nome == "golpe_volta" else 0.22
    pernas = {"passo": m["passo"] * (0.8 if esq else 1.0), "frente": m["passo"] * 0.55, "desce": 0.12 + m["passo"] * 0.14, "recuo": 0.06, "pe": 34, "tronco": (66, 40, 16)}
    if nome == "pancada":               # os dois braços juntos, de cima para baixo, com o corpo todo
        sobe = passa(k, 0.03, onde - ALTO) - passa(k, onde - ALTO * 0.8, onde); cai = passa(k, onde - ALTO * 0.8, onde) - passa(k, onde + 0.20, 0.96)
        ang = a0 * [0.3, 1, 0.3] + np.outer(sobe, [0, -26, 0]) + np.outer(cai, [0, 26, 0]); pernas.update(desce=0.24, frente=0.20, recuo=0.10, pe=42)
        torce(b, Q, "RightArm", (1.0, 0, 0), -m.get("sobe", 34) * sobe); Q = aplica_braco(b, T, segue(Q), "Left", espelha_braco(b, T, Q, "Right", "Left"))
    elif nome == "conjura":
        ang = a0 + (ang - a0) * [0.4, 1, 0.4]; pernas.update(passo=0.10, frente=0.02, desce=0.05)
    elif nome == "disparo": pernas.update(passo=0.20, frente=0.12, desce=0.08)
    if m.get("abre"): _, Q = jeito(b, T, Q, m, False)
    if not esq and nome in ("attack", "golpe_volta"): Q = contem(b, Q, "Left", p1[1], 0.85 if m.get("escudo") else 0.65 if nome == "golpe_volta" else 0.25)
    if esq and m.get("arma"): Q = contem(b, Q, "Right", p1[1], 0.75)
    ang = mistura_ang(ang, a0, k, onde, cedo); T, Q = volta_a(T, Q, k, onde, parado)
    if cedo: T, Q = sai_de(T, Q, k, 0.78, parado)
    T, Q = ps.golpe(b, T, Q, k, onde, p1, angulos=ang, **pernas); T, Q = ps.joelhos(b, T, Q, 0.27 * e); return T, fim.olha(b, T, Q, 0.75, -30, 18)


def poe_braco(b, T, Q, lado, pulso, mao):
    """Braço com o pulso e a mão em lugares dados (o mesmo acerto de cotovelo do herói)."""
    B = br.Braco(b, lado); return B.resolve(T, Q, lambda f: (np.repeat(pulso[:, None], f.shape[1], 1), np.repeat(mao[:, None], f.shape[1], 1)), lambda f: 0 * f, np.array([0.0]))[0]


def mao_para(b, lado, dedos_, palma):
    """Giro da mão com os dedos e a palma virados para esses lados."""
    from movimento import quadro
    P0, G0 = b.mundo(*b.repouso()); i = b.no[lado + "Hand"]; d0 = P0[b.no[lado + "HandIndex1"]] - P0[i]; p0 = G0[i][:, 2] * (-1 if lado == "Left" else 1)
    return quadro(np.array(dedos_, float), np.array(palma, float)) @ quadro(d0, p0).T @ G0[i]


def liga(A, B, x):
    """De um giro (n, 3, 3) para outro."""
    A, B = R.from_matrix(A), R.from_matrix(B); return (A * R.from_rotvec((A.inv() * B).as_rotvec() * x[:, None])).as_matrix()


def arco(b, m, dur, onde, parado):
    """Ergue o arco de lado, puxa a corda até o queixo, solta."""
    n = int(round(dur * FPS)) + 1; k = np.linspace(0, 1, n); e = b.altura; T, Q = np.tile(parado[1][0], (n, 1)), np.tile(parado[2][0], (n, 1, 1)); p1 = (T[0], Q[0]); a0 = ps.tronco_de(b, T[:1], Q[:1])[0]
    x = passa(k, 0.02, 0.24) - passa(k, onde + 0.18, 0.98); puxa = passa(k, 0.16, onde - 0.06); solto = passa(k, onde, onde + 0.07)
    T, Q = ps.golpe(b, T, Q, k, onde, p1, angulos=a0 + x[:, None] * (np.array([-58, 4, 0]) - a0), passo=0.10, frente=0.0, desce=0.03, recuo=0.0, pe=6); Q = fim.olha(b, T, Q, 1.0, -8, 8)
    P, G = fim.mundos(b, T, Q); peito, cab = P[:, b.no["Spine2"]], P[:, b.no["Head"]]; E, D = P[:, b.no["LeftHand"]], P[:, b.no["RightHand"]]; ombro = P[:, b.no["LeftArm"]]
    mira = np.stack([[0, -0.10, 0.995], [0, 0.995, 0.10], [-1.0, 0, 0]], 1); B = br.Braco(b, "Left"); W, gm = B.na_arma((ombro * [0.35, 1, 1] + np.array([0.0, 0.0, 0.60 * e]) + [0.0, 0.02, 0])[:, None], np.tile(mira, (n, 1, 1))[:, None], 0.0, np.zeros((n, 1)))
    Q = poe_braco(b, T, Q, "Left", E + (W[:, 0] - E) * x[:, None], liga(G[:, b.no["LeftHand"]], gm[:, 0], x))
    arco_ = W[:, 0]; queixo = cab + np.array([-0.05, -0.03, 0.10]) * e; perto = arco_ + np.array([-0.05, 0.0, -0.10]) * e; alvo = perto + (queixo - perto) * puxa[:, None]
    alvo = np.where((k > onde)[:, None], queixo + np.array([-0.16, -0.02, -0.22]) * e * solto[:, None], alvo)
    dedo = np.tile(mao_para(b, "Right", [0.25, 0.0, 1.0], [1.0, 0, 0]), (n, 1, 1))
    return T, poe_braco(b, T, Q, "Right", D + (alvo - D) * x[:, None], liga(G[:, b.no["RightHand"]], dedo, x))


def escudo(b, m, dur, onde, parado):
    """Encolhe atrás do escudo e empurra com ele, o ombro esquerdo na frente."""
    n = int(round(dur * FPS)) + 1; k = np.linspace(0, 1, n); e = b.altura; T, Q = np.tile(parado[1][0], (n, 1)), np.tile(parado[2][0], (n, 1, 1)); p1 = (T[0], Q[0]); a0 = ps.tronco_de(b, T[:1], Q[:1])[0]
    arma = passa(k, 0.02, onde - ALTO) - passa(k, onde - ALTO, onde); sai = passa(k, onde - ALTO * 0.9, onde) - passa(k, onde + 0.18, 0.96)
    T, Q = ps.golpe(b, T, Q, k, onde, p1, angulos=a0 + np.outer(arma, [30, 14, 0]) + np.outer(sai, [-42, 16, 0]), passo=0.42, frente=0.26, desce=0.16, recuo=0.10, pe=40); Q = fim.olha(b, T, Q, 0.9, -20, 10)
    P, G = fim.mundos(b, T, Q); E = P[:, b.no["LeftHand"]]; c = P[:, b.no["Spine2"]]; W = E + arma[:, None] * (c + np.array([0.10, -0.06, 0.24]) * e - E) + sai[:, None] * (c + np.array([0.02, -0.02, 0.52]) * e - E)
    x = np.clip(arma + sai, 0, 1); mao = np.tile(mao_para(b, "Left", [-0.9, 0.25, 0.1], [0, 0, -1.0]), (n, 1, 1)); return T, poe_braco(b, T, Q, "Left", W, liga(G[:, b.no["LeftHand"]], mao, x))


def cair(b, fontes, m):
    o, clipe, quando, quadros = m["die"]; t = np.arange(int(round(quando[-1] * FPS)) + 1) / FPS; T, Q = locais(b, *fontes[o].para(b, clipe)); T, Q = recorta(T, Q, PchipInterpolator(quando, quadros)(t)); n = len(T); T = T * [0.6, 1, 0.6]; p = m["_paradas"]["guard"]
    T, Q = sai_de(T, Q, np.linspace(0, 1, n), 0.86, p); return no_piso(b, T, Q)


RAIO = {"Hips": 0.11, "Spine2": 0.12, "Head": 0.09, "LeftLeg": 0.055, "RightLeg": 0.055, "LeftFoot": 0.045, "RightFoot": 0.045, "LeftHand": 0.02, "RightHand": 0.02, "LeftForeArm": 0.04, "RightForeArm": 0.04}


def no_piso(b, T, Q):
    """Nenhuma parte do corpo entra no chão."""
    P, _ = fim.mundos(b, T, Q); f = np.zeros(len(T)); g = b.gordura
    for o, r in RAIO.items(): f = np.maximum(f, r * b.altura * (g if o in ("Hips", "Spine2") else 1) - P[:, b.no[o], 1])
    for l, _ in fim.LADOS: f = np.maximum(f, 0.012 - P[:, b.no[l + "ToeBase"], 1])
    T = T.copy(); T[:, 1] += np.maximum(f, fim.gauss(f, 1.5)); return T, Q


def apanha(b, fontes, m):
    o, clipe = m["hit"]; T, Q = locais(b, *fontes[o].para(b, clipe)); T, Q = T[3:], Q[3:]; n = len(T); k = np.linspace(0, 1, n); p = m["_paradas"]["guard"]; p1 = (p[1][0], p[2][0]); a0 = ps.tronco_de(b, p1[0][None], p1[1][None])[0]
    ang = ps.tronco_de(b, T, Q); s = passa(k, 0.0, 0.22) * (1 - passa(k, 0.42, 1.0)); ang = a0 + np.outer(s, [24, -30, 8]); T, Q = volta_a(T, Q, k, 0.30, p)
    T, Q = ps.golpe(b, T, Q, k, 0.3, p1, angulos=ang, passo=0.0, frente=-0.13, desce=0.07, recuo=0.0, pe=0); return T, fim.olha(b, T, Q, 0.5, -30, 30)


def monstro(arquivo, m, fontes, saida):
    b = Boneco(arquivo); endireita_maos(b)
    if m.get("saia"): solta_saia(b)
    P0, _ = b.mundo(*b.repouso()); b.altura = float(P0[b.no["LeftUpLeg"]][1] / 0.98); b.gordura = m.get("gordura", 1.0)
    m = dict(m); prontas = {}
    for nome in ("idle", "guard"): T, Q = parada(b, fontes, m, nome); prontas[nome] = (None, T, Q)
    m["_paradas"] = prontas
    for nome in ("walk", "run"): prontas[nome] = (None, *andar(b, fontes, m, nome))
    golpes = {n: m[n] for n in ("attack", "golpe_volta", "golpe_esquerda", "pancada")}; golpes.update(m.get("mais", {}))
    for nome, de in golpes.items(): prontas[nome] = (None, *golpe(b, fontes, m, nome, de, prontas))
    prontas["hit"] = (None, *apanha(b, fontes, m)); prontas["die"] = (None, *cair(b, fontes, m)); b.glb.g["animations"] = []
    for nome, (_, T, Q) in prontas.items(): Q = segue(np.array(Q)); dedos(b, Q, m); tudo_no_glb(b, nome, T, Q)
    limpar(b.glb); b.glb.gravar(saida); return {n: TEMPO[n][1] for n in golpes}


def mercador(arquivo, fontes, saida):
    """Espera freguês olhando para um lado e para o outro; de perto, fala com as mãos."""
    b = Boneco(arquivo); endireita_maos(b); solta_saia(b); P0, _ = b.mundo(*b.repouso()); b.altura = float(P0[b.no["LeftUpLeg"]][1] / 0.98); b.gordura = 1.0; b.glb.g["animations"] = []
    for nome, clipe, seg, voltas in (("idle", "Idle_Loop", 2.8, 3), ("falar", "Idle_Talking_Loop", 3.2, 2)):
        T, Q = laco(b, fontes, ("u", clipe, seg)); n = len(T) - 1; q = np.arange(n * voltas + 1) % n; T, Q = T[q].copy(), Q[q].copy(); Q = ergue(b, T, Q, *MERCADOR["ergue"]); w = 2 * np.pi * np.arange(len(T)) / (len(T) - 1)
        P, G = fim.mundos(b, T, Q); alvo = {l: np.tile(P[:, b.no[l + "ToeBase"]].mean(0) * [1, 0, 1] + [0, P0[b.no[l + "ToeBase"]][1], 0], (len(T), 1)) for l, _ in fim.LADOS}; giro = {l: np.tile(R.from_matrix(G[:, b.no[l + "Foot"]]).mean().as_matrix(), (len(T), 1, 1)) for l, _ in fim.LADOS}
        peso = np.sin(w) if nome == "idle" else 0.4 * np.sin(w); T[:, 0] += 0.035 * b.altura * peso; T, Q = fim.pernas(b, T, segue(Q), alvo, giro, True); torce(b, Q, "Spine", (0, 0, 1.0), 2.5 * peso)
        olhar = 26 * np.sin(w) + 14 * np.sin(2 * w + 0.7) if nome == "idle" else 9 * np.sin(2 * w); torce(b, Q, "Neck", (0, 1.0, 0), olhar * 0.4); torce(b, Q, "Head", (0, 1.0, 0), olhar * 0.6); torce(b, Q, "Spine1", (0, 1.0, 0), olhar * 0.18)
        T, Q = ps.vivo(b, T, segue(Q), MERCADOR["vivo"], voltas); dedos(b, Q, {}, 1.0); tudo_no_glb(b, nome, T, Q)
    limpar(b.glb); b.glb.gravar(saida)


def tudo(pasta, saida=None, so=None):
    fontes = {"m": Origem(pasta + "/mix.npz"), "u": Origem(pasta + "/ual.npz", UAL), "v": Origem(pasta + "/ual2.npz", UAL)}; impactos = {}
    for nome, m in MONSTROS.items():
        curto = nome.split("/")[-1]
        if so and curto not in so: continue
        arq = RAIZ / "jogo/assets" / (nome + ".glb"); fora = Path(saida) / (nome + ".glb") if saida else arq; fora.parent.mkdir(parents=True, exist_ok=True)
        print(curto, flush=True); impactos[curto] = monstro(arq, m, fontes, fora)
    nome = "regioes/bichos/mercador"
    if not so or "mercador" in so: arq = RAIZ / "jogo/assets" / (nome + ".glb"); fora = Path(saida) / (nome + ".glb") if saida else arq; fora.parent.mkdir(parents=True, exist_ok=True); print("mercador"); mercador(arq, fontes, fora)
    if saida: return
    d = json.load(open(TABELA, encoding="utf-8"))
    for n, v in impactos.items(): d["modelos"][n] = dict(sorted(v.items()))
    d["modelos"] = dict(sorted(d["modelos"].items())); open(TABELA, "w", encoding="utf-8").write(json.dumps(d, ensure_ascii=False, indent=1) + "\n")


if __name__ == "__main__":
    a = [x for x in sys.argv[1:] if not x.startswith("--so=")]; tudo(*a[:2], so=next((x[5:].split(",") for x in sys.argv[1:] if x.startswith("--so=")), None))
