"""As animações do aventureiro tiradas de captura de movimento: Mixamo (Sword and
Shield Pack) e Universal Animation Library 1 e 2 (Quaternius, CC0).

Os arquivos do Mixamo não podem ser redistribuídos soltos, então não estão no
repositório: baixe o pacote e tire os movimentos com
  blender -b --python tirar_movimento.py -- <pasta dos .fbx> mix.npz
  blender -b --python tirar_movimento.py -- UAL1_Standard.glb ual.npz
  blender -b --python tirar_movimento.py -- UAL2_Standard.glb ual2.npz

python3 heroi_mixamo.py <pasta dos .npz> <heroi de base.glb> [saida.glb]
  sem a saída, grava no glb do jogo e em data/animacoes.json

O herói de base é o que tem as animações de heroi_animacoes.py: dele vem o
caminho da arma nas estocadas, no bloqueio e no tiro da besta. O corpo é captura,
os braços seguem a arma (bracos.py) e o acabamento (acabamento.py) planta os pés,
vira o rosto e balança o pano. As animações que só as habilidades usam (TECNICA)
vêm de tecnicas.glb, o herói de 24/12/2026.
"""
import json
import sys
from collections import OrderedDict

import numpy as np
from scipy.interpolate import PchipInterpolator
from scipy.spatial.transform import Rotation as R

from boneco import HEROI, Boneco
from heroi_animacoes import DEDOS, TABELA, Corpo, gravar_no_glb, limpar
import acabamento as fim
import bracos as br
import passos as ps
from movimento import OSSOS, UAL, Origem, locais

FPS = 30

# nome: (origem, clipe, começo, impacto, fim, onde o impacto cai na animação, mais)
#   duas: a mão esquerda no cabo, a partir da direita (+ = para a ponta)
#   volta: quantos graus a arma pode girar na mão (None = qualquer, para cabo redondo)
#   lento: quantas vezes mais devagar que a captura (o jogo estica o golpe; aqui é para o passo caber)
#   debruca: (graus que o tronco vai para a frente, quanto a bacia avança, quanto desce)
#   chao: o pé mais baixo fica no chão (quem salta é o jogo)
#   pernas: as pernas da captura não servem; refaz com passos.golpe e estes valores
DIREITA = ("m", "slash", 9, 18.7, 29)            # da direita para a esquerda, descendo
DIREITA_ALTA = ("m", "slash (2)", 13, 21.4, 30)
VOLTA = ("m", "slash (2)", 28, 37.8, 47)         # da esquerda para a direita
REVES = ("v", "Sword_Regular_Combo", 13.5, 17.6, 25.5)   # da esquerda para a direita, num avanço baixo
PESADA = ("v", "Sword_Heavy_Combo", 55, 63.6, 82)         # de cima, com o corpo todo
CIMA = ("m", "slash (4)", 34, 41.6, 58)          # de cima, fechando a sequência

VIRA = {"slash (4)": 8}
TECNICA = ["giro", "giro_duas", "giro_haste", "salto_golpe", "salto_golpe_duas", "salto_golpe_haste", "investida", "investida_duas", "investida_haste", "arremesso"]

GOLPES = OrderedDict([
    ("golpe_espada", (*DIREITA, 0.42, {})),
    ("golpe_espada_2", (*VOLTA, 0.42, {})),
    ("golpe_espada_3", (*CIMA, 0.44, {"pernas": {"passo": 0.34, "frente": 0.18, "desce": 0.17}})),
    ("golpe_katana", (*REVES, 0.42, {"lento": 2.0, "pernas": {"passo": 0.52, "frente": 0.38, "desce": 0.20}})),
    ("golpe_katana_2", (*DIREITA_ALTA, 0.42, {})),
    ("golpe_machado", (*PESADA, 0.44, {"pernas": {"passo": 0.28, "frente": 0.16, "desce": 0.15}})),
    ("golpe_machado_2", (*REVES, 0.44, {"lento": 2.0, "pernas": {"passo": 0.24, "frente": 0.13, "desce": 0.15}})),
    ("golpe_maca", (*DIREITA_ALTA, 0.45, {})),
    ("golpe_maca_2", (*VOLTA, 0.44, {})),
    ("golpe_adaga", (*DIREITA_ALTA, 0.40, {})),
    ("golpe_adaga_2", (*REVES, 0.40, {"lento": 2.0, "pernas": {"passo": 0.22, "frente": 0.12, "desce": 0.13}})),
    ("golpe_adaga_3", (*DIREITA, 0.42, {})),
    ("attack", (*DIREITA, 0.42, {})),
    ("golpe_montante", (*DIREITA, 0.46, {"duas": -0.14})),
    ("golpe_montante_2", (*VOLTA, 0.46, {"duas": -0.14})),
    ("golpe_montante_3", (*CIMA, 0.48, {"duas": -0.14, "pernas": {"passo": 0.36, "frente": 0.19, "desce": 0.18}})),
    ("pancada_martelo", (*CIMA, 0.52, {"duas": -0.20, "volta": 90, "pernas": {"passo": 0.32, "frente": 0.20, "desce": 0.20, "soma": (0, 6, 0)}})),
    ("pancada_martelo_2", (*DIREITA, 0.50, {"duas": -0.20, "volta": 90, "pernas": {"passo": 0.38, "frente": 0.22, "desce": 0.21, "soma": (0, 8, 0)}})),
    ("golpe_foice", (*DIREITA_ALTA, 0.46, {"duas": 0.30})),
    ("golpe_foice_2", (*CIMA, 0.48, {"duas": 0.30, "pernas": {"passo": 0.30, "frente": 0.17, "desce": 0.16}})),
    ("soco", ("u", "Punch_Jab", 1, 5.0, 18, 0.38, {"mao": "solta", "debruca": (12, 0.08, 0.03)})),
    ("soco_2", ("u", "Punch_Cross", 1, 6.0, 22, 0.40, {"mao": "solta", "debruca": (14, 0.08, 0.03)})),
    ("soco_3", ("v", "Melee_Hook", 0, 6.6, 11, 0.44, {"mao": "solta", "lento": 2.6, "pernas": {"passo": 0.34, "frente": 0.22, "desce": 0.17, "soma": (14, 4, 0)}})),
    ("lancar_funda", ("v", "OverhandThrow", 1, 9.0, 24, 0.43, {"pernas": {"passo": 0.30, "frente": 0.17, "desce": 0.13}})),
])

