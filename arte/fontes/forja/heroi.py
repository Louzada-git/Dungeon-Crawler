"""O aventureiro, esculpido em cima do próprio esqueleto (o do Mixamo que ele já
usa), com todas as animações do glb mantidas.

A escultura é feita com os braços e as pernas abertos, para a manga não grudar no
peito; depois a pele volta à pose de descanso pelo caminho inverso dos pesos.

python3 heroi.py            esculpe, pinta e grava no glb do jogo
python3 heroi.py --prova=x  grava em /tmp/heroi/x.glb, sem mexer no do jogo
"""
import math
import sys

import numpy as np
from scipy import ndimage
from scipy.sparse import coo_matrix, diags
from scipy.spatial import cKDTree
from scipy.spatial.transform import Rotation as R

from boneco import HEROI, Boneco
from escultor import Escultura, Ponto, _pesos, liso, mistura, rgb, tinta
from malha import Glb, rot

V = np.array
LADOS = [("Left", 1), ("Right", -1)]
DEDOS = {"Right": (70, 80, 60), "Left": (20, 25, 15)}


def so_ossos():
    """O glb do herói sem a pele: ossos, animações, posições de descanso e o número de cada osso na pele."""
    glb = Glb(HEROI); g = glb.g
    for k in ("meshes", "materials", "textures", "images", "samplers"): g[k] = []
    s = g["skins"][0]
    inv = glb.ler(s["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1)
    P, J = {}, {}
    for i, j in enumerate(s["joints"]):
        n = g["nodes"][j]["name"].replace("mixamorig_", "")
        x, y, z = np.linalg.inv(inv[i])[:3, 3]
        P[n], J[n] = V([y, z, x]), i
    return glb, P, J


class Heroi(Escultura):
    def __init__(self, rugas=0.0):
        self.glb, bind, J = so_ossos()
        super().__init__(J, rugas)
        b = self.b = Boneco()
        T, Q = b.repouso()
        T[b.no["Hips"]] = bind["Hips"]
        self.B, _ = b.mundo(T, Q)
        # Pose de esculpir: braços a 50 graus do corpo, pernas um pouco abertas, mão direita fechada.
        P, G = b.mundo(T, Q)
        def gira(osso, m):
            i = b.no[osso]; p = b.pai[i]
            Q[i] = R.from_matrix(G[p].T @ m @ G[i]).as_quat()
        for lado, s in LADOS:
            gira(lado + "Arm", rot(z=s * 32)); gira(lado + "UpLeg", rot(z=s * 5))
            for j in range(3):
                i = b.no[f"{lado}HandIndex{j + 1}"]
                Q[i] = (R.from_quat(Q[i]) * R.from_euler("x", DEDOS[lado][j] * -s, degrees=True)).as_quat()
        self.PP, self.GG = b.mundo(T, Q)
        self.P = {n: self.PP[i] for n, i in b.no.items()}
        self.G = {n: self.GG[i] for n, i in b.no.items()}

    def em(self, osso):
        self.osso = self.ossos[osso]
        return self.P[osso]

    # ---------------------------------------------------------------- pele
    def pesos(self, maciez=0.016, voltas=5):
        """Peso por osso na malha antes do corte da UV, alisado pelas vizinhas."""
        w = _pesos(self._M, np.array(self.oss, np.int64), len(self.ossos), self.v, maciez)
        w /= w.sum(1, keepdims=True)
        w = self.ajusta(w)
        n = len(self.v); f = self.f
        a = coo_matrix((np.ones(len(f) * 6), (np.r_[f[:, 0], f[:, 1], f[:, 2], f[:, 1], f[:, 2], f[:, 0]], np.r_[f[:, 1], f[:, 2], f[:, 0], f[:, 0], f[:, 1], f[:, 2]])), shape=(n, n)).tocsr()
        a.data[:] = 1; a = diags(1 / np.maximum(1, np.asarray(a.sum(1)).ravel())) @ a
        solto = np.ones(n)
        for l in ("Left", "Right"):      # as mãos ficam firmes: o cabo não escorrega
            h = self.P[l + "Hand"]
            solto[np.linalg.norm(self.v - h - self.G[l + "Hand"][:, 1] * 0.07, axis=1) < 0.12] = 0.25
        solto[self.v[:, 1] > self.P["Head"][1] + 0.01] = 0.3
        for _ in range(voltas):
            w = w + (a @ w - w) * (0.5 * solto)[:, None]
        return w

    def ajusta(self, w):
        return w

    def primitiva(self, glb, juntas=True, maciez=0.016):
        w = self.pesos(maciez)
        _, qual = cKDTree(self.v).query(self.V)
        w = w[qual]
        top = np.argsort(-w, 1)[:, :4]
        pw = np.take_along_axis(w, top, 1); pw = np.where(pw < 0.03, 0, pw); pw /= pw.sum(1, keepdims=True)
        # Volta da pose de esculpir para a de descanso.
        skin = glb.g["skins"][0]
        inv = glb.ler(skin["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1).astype(float)
        nos = np.array(skin["joints"])
        M = np.tile(np.eye(4), (len(nos), 1, 1)); M[:, :3, :3] = self.GG[nos]; M[:, :3, 3] = self.PP[nos]
        A = np.einsum("nk,nkij->nij", pw, (M @ inv)[top])
        # Dedo muito dobrado mistura giros opostos e a conta explode: ali o vértice segue um osso só.
        ruim = np.linalg.det(A[:, :3, :3]) < 0.55 * np.linalg.det((M @ inv)[top[:, 0], :3, :3])
        pw[ruim] = (1.0, 0.0, 0.0, 0.0)
        A[ruim] = (M @ inv)[top[ruim, 0]]
        q = np.concatenate([self.V, np.ones((len(self.V), 1))], 1)
        guarda = self.V, self.VN
        # `Escultura.primitiva` troca os eixos (lado, altura, frente) -> (frente, lado, altura).
        p = np.linalg.solve(A, q[..., None])[:, :3, 0]
        n = np.einsum("nji,nj->ni", A[:, :3, :3], self.VN); n /= np.linalg.norm(n, axis=1, keepdims=True)
        self.V, self.VN = p[:, [1, 2, 0]], n[:, [1, 2, 0]]
        prim = super().primitiva(glb, True, maciez)
        prim["attributes"]["JOINTS_0"] = glb.leitor(top.astype(np.uint16), "VEC4", 5123)
        prim["attributes"]["WEIGHTS_0"] = glb.leitor(pw.astype(np.float32), "VEC4", 5126)
        self.V, self.VN = guarda
        return prim

    def nova(self):
        """Outra escultura no mesmo corpo, com malha e textura próprias (cabeça, mãos)."""
        p = Heroi.__new__(Heroi); Escultura.__init__(p, self.ossos)
        p.glb, p.b, p.PP, p.GG, p.P, p.G = self.glb, self.b, self.PP, self.GG, self.P, self.G
        return p


def gravar(pecas, destino):
    glb = pecas[0].glb; g = glb.g
    g["meshes"].append({"name": "aventureiro", "primitives": [p.primitiva(glb) for p in pecas]})
    for i, nome in enumerate(("corpo", "cabeca", "maos")):
        g["materials"][i]["name"] = "aventureiro_" + nome; g["images"][i]["name"] = nome
    for n in g["nodes"]:
        if "mesh" in n: n["mesh"] = 0
    from heroi_animacoes import limpar
    limpar(glb); glb.gravar(destino)
    print(f"{destino}: " + " + ".join(str(len(p.F)) for p in pecas), "=", sum(len(p.F) for p in pecas), "triângulos")


# ====================================================================== corpo

def volta(c, rx, rz, y=0.0, de=0.0, ate=math.tau, n=15, sobe=lambda a: 0.0):
    """Pontos em volta de um eixo de pé: 0 = frente, + para a esquerda."""
    return [c + V([math.sin(a) * rx, y + sobe(a), math.cos(a) * rz]) for a in np.linspace(de, ate, n)]


def mao(e, m, lado):
    """Mão enluvada, de quatro dedos em volta do cabo e o polegar por cima."""
    G, h = e.G[lado + "Hand"], e.em(lado + "Hand")
    pal = 1 if lado == "Right" else -1
    l = lambda x, y, z: h + G @ V([x, y, z * pal])
    e.cone(m, l(-0.004, -0.02, 0), l(-0.004, 0.02, 0), 0.031, 0.033, 0.02, 0.8, G[:, 2])
    e.caixa(m, l(-0.003, 0.052, -0.004), (0.084, 0.078, 0.032), G, 0.014, 0.018)
    a = [e.P[f"{lado}HandIndex{i}"] for i in (1, 2, 3, 4)]
    for i, (x, k) in enumerate(((-0.033, 0.86), (-0.0115, 0.97), (0.0105, 1.0), (0.032, 0.94))):
        q = [a[0] + G[:, 0] * x + G[:, 1] * (-0.006 * abs(i - 1.8))]
        for j in range(3): q.append(q[-1] + (a[j + 1] - a[j] - G[:, 0] * ((a[j + 1] - a[j]) @ G[:, 0])) * k * (1, 0.94, 0.62)[j])
        for j in range(3):
            e.em(f"{lado}HandIndex{j + 1}")
            e.cone(m, q[j], q[j + 1], 0.0128 - 0.0008 * j, 0.0122 - 0.0010 * j, 0.004)
        e.em(f"{lado}HandIndex1"); e.bola(m, q[0] - G[:, 2] * pal * 0.005, 0.0125, None, 0.006)
    e.em(lado + "Hand")
    if lado == "Right": e.tubo(m, [l(0.034, 0.018, 0.012), l(0.049, 0.050, 0.034), l(0.044, 0.078, 0.056), l(0.030, 0.088, 0.064)], [0.0175, 0.0145, 0.0125, 0.0105], 0.008)
    else: e.tubo(m, [l(0.034, 0.018, 0.010), l(0.053, 0.048, 0.026), l(0.052, 0.080, 0.042), l(0.044, 0.100, 0.050)], [0.0175, 0.0145, 0.0125, 0.0105], 0.008)


def cabeca(e):
    c = e.em("Head").copy()
    q = lambda x, y, z: c + V([x, y, z])
    n = e.em("Neck")
    e.cone("pele", n - [0, 0.05, 0.0], q(0, 0.03, -0.014), 0.053, 0.048, 0.02)
    e.em("Head")
    e.bola("pele", q(0, 0.108, -0.008), (0.073, 0.084, 0.088), None, 0.0)       # crânio
    e.bola("pele", q(0, 0.066, 0.030), (0.057, 0.066, 0.050), None, 0.03)       # rosto
    e.caixa("pele", q(0, 0.014, 0.046), (0.066, 0.042, 0.056), None, 0.018, 0.028)
    e.bola("pele", q(0, 0.002, 0.074), (0.021, 0.016, 0.014), None, 0.012)      # queixo
    for s in (-1, 1):
        e.cone("pele", q(s * 0.060, 0.034, 0.006), q(s * 0.030, 0.000, 0.060), 0.016, 0.014, 0.016)       # mandíbula
        e.bola("pele", q(s * 0.040, 0.060, 0.060), (0.019, 0.013, 0.016), None, 0.012)       # maçã
        e.cone("pele", q(s * 0.012, 0.100, 0.078), q(s * 0.050, 0.100, 0.060), 0.0095, 0.0090, 0.010)       # arcada
        e.bola("cova", q(s * 0.031, 0.082, 0.086), (0.0185, 0.0110, 0.0140), None, 0.006, True)
        e.bola("olho", q(s * 0.031, 0.0815, 0.0660), (0.0150, 0.0105, 0.0125), None, 0.0)
        e.bola("pupila", q(s * 0.0295, 0.0815, 0.0765), (0.0066, 0.0080, 0.0040), None, 0.0)
        e.cone("sobra", q(s * 0.011, 0.0985, 0.0865), q(s * 0.050, 0.1035, 0.0680), 0.0056, 0.0042, 0.002)
        e.bola("pele", q(s * 0.073, 0.072, -0.008), (0.010, 0.024, 0.016), rot(y=s * 22), 0.006)       # orelha
        e.bola("pele", q(s * 0.0105, 0.050, 0.088), (0.0080, 0.0070, 0.0095), None, 0.005)
    e.cone("pele", q(0, 0.098, 0.079), q(0, 0.054, 0.098), 0.0080, 0.0110, 0.008)       # nariz
    e.cone("boca", q(-0.019, 0.0255, 0.0765), q(0.019, 0.0255, 0.0765), 0.0050, 0.0050, 0.002, 1.3, (0, 0, 1))
    e.bola("pele", q(0, 0.0165, 0.0785), (0.017, 0.0055, 0.008), None, 0.004)
    # Cabelo repartido de lado, em mechas pontudas soltas sobre uma casca justa.
    e.bola("cabelo", q(0, 0.122, -0.026), (0.079, 0.080, 0.084), None, 0.0)
    e.bola("cabelo", q(0, 0.060, -0.050), (0.066, 0.066, 0.050), None, 0.02)
    sorte = np.random.default_rng(7)
    raio = V([0.082, 0.086, 0.092]); meio = V([0, 0.112, -0.016])
    def casca(v, solta): return c + meio + v / np.linalg.norm(v / raio) * (1 + solta)
    for camada in (0, 1):
        for i in range(17):
            a = (i + 0.5 * camada + sorte.uniform(-.2, .2)) / 17 * math.tau       # 0 = testa
            frente = math.cos(a)
            topo = V([0.022, 0.085, 0.030 * frente - 0.012])
            fim_y = {0: -0.085, 1: -0.045}[camada] + (0.066 if frente > 0.80 else 0.030 if frente > 0.35 else 0.0) + sorte.uniform(-.012, .012)
            f = V([math.sin(a) * 0.080, fim_y, frente * 0.090])
            if frente > 0.55: f = V([math.sin(a) * 0.080 - 0.020, fim_y + 0.012, frente * 0.090])       # franja varrida
            pts = []
            for t, solta in ((0.0, 0.0), (0.35, 0.05), (0.7, 0.05), (1.0, 0.06 + 0.05 * camada)): pts.append(casca(topo * (1 - t) + f * t + V([0, 0.035 * math.sin(math.pi * t), 0]), solta))
            r = sorte.uniform(0.0125, 0.0165)
            e.tubo("cabelo", pts, [r * 0.8, r, r * 0.85, 0.0035], 0.009)


def corpo(e):
    P = e.P
    q = e.em("Hips")
    # Pernas: calça de lã, joelheira de couro, bota alta dobrada e gasta.
    for lado, s in LADOS:
        a, b, h, t = P[lado + "UpLeg"], P[lado + "Leg"], P[lado + "Foot"], P[lado + "ToeBase"]
        d, f = b - a, h - b
        e.em(lado + "UpLeg")
        e.cone("calca", a + [0, 0.02, 0], b, 0.092, 0.062, 0.05)
        e.bola("calca", a + d * 0.35 + [s * 0.012, 0, 0.012], (0.082, 0.15, 0.082), None, 0.03)
        e.em(lado + "Leg")
        e.bola("couro", b + [0, 0.004, 0.026], (0.050, 0.062, 0.042), None, 0.004)
        e.cone("tira", b + [0, 0.036, -0.004], b + [0, 0.020, -0.004], 0.067, 0.066, 0.002)
        e.cone("calca", b, b + f * 0.3, 0.061, 0.058, 0.02)
        e.cone("bota", b + f * 0.24, b + f * 0.62, 0.066, 0.058, 0.006)
        e.bola("bota", b + f * 0.40 + [0, 0, -0.022], (0.056, 0.10, 0.050), None, 0.02)
        e.cone("bota", b + f * 0.62, h, 0.056, 0.047, 0.02)
        e.cone("bota_dobra", b + f * 0.13, b + f * 0.27, 0.079, 0.072, 0.003)
        e.cone("tira", b + f * 0.55, b + f * 0.60, 0.063, 0.062, 0.002)
        e.caixa("metal", b + f * 0.575 + [s * 0.058, 0, 0.020], (0.020, 0.030, 0.030), rot(y=s * 20), 0.005, 0.0)
        u = V([t[0] - h[0], 0, t[2] - h[2]]); u /= np.linalg.norm(u); g = rot(y=math.degrees(math.atan2(u[0], u[2])))
        e.em(lado + "Foot")
        e.bola("bota", h + [0, -0.018, -0.016], (0.045, 0.048, 0.056), None, 0.02)
        e.cone("bota", h + [0, -0.010, 0.0], t + [0, 0.036, 0], 0.044, 0.036, 0.03, 1.25, g @ V([1, 0, 0]))
        e.cone("tira", h + u * 0.040 + [0, 0.022, 0], h + u * 0.062 + [0, 0.006, 0], 0.052, 0.050, 0.002, 1.05, g @ V([1, 0, 0]))
        e.caixa("sola", h - u * 0.022 + [0, -0.064, 0], (0.076, 0.028, 0.072), g, 0.008, 0.004)
        e.em(lado + "ToeBase")
        e.cone("bota", t + [0, 0.036, 0] - u * 0.01, t + u * 0.055 + [0, 0.026, 0], 0.037, 0.030, 0.02, 1.35, g @ V([1, 0, 0]))
        e.caixa("sola", t + u * 0.022 + [0, 0.006, 0], (0.092, 0.020, 0.130), g, 0.008, 0.004)
    # Tronco: gibão acolchoado, justo o bastante para a armadura vestir por cima.
    q = e.em("Hips"); z = V([0, 0, 1.0])
    e.bola("gibao", q + [0, 0.0, -0.010], (0.158, 0.105, 0.112), None, 0.04)
    e.saia("gibao", q + [0, -0.215, -0.012], 0.27, 0.205, 0.140, 9, 0.010, 0.80, 0.35, 0.75, 0.02)
    e.saia("fundo", q + [0, -0.235, -0.012], 0.09, 0.172, 0.166, 9, 0.006, 0.80, 0.35, 0.75, 0.0, True)
    e.caixa("calca", q + [0, -0.18, 0.17], (0.040, 0.20, 0.18), rot(z=0), 0.012, 0.012, 0.5, True)           # fenda da frente
    a = e.em("Spine"); e.bola("gibao", a + [0, 0.02, -0.006], (0.132, 0.12, 0.098), None, 0.05)
    a = e.em("Spine1"); e.bola("gibao", a + [0, 0.045, -0.006], (0.152, 0.13, 0.106), None, 0.05)
    c = e.em("Spine2")
    e.bola("gibao", c + [0, 0.012, -0.004], (0.172, 0.130, 0.112), None, 0.05)
    n = P["Neck"]
    # Meia capa no braço esquerdo, oca por baixo: vem antes do braço, que passa por dentro.
    a = P["LeftArm"]; d = P["LeftForeArm"] - a
    e.em("LeftShoulder"); e.cone("capa", n + [0.05, 0.0, 0.0], a + [0, 0.028, 0], 0.074, 0.080, 0.03)
    e.em("LeftArm")
    e.bola("capa", a + d * 0.10 + [0.006, 0.010, 0], (0.092, 0.090, 0.098), None, 0.03)
    lado_ = np.cross(d / np.linalg.norm(d), z); lado_ /= np.linalg.norm(lado_)
    e.cone("capa", a + d * 0.05, a + d * 0.66, 0.092, 0.094, 0.03, 1.06)
    for i in range(7):      # barra rasgada em volta do braço
        t = i / 7 * math.tau; v = lado_ * math.cos(t) + z * math.sin(t)
        e.cone("capa", a + d * 0.55 + v * 0.072, a + d * (0.74 + 0.10 * ((i * 3) % 4) / 3) + v * 0.078, 0.034, 0.010, 0.016, 0.7, v)
    e.cone("fundo", a + d * 0.60, a + d * 1.12, 0.076, 0.098, 0.004, tira=True)
    for lado, s in LADOS:
        e.em(lado + "Shoulder")
        e.cone("gibao", n + [s * 0.03, -0.02, 0.0], P[lado + "Arm"] + [-s * 0.01, 0.004, 0], 0.056, 0.062, 0.04)
        a, b, h = P[lado + "Arm"], P[lado + "ForeArm"], P[lado + "Hand"]
        d, f = b - a, h - b
        e.em(lado + "Arm")
        e.bola("gibao", a + d * 0.06, 0.068, None, 0.03)
        e.cone("gibao", a, a + d * 0.9, 0.064, 0.050, 0.03)
        for t in (0.42, 0.60, 0.78): e.cone("gibao", a + d * t, a + d * (t + 0.06), 0.060, 0.059, 0.010)       # gomos
        e.em(lado + "ForeArm")
        e.cone("linho", b - f * 0.05, b + f * 0.42, 0.049, 0.043, 0.02)
        e.cone("couro", b + f * 0.32, b + f * 0.95, 0.049, 0.037, 0.004)
        e.cone("couro_claro", b + f * 0.29, b + f * 0.35, 0.052, 0.051, 0.002)
        for t in (0.52, 0.74): e.cone("tira", b + f * t, b + f * (t + 0.05), 0.0485 - 0.012 * (t - 0.3), 0.048 - 0.012 * (t - 0.3), 0.002)
        e.em(lado + "Hand"); e.cone("couro_claro", h - e.G[lado + "Hand"][:, 1] * 0.022, h - e.G[lado + "Hand"][:, 1] * 0.006, 0.040, 0.041, 0.002)
    # Ombreira de couro no braço da arma: três lâminas e a borda de metal.
    a = e.em("RightArm"); d = P["RightForeArm"] - a; d /= np.linalg.norm(d)
    g = np.stack([np.cross(d, z) / np.linalg.norm(np.cross(d, z)), d, z], 1)
    for i, (k, r) in enumerate(((0.060, 0.080), (0.020, 0.090), (-0.022, 0.094))):
        e.bola("couro", a + d * k + [-0.004, 0.012, 0], (r, r * 0.62, r * 0.98), rot(z=-46), 0.002)
        e.tubo("metal" if i == 0 else "couro_claro", [a + d * (k + 0.050) + [-0.002, 0.010, 0] + rot(z=-46) @ V([math.cos(t) * r * 0.93, 0, math.sin(t) * r * 0.93]) * 1.0 for t in np.linspace(math.pi - 1.75, math.pi + 1.75, 9)] if i == 0 else [a + d * k, a + d * (k + 0.001)], [0.0065] * (9 if i == 0 else 2), 0.002)
    for w in (-0.045, 0.0, 0.045): e.bola("metal", a + d * 0.0 + [-0.070, 0.048, w], 0.0085, None, 0.0)
    # Correia do peito, da ombreira até a cintura do outro lado, com a fivela.
    e.em("Spine2")
    cinta = [n + [-0.105, 0.005, 0.030], c + [-0.070, 0.055, 0.104], c + [0.015, -0.060, 0.116], P["Spine1"] + [0.092, -0.030, 0.100]]
    e.tubo("tira", cinta, [0.0185] * 4, 0.003, achata=0.55)
    e.em("Spine1"); e.tubo("tira", [cinta[-1], P["Spine"] + [0.140, -0.035, 0.030]], [0.0185] * 2, 0.003)
    e.tubo("tira", [P["Spine"] + [0.140, -0.035, 0.030], P["Spine1"] + [0.075, 0.0, -0.110]], [0.0185] * 2, 0.003)
    e.em("Spine2"); e.tubo("tira", [P["Spine1"] + [0.075, 0.0, -0.110], c + [-0.040, 0.030, -0.120], n + [-0.105, 0.005, -0.035]], [0.0185] * 3, 0.003)
    e.caixa("metal", c + [-0.022, -0.002, 0.120], (0.050, 0.046, 0.018), rot(z=-48), 0.006)
    # Cinto largo, faixa ferrugem por baixo, bolsas, cantil.
    e.em("Hips")
    e.tubo("faixa", volta(q + [0, 0.066, -0.012], 0.140, 0.104), [0.030] * 15, 0.004, achata=0.8, eixo_achata=(0, 0, 1))
    e.tubo("couro", volta(q + [0, 0.030, -0.012], 0.156, 0.112), [0.0225] * 15, 0.004)
    e.caixa("metal", q + [0, 0.030, 0.118], (0.062, 0.056, 0.022), None, 0.008); e.caixa("couro", q + [0, 0.030, 0.128], (0.034, 0.030, 0.014), None, 0.004)
    e.tubo("tira", [q + [0.02, 0.018, 0.122], q + [0.045, -0.04, 0.128], q + [0.050, -0.115, 0.138]], [0.014, 0.014, 0.010], 0.003, achata=0.5)
    e.tubo("faixa", [q + [-0.075, 0.055, 0.105], q + [-0.090, -0.05, 0.135], q + [-0.098, -0.175, 0.150]], [0.024, 0.030, 0.016], 0.006, achata=0.45)
    for x, zz, gy, t in ((0.150, 0.030, 78, (0.082, 0.088, 0.050)), (0.090, -0.118, 150, (0.090, 0.082, 0.050)), (-0.060, -0.132, 190, (0.074, 0.074, 0.044))):
        g = rot(y=gy); o = q + V([x, -0.045, zz])
        e.caixa("bolsa", o, t, g, 0.016, 0.004); e.caixa("couro", o + g @ V([0, 0.024, 0.010]), (t[0] * 1.04, t[1] * 0.52, t[2] * 0.96), g, 0.012, 0.002)
        e.bola("metal", o + g @ V([0, 0.004, t[2] * 0.5 + 0.012]), 0.008)
    o = q + [-0.172, -0.050, -0.020]
    e.bola("bolsa", o, (0.032, 0.052, 0.046), None, 0.004); e.cone("tira", o + [0, 0.045, 0], o + [0, 0.066, 0], 0.013, 0.012, 0.004)
    # Gola do capuz caído e a meia capa sobre o ombro esquerdo.
    e.em("Spine2")
    k = n + [0, 0.012, 0.004]
    e.tubo("capa", volta(k, 0.098, 0.090, 0.0, n=13, sobe=lambda a: -0.030 * math.cos(a)), [0.038] * 13, 0.014)
    e.tubo("capa", volta(k + [0, 0.032, -0.004], 0.078, 0.074, 0.0, n=13, sobe=lambda a: -0.026 * math.cos(a)), [0.024] * 13, 0.012)
    e.bola("capa", n + [0.0, 0.010, -0.098], (0.092, 0.062, 0.052), rot(x=-18), 0.04)
    e.bola("capa", n + [0.0, -0.045, -0.128], (0.060, 0.060, 0.034), rot(x=-12), 0.04)
    e.bola("fundo", n + [0.0, 0.068, -0.082], (0.056, 0.030, 0.030), rot(x=-20), 0.014, True)
    # Costas da capa: panos que descem lado a lado, em bicos rasgados.
    for i, (x0, x1, y1, z1, r) in enumerate(((-0.120, -0.140, -0.225, -0.128, 0.046), (-0.060, -0.075, -0.300, -0.146, 0.050), (0.005, 0.0, -0.350, -0.154, 0.052), (0.070, 0.080, -0.385, -0.150, 0.052), (0.130, 0.150, -0.345, -0.124, 0.050))):
        e.em("Spine2"); topo, meio, fim = n + [x0 * 0.8, -0.02, -0.085], n + [(x0 + x1) / 2, -0.15, -0.136 + abs(x0) * 0.12], n + [x1, y1, z1 - 0.004 * (i % 2)]
        e.tubo("capa", [topo, meio], [r, r], 0.03, achata=0.46)
        e.em("Spine1"); e.tubo("capa", [meio, fim, fim + V([0.004, -0.050, 0.0])], [r, r * 0.95, r * 0.30], 0.022, achata=0.40)
    e.em("Spine2")
    e.caixa("metal", n + [0.052, -0.052, 0.098], (0.042, 0.042, 0.018), rot(z=45), 0.008)
    e.bola("pedra", n + [0.052, -0.052, 0.108], 0.0115)


# ===================================================================== tintas

def tecido(base, escuro, claro, mancha=None, semente=11, trama=0.13, sujo=0.95):
    return tinta(base, escuro, claro, mancha, 8, 0.55, trama, (90, (1, 0.08, 1), 0.12), semente, gasto=0.45, sujo=sujo, pinga=("1c1510", 12, 0.24, 0.35))


def pele(t, c):
    """Rosto: sangue nas faces e no nariz, barba por fazer, sujeira."""
    b = np.broadcast_to(rgb("c08a66"), (len(t.p), 3))
    r = t.ruido(16, 3, 3)
    b = mistura(b, rgb("8e5b41"), np.clip(-r, 0, 1) * 0.5); b = mistura(b, rgb("dba985"), np.clip(r, 0, 1) * 0.5)
    p = t.p - c
    faces = np.exp(-(((np.abs(p[:, 0]) - 0.042) / 0.020) ** 2 + ((p[:, 1] - 0.058) / 0.016) ** 2)) + np.exp(-((p[:, 0] / 0.014) ** 2 + ((p[:, 1] - 0.055) / 0.014) ** 2))
    b = mistura(b, rgb("b4583f"), faces * np.clip(p[:, 2] * 20, 0, 1) * 0.40)
    barba = np.clip((0.052 - p[:, 1] + np.abs(p[:, 0]) * 0.35) / 0.016, 0, 1) * np.clip((p[:, 1] + 0.035) / 0.02, 0, 1) * np.clip((p[:, 2] + 0.02) / 0.03, 0, 1)
    b = mistura(b, rgb("5c4030"), barba * (0.50 + 0.35 * t.ruido(140, 2, 8)))
    b = mistura(b, rgb("4a3322"), np.clip(t.ruido(24, 3, 19) - 0.28, 0, 1) * 0.9)
    return mistura(b, rgb("3a211a"), (1 - t.ao) ** 1.7 * 0.9) * 1.06


def acolchoado(centro, base="a48a5e"):
    """Pano costurado em gomos: linhas de pé em volta do corpo e três deitadas."""
    f = tecido(base, "5c4629", "cdb583", ("5a4a30", 7, 0.10, 0.55), 12)
    def g(t):
        c = f(t); p = t.p - centro
        a = np.arctan2(p[:, 0], p[:, 2]) * 11 / math.pi
        tronco = np.abs(p[:, 0]) < 0.178
        k = np.abs(a - np.round(a)) * 0.030
        costura = np.where(tronco, np.clip(1 - k / 0.0042, 0, 1), 0) * (np.abs(t.n[:, 1]) < 0.8)
        gomo = np.where(tronco, np.cos((a - np.round(a)) * math.pi) * 0.16 - 0.04, 0)
        c = c * (1 + gomo)[:, None]
        return mistura(c, rgb("4a3820"), costura * 0.75)
    return g


def fios(base, escuro, claro, semente):
    f = tinta(base, escuro, claro, None, 14, 0.6, 0.10, (55, (1.6, 0.5, 0.35), 0.42), semente, gasto=0.28, sujo=0.9)
    return f


def pintura(e):
    c = e.P["Head"]
    couro = tinta("5f4028", "2a1a0e", "99704a", ("20140b", 10, 0.16, 0.6), 11, 0.7, 0.10, None, 7, gasto=0.9, sujo=0.9)
    return {
        "pele": lambda t: pele(t, c), "cova": liso("5e3a2a"), "sobra": liso("2c1a10"), "olho": liso("e6dfcc"), "pupila": liso("241a14"), "boca": liso("7c4236"),
        "cabelo": fios("3f2717", "190e08", "74482a", 5), "tira": tinta("3a2616", "1a1009", "6e4d2e", None, 12, 0.6, 0.10, None, 9, gasto=0.9, sujo=0.8),
        "gibao": acolchoado(e.P["Spine2"]), "linho": tecido("bcae8c", "766848", "ded2b0", ("6b5a3c", 10, 0.12, 0.5), 14),
        "calca": tecido("4b4038", "241d19", "6e6052", ("2b2018", 7, 0.10, 0.6), 15, 0.16), "couro": couro,
        "couro_claro": tinta("8a6238", "4a3018", "bd9058", None, 12, 0.6, 0.10, None, 17, gasto=0.9, sujo=0.8),
        "luva": tinta("6c4a2c", "2f1d10", "a57a4c", ("2a1a0f", 13, 0.16, 0.6), 13, 0.7, 0.10, None, 18, gasto=1.0, sujo=1.0),
        "bota": tinta("46301f", "1d120a", "7d5a39", ("6b563a", 9, 0.16, 0.5), 11, 0.7, 0.10, None, 19, gasto=0.9, sujo=0.9),
        "bota_dobra": tinta("7a5632", "3c2714", "a97f50", None, 12, 0.6, 0.12, None, 20, gasto=0.8, sujo=0.8), "sola": tinta("241a13", "100b07", "44352a", None, 12, 0.5, 0.1, None, 21),
        "bolsa": tinta("7b5a34", "3a2815", "ac8450", ("2e1f11", 12, 0.18, 0.5), 12, 0.6, 0.12, None, 22, gasto=0.8, sujo=0.9),
        "capa": tecido("37584b", "152a26", "648a72", ("1a2422", 6, 0.12, 0.6), 23, 0.14, 1.05), "faixa": tecido("8a3d2a", "451b12", "b36442", ("34130c", 8, 0.14, 0.5), 24),
        "metal": tinta("8d8f8c", "3c3d3c", "bcbdb6", ("6e3a1c", 12, 0.16, 0.6), 14, 0.6, 0.10, None, 25, gasto=1.0, sujo=1.0), "pedra": liso("c8963c"), "fundo": tinta("1a2724", "0c1312", "243834", None, 10, 0.4, 0.1, None, 26),
    }


def soltos(self, w):
    """O que pende acompanha a coxa e o braço em vez de furar."""
    J, v, P = self.ossos, self.v, self.P
    _, dono = __import__("escultor")._amostra(self._M, v, 0.0)
    mat = np.array(self.mats)[dono]
    q = P["Hips"]
    # Barra do gibão, bolsas e pontas da faixa: parte do peso vai para a coxa.
    pende = np.isin(mat, ["gibao", "bolsa", "faixa", "tira", "couro", "metal", "fundo"]) & (v[:, 1] < q[1] + 0.02) & (v[:, 1] > q[1] - 0.30) & (np.abs(v[:, 0]) < 0.27)
    k = np.clip((q[1] - 0.01 - v[:, 1]) / 0.20, 0, 1) * 0.72 * pende
    lado = np.clip(v[:, 0] / 0.07 * 0.5 + 0.5, 0, 1)
    novo = np.zeros_like(w); novo[:, J["Hips"]] = 1 - k
    novo[:, J["LeftUpLeg"]] = k * lado; novo[:, J["RightUpLeg"]] = k * (1 - lado)
    w = np.where(pende[:, None], novo, w)
    return w


if __name__ == "__main__":
    op = dict((a[2:].split("=", 1) + [""])[:2] for a in sys.argv[1:] if a.startswith("--"))
    Heroi.ajusta = soltos
    e, sujo = Heroi(0.0), V([0.17, 0.13, 0.09])
    corpo(e); cores = pintura(e)
    c, m = e.nova(), e.nova()
    cabeca(c)
    for lado, _ in LADOS: mao(m, "luva", lado)
    e.esculpir(5200, 0.0062).pintar(cores, 512, (), sujo)
    c.esculpir(1500, 0.0038).pintar(cores, 256)
    m.esculpir(1000, 0.0036).pintar(cores, 128)
    # A masmorra é escura: a pintura sai mais clara do que parece certo no estúdio.
    for x, k in ((e, 1.28), (c, 1.12), (m, 1.18)): x.img = (np.clip(x.img / 255.0 * k, 0, 1) ** 0.96 * 255).astype(np.uint8)
    gravar([e, c, m], f"/tmp/heroi/{op['prova']}.glb" if "prova" in op else HEROI)
