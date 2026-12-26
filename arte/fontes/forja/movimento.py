"""Passa movimento de outro esqueleto (Mixamo, Quaternius) para o do aventureiro.

Lê os .npz tirados por tirar_movimento.py: giro e posição de cada osso no mundo,
30 vezes por segundo, e a pose em T. Cada osso do aventureiro faz o mesmo giro
que o da origem fez a partir da pose em T. Braços e mãos casam por dois eixos
(para onde o osso aponta e para onde ele dobra): só com o primeiro a torção
sobra e o pulso sai virado.
"""
import numpy as np
from scipy.spatial.transform import Rotation as R

UAL = {"Hips": "pelvis", "Spine": "spine_01", "Spine1": "spine_02", "Spine2": "spine_03", "Neck": "neck_01", "Head": "Head"}
for _l, _s in (("Left", "_l"), ("Right", "_r")):
    UAL.update({_l + a: b + _s for a, b in (("Shoulder", "clavicle"), ("Arm", "upperarm"), ("ForeArm", "lowerarm"), ("Hand", "hand"), ("UpLeg", "thigh"), ("Leg", "calf"), ("Foot", "foot"), ("ToeBase", "ball"), ("HandIndex1", "index_01"), ("HandMiddle1", "middle_01"))})
# O dedo do aventureiro é a mão inteira: na origem quem fica no meio é o médio.
SEGUE = {}
for _l in ("Left", "Right"):
    SEGUE.update({_l + a: _l + b for a, b in (("Arm", "ForeArm"), ("ForeArm", "Hand"), ("Hand", "HandMiddle1"), ("UpLeg", "Leg"), ("Leg", "Foot"))})
OSSOS = ["Hips", "Spine", "Spine1", "Spine2", "Neck", "Head"] + [l + n for l in ("Left", "Right") for n in ("Shoulder", "Arm", "ForeArm", "Hand", "UpLeg", "Leg", "Foot", "ToeBase")]


def un(v):
    return v / np.linalg.norm(v)


def quadro(d, n):
    """Base com o primeiro eixo em d e o segundo o mais perto possível de n."""
    d = un(d); n = un(n - d * (n @ d))
    return np.stack([d, n, np.cross(d, n)], 1)


def casa(b, P0, G0, o, d0, d1):
    """Giro que leva o osso `o` do repouso do aventureiro à pose em T da origem."""
    lado, parte = ("Left", o[4:]) if o.startswith("Left") else ("Right", o[5:])
    if parte in ("UpLeg", "Leg"):       # o joelho aponta para a frente nos dois
        return quadro(d1, np.array([0, 0, 1.0])) @ quadro(d0, np.array([0, 0, 1.0])).T
    if parte == "Hand":                 # palma: para a coxa no repouso, para baixo no T
        palma = G0[b.no[o]][:, 2]; palma = palma * np.sign(palma @ [-1.0 if lado == "Left" else 1.0, -1.0, 0])
        return quadro(d1, np.array([0, -1.0, 0])) @ quadro(d0, palma).T
    a, m, f = (P0[b.no[lado + n]] for n in ("Arm", "ForeArm", "Hand"))
    dobra = np.cross(un(m - a), un(f - m))
    if np.linalg.norm(dobra) < 0.2: dobra = np.cross(un(m - a), [0, 0, 1.0])      # braço quase reto: o cotovelo dobra para a frente
    return quadro(d1, np.array([0, -1.0 if lado == "Left" else 1.0, 0])) @ quadro(d0, dobra).T


class Origem:
    def __init__(self, arquivo, nomes=None):
        self.d = np.load(arquivo); self.nomes = nomes or {}
        self.b0 = list(self.d["_|B0"]); self.r0 = self.d["_|R0"]; self.p0 = self.d["_|P0"]

    def clipes(self):
        return [k[:-2] for k in self.d.files if k.endswith("|P")]

    def para(self, b, clipe, parado=True):
        """Giros e posições de mundo do aventureiro (quadros, ossos, ...)."""
        d = self.d; B = list(d[clipe + "|B"]); RR = d[clipe + "|R"]; PP = d[clipe + "|P"]
        nome = lambda n: self.nomes.get(n, n)
        P0, G0 = b.mundo(*b.repouso())
        n = len(RR)
        # A altura vem das coxas, não da bacia: cada esqueleto põe a bacia num lugar.
        coxa = lambda P, B_: (P[..., B_.index(nome("LeftUpLeg")), :] + P[..., B_.index(nome("RightUpLeg")), :]) / 2
        meio = (P0[b.no["LeftUpLeg"]] + P0[b.no["RightUpLeg"]]) / 2
        k = meio[1] / coxa(self.p0, self.b0)[1]
        giro = {}
        for o in OSSOS:
            s0, s = self.b0.index(nome(o)), B.index(nome(o))
            A = np.eye(3)
            if o in SEGUE:
                f = SEGUE[o]; meu = f.replace("Middle", "Index")
                A = casa(b, P0, G0, o, P0[b.no[meu]] - P0[b.no[o]], self.p0[self.b0.index(nome(f))] - self.p0[s0])
            giro[o] = np.einsum("tij,jk->tik", RR[:, s], self.r0[s0].T @ A @ G0[b.no[o]])
        h = coxa(PP, B) * k - giro["Hips"] @ (G0[b.no["Hips"]].T @ (meio - P0[b.no["Hips"]]))
        if parado:   # quem anda é o jogo: fica só o balanço em volta do caminho
            t = np.linspace(0, 1, n)[:, None]
            h = h - (h[:1] + (h[-1:] - h[:1]) * t) * [1, 0, 1]
        return giro, h


def locais(b, giro, h):
    """Posição do quadril e giros locais (quadros, ossos, 4) para gravar."""
    n = len(h); T0, Q0 = b.repouso(); Q = np.tile(Q0, (n, 1, 1))
    P0, G0 = b.mundo(T0, Q0)
    for o, G in giro.items():
        i = b.no[o]; p = b.pai[i]; np_ = b.nome[p] if p >= 0 else ""
        pai = giro[np_] if np_ in giro else np.tile(G0[p] if p >= 0 else np.eye(3), (n, 1, 1))
        Q[:, i] = R.from_matrix(np.einsum("tji,tjk->tik", pai, G)).as_quat()
    p = b.pai[b.no["Hips"]]
    T = (h - P0[p]) @ G0[p] if p >= 0 else h
    for i in range(1, n):
        s = np.sum(Q[i] * Q[i - 1], 1) < 0; Q[i][s] *= -1
    return T, Q