# Sem captura de estocada: o corpo vem de um soco e a arma sai da guarda, recua e dispara reta.
AVANCO = ("v", "Melee_Hook", 0, 6.4, 11)
CURTA = ("u", "Punch_Cross", 0, 6.5, 14)
#   (origem..., impacto, arma recolhida e na ponta do golpe como em LEVA, volta, pernas de passos.golpe)
FUNDA = {"passo": 0.46, "frente": 0.30, "desce": 0.20, "recuo": 0.09, "pe": 42}      # a passada inteira
FIRME = {"passo": 0.22, "frente": 0.18, "desce": 0.13, "recuo": 0.07, "pe": 34}      # um meio passo
ESTOCADAS = OrderedDict([
    ("estocada_lanca", (*AVANCO, 0.44, (-0.24, -0.20, -0.02, 5, 4, 0, 0.42), (-0.16, -0.12, 0.34, 2, 2, 0, 0.42), None, FUNDA)),
    ("estocada_lanca_2", (*CURTA, 0.46, (-0.24, -0.22, -0.02, 5, 6, 0, 0.42), (-0.16, -0.06, 0.34, 2, -3, 0, 0.42), None, FIRME)),
    ("estocada_alabarda", (*AVANCO, 0.46, (-0.24, -0.20, -0.02, 5, 4, 0, 0.42), (-0.16, -0.12, 0.34, 2, 2, 0, 0.42), 45, FUNDA)),
    ("estocada_alabarda_2", (*CURTA, 0.48, (-0.24, -0.22, -0.02, 5, 6, 0, 0.42), (-0.16, -0.06, 0.34, 2, -3, 0, 0.42), 45, FIRME)),
    ("estocada_florete", (*CURTA, 0.40, (-0.24, -0.20, 0.14, 2, 8, 0, None), (-0.10, 0.02, 0.58, 1, 0, 0, None), 90, {**FIRME, "passo": 0.34, "frente": 0.24, "desce": 0.17})),
    ("estocada_florete_2", (*AVANCO, 0.40, (-0.26, -0.14, 0.12, 2, 3, 0, None), (-0.12, 0.03, 0.58, 1, 0, 0, None), 90, FUNDA)),
    ("stab", (*CURTA, 0.44, (-0.24, -0.22, -0.04, 5, 5, 0, 0.42), (-0.16, -0.10, 0.34, 2, 0, 0, 0.42), None, {**FIRME, "passo": 0.30, "frente": 0.22, "desce": 0.16})),
])

# Como ele carrega a arma: lugar do punho a partir do peito (esquerda, cima, frente),
# rumo e elevação da ponta, para onde o fio olha, volta que a mão pode dar, esquerda no cabo.
MAOS = {"": 25, "_duas": 25, "_haste": None, "_besta": 0}
LEVA = {
    ("idle", ""): (-0.27, -0.41, 0.19, -14, -33, 0, None), ("idle", "_duas"): (-0.07, -0.36, 0.34, -14, -28, 0, -0.15),
    ("idle", "_haste"): (-0.27, -0.20, 0.24, -8, 82, 0, None), ("idle", "_besta"): (-0.12, -0.28, 0.30, 14, -22, 90, 0.20),
    ("walk", ""): (-0.27, -0.24, 0.22, -4, 18, 0, None), ("walk", "_duas"): (-0.13, -0.16, 0.30, 12, 60, 0, -0.15),
    ("walk", "_haste"): (-0.27, -0.24, 0.20, -4, 32, 0, None), ("walk", "_besta"): (-0.12, -0.18, 0.28, 12, -4, 90, 0.20),
    ("run", ""): (-0.27, -0.24, 0.22, -4, 12, 0, None), ("run", "_duas"): (-0.13, -0.18, 0.30, 12, 52, 0, -0.15),
    ("run", "_haste"): (-0.27, -0.26, 0.20, -4, 26, 0, None), ("run", "_besta"): (-0.12, -0.20, 0.28, 12, -6, 90, 0.20),
    ("guard", ""): (-0.16, -0.16, 0.34, 6, 32, 0, None), ("guard", "_duas"): (-0.11, -0.17, 0.42, 6, 36, 0, -0.15),
    ("guard", "_haste"): (-0.20, -0.16, 0.20, 4, 4, 0, 0.42), ("guard", "_besta"): (-0.12, 0.02, 0.34, 3, 2, 90, 0.22),
    ("furtivo", ""): (-0.29, -0.20, 0.20, -4, 24, 0, None), ("furtivo", "_duas"): (-0.17, -0.10, 0.40, -6, 34, 0, -0.15),
    ("furtivo", "_haste"): (-0.24, -0.10, 0.24, 2, 9, 0, 0.40), ("furtivo", "_besta"): (-0.12, -0.08, 0.36, 4, 5, 90, 0.20),
    ("bloqueio", ""): (-0.27, 0.15, 0.36, 74, 14, 180, None), ("bloqueio", "_duas"): (-0.24, 0.30, 0.34, 80, 8, 180, -0.15),
    ("bloqueio", "_haste"): (-0.26, 0.22, 0.34, 84, 4, 180, 0.48),
}
# O arco vai na esquerda, em pé e ao longo do passo, como Archer o põe no jogo.
ARCO = {"idle": (0.30, -0.30, 0.27), "walk": (0.30, -0.26, 0.26), "run": (0.30, -0.26, 0.28), "guard": (0.24, -0.14, 0.44), "furtivo": (0.30, -0.16, 0.32)}

# nome: (origem, clipe, repete)
CARREGA = ("", "_livre", "_duas", "_haste", "_besta", "_arco")
CORPO = {"idle": ("u", "Idle_Loop"), "walk": ("u", "Jog_Fwd_Loop"), "run": ("u", "Sprint_Loop"), "guard": ("u", "Sword_Idle"),
         "furtivo": ("u", "Crouch_Idle_Loop"), "furtivo_andar": ("u", "Crouch_Fwd_Loop"), "bloqueio": ("u", "Sword_Idle")}
RESTO = OrderedDict()
for s in CARREGA:
    for n, (o, c) in CORPO.items():
        if s == "_livre" and n.startswith(("guard", "furtivo")) or n == "bloqueio" and s in ("_besta", "_arco"): continue
        RESTO[n + s] = (o, c, True)
RESTO["guard_livre"] = ("u", "Punch_Jab", "parado")
RESTO["bloqueio_livre"] = ("u", "Punch_Jab", "parado")
RESTO["disparo_arco"] = ("v", "Idle_Shield_Loop", False)
RESTO["disparo_besta"] = ("v", "Idle_Shield_Loop", False)
RESTO["hit"] = ("m", "impact (3)", False)
RESTO["die"] = ("m", "death", False)
RESTO["dodge"] = ("u", "Roll", False)

# Metros por segundo do jogo quando o laço toca na velocidade normal, e quantos
# segundos dura uma volta (dois passos). O resto acerta o tamanho da passada.
ANDA = {"walk": (3.5, 0.77), "run": (5.7, 0.60), "furtivo_andar": (2.0, 0.80)}


# Quem espera respira: força e quantas vezes por volta do laço.
VIVO = {"idle": (1.5, 1), "guard": (1.2, 1), "furtivo": (1.0, 1), "bloqueio": (0.8, 1)}
# A arma balança com o passo: quanto vai e vem (m), sobe (m), a ponta mexe (graus) e quanto vira para os lados.
BALANCA = {"walk": (0.050, 0.014, 7, 5), "run": (0.085, 0.022, 11, 8), "furtivo_andar": (0.025, 0.008, 3, 3)}


def suave(Q, sigma):
    """Alisa os giros no tempo (a origem tem 30 quadros por segundo)."""
    n = len(Q); x = np.arange(n); k = np.exp(-0.5 * ((x[:, None] - x[None]) / sigma) ** 2); k /= k.sum(1, keepdims=True)
    M = np.einsum("ts,soj->toj", k, Q)
    return M / np.linalg.norm(M, axis=2, keepdims=True)


def em(T, Q, q):
    """A pose no quadro quebrado q."""
    i = int(np.clip(np.floor(q), 0, len(T) - 2)); k = q - i
    a, z = Q[i], Q[i + 1].copy(); s = np.sum(a * z, 1) < 0; z[s] *= -1
    v = a + (z - a) * k
    return T[i] + (T[i + 1] - T[i]) * k, v / np.linalg.norm(v, axis=1, keepdims=True)


def recorta(T, Q, quadros):
    p = [em(T, Q, q) for q in quadros]
    return np.array([a for a, _ in p]), segue(np.array([a for _, a in p]))


def segue(Q):
    """O mesmo giro tem dois sinais: escolhe o que continua o quadro de antes."""
    for i in range(1, len(Q)):
        s = np.sum(Q[i] * Q[i - 1], 1) < 0; Q[i][s] *= -1
    return Q


def fecha(T, Q):
    """O último quadro igual ao primeiro, sem degrau."""
    longe = lambda a, z: np.degrees(2 * np.arccos(np.clip(np.abs(np.sum(Q[a] * Q[z], 1)), 0, 1))).max()
    if longe(-1, 0) > 0.6 * np.median([longe(i, i + 1) for i in range(len(Q) - 1)]): T, Q = np.concatenate([T, T[:1]]), segue(np.concatenate([Q, Q[:1]]))   # a captura para um quadro antes
    n = len(T) - 1; k = np.linspace(0, 1, n + 1)
    T = T + (T[0] - T[-1]) * k[:, None]; Q = Q.copy()
    for o in range(Q.shape[1]):
        falta = (R.from_quat(Q[-1, o]).inv() * R.from_quat(Q[0, o])).as_rotvec()
        Q[:, o] = (R.from_quat(Q[:, o]) * R.from_rotvec(k[:, None] * falta)).as_quat()
    return T, segue(Q)


def volta_a(T, Q, k, onde, postura):
    """Depois do golpe o corpo volta à postura de quem está parado; na sequência o próximo golpe corta antes."""
    x = np.clip((k - (onde + (1 - onde) * 0.42)) / ((1 - onde) * 0.58), 0, 1); x = x * x * (3 - 2 * x)
    _, TP, QP = postura; fim = QP[0]
    s = np.where(np.sum(Q * fim, 2, keepdims=True) < 0, -1, 1)
    # Pelo arco, e não pela corda: com meia volta de diferença a corda faz tudo num quadro só.
    ang = np.arccos(np.clip(np.sum(Q * fim * s, 2, keepdims=True), -1, 1)); w = x[:, None, None]; sen = np.maximum(np.sin(ang), 1e-6)
    V = np.where(ang < 1e-3, Q, (np.sin((1 - w) * ang) * Q + np.sin(w * ang) * fim * s) / sen)
    return T + (TP[0] - T) * x[:, None], V / np.linalg.norm(V, axis=2, keepdims=True)


def dedos(b, Q, direita, esquerda):
    r0 = R.from_quat(b.repouso()[1])
    for lado, s, m in (("Right", 1, direita), ("Left", -1, esquerda)):
        for j in range(3):
            i = b.no[f"{lado}HandIndex{j + 1}"]
            Q[:, i] = (r0[i] * R.from_euler("x", DEDOS[m][j] * s, degrees=True)).as_quat()


def no_chao(b, T, Q):
    for i in range(len(T)):
        t0, _ = b.repouso(); t0[b.no["Hips"]] = T[i]
        P, _ = b.mundo(t0, Q[i])
        T[i, 1] -= max(0.0, min(P[b.no["LeftToeBase"]][1], P[b.no["RightToeBase"]][1]) - 0.02)
    return T


def ergue(b, T, Q, tronco=0.0, cabeca=0.7):
    """Tira parte da inclinação do tronco e levanta o rosto: quem ataca ou anda agachado olha para a frente."""
    c = Corpo(b); no = b.no; Q = Q.copy()
    inclina = lambda G, o: np.degrees(np.arctan2(*(G[no[o]] @ c.G0[no[o]].T @ np.array([0, 1.0, 0]))[[2, 1]]))
    graus = np.zeros((len(T), 2)); quadros = []
    for i in range(len(T)):
        t0, _ = b.repouso(); t0[no["Hips"]] = T[i]; P, G = b.mundo(t0, Q[i]); quadros.append(G)
        graus[i, 0] = tronco * max(0.0, inclina(G, "Spine2") - 12)
        graus[i, 1] = cabeca * max(0.0, inclina(G, "Head") - graus[i, 0] - 8)
    x = np.arange(len(T)); k = np.exp(-0.5 * (x[:, None] - x[None]) ** 2); graus = k @ graus / k.sum(1, keepdims=True)
    for i, G in enumerate(quadros):
        novo = {}
        for o, parte, rosto in (("Spine", 1 / 3, 0), ("Spine1", 2 / 3, 0), ("Spine2", 1, 0), ("Neck", 1, 0.5), ("Head", 1, 1)):
            novo[o] = R.from_euler("x", -(graus[i, 0] * parte + graus[i, 1] * rosto), degrees=True).as_matrix() @ G[no[o]]
            pai = b.nome[b.pai[no[o]]]; Q[i, no[o]] = R.from_matrix((novo[pai] if pai in novo else G[no[pai]]).T @ novo[o]).as_quat()
    for i in range(1, len(Q)):
        s = np.sum(Q[i] * Q[i - 1], 1) < 0; Q[i][s] *= -1
    return Q


def pisa(b, T, Q, sigma=1.5):
    """Nenhum pé entra no chão: o corpo sobe o que faltar, sem solavanco."""
    falta = np.zeros(len(T)); P0, G0 = b.mundo(*b.repouso())
    for i in range(len(T)):
        t0, _ = b.repouso(); t0[b.no["Hips"]] = T[i]; P, G = b.mundo(t0, Q[i])
        for l in ("Left", "Right"):
            pe, dedo = b.no[l + "Foot"], b.no[l + "ToeBase"]
            sola = P0[pe] * [1, 0, 1] + [0, 0, -0.05]                       # o calcanhar
            falta[i] = max(falta[i], P0[dedo][1] - P[dedo][1], -(P[pe] + G[pe] @ G0[pe].T @ (sola - P0[pe]))[1])
    x = np.arange(len(T)); k = np.exp(-0.5 * ((x[:, None] - x[None]) / sigma) ** 2); k /= k.sum(1, keepdims=True)
    T = T.copy(); T[:, 1] += np.maximum(k @ falta, falta * 0.8)
    return T


def peito_de(b, T, Q):
    P, G = fim.mundos(b, T, Q); _, G0 = b.mundo(*b.repouso()); return P[:, b.no["Spine2"]], G[:, b.no["Spine2"]] @ G0[b.no["Spine2"]].T


def meio_giro(M):
    q = R.from_matrix(M); return q.mean()


def leva(b, T, Q, lugar, g, quanto=0.35):
    """Uma arma parada em relação ao peito, que acompanha só parte do balanço dele."""
    P, C = peito_de(b, T, Q); m = meio_giro(C); d = R.from_rotvec((R.from_matrix(C) * m.inv()).as_rotvec() * quanto).as_matrix()
    return P + np.einsum("tij,j->ti", d, np.array(lugar, float)), d @ g


def balanca(b, T, Q, o, g, quanto, forca=1.0):
    """A arma na mão direita vai para a frente com o pé esquerdo, um pouco atrasada, e a ponta acompanha."""
    if not quanto: return o, g
    P, _ = fim.mundos(b, T, Q); d = P[:, b.no["LeftToeBase"], 2] - P[:, b.no["RightToeBase"], 2]; n = len(d) - 1
    f = np.fft.rfft(d[:-1]); fase = np.angle(f[1]) - 0.35; w = 2 * np.pi * np.arange(n + 1) / n; s, c = np.cos(w + fase), np.cos(2 * (w + fase) + 0.8); z, y, sobe, vira = (forca * q for q in quanto)
    o = o + np.stack([0.25 * z * s, y * c, z * s], 1); M = R.from_euler("YX", np.stack([vira * s, -sobe * s], 1), degrees=True).as_matrix(); return o, M @ g


def nomes_das_armas(pasta):
    """animação: modelos das armas que a usam."""
    d = json.load(open(HEROI.parents[2] / "data/itens.json", encoding="utf-8")); d = d.get("itens", d); usa = {}
    def anda(o, quem):
        for k, v in (o.items() if isinstance(o, dict) else enumerate(o)):
            if k == "animacao" and isinstance(v, str): usa.setdefault(v.replace("_canhota", ""), set()).add(quem)
            elif isinstance(v, (dict, list)): anda(v, quem)
    for k, v in d.items():
        if not isinstance(v, dict): continue
        quem = v.get("base", k)
        if (br_armas / (k + ".glb")).exists(): quem = k
        if not (br_armas / (quem + ".glb")).exists(): continue
        anda(v, quem); usa.setdefault("porte_" + ("_" + v["porte"] if v.get("porte") else ""), set()).add(quem) if ("porte" in v or "golpes" in v or "animacao" in v) and quem not in ("funda",) else None
    return {k: sorted(v) for k, v in usa.items()}


def fio_no_golpe(g, o, k, onde, dois):
    """Quantos graus a arma tem de girar no cabo para o fio ir na frente no impacto."""
    i = int(round(onde * (len(k) - 1))); a, z = max(0, i - 2), min(len(k) - 1, i + 1); ponta = o + g[:, :, 1] * 0.8; v = ponta[z] - ponta[a]
    x, w = v @ g[i][:, 0], v @ g[i][:, 2]; f = np.degrees(np.arctan2(-w, x))
    if dois: f = (f + 90) % 180 - 90
    return f


def caminho(b, anim, n):
    """Por onde a arma de uma animação antiga passa, em volta do peito."""
    out = []
    for k in np.linspace(0, 1, n):
        P, G = b.mundo(*b.pose(anim, k * b.dura(anim))); o, g = b.cabo(P, G)
        out.append((o - P[b.no["Spine2"]], g))
    return np.array([o for o, _ in out]), np.array([g for _, g in out])


def mistura(o, g, o2, g2, x):
    """De um caminho para outro, x por quadro (0..1)."""
    A = R.from_matrix(g); return o + (o2 - o) * x[:, None], (A * R.from_rotvec((A.inv() * R.from_matrix(g2)).as_rotvec() * x[:, None])).as_matrix()


def pose1(p):
    """Um quadro só de uma animação pronta (tempos, T, Q)."""
    return p[1][0], p[2][0]


passa = ps.passa


def volta_da_arma(b, T, Q, k, onde, o, g, porte, cedo=None):
    """No fim do golpe a arma vai para onde fica com ele parado."""
    l = LEVA[("idle", porte)]; P, _ = peito_de(b, T, Q); x = passa(k, onde + (1 - onde) * ((0.18 if porte == "_haste" else 0.40) if cedo is None else cedo), 1.0)
    # A arma comprida volta por fora, pela frente dele.
    o, g = mistura(o, g, P + np.array(l[:3]), np.tile(br.pose(*l[3:6]), (len(k), 1, 1)), x)
    return o + np.array([-0.06, 0, {"_haste": 0.27, "_duas": 0.08}.get(porte, 0.03)]) * (4 * x * (1 - x))[:, None], g


ESPERA = 0.42          # da volta, quanto passa antes de a esquerda largar a haste


# A investida: como a arma vai na corrida e na estocada final (o mesmo que LEVA).
ESPETA = {"": ((-0.24, -0.20, 0.20, 2, 6, 0, None), (-0.14, -0.02, 0.50, 2, 2, 0, None)),
          "_duas": ((-0.15, -0.20, 0.28, 4, 8, 0, -0.15), (-0.10, -0.04, 0.46, 2, 3, 0, -0.15)),
          "_haste": ((-0.22, -0.18, 0.06, 4, 3, 0, 0.42), (-0.17, -0.10, 0.26, 3, 1, 0, 0.42))}


# O giro da haste: quando, lugar do punho a partir do peito, rumo e elevação da ponta.
VARRE = [(0.0, -0.27, -0.18, 0.06, -48, 8), (0.18, -0.29, -0.18, -0.02, -72, 5), (0.46, -0.17, -0.20, 0.28, 0, -3), (0.70, -0.06, -0.18, 0.32, 42, -3), (1.0, -0.06, -0.18, 0.32, 48, 0)]


def tecnica(b, velho, nome, onde, corre, avanco, armas, paradas):
    """As animações das habilidades mantêm a coreografia, a duração e o caminho da arma até o golpe."""
    n = max(3, int(round(velho.dura(nome) * FPS))) + 1; x = np.linspace(0, velho.dura(nome), n); T, Q = [], []
    for t in x:
        a, q = velho.pose(nome, t); r = b.repouso()[1]; r[:len(q)] = q; T.append(a[velho.no["Hips"]]); Q.append(r)
    T, Q = np.array(T), segue(np.array(Q)); k = np.linspace(0, 1, n); porte = "_duas" if nome.endswith("_duas") else "_haste" if nome.endswith("_haste") else ""
    parado = paradas["idle" + porte]; o, g = br.na_mao(b, T, Q); P, _ = peito_de(b, T, Q); rel = o - P
    if nome == "arremesso":       # sai da postura parada e volta para ela
        T, Q = volta_a(T, Q, k, 0.45, parado); T, Q = volta_a(T[::-1], Q[::-1], k, 0.80, parado); T, Q = fim.planta(b, T[::-1], segue(Q[::-1]), onde); return x, T, Q
    if nome.startswith("investida"): T, Q = investida(b, T, Q, corre, avanco, parado)
    else:
        T, Q = volta_a(T, Q, k, onde, parado); T, Q = ps.salto(b, T, Q, k, onde, pose1(parado)) if nome.startswith("salto") else ps.joelhos(b, *fim.planta(b, T, Q, onde))
    Q = fim.olha(b, T, Q)
    P, _ = peito_de(b, T, Q)
    if nome.startswith("investida"):
        (a, z), f = ESPETA[porte], passa(k, 0.47, 0.60); oo, g = leva(b, T, Q, a[:3], br.pose(*a[3:6])); oo, g = mistura(oo, g, P + np.array(z[:3]), np.tile(br.pose(*z[3:6]), (n, 1, 1)), f); onde = 0.62
    elif nome == "giro_haste":      # a lança varre deitada, da direita para a esquerda, à altura da cintura
        v = np.array([np.interp(k, [q[0] for q in VARRE], [q[i] for q in VARRE]) for i in range(1, 6)]).T; v = fim.gauss(v, 1.5); oo = P + v[:, :3]; g = np.stack([br.pose(a, e) for a, e in v[:, 3:]])
    else: oo = P + rel
    oo, g = volta_da_arma(b, T, Q, k, onde, oo, g, porte, 0.36 if nome.startswith("giro") else 0.06 if nome == "salto_golpe_duas" else None); esq = None
    if porte: esq = (-0.15, np.ones(n)) if porte == "_duas" else (0.42 if nome.startswith("investida") else 0.36, 1 - passa(k, onde + (1 - onde) * ESPERA, 0.85))
    Q, nota, pior = br.arma_nas_maos(b, T, Q, oo, g, armas["porte_" + porte], 25 if nome == "salto_golpe_duas" else {"": 25, "_duas": 60, "_haste": 60}[porte], esq, br.solta(b, T, Q) if porte == "_haste" else None, chega=True)
    conta(nome, nota, pior); dedos(b, Q, "punho", "punho" if porte else "solta")
    return freia(b, x, T, segue(Q), {"giro": 0.46}.get(nome.split("_")[0], 0.60))


def conta(nome, nota, pior):
    print(f"  {nome:20s} pulso {' / '.join(f'{d:.0f}+{t:.0f}' for d, t, _ in nota)}  falta {max(f for *_, f in nota) * 100:.1f} cm  dentro {pior[0] * 100:.1f} cm  desviou {pior[1] * 100:.0f} cm {pior[2]:.0f}g", flush=True)


def investida(b, T0, Q0, corre, avanco, parado):
    """Corre com a ponta na frente e fecha com o corpo inteiro na estocada."""
    n = len(T0); k = np.linspace(0, 1, n); Tc, Qc = corre; Ta, Qa = avanco; T, Q = [], []
    for q in k:
        t, g = em(Tc, Qc, (min(q, 0.6) / 0.5 * 1.5 % 1.0) * (len(Tc) - 1))
        ta, ga = em(Ta, Qa, float(np.interp(q, [0.46, 0.60, 0.72, 1], [2.5, 6.4, 6.8, 7.5])))
        x = float(passa(q, 0.46, 0.60))
        s = np.where(np.sum(g * ga, 1, keepdims=True) < 0, -1, 1); v = g * (1 - x) + ga * s * x
        T.append(t + (ta - t) * x); Q.append(v / np.linalg.norm(v, axis=1, keepdims=True))
    T, Q = np.array(T), segue(np.array(Q)); Q = ergue(b, T, Q, 0.6); T = pisa(b, T, Q)
    T, Q = volta_a(T, Q, k, 0.62, parado)
    i = int(0.58 * (n - 1)); T[i:], Q[i:] = fim.planta(b, T[i:], Q[i:], 0.4)
    T[i:], Q[i:] = ps.joelhos(b, T[i:], Q[i:]); return pisa(b, T, Q), Q


def anda_de(b, fontes, nome, o, clipe, seg):
    """Um laço de andar com n quadros: no trote o tronco é da UAL e as pernas são do Mixamo."""
    n = int(round(seg * FPS)); lac = lambda o, c: recorta(*(lambda T, Q: (T, Q, np.linspace(0, len(T) - 1, n + 1)))(*fecha(*locais(b, *fontes[o].para(b, c)))))
    liso = lambda T, Q: (fim.gauss(T, 0.8, True), (lambda q: q / np.linalg.norm(q, axis=2, keepdims=True))(fim.gauss(segue(Q), 0.8, True)))
    T, Q = lac(o, clipe)
    if nome.startswith("walk"):
        Tp, Qp = lac("m", "run"); z = lambda T, Q: (lambda P: P[:-1, b.no["LeftToeBase"], 2] - P[:-1, b.no["RightToeBase"], 2])(fim.mundos(b, T, Q)[0]); a, c = z(T, Q), z(Tp, Qp)
        d = max(range(n), key=lambda d: np.roll(a, -d) @ c); ordem = [(i + d) % n for i in range(n)]; ordem.append(ordem[0])
        T, Q = fim.outras_pernas(b, T[ordem], segue(Q[ordem].copy()), Tp, Qp)
    return liso(T, Q)


br_armas = HEROI.parents[1] / "armas"


def ritmo(b, T, Q, a, i, z, onde, lento=1.0, limite=950.0):
    """Que quadro da captura toca em cada instante: o impacto cai na fração `onde`, o preparo e a
    volta andam cada um no seu passo e a arma nunca gira mais que `limite` graus por segundo."""
    y = np.linspace(a, z, int((z - a) * 6) + 1); Ty, Qy = recorta(T, Q, y); _, g = br.na_mao(b, Ty, Qy); d = np.gradient(g[:, :, 1], y, axis=0)
    v = np.degrees(np.linalg.norm(fim.gauss(d, 4), axis=1)); dt = np.maximum(lento / FPS, v / limite); s = np.concatenate([[0], np.cumsum((dt[1:] + dt[:-1]) / 2 * np.diff(y))])
    si = np.interp(i, y, s); dura = max(si / onde, (s[-1] - si) / (1 - onde)); n = int(round(dura * FPS)) + 1; k = np.linspace(0, 1, n)
    return n, k, np.interp(np.interp(k, [0, onde, 1], [0, si, s[-1]]), s, y)


def freia(b, x, T, Q, onde, braco=1300.0, perna=1100.0, lamina=1500.0):
    """Nada gira mais do que se consegue ver: onde um braço, uma perna ou a arma dispara, o tempo abre
    um pouco em volta. O impacto continua na mesma fração."""
    n = len(T); _, G = fim.mundos(b, T, Q); passo = np.zeros(n - 1); base = np.diff(x)
    for ossos, lim in ((("Arm", "ForeArm", "Hand"), braco), (("UpLeg", "Leg", "Foot"), perna)):
        for l in ("Left", "Right"):
            for o in ossos:
                g = R.from_matrix(G[:, b.no[l + o]]); passo = np.maximum(passo, np.degrees((g[1:] * g[:-1].inv()).magnitude()) / lim)
    _, g = br.na_mao(b, T, Q); passo = np.maximum(passo, np.degrees(np.arccos(np.clip(np.sum(g[1:, :, 1] * g[:-1, :, 1], 1), -1, 1))) / lamina)
    dt = np.maximum(base, passo); dt = np.maximum(dt, fim.gauss(np.max([np.roll(dt, d) for d in (-1, 0, 1)], 0), 1.5)) if n > 6 else dt
    s = np.concatenate([[0], np.cumsum(dt)]); i = onde * x[-1]; si = np.interp(i, x, s); dura = max(si / onde, (s[-1] - si) / (1 - onde))
    if dura < x[-1] * 1.02: return x, T, Q
    m = int(round(dura * FPS)) + 1; k = np.linspace(0, 1, m); T, Q = recorta(T, Q, np.interp(np.interp(np.interp(k, [0, onde, 1], [0, si, s[-1]]), s, x), x, np.arange(n)))
    return k * (m - 1) / FPS, T, segue(Q)


def nao_afunda(b, T, Q):
    """Na rolagem ele sobe o bastante para nada entrar no chão."""
    P, _ = fim.mundos(b, T, Q); P0, _ = b.mundo(*b.repouso()); f = np.zeros(len(T))
    for o, r in (("LeftToeBase", P0[b.no["LeftToeBase"]][1]), ("RightToeBase", P0[b.no["RightToeBase"]][1]), ("LeftLeg", 0.06), ("RightLeg", 0.06), ("Head", 0.12), ("Spine2", 0.13), ("Hips", 0.12), ("LeftHand", 0.03), ("RightHand", 0.03)):
        f = np.maximum(f, r - P[:, b.no[o], 1])
    T = T.copy(); T[:, 1] += np.maximum(f, fim.gauss(f, 1.5)); return T


def tudo(pasta, base, saida=None, so=None):
    b = Boneco(base); velho = Boneco(base); habil = Boneco(pasta + "/tecnicas.glb"); armas = nomes_das_armas(pasta)
    fim.ossos_novos(b); b.glb.gravar("/tmp/heroi_rig.glb"); b = Boneco("/tmp/heroi_rig.glb")
    fontes = {"m": Origem(pasta + "/mix.npz"), "u": Origem(pasta + "/ual.npz", UAL), "v": Origem(pasta + "/ual2.npz", UAL)}
    impactos = {}; prontas = OrderedDict(); quer = lambda n: so is None or n.startswith(("idle", "run_livre")) or any(n.startswith(x) for x in so)
    for nome, (o, clipe, repete) in RESTO.items():
        if not quer(nome): continue
        porte = "_" + nome.split("_")[-1] if nome.split("_")[-1] in ("livre", "duas", "haste", "besta", "arco") and not nome.startswith("disparo") else ""; pose = nome[:len(nome) - len(porte)]
        passo = ANDA.get(pose)
        if passo: T, Q = anda_de(b, fontes, nome, o, clipe, passo[1])
        else:
            T, Q = locais(b, *fontes[o].para(b, clipe))
            if repete == "parado": T, Q = fim.respira(b, T[0], Q[0])
            elif repete: T, Q = fecha(T, Q)
        n = len(T)
        if nome.startswith("disparo"): n = int(round(velho.dura(nome) * FPS)) + 1; T, Q = T[:n], Q[:n]
        if nome in ("die", "dodge"): T = T * [0.6, 1, 0.6]
        if nome == "die":       # cai logo, sem esperar em pé
            T, Q = recorta(T, Q, PchipInterpolator((0, 0.36, 0.86, 1.10, 1.60), (12, 36, 57, 62, 69))(np.arange(49) / 30)); n = len(T)
        if nome == "dodge":     # rola rente ao chão, em vez de voar
            k = np.linspace(0, 1, n); T[:, 1] = T[:, 1] - np.maximum(0, T[:, 1] - 0.50) * 0.75 * (passa(k, 0.02, 0.18) - passa(k, 0.42, 0.60))
        if nome == "dodge": T, Q = volta_a(T, Q, np.linspace(0, 1, n), 0.50, prontas["idle"]); T = nao_afunda(b, T, Q)
        if nome == "disparo_arco": T, Q = volta_a(T, Q, np.linspace(0, 1, n), 0.30, prontas["idle_arco"])
        if nome == "disparo_besta": T, Q = volta_a(T, Q, np.linspace(0, 1, n), 0.40, prontas["idle_besta"])
        if nome == "hit":
            T, Q = T[3:], Q[3:]; T = T * [0.5, 1, 0.5]; k = np.linspace(0, 1, len(T)); T, Q = volta_a(T, Q, k, 0.35, prontas["idle"]); T, Q = fim.planta(b, pisa(b, T, Q), fim.olha(b, T, Q, 0.8, -30, 24), 0.2)
        if nome == "bloqueio_livre":        # sem arma: os antebraços tapam o rosto e o corpo se encolhe atrás deles
            _, G0 = b.mundo(*b.repouso())
            for o, graus in (("LeftArm", -30), ("RightArm", -30), ("LeftForeArm", -14), ("RightForeArm", -14), ("Spine1", 9), ("Neck", 6)):
                i = b.no[o]; Q[:, i] = (R.from_quat(Q[:, i]) * R.from_rotvec(np.radians(graus) * (G0[i].T @ [1.0, 0, 0]))).as_quat()
        if nome.startswith("furtivo"): Q = ergue(b, T, Q, 0.25, 0.8)
        if repete and pose in VIVO: T, Q = ps.vivo(b, *fecha(T, Q), *VIVO[pose])
        if pose == "furtivo_andar": T[:, 1] += 0.15
        if passo: T, Q = fim.anda(b, T, Q, passo[0], 0.06 if pose == "furtivo_andar" else 0.0)
        elif nome not in ("dodge", "hit"): T = pisa(b, T, Q)
        n = len(T); chave = {"furtivo_andar": "furtivo"}.get(pose, pose); nota = None
        if (chave, porte) in LEVA:
            l = LEVA[(chave, porte)]; oo, g = leva(b, T, Q, l[:3], br.pose(*l[3:6])); oo, g = balanca(b, T, Q, oo, g, BALANCA.get(pose), 0.55 if l[6] else 1.0); esq = None if l[6] is None else (l[6], np.ones(n))
            Q, nota, pior = br.arma_nas_maos(b, T, Q, oo, g, armas["porte_" + porte], MAOS[porte], esq, repete=bool(repete), desviar=porte != "_besta")
        elif porte == "_arco" or nome == "disparo_arco":
            oo, g = leva(b, T, Q, ARCO.get(chave, ARCO["idle"]), np.stack([[0, -0.31, 0.95], [0, 0.95, 0.31], [-1.0, 0, 0]], 1), 0.2)
            B = br.Braco(b, "Left"); Q, _ = B.resolve(T, Q, lambda f: B.na_arma(oo[:, None], g[:, None], 0.0, f), lambda f: 0 * f, np.array([0.0]), None, bool(repete)); nota, pior = [B.nota], (0, 0, 0)
        elif nome == "disparo_besta":
            oo, g = caminho(velho, nome, n); P, _ = peito_de(b, T, Q); oo, g = volta_da_arma(b, T, Q, np.linspace(0, 1, n), 0.40, P + oo, g, "_besta"); Q, nota, pior = br.arma_nas_maos(b, T, Q, oo, g, armas["porte__besta"], 0, (0.22, np.ones(n)), desviar=False, chega=True)
        elif nome in ("hit", "die", "dodge"):
            oo, g = br.na_mao(b, T, Q); Q, nota, pior = br.arma_nas_maos(b, T, Q, oo, g, ["espada_larga"], 40, chega=nome != "die")
        if nota: conta(nome, nota, pior)
        duas = porte in ("_duas", "_besta") or nome in ("guard_livre", "bloqueio_livre", "disparo_besta") or porte == "_arco" or porte == "_haste" and LEVA[(chave, porte)][6] is not None
        dedos(b, Q, "solta" if porte in ("_livre", "_arco") and nome not in ("guard_livre", "bloqueio_livre") else "punho", "punho" if duas else "solta")
        prontas[nome] = (np.arange(n) / FPS, T, segue(Q))
    for nome, (o, clipe, a, i, z, onde, mais) in GOLPES.items():
        if not quer(nome): continue
        giro, h = fontes[o].para(b, clipe, parado=False)
        # O golpe que desce cai bem na frente: o corpo todo vira o que falta.
        ry = R.from_euler("y", VIRA.get(clipe, 0), degrees=True).as_matrix()
        giro = {n: ry @ g for n, g in giro.items()}; h = h @ ry.T
        T, Q = locais(b, giro, h)
        n, k, quais = ritmo(b, T, Q, a, i, z, onde, mais.get("lento", 1.0)); T, Q = recorta(T, Q, quais)
        T = T - (T[:1] + (T[-1:] - T[:1]) * k[:, None]) * [1, 0, 1]
        T *= [0.7, 1, 0.7]
        T[:, [0, 2]] += b.repouso()[0][b.no["Hips"]][[0, 2]]
        if "ergue" in mais: Q = ergue(b, T, Q, mais["ergue"])
        if mais.get("chao"): T = no_chao(b, T, Q)
        duas = mais.get("duas"); porte = "" if duas is None else "_haste" if duas > 0 else "_duas"
        T, Q = volta_a(T, Q, k, onde, prontas["idle" + ("_livre" if "mao" in mais else porte)])
        if "pernas" in mais: T, Q = ps.golpe(b, T, Q, k, onde, pose1(prontas["idle" + ("_livre" if "mao" in mais else porte)]), **mais["pernas"]); Q = fim.olha(b, T, Q)
        else: T, Q = fim.planta(b, pisa(b, T, Q), fim.olha(b, T, Q), onde); T, Q = ps.joelhos(b, T, Q)
        if "debruca" in mais: T, Q = fim.debruca(b, T, Q, mais["debruca"][0] * (0.45 * (1 - passa(k, onde + 0.15, 0.95)) + 0.55 * (passa(k, onde * 0.4, onde) - passa(k, onde + 0.15, 0.95))), *mais["debruca"][1:])
        if "mao" not in mais and nome != "lancar_funda":
            oo, g = br.na_mao(b, T, Q); lista = armas.get(nome, ["espada_larga"]); vira = fio_no_golpe(g, oo, k, onde, not nome.startswith(("golpe_foice", "golpe_machado")))
            vira = float(np.clip(vira, -70, 70)); g = g @ br.em_y(np.radians(vira) * (1 - passa(k, onde + 0.12, 0.95)))
            if porte: oo, g = volta_da_arma(b, T, Q, k, onde, oo, g, porte)
            esq = None if duas is None else (duas, np.ones(n) if duas < 0 else 1 - passa(k, onde + (1 - onde) * ESPERA, 0.85))
            Q, nota, pior = br.arma_nas_maos(b, T, Q, oo, g, lista, mais.get("volta", 25), esq, br.solta(b, T, Q) if duas and duas > 0 else None, chega=True)
            conta(f"{nome} ({vira:.0f}g)", nota, pior)
        dedos(b, Q, "punho", "punho" if "duas" in mais or "mao" in mais else "solta")
        prontas[nome] = freia(b, np.arange(n) / FPS, T, segue(Q), onde); impactos[nome] = onde
    for nome, (o, clipe, a, i, z, onde, recolhe, dispara, volta, pernas) in ESTOCADAS.items():
        if not quer(nome): continue
        T, Q = locais(b, *fontes[o].para(b, clipe, parado=False))
        n = 37; k = np.linspace(0, 1, n)
        # Recolhe devagar, dispara, segura um instante lá na frente.
        T, Q = recorta(T, Q, np.interp(k, [0, onde * 0.6, onde, onde + 0.10, 1], [a, a + (i - a) * 0.55, i, i + (z - i) * 0.25, z]))
        Q = ergue(b, T, suave(Q, 1.0), 0.7)
        T = T - (T[:1] + (T[-1:] - T[:1]) * k[:, None]) * [1, 0, 1]; T *= [0.7, 1, 0.7]
        T[:, [0, 2]] += b.repouso()[0][b.no["Hips"]][[0, 2]]
        pega = recolhe[6]; porte = "_haste" if pega else ""
        T, Q = volta_a(T, Q, k, onde, prontas["idle" + porte])
        # O peito gira com a arma: o ombro direito vai para trás e entra com a estocada.
        a0 = ps.tronco_de(b, T, Q)[-1]; arma_ = passa(k, 0.02, onde * 0.55) - passa(k, onde * 0.60, onde); sai = passa(k, onde * 0.60, onde) - passa(k, onde + 0.14, 0.94)
        angs = a0 + np.outer(arma_, [-22, -8, 0]) + np.outer(sai, [46, 12 if pega else 9, 0])
        T, Q = ps.golpe(b, T, Q, k, onde, pose1(prontas["idle" + porte]), angulos=angs, **pernas); Q = fim.olha(b, T, Q)
        P, _ = peito_de(b, T, Q); tudo_ = lambda l: (P + np.array(l[:3]), np.tile(br.pose(*l[3:6]), (n, 1, 1)))
        # Antes de disparar ela ainda recua um palmo.
        oo, g = mistura(*tudo_(recolhe), *tudo_(dispara), passa(k, onde * 0.62, onde)); oo = oo - g[:, :, 1] * (0.09 * np.sin(np.pi * np.clip(k / (onde * 0.72), 0, 1)) ** 2)[:, None]
        oo, g = volta_da_arma(b, T, Q, k, onde, oo, g, porte)
        esq = None if pega is None else (pega, 1 - passa(k, onde + (1 - onde) * ESPERA, 0.85))
        Q, nota, pior = br.arma_nas_maos(b, T, Q, oo, g, armas.get(nome, ["spear", "tridente"]), volta, esq, br.solta(b, T, Q) if pega else None, chega=True); conta(nome, nota, pior)
        dedos(b, Q, "punho", "punho" if pega else "solta")
        prontas[nome] = freia(b, k * 1.2, T, segue(Q), onde); impactos[nome] = onde
    tempos = json.load(open(TABELA, encoding="utf-8"))["modelos"]["aventureiro_psx"]
    avanco = locais(b, *fontes["v"].para(b, "Melee_Hook", parado=False)); avanco[0][:, [0, 2]] += b.repouso()[0][b.no["Hips"]][[0, 2]] - avanco[0][6][[0, 2]]
    for nome in TECNICA:
        if quer(nome): prontas[nome] = tecnica(b, habil, nome, tempos.get(nome, 0.45), prontas["run_livre"][1:], avanco, armas, prontas)
    for nome, (x, T, Q) in prontas.items():
        repete = nome in RESTO and bool(RESTO[nome][2]); passo = next((v for a, v in ANDA.items() if nome.startswith(a)), (0, 0))
        x, T, Q = fim.fino(np.asarray(x, float), T, segue(Q), repete)
        fim.torcao(b, Q); Q = fim.pano(b, T, Q, repete, passo[0], float(x[1] - x[0]))
        gravar_no_glb(b, nome, x, T, Q)
    if so:
        g = b.glb.g; g["animations"] = [a for a in g["animations"] if a["name"] in prontas]
    limpar(b.glb)
    b.glb.gravar(saida or HEROI)
    if saida: return
    d = json.load(open(TABELA, encoding="utf-8")); d["modelos"]["aventureiro_psx"].update(impactos)
    d["modelos"]["aventureiro_psx"] = dict(sorted(d["modelos"]["aventureiro_psx"].items()))
    open(TABELA, "w", encoding="utf-8").write(json.dumps(d, ensure_ascii=False, indent=1) + "\n")


if __name__ == "__main__":
    a = [x for x in sys.argv[1:] if not x.startswith("--so=")]; so = next((x[5:].split(",") for x in sys.argv[1:] if x.startswith("--so=")), None)
    tudo(*a[:3], **({"so": so} if so else {}))
