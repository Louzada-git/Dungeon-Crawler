"""Os golpes do aventureiro, escritos em poses-chave e gravados dentro do glb.

Cada golpe diz por onde passam o punho, a lâmina, o tronco e os pés; o corpo
sai por cinemática inversa: o ombro e o cotovelo seguem a mão, o quadril gira
antes do ombro, o pé plantado fica no chão e a mão esquerda acompanha o cabo.
O fim de um golpe é o começo do próximo da sequência.

python3 heroi_animacoes.py                       grava todas no glb e em data/animacoes.json
python3 heroi_animacoes.py --ver golpe_espada_2  só fotografa (não grava) em /tmp/heroi

Medidas em metros e graus, no espaço do aventureiro (+X esquerda, +Y cima, +Z frente).
Chaves de uma pose (o que falta segue das chaves vizinhas):
  mao   (azimute, raio, altura) do punho direito em volta do corpo; + é para a esquerda
  lam   (azimute, elevação) da lâmina: 0,0 = para a frente; elevação passa de 90 por cima da cabeça
  fio   para onde o gume vai: 0 = para baixo, 90 = para a esquerda, -90 = para a direita
  duas  onde a mão esquerda pega o cabo, a partir da direita (+ = para a ponta)
  esq   (azimute, raio, altura) da mão esquerda livre
  giro, bacia, inclina, tomba   tronco e quadril (graus); quad (lado, altura, frente) do quadril
  pd, pe   pé direito e esquerdo: (lado, frente, rumo, altura, calcanhar)
  cot, cote   para onde aponta o cotovelo direito / esquerdo;  olha   quanto a cabeça segue a frente
"""
import json
import math
import sys
from collections import OrderedDict

import numpy as np
from scipy.interpolate import PchipInterpolator
from scipy.spatial.transform import Rotation as R

from boneco import CABO, HEROI, PEGA, Boneco, folha
from malha import RAIZ

FPS = 30
DURA = 1.5            # o jogo estica cada golpe para o preparo da arma: aqui só conta a finura
TABELA = RAIZ / "jogo/data/animacoes.json"
Y = np.array([0, 1.0, 0]); Z = np.array([0, 0, 1.0]); X = np.array([1.0, 0, 0])
V = np.array
DEDOS = {"punho": (70, 80, 60), "solta": (20, 25, 15)}


def un(v):
    return v / max(1e-9, np.linalg.norm(v))


def ry(g):
    return R.from_euler("y", g, degrees=True).as_matrix()


def quadro(d, n):
    d = un(d); n = un(n - d * (n @ d))
    return np.stack([d, n, np.cross(d, n)], 1)


class Corpo:
    """Resolve uma pose escrita em giros de ossos."""

    def __init__(self, b):
        self.b = b
        self.T, self.Q = b.repouso()
        self.P0, self.G0 = b.mundo(self.T, self.Q)
        self.falta = 0.0; self.torce = [0.0, 0.0]
        self.notas, self.torcoes, self.quadro = {}, None, 0

    def no(self, n): return self.b.no[n]

    def membro(self, P, G, nomes, alvo, cotovelo, repouso):
        """Dois ossos até o alvo; `cotovelo` diz para que lado dobra."""
        a, m, f = (self.no(n) for n in nomes)
        l1 = np.linalg.norm(self.T[m]); l2 = np.linalg.norm(self.T[f])
        o = P[a]; d = alvo - o; n = np.linalg.norm(d)
        n = max(abs(l1 - l2) + 0.06, min(n, (l1 + l2) * 0.992)); t = un(d)
        al = (l1 * l1 - l2 * l2 + n * n) / (2 * n); up = math.sqrt(max(0, l1 * l1 - al * al))
        p = un(cotovelo - t * (cotovelo @ t))
        E = o + t * al + p * up; F = o + t * n
        nor = np.cross(p, t)
        for i, j, de, para in ((a, m, o, E), (m, f, E, F)):
            d0 = self.P0[j] - self.P0[i]
            n0 = np.cross(repouso, un(d0))
            G[i] = quadro(para - de, nor) @ quadro(d0, n0).T @ self.G0[i]
        P[m] = E; P[f] = F
        return E, F

    def pose(self, k):
        """k: valores já interpolados. Devolve posições e giros locais."""
        b, P, G = self.b, self.P0.copy(), self.G0.copy()
        no = self.no
        qx, qy, qz = k["quad"]
        # Tronco: quadril primeiro, o resto da volta se reparte pela coluna.
        bac, giro, inc, tom = k["bacia"][0], k["giro"][0], k["inclina"][0], k["tomba"][0]
        def tronco(f, h):
            return ry(bac + (giro - bac) * f) @ R.from_euler("zx", [tom * h, inc * h], degrees=True).as_matrix()
        h = no("Hips")
        P[h] = V([0.0, self.P0[h][1] + qy, qz]) + [qx, 0, 0]
        G[h] = tronco(0, 0.25) @ self.G0[h]
        for n, f, q in (("Spine", 0.30, 0.5), ("Spine1", 0.65, 0.8), ("Spine2", 1.0, 1.0)):
            i = no(n); p = b.pai[i]
            P[i] = P[p] + G[p] @ self.T[i]; G[i] = tronco(f, q) @ self.G0[i]
        olha = k["olha"][0]
        for n, f in (("Neck", 0.5), ("Head", 1.0)):
            i = no(n); p = b.pai[i]
            P[i] = P[p] + G[p] @ self.T[i]
            y = giro * (1 - olha * f)
            G[i] = ry(y) @ R.from_euler("zx", [tom * (1 - 0.7 * f), inc * (1 - 0.75 * f) + k["queixo"][0] * f], degrees=True).as_matrix() @ self.G0[i]
        c = V([P[h][0], 0, P[h][2]])
        polar = lambda q: c + V([math.sin(math.radians(q[0])) * q[1], q[2], math.cos(math.radians(q[0])) * q[1]])
        gt = tronco(1, 0.4)
        # Arma: o punho e a lâmina mandam na mão.
        az, el = k["lam"]
        g = ry(az); e = math.radians(el)
        lam = g @ V([0, math.sin(e), math.cos(e)]); baixo = g @ V([0, -math.cos(e), math.sin(e)]); lado = g @ X
        f = math.radians(k["fio"][0])
        fio = baixo * math.cos(f) + lado * math.sin(f)
        ga = np.stack([fio, lam, np.cross(fio, lam)], 1)
        cabo = polar(k["mao"])
        livre = "duas" not in k
        puxa = np.zeros(3)
        for volta in range(3):
            falta = self._braco(P, G, "Right", cabo + puxa, ga, gt, k["cot"])
            if livre: break
            o, gg = b.cabo(P, G)
            f2 = self._braco(P, G, "Left", o + ga[:, 1] * k["duas"][0], ga, gt, k["cote"])
            if f2 < 0.002: break
            puxa += un(P[no("LeftArm")] - (o + ga[:, 1] * k["duas"][0])) * f2 * 1.1
        if livre:
            self._braco(P, G, "Left", polar(k["esq"]), None, gt, k["cote"])
        else:       # quanto a mão esquerda ficou longe do cabo
            o, _ = b.cabo(P, G); e, _ = b.cabo(P, G, "LeftHand")
            self.falta = max(self.falta, np.linalg.norm(o + ga[:, 1] * k["duas"][0] - e))
        # Pernas: a ponta do pé no chão, o calcanhar pode subir.
        for lado, s, q in (("Right", -1, k["pd"]), ("Left", 1, k["pe"])):
            u, m, pe, dedo = (no(lado + n) for n in ("UpLeg", "Leg", "Foot", "ToeBase"))
            P[u] = P[h] + G[h] @ self.T[u]
            rumo = ry(q[2] - s * -7.0) @ R.from_euler("x", q[4], degrees=True).as_matrix()
            G[pe] = rumo @ self.G0[pe]
            G[dedo] = ry(q[2] - s * -7.0) @ self.G0[dedo]
            chao = V([q[0], self.P0[dedo][1] + q[3], q[1]])
            alvo = chao - G[pe] @ self.T[dedo]
            frente = un(ry(q[2] * 0.6 + bac * 0.4) @ V([s * 0.12, 0, 1]))
            _, fim = self.membro(P, G, (lado + "UpLeg", lado + "Leg", lado + "Foot"), alvo, frente, Z)
            P[dedo] = fim + G[pe] @ self.T[dedo]
        return self.locais(P, G)

    def _braco(self, P, G, lado, cabo, ga, gt, cot):
        no, b = self.no, self.b
        s = 1 if lado == "Left" else -1
        c, a, m, f = (no(lado + n) for n in ("Shoulder", "Arm", "ForeArm", "Hand"))
        p = b.pai[c]
        P[c] = P[p] + G[p] @ self.T[c]
        base = G[p] @ self.G0[p].T @ self.G0[c]
        l = np.linalg.norm(self.T[m]) + np.linalg.norm(self.T[f])
        q, dd = PEGA[lado + "Hand"]
        if ga is not None:
            gm = ga @ q.as_matrix().T
            alvo = cabo - ga @ CABO - gm @ dd
        else:
            gm, alvo = None, cabo
        # A clavícula ajuda: vai um pouco atrás da mão.
        neutro = base @ un(self.T[a]); quer = un(alvo - P[c])
        ang = math.degrees(math.acos(np.clip(neutro @ quer, -1, 1)))
        G[c] = R.from_rotvec(un(np.cross(neutro, quer)) * math.radians(min(17, ang * 0.20))).as_matrix() @ base
        P[a] = P[c] + G[c] @ self.T[a]
        d = np.linalg.norm(alvo - P[a])
        E, F = self.membro(P, G, (lado + "Arm", lado + "ForeArm", lado + "Hand"), alvo, gt @ un(V(cot) * [1, 1, 1]), -Z)
        eixo = un(F - E)
        neutra = G[m] @ self.G0[m].T @ self.G0[f]
        if gm is None:
            G[f] = neutra
        else:
            dq = R.from_matrix(gm @ neutra.T).as_quat()
            tor = math.degrees(2 * math.atan2(dq[:3] @ eixo, dq[3]))
            tor = (tor + 180) % 360 - 180
            if self.torcoes is None:      # primeira passada: só anota, com a confiança da medida
                self.notas.setdefault(lado, []).append((tor, math.hypot(dq[:3] @ eixo, dq[3])))
            else:
                tor = self.torcoes[lado][self.quadro]
                if lado == "Right": self.torce = [min(self.torce[0], tor), max(self.torce[1], tor)]
            # O antebraço divide a torção com o pulso.
            G[m] = R.from_rotvec(eixo * math.radians(np.clip(tor, -150, 150) * 0.6)).as_matrix() @ G[m]
            G[f] = gm
        return d - l * 0.992

    def locais(self, P, G):
        T, Q = self.T.copy(), self.Q.copy()
        for i in self.b.ordem:
            p = self.b.pai[i]
            if self.b.nome[i] not in USADOS: continue
            Q[i] = R.from_matrix(G[p].T @ G[i]).as_quat() if p >= 0 else R.from_matrix(G[i]).as_quat()
        T[self.no("Hips")] = P[self.no("Hips")]
        return T, Q


USADOS = ["Hips", "Spine", "Spine1", "Spine2", "Neck", "Head"] + [l + n for l in ("Left", "Right") for n in ("Shoulder", "Arm", "ForeArm", "Hand", "UpLeg", "Leg", "Foot", "ToeBase")]
PADRAO = {"giro": 0, "bacia": 0, "inclina": 4, "tomba": 0, "quad": (0, -0.10, 0), "olha": 0.85, "queixo": 0, "fio": 0,
          "cot": (-0.55, -0.80, -0.30), "cote": (0.55, -0.80, -0.30), "esq": (55, 0.36, 1.04),
          "pd": (-0.14, -0.20, -38, 0, 0), "pe": (0.12, 0.22, 8, 0, 0)}

GOLPES = OrderedDict()


def golpe(nome, impacto, chaves, dura=DURA, esquerda=None, **extra):
    """chaves: [(fração, pose)...]. Guarda para gravar."""
    GOLPES[nome] = {"impacto": impacto, "chaves": chaves, "dura": dura, "esquerda": esquerda, **extra}


def com(*poses, **mais):
    r = {}
    for p in poses: r.update(p)
    r.update(mais)
    return r


def faixa(chaves):
    """Uma curva sem sobressalto por medida."""
    curvas = {}
    for nome in set(PADRAO) | {k for _, p in chaves for k in p}:
        pts = [(t, np.atleast_1d(np.asarray(p[nome], float))) for t, p in chaves if nome in p]
        if not pts: pts = [(0.0, np.atleast_1d(np.asarray(PADRAO[nome], float)))]
        if len(pts) == 1:
            curvas[nome] = (lambda v: (lambda t: v))(pts[0][1])
        else:
            c = PchipInterpolator([t for t, _ in pts], np.array([v for _, v in pts]))
            a, z = pts[0][0], pts[-1][0]
            curvas[nome] = (lambda c, a, z: (lambda t: c(min(max(t, a), z))))(c, a, z)
    return curvas


def alisa(notas, sigma=1.6):
    """Torção contínua no tempo, pesada pela confiança de cada medida."""
    v = np.array([n[0] for n in notas]); w = np.array([n[1] for n in notas]) ** 3 + 1e-4
    # Desenrola a partir do quadro mais seguro perto de zero.
    i0 = int(np.argmax(w - np.abs(v) / 400))
    for passo in (1, -1):
        ref, i = v[i0], i0 + passo
        while 0 <= i < len(v):
            v[i] += 360 * round((ref - v[i]) / 360)
            ref += (v[i] - ref) * min(1, w[i] * 1.5); i += passo
    x = np.arange(len(v))
    k = np.exp(-0.5 * ((x[:, None] - x[None]) / sigma) ** 2) * w
    v = k @ v / k.sum(1)
    # A volta inteira que deixa o braço mais perto do natural.
    return v - 360 * min((-2, -1, 0, 1, 2), key=lambda n: np.abs(v - 360 * n).max())


def fazer(b, nome, d, fala=True):
    """Assa um golpe: tempos, e giro por osso em cada quadro."""
    corpo = Corpo(b)
    curvas = faixa(d["chaves"])
    n = int(round(d["dura"] * FPS))
    tempos = np.arange(n + 1) / FPS
    # Duas passadas: a torção do antebraço é medida em todos os quadros e alisada
    # (com o pulso muito dobrado a medida salta de um lado para o outro).
    for t in tempos:
        passo = {k: c(t / d["dura"]) for k, c in curvas.items()}
        cheias = {l: len(v) for l, v in corpo.notas.items()}
        corpo.pose(passo)
        for l, v in corpo.notas.items(): del v[cheias.get(l, 0):-1]
    corpo.torcoes = {l: alisa(v) for l, v in corpo.notas.items()}
    TT, QQ = [], []
    for corpo.quadro, t in enumerate(tempos):
        T, Q = corpo.pose({k: c(t / d["dura"]) for k, c in curvas.items()})
        if "pernas" in d:
            T, Q = pernas_de(b, T, Q, *d["pernas"], t / d["dura"])
        TT.append(T[b.no["Hips"]]); QQ.append(Q)
    QQ = np.array(QQ)
    for i in range(1, len(QQ)):
        s = np.sum(QQ[i] * QQ[i - 1], 1) < 0
        QQ[i][s] *= -1
    # Dedos fechados no cabo; a esquerda só quando segura alguma coisa.
    duas = any("duas" in p for _, p in d["chaves"])
    maos = {"Right": "punho", "Left": d["esquerda"] or ("punho" if duas else "solta")}
    r0 = R.from_quat(b.repouso()[1])
    for lado, s in (("Right", 1), ("Left", -1)):
        for j in range(3):
            i = b.no[f"{lado}HandIndex{j + 1}"]
            QQ[:, i] = (r0[i] * R.from_euler("x", DEDOS[maos[lado]][j] * s, degrees=True)).as_quat()
    if fala:
        salto = max(np.degrees((R.from_quat(QQ[i - 1][usa]).inv() * R.from_quat(QQ[i][usa])).magnitude()).max() for usa in [[b.no[n] for n in USADOS]] for i in range(1, len(QQ)))
        print(f"  {nome:22s} esquerda a {corpo.falta * 100:4.1f} cm do cabo  torção {corpo.torce[0]:5.0f}..{corpo.torce[1]:4.0f}  maior giro num quadro {salto:3.0f}°")
    return tempos, np.array(TT), QQ


def pernas_de(b, T, Q, anim, ate, volta, passo, t):
    """Pernas de outra animação (a corrida) que cedem às escritas entre `ate` e `volta`."""
    k = np.clip((t - ate) / (volta - ate), 0, 1); k = k * k * (3 - 2 * k)
    if k >= 1: return T, Q
    T2, Q2 = b.pose(anim, (t * passo) % 1.0 * b.dura(anim))
    for l in ("Left", "Right"):
        for n in ("UpLeg", "Leg", "Foot", "ToeBase"):
            i = b.no[l + n]
            a, z = Q2[i], Q[i]
            if a @ z < 0: z = -z
            Q[i] = R.from_quat(a + (z - a) * k).as_quat()
    h = b.no["Hips"]
    T[h] = T[h] * k + V([T[h][0], T2[h][1], T[h][2]]) * (1 - k)
    return T, Q


def gravar_no_glb(b, nome, tempos, TT, QQ):
    """Troca (ou acrescenta) a animação dentro do glb aberto."""
    g = b.glb.g
    x = b.glb.leitor(tempos.astype(np.float32).reshape(-1, 1), "SCALAR", 5126, True)
    canais, amostras = [], []
    def poe(no, tipo, dados, forma):
        amostras.append({"input": x, "interpolation": "LINEAR", "output": b.glb.leitor(dados.astype(np.float32), forma, 5126)})
        canais.append({"sampler": len(amostras) - 1, "target": {"node": no, "path": tipo}})
    poe(b.no["Hips"], "translation", TT, "VEC3")
    dedos = [f"{l}HandIndex{j}" for l in ("Left", "Right") for j in (1, 2, 3)]
    pano = [n for n in b.no if "Cape" in n or "Skirt" in n or n.endswith("Twist")]   # ossos de acabamento.py
    for n in USADOS + dedos + pano:
        poe(b.no[n], "rotation", QQ[:, b.no[n]], "VEC4")
    nova = {"name": nome, "channels": canais, "samplers": amostras}
    for i, a in enumerate(g["animations"]):
        if a["name"] == nome:
            g["animations"][i] = nova; break
    else:
        g["animations"].append(nova)
    b.anims[nome] = nova


def limpar(glb):
    """Tira do arquivo o que nenhuma animação, malha ou imagem usa mais."""
    g = glb.g
    usa = []
    for a in g["animations"]:
        for s in a["samplers"]: usa += [s["input"], s["output"]]
    for m in g["meshes"]:
        for p in m["primitives"]: usa += list(p["attributes"].values()) + [p["indices"]]
    usa += [s["inverseBindMatrices"] for s in g["skins"]]
    novo_a = {}; velhos = g["accessors"]; vistas = g["bufferViews"]; velho_b = bytes(glb.b)
    glb.b = bytearray(); g["bufferViews"] = []; g["accessors"] = []; novo_v = {}
    def vista(i):
        if i not in novo_v:
            v = vistas[i]; o = v.get("byteOffset", 0)
            novo_v[i] = glb.visao(velho_b[o:o + v["byteLength"]])
        return novo_v[i]
    for i in sorted(set(usa)):
        a = dict(velhos[i]); a["bufferView"] = vista(a["bufferView"])
        g["accessors"].append(a); novo_a[i] = len(g["accessors"]) - 1
    for a in g["animations"]:
        for s in a["samplers"]: s["input"], s["output"] = novo_a[s["input"]], novo_a[s["output"]]
    for m in g["meshes"]:
        for p in m["primitives"]:
            p["attributes"] = {k: novo_a[v] for k, v in p["attributes"].items()}; p["indices"] = novo_a[p["indices"]]
    for s in g["skins"]: s["inverseBindMatrices"] = novo_a[s["inverseBindMatrices"]]
    for im in g["images"]: im["bufferView"] = vista(im["bufferView"])


# ======================================================================== poses

ESQ_NA_FRENTE = {"pd": (-0.17, -0.23, -42, 0, 0), "pe": (0.13, 0.25, 6, 0, 0)}
DIR_NA_FRENTE = {"pd": (-0.13, 0.29, -5, 0, 0), "pe": (0.17, -0.23, 46, 0, 12)}


def passada(t0, t1, qual, de, para, alto=0.05):
    """Chaves de um passo: o pé `qual` ("pd" ou "pe") sai do chão entre t0 e t1; o outro fica."""
    outro = "pe" if qual == "pd" else "pd"
    a, z = V(de[qual], float), V(para[qual], float)
    m = (a + z) / 2; m[3] = alto; m[4] = 14
    return [(0.0, {qual: de[qual], outro: de[outro]}), (t0, {qual: a + [0, 0, 0, 0, 10], outro: de[outro]}), ((t0 + t1) / 2, {qual: m}), (t1, {qual: z, outro: para[outro]}), (1.0, {qual: z, outro: para[outro]})]


def junto(*listas):
    d = {}
    for l in listas:
        for t, p in l: d.setdefault(round(t, 4), {}).update(p)
    return sorted(d.items())


# ---------------------------------------------------------------- uma mão: espada
GUARDA = com(giro=-14, bacia=-18, inclina=6, tomba=0, quad=(0, -0.11, 0), mao=(-20, 0.38, 1.02), lam=(6, 42), fio=0, esq=(48, 0.34, 1.08))
FIM_E1 = com(giro=30, bacia=16, inclina=10, tomba=0, quad=(0, -0.13, 0.03), mao=(48, 0.40, 0.98), lam=(104, -4), fio=60, esq=(105, 0.36, 1.02))
FIM_E2 = com(giro=-36, bacia=-22, inclina=5, tomba=0, quad=(0, -0.11, 0.02), mao=(-62, 0.40, 1.36), lam=(-116, 42), fio=-78, esq=(38, 0.40, 1.12))

golpe("golpe_espada", 0.42, junto([
    (0.00, GUARDA),
    (0.12, com(giro=-34, bacia=-28, lam=(-60, 66), mao=(-52, 0.36, 1.36), fio=45)),
    (0.23, com(giro=-50, bacia=-32, inclina=-1, tomba=4, quad=(0, -0.10, -0.05), mao=(-84, 0.36, 1.52), lam=(-146, 34), fio=85, esq=(30, 0.42, 1.16))),
    (0.34, com(giro=-12, bacia=2, inclina=8, quad=(0, -0.13, 0.03), mao=(-42, 0.52, 1.38), lam=(-72, 17), fio=75)),
    (0.42, com(giro=16, bacia=14, inclina=13, tomba=-3, quad=(0, -0.15, 0.07), mao=(-3, 0.58, 1.18), lam=(-2, -2), fio=68, esq=(88, 0.40, 1.02))),
    (0.51, com(giro=36, bacia=20, inclina=14, mao=(36, 0.50, 1.00), lam=(72, -13), fio=62)),
    (0.62, com(giro=42, bacia=22, inclina=13, tomba=-3, quad=(0, -0.15, 0.06), mao=(54, 0.42, 0.92), lam=(116, -14), fio=60, esq=(118, 0.38, 0.98))),
    (1.00, FIM_E1),
], passada(0.18, 0.42, "pd", ESQ_NA_FRENTE, DIR_NA_FRENTE)))

golpe("golpe_espada_2", 0.42, junto([
    (0.00, FIM_E1),
    (0.18, com(giro=46, bacia=24, inclina=8, quad=(0, -0.14, 0.0), mao=(64, 0.38, 1.06), lam=(138, 2), fio=-70, esq=(112, 0.36, 1.0))),
    (0.32, com(giro=30, bacia=6, inclina=9, mao=(34, 0.50, 1.10), lam=(72, 0), fio=-76)),
    (0.42, com(giro=2, bacia=-8, inclina=9, quad=(0, -0.14, 0.05), mao=(-10, 0.58, 1.18), lam=(-2, 3), fio=-80, esq=(70, 0.36, 1.02))),
    (0.51, com(giro=-24, bacia=-20, mao=(-44, 0.54, 1.28), lam=(-72, 10), fio=-82)),
    (0.62, com(giro=-42, bacia=-26, inclina=4, quad=(0, -0.13, 0.04), mao=(-68, 0.47, 1.36), lam=(-118, 22), fio=-82, esq=(30, 0.42, 1.12))),
    (1.00, FIM_E2),
], passada(0.16, 0.40, "pe", DIR_NA_FRENTE, ESQ_NA_FRENTE)))

# De cima: a mesma lâmina, dita pelo outro lado (elevação além de 90).
FIM_E2_ALTO = com(FIM_E2, lam=(64, 138), fio=102)
golpe("golpe_espada_3", 0.44, junto([
    (0.00, FIM_E2_ALTO),
    (0.24, com(giro=-22, bacia=-18, inclina=-12, tomba=0, quad=(0, -0.05, -0.05), mao=(-38, 0.16, 1.80), lam=(8, 146), fio=0, esq=(18, 0.36, 1.50), cot=(-0.8, 0.1, 0.5), olha=0.9, queixo=-4)),
    (0.35, com(giro=-4, bacia=0, inclina=6, quad=(0, -0.10, 0.05), mao=(-12, 0.42, 1.68), lam=(2, 78), cot=(-0.8, -0.3, 0.3))),
    (0.44, com(giro=12, bacia=10, inclina=24, quad=(0, -0.20, 0.13), mao=(-4, 0.62, 1.20), lam=(0, 0), esq=(82, 0.38, 0.98), cot=(-0.6, -0.8, 0.0))),
    (0.53, com(giro=18, bacia=12, inclina=31, quad=(0, -0.25, 0.15), mao=(2, 0.56, 0.88), lam=(2, -34))),
    (0.66, com(giro=18, bacia=12, inclina=30, quad=(0, -0.25, 0.14), mao=(4, 0.52, 0.80), lam=(4, -38), fio=0, esq=(96, 0.38, 0.92), queixo=-10)),
    (1.00, com(GUARDA, queixo=0, cot=PADRAO["cot"])),
], [(0.0, ESQ_NA_FRENTE), (0.20, com(pd=(-0.14, -0.22, -38, 0, 12), pe=(0.11, 0.24, 6, 0, 0))), (0.32, com(pd=(-0.12, 0.06, -16, 0.09, 16))), (0.43, com(pd=(-0.11, 0.36, -4, 0, 0), pe=(0.13, -0.18, 40, 0, 22))),
    (0.68, com(pd=(-0.11, 0.36, -4, 0, 0), pe=(0.13, -0.18, 40, 0, 22))), (0.84, com(pe=(0.12, 0.05, 20, 0.05, 10), pd=(-0.13, 0.05, -20, 0, 0))), (1.0, ESQ_NA_FRENTE)]))



# ------------------------------------------------------------- duas mãos: montante
GUARDA_2 = com(giro=-12, bacia=-16, inclina=6, tomba=0, quad=(0, -0.12, 0), mao=(-8, 0.34, 1.00), lam=(8, 46), fio=0, duas=-0.14)
FIM_M1 = com(giro=44, bacia=24, inclina=9, tomba=0, quad=(0, -0.13, 0.02), mao=(56, 0.34, 1.06), lam=(122, 4), fio=70, duas=-0.14)
FIM_M2 = com(giro=-46, bacia=-28, inclina=4, tomba=0, quad=(0, -0.12, 0.0), mao=(-50, 0.34, 1.30), lam=(-124, 44), fio=-78, duas=-0.14)

golpe("golpe_montante", 0.46, junto([
    (0.00, GUARDA_2),
    (0.13, com(giro=-38, bacia=-28, lam=(-52, 66), mao=(-34, 0.34, 1.24), fio=45)),
    (0.27, com(giro=-60, bacia=-38, inclina=-2, tomba=5, quad=(0, -0.10, -0.07), mao=(-66, 0.35, 1.34), lam=(-150, 26), fio=82)),
    (0.38, com(giro=-24, bacia=-4, inclina=7, quad=(0, -0.15, 0.02), mao=(-34, 0.46, 1.26), lam=(-78, 12), fio=82)),
    (0.46, com(giro=10, bacia=14, inclina=12, tomba=-3, quad=(0, -0.18, 0.08), mao=(-2, 0.50, 1.16), lam=(-3, 0), fio=80)),
    (0.55, com(giro=38, bacia=26, inclina=13, mao=(34, 0.44, 1.08), lam=(74, -6), fio=78)),
    (0.68, com(giro=54, bacia=30, inclina=11, tomba=-4, quad=(0, -0.17, 0.05), mao=(62, 0.36, 1.03), lam=(136, -8), fio=74)),
    (1.00, FIM_M1),
], passada(0.20, 0.45, "pd", ESQ_NA_FRENTE, DIR_NA_FRENTE)), dura=1.8, arma="montante")

golpe("golpe_montante_2", 0.46, junto([
    (0.00, FIM_M1),
    (0.20, com(giro=56, bacia=32, inclina=5, quad=(0, -0.13, -0.03), mao=(66, 0.33, 1.14), lam=(152, 10), fio=-60)),
    (0.36, com(giro=28, bacia=8, inclina=8, quad=(0, -0.16, 0.02), mao=(34, 0.44, 1.12), lam=(78, 2), fio=-78)),
    (0.46, com(giro=-8, bacia=-10, inclina=11, tomba=3, quad=(0, -0.18, 0.07), mao=(-6, 0.50, 1.18), lam=(-2, 2), fio=-80)),
    (0.55, com(giro=-34, bacia=-24, mao=(-34, 0.44, 1.24), lam=(-74, 9), fio=-80)),
    (0.68, com(giro=-54, bacia=-34, inclina=5, tomba=4, quad=(0, -0.15, 0.04), mao=(-58, 0.36, 1.30), lam=(-132, 22), fio=-80)),
    (1.00, FIM_M2),
], passada(0.20, 0.44, "pe", DIR_NA_FRENTE, ESQ_NA_FRENTE)), dura=1.8, arma="montante")

DE_CIMA = [(0.0, ESQ_NA_FRENTE), (0.22, com(pd=(-0.17, -0.23, -42, 0, 14), pe=(0.13, 0.25, 6, 0, 0))), (0.36, com(pd=(-0.14, 0.08, -16, 0.10, 16))), (0.47, com(pd=(-0.13, 0.38, -5, 0, 0), pe=(0.16, -0.20, 44, 0, 24))),
           (0.72, com(pd=(-0.13, 0.38, -5, 0, 0), pe=(0.16, -0.20, 44, 0, 24))), (0.87, com(pe=(0.14, 0.06, 20, 0.05, 10), pd=(-0.16, 0.06, -24, 0, 0))), (1.0, ESQ_NA_FRENTE)]
golpe("golpe_montante_3", 0.48, junto([
    (0.00, com(FIM_M2, lam=(56, 136), fio=102)),
    (0.27, com(giro=-14, bacia=-12, inclina=-14, tomba=0, quad=(0, -0.04, -0.06), mao=(-20, 0.14, 1.74), lam=(4, 142), fio=0, cot=(-0.9, 0.0, 0.5), cote=(0.9, 0.0, 0.5), queixo=-4)),
    (0.39, com(giro=-4, bacia=0, inclina=8, quad=(0, -0.10, 0.05), mao=(-8, 0.40, 1.62), lam=(2, 76), cot=(-0.8, -0.4, 0.2), cote=(0.8, -0.4, 0.2))),
    (0.48, com(giro=8, bacia=8, inclina=28, quad=(0, -0.23, 0.14), mao=(-2, 0.54, 1.12), lam=(0, 0), cot=(-0.6, -0.8, 0.0), cote=(0.6, -0.8, 0.0))),
    (0.57, com(giro=10, bacia=10, inclina=36, quad=(0, -0.29, 0.16), mao=(0, 0.50, 0.84), lam=(1, -22))),
    (0.70, com(giro=10, bacia=10, inclina=35, quad=(0, -0.29, 0.15), mao=(0, 0.48, 0.80), lam=(2, -24), fio=0, queixo=-12)),
    (1.00, com(GUARDA_2, queixo=0, cot=PADRAO["cot"], cote=PADRAO["cote"])),
], DE_CIMA), dura=1.8, arma="montante")

# ----------------------------------------------------------------- machado e maça
FIM_A1 = com(giro=26, bacia=16, inclina=18, tomba=0, quad=(0, -0.16, 0.05), mao=(40, 0.42, 0.86), lam=(54, -26), fio=30, esq=(108, 0.36, 0.98))
golpe("golpe_machado", 0.44, junto([
    (0.00, GUARDA),
    (0.12, com(giro=-28, bacia=-26, mao=(-44, 0.34, 1.40), lam=(4, 84), fio=8)),
    (0.25, com(giro=-46, bacia=-32, inclina=-8, tomba=4, quad=(0, -0.07, -0.06), mao=(-86, 0.30, 1.66), lam=(16, 146), fio=16, esq=(22, 0.42, 1.24), cot=(-0.8, 0.0, 0.3))),
    (0.36, com(giro=-8, bacia=4, inclina=10, quad=(0, -0.13, 0.03), mao=(-32, 0.48, 1.52), lam=(-14, 66), fio=26, cot=(-0.8, -0.5, 0.1))),
    (0.44, com(giro=18, bacia=14, inclina=22, tomba=-4, quad=(0, -0.19, 0.10), mao=(0, 0.60, 1.16), lam=(2, 4), fio=30, esq=(92, 0.40, 1.0), cot=(-0.6, -0.8, 0.0))),
    (0.53, com(giro=32, bacia=20, inclina=27, quad=(0, -0.23, 0.11), mao=(24, 0.54, 0.86), lam=(28, -36), fio=32)),
    (0.64, com(giro=36, bacia=20, inclina=27, quad=(0, -0.23, 0.10), mao=(38, 0.48, 0.76), lam=(46, -48), fio=32, esq=(116, 0.38, 0.94))),
    (1.00, FIM_A1),
], passada(0.18, 0.43, "pd", ESQ_NA_FRENTE, DIR_NA_FRENTE)), arma="machado")

def volta_uma_mao(nome, de, arma, alto=1.0, impacto=0.44):
    """Volta da esquerda para a direita, subindo, e termina na guarda (fecha a sequência)."""
    golpe(nome, impacto, junto([
        (0.00, de),
        (0.20, com(giro=48, bacia=26, inclina=12, quad=(0, -0.17, 0.0), mao=(66, 0.38, 0.98), lam=(128, -10), fio=-52, esq=(112, 0.36, 1.0))),
        (0.34, com(giro=26, bacia=4, inclina=12, mao=(32, 0.52, 1.06), lam=(70, -8), fio=-68)),
        (0.44, com(giro=0, bacia=-10, inclina=10, tomba=3, quad=(0, -0.15, 0.07), mao=(-10, 0.60, 1.18), lam=(-2, 2), fio=-74, esq=(66, 0.38, 1.04))),
        (0.53, com(giro=-26, bacia=-22, mao=(-46, 0.54, 1.34), lam=(-68, 20), fio=-78)),
        (0.65, com(giro=-40, bacia=-28, inclina=3, tomba=4, quad=(0, -0.12, 0.05), mao=(-68, 0.46, 1.44), lam=(-104, 44), fio=-70, esq=(30, 0.42, 1.14))),
        (0.80, com(mao=(-52, 0.40, 1.28), lam=(-58, 62), fio=-30)),
        (1.00, GUARDA),
    ], passada(0.16, 0.42, "pe", DIR_NA_FRENTE, ESQ_NA_FRENTE)), arma=arma)

volta_uma_mao("golpe_machado_2", FIM_A1, "machado")
FIM_C1 = com(FIM_E1, mao=(50, 0.40, 0.96), lam=(98, -8))
golpe("golpe_maca", 0.45, junto([
    (0.00, GUARDA),
    (0.12, com(giro=-34, bacia=-28, lam=(-44, 74), mao=(-52, 0.36, 1.36), fio=40)),
    (0.27, com(giro=-54, bacia=-36, inclina=-5, tomba=6, quad=(0, -0.08, -0.07), mao=(-90, 0.38, 1.54), lam=(-150, 40), fio=78, esq=(24, 0.42, 1.18), cot=(-0.7, -0.3, 0.0))),
    (0.37, com(giro=-18, bacia=0, inclina=8, quad=(0, -0.14, 0.03), mao=(-46, 0.52, 1.42), lam=(-76, 24), fio=66)),
    (0.45, com(giro=16, bacia=16, inclina=17, tomba=-4, quad=(0, -0.19, 0.10), mao=(-2, 0.60, 1.18), lam=(-2, 0), fio=60, esq=(90, 0.40, 1.0), cot=(-0.6, -0.8, -0.1))),
    (0.54, com(giro=38, bacia=24, inclina=20, mao=(36, 0.52, 0.94), lam=(66, -22), fio=58)),
    (0.66, com(giro=46, bacia=26, inclina=18, quad=(0, -0.19, 0.08), mao=(58, 0.44, 0.84), lam=(108, -24), fio=58, esq=(120, 0.38, 0.96))),
    (1.00, FIM_C1),
], passada(0.20, 0.44, "pd", ESQ_NA_FRENTE, DIR_NA_FRENTE)), arma="maca")
volta_uma_mao("golpe_maca_2", FIM_C1, "maca")

# -------------------------------------------------------------------------- adaga
GUARDA_A = com(giro=-10, bacia=-20, inclina=12, tomba=0, quad=(0, -0.16, 0.02), mao=(-16, 0.40, 1.08), lam=(16, 30), fio=20, esq=(42, 0.38, 1.12))
FIM_D1 = com(giro=28, bacia=14, inclina=14, quad=(0, -0.17, 0.05), mao=(42, 0.40, 1.04), lam=(92, 6), fio=66, esq=(84, 0.34, 1.12))
FIM_D2 = com(giro=-32, bacia=-22, inclina=12, quad=(0, -0.17, 0.02), mao=(-58, 0.38, 1.06), lam=(-20, 14), fio=-30, esq=(34, 0.42, 1.14))
golpe("golpe_adaga", 0.40, junto([
    (0.00, GUARDA_A),
    (0.18, com(giro=-38, bacia=-26, inclina=8, mao=(-72, 0.42, 1.28), lam=(-86, 34), fio=70, esq=(28, 0.42, 1.18))),
    (0.32, com(giro=-6, bacia=2, inclina=16, quad=(0, -0.19, 0.08), mao=(-36, 0.58, 1.24), lam=(-48, 10), fio=72)),
    (0.40, com(giro=16, bacia=14, inclina=19, quad=(0, -0.21, 0.14), mao=(-2, 0.66, 1.18), lam=(2, 0), fio=70, esq=(78, 0.36, 1.08))),
    (0.49, com(giro=34, bacia=20, inclina=18, mao=(34, 0.56, 1.08), lam=(66, -4), fio=68)),
    (0.62, com(giro=38, bacia=20, inclina=17, quad=(0, -0.20, 0.10), mao=(52, 0.46, 1.02), lam=(104, -2), fio=66, esq=(94, 0.34, 1.10))),
    (1.00, FIM_D1),
], passada(0.12, 0.38, "pd", ESQ_NA_FRENTE, DIR_NA_FRENTE)), arma="adaga", dura=1.2)
golpe("golpe_adaga_2", 0.40, junto([
    (0.00, FIM_D1),
    (0.16, com(giro=42, bacia=24, inclina=13, mao=(60, 0.40, 1.12), lam=(118, 8), fio=-50)),
    (0.30, com(giro=20, bacia=2, inclina=16, quad=(0, -0.19, 0.08), mao=(26, 0.58, 1.18), lam=(58, 2), fio=-72)),
    (0.40, com(giro=2, bacia=-8, inclina=17, quad=(0, -0.20, 0.13), mao=(-12, 0.65, 1.20), lam=(-6, 2), fio=-76, esq=(56, 0.36, 1.1))),
    (0.49, com(giro=-22, bacia=-18, mao=(-44, 0.58, 1.20), lam=(-62, 6), fio=-76)),
    (0.62, com(giro=-34, bacia=-24, inclina=13, quad=(0, -0.18, 0.07), mao=(-66, 0.48, 1.18), lam=(-88, 12), fio=-70, esq=(32, 0.42, 1.14))),
    (1.00, FIM_D2),
], passada(0.12, 0.38, "pe", DIR_NA_FRENTE, ESQ_NA_FRENTE)), arma="adaga", dura=1.2)
ESTOCADA_PES = [(0.0, ESQ_NA_FRENTE), (0.14, com(pd=(-0.17, -0.23, -42, 0, 14), pe=(0.13, 0.25, 6, 0, 0))), (0.27, com(pd=(-0.14, 0.12, -14, 0.07, 10))), (0.38, com(pd=(-0.13, 0.44, -3, 0, 0), pe=(0.15, -0.26, 50, 0, 24))),
                (0.64, com(pd=(-0.13, 0.44, -3, 0, 0), pe=(0.15, -0.26, 50, 0, 24))), (0.83, com(pe=(0.14, 0.02, 24, 0.05, 12), pd=(-0.16, 0.06, -20, 0, 0))), (1.0, ESQ_NA_FRENTE)]
golpe("golpe_adaga_3", 0.42, junto([
    (0.00, FIM_D2),
    (0.22, com(giro=-46, bacia=-32, inclina=6, quad=(0, -0.17, -0.05), mao=(-84, 0.36, 1.06), lam=(-6, 6), fio=0, esq=(16, 0.46, 1.20), cot=(-0.4, -0.5, -0.8))),
    (0.34, com(giro=-8, bacia=4, inclina=18, quad=(0, -0.22, 0.10), mao=(-24, 0.52, 1.14), lam=(0, 2))),
    (0.42, com(giro=26, bacia=18, inclina=24, quad=(0, -0.27, 0.22), mao=(0, 0.74, 1.20), lam=(0, 0), fio=0, esq=(112, 0.40, 0.98), cot=(-0.5, -0.8, 0.0))),
    (0.56, com(giro=28, bacia=18, inclina=25, quad=(0, -0.27, 0.22), mao=(1, 0.74, 1.18), lam=(1, -1), esq=(118, 0.40, 0.96))),
    (1.00, com(GUARDA_A, cot=PADRAO["cot"])),
], ESTOCADA_PES), arma="adaga", dura=1.2)

# ------------------------------------------------------------------------- katana
GUARDA_K = com(giro=-16, bacia=-20, inclina=5, tomba=0, quad=(0, -0.13, 0), mao=(-8, 0.38, 1.00), lam=(6, 34), fio=0, duas=-0.10)
FIM_K1 = com(giro=36, bacia=20, inclina=12, quad=(0, -0.17, 0.04), mao=(48, 0.36, 0.94), lam=(112, -8), fio=54, duas=-0.10)
golpe("golpe_katana", 0.42, junto([
    (0.00, GUARDA_K),
    (0.11, com(giro=-32, bacia=-26, mao=(-30, 0.30, 1.38), lam=(2, 88), fio=12)),
    (0.23, com(giro=-46, bacia=-32, inclina=-4, tomba=3, quad=(0, -0.09, -0.05), mao=(-74, 0.26, 1.60), lam=(28, 142), fio=30, cot=(-0.9, -0.2, 0.2), cote=(0.8, -0.3, 0.5))),
    (0.34, com(giro=-14, bacia=0, inclina=8, quad=(0, -0.14, 0.03), mao=(-30, 0.44, 1.42), lam=(-26, 58), fio=44)),
    (0.42, com(giro=12, bacia=14, inclina=16, tomba=-3, quad=(0, -0.19, 0.09), mao=(-3, 0.54, 1.16), lam=(-2, 4), fio=52, cot=(-0.6, -0.8, -0.1), cote=(0.6, -0.8, 0.0))),
    (0.51, com(giro=34, bacia=22, inclina=19, mao=(28, 0.46, 0.94), lam=(56, -26), fio=54)),
    (0.62, com(giro=44, bacia=24, inclina=17, quad=(0, -0.21, 0.07), mao=(54, 0.38, 0.88), lam=(114, -26), fio=54)),
    (1.00, FIM_K1),
], passada(0.16, 0.41, "pd", ESQ_NA_FRENTE, DIR_NA_FRENTE)), arma="katana")
golpe("golpe_katana_2", 0.42, junto([
    (0.00, FIM_K1),
    (0.16, com(giro=52, bacia=30, inclina=10, quad=(0, -0.17, 0.0), mao=(60, 0.34, 1.02), lam=(146, -2), fio=-58)),
    (0.32, com(giro=26, bacia=6, inclina=11, mao=(28, 0.46, 1.10), lam=(68, 2), fio=-76)),
    (0.42, com(giro=-4, bacia=-10, inclina=12, tomba=3, quad=(0, -0.18, 0.09), mao=(-8, 0.54, 1.20), lam=(-2, 4), fio=-80)),
    (0.51, com(giro=-30, bacia=-22, mao=(-36, 0.48, 1.28), lam=(-72, 12), fio=-80)),
    (0.64, com(giro=-46, bacia=-30, inclina=4, tomba=3, quad=(0, -0.14, 0.04), mao=(-54, 0.40, 1.32), lam=(-110, 26), fio=-74)),
    (0.80, com(mao=(-34, 0.38, 1.18), lam=(-50, 52), fio=-30)),
    (1.00, GUARDA_K),
], passada(0.15, 0.40, "pe", DIR_NA_FRENTE, ESQ_NA_FRENTE)), arma="katana")

# -------------------------------------------------------------------------- foice
GUARDA_F = com(giro=-24, bacia=-24, inclina=8, tomba=0, quad=(0, -0.13, 0), mao=(-38, 0.34, 1.00), lam=(12, 20), fio=80, duas=0.40)
FIM_F1 = com(giro=42, bacia=24, inclina=12, quad=(0, -0.16, 0.03), mao=(20, 0.34, 1.02), lam=(94, 4), fio=88, duas=0.36)
golpe("golpe_foice", 0.46, junto([
    (0.00, GUARDA_F),
    (0.27, com(giro=-62, bacia=-40, inclina=2, tomba=4, quad=(0, -0.12, -0.06), mao=(-54, 0.42, 1.10), lam=(-88, 20), fio=88, duas=0.16)),
    (0.38, com(giro=-30, bacia=-8, inclina=12, quad=(0, -0.18, 0.02), mao=(-40, 0.50, 1.08), lam=(-52, 10), fio=90, duas=0.20)),
    (0.46, com(giro=6, bacia=12, inclina=17, tomba=-3, quad=(0, -0.21, 0.08), mao=(-33, 0.46, 1.04), lam=(-6, 4), fio=90, duas=0.12)),
    (0.56, com(giro=38, bacia=26, inclina=17, mao=(-6, 0.44, 1.02), lam=(56, 0), fio=90, duas=0.16)),
    (0.70, com(giro=56, bacia=32, inclina=14, tomba=-3, quad=(0, -0.20, 0.05), mao=(32, 0.35, 1.00), lam=(104, 0), fio=90, duas=0.36)),
    (1.00, FIM_F1),
], passada(0.20, 0.45, "pd", ESQ_NA_FRENTE, DIR_NA_FRENTE)), dura=1.8, arma="foice")
golpe("golpe_foice_2", 0.48, junto([
    (0.00, FIM_F1),
    (0.14, com(lam=(100, 30), fio=10, mao=(28, 0.33, 1.08))),
    (0.26, com(giro=58, bacia=32, inclina=6, quad=(0, -0.14, -0.02), mao=(36, 0.32, 1.12), lam=(106, 22), fio=-84, duas=0.36)),
    (0.39, com(giro=28, bacia=8, inclina=11, quad=(0, -0.18, 0.02), mao=(12, 0.38, 1.10), lam=(54, 8), fio=-90)),
    (0.48, com(giro=-6, bacia=-10, inclina=14, quad=(0, -0.20, 0.07), mao=(-33, 0.46, 1.10), lam=(2, 4), fio=-90, duas=0.12)),
    (0.58, com(giro=-38, bacia=-24, inclina=11, mao=(-38, 0.52, 1.12), lam=(-52, 8), fio=-90, duas=0.15)),
    (0.72, com(giro=-54, bacia=-32, inclina=7, quad=(0, -0.15, 0.03), mao=(-42, 0.50, 1.14), lam=(-74, 18), fio=-80, duas=0.14)),
    (0.86, com(lam=(-34, 34), fio=0)),
    (1.00, GUARDA_F),
], passada(0.20, 0.46, "pe", DIR_NA_FRENTE, ESQ_NA_FRENTE)), dura=1.8, arma="foice")

# -------------------------------------------------- lança, alabarda e florete: a ponta
# A mão da frente guia, a de trás empurra: o cabo corre dentro da esquerda.
GUARDA_L = com(giro=-34, bacia=-30, inclina=6, tomba=0, quad=(0, -0.13, 0), mao=(-52, 0.30, 1.00), lam=(0, 4), fio=60, duas=0.56, cot=(-0.5, -0.4, -0.9))
FIM_L1 = com(giro=-10, bacia=-12, inclina=13, quad=(0, -0.17, 0.06), mao=(-30, 0.38, 1.08), lam=(0, 1), fio=60, duas=0.40)

def estocadas(nome, arma, dura, i, seco=0.12):
    golpe(nome, i, junto([
        (0.00, GUARDA_L),
        (i - 0.21, com(giro=-54, bacia=-36, inclina=0, quad=(0, -0.14, -0.10), mao=(-88, 0.34, 1.04), lam=(1, 3), duas=0.62)),
        (i - 0.08, com(giro=-24, bacia=-14, inclina=12, quad=(0, -0.18, 0.06), mao=(-34, 0.38, 1.12), lam=(0, 1), duas=0.36)),
        (i, com(giro=14, bacia=8, inclina=21, quad=(0, -0.23, 0.17), mao=(-20, 0.62, 1.18), lam=(0, 0), duas=0.12, cot=(-0.6, -0.7, -0.4))),
        (i + seco, com(giro=16, bacia=8, inclina=21, quad=(0, -0.23, 0.17), mao=(-20, 0.62, 1.17), lam=(0, 0), duas=0.12)),
        (1.00, com(FIM_L1, cot=(-0.5, -0.5, -0.8))),
    ], [(0.0, ESQ_NA_FRENTE), (i - 0.18, com(pe=(0.13, 0.25, 6, 0, 0), pd=(-0.17, -0.23, -42, 0, 0))), (i - 0.09, com(pe=(0.13, 0.36, 5, 0.06, -8))), (i, com(pe=(0.13, 0.46, 4, 0, 0), pd=(-0.17, -0.28, -46, 0, 14))),
        (i + seco + 0.06, com(pe=(0.13, 0.46, 4, 0, 0), pd=(-0.17, -0.28, -46, 0, 14))), (0.88, com(pe=(0.13, 0.30, 5, 0.02, 0))), (1.0, ESQ_NA_FRENTE)]), dura=dura, arma=arma)
    # A segunda entra com o pé de trás, mais alta e mais longa.
    golpe(nome + "_2", i + 0.02, junto([
        (0.00, com(FIM_L1, cot=(-0.5, -0.5, -0.8))),
        (i - 0.18, com(giro=-46, bacia=-34, inclina=2, quad=(0, -0.13, -0.05), mao=(-86, 0.34, 1.20), lam=(2, -2), fio=60, duas=0.60, cot=(-0.7, 0.1, -0.7))),
        (i - 0.06, com(giro=-10, bacia=-2, inclina=14, quad=(0, -0.18, 0.12), mao=(-30, 0.42, 1.28), lam=(0, -2), duas=0.30)),
        (i + 0.02, com(giro=34, bacia=24, inclina=24, quad=(0, -0.24, 0.26), mao=(-17, 0.70, 1.26), lam=(0, -2), duas=0.08, cot=(-0.8, -0.5, -0.1))),
        (i + 0.02 + seco, com(giro=36, bacia=24, inclina=24, quad=(0, -0.24, 0.26), mao=(-17, 0.70, 1.24), lam=(0, -2), duas=0.08)),
        (1.00, GUARDA_L),
    ], [(0.0, ESQ_NA_FRENTE), (i - 0.18, com(pd=(-0.17, -0.23, -42, 0, 12), pe=(0.13, 0.25, 6, 0, 0))), (i - 0.07, com(pd=(-0.14, 0.14, -14, 0.08, 10))), (i + 0.02, com(pd=(-0.13, 0.50, -3, 0, 0), pe=(0.16, -0.20, 48, 0, 26))),
        (i + 0.08 + seco, com(pd=(-0.13, 0.50, -3, 0, 0), pe=(0.16, -0.20, 48, 0, 26))), (0.86, com(pe=(0.14, 0.04, 22, 0.05, 10), pd=(-0.16, 0.08, -24, 0, 0))), (1.0, ESQ_NA_FRENTE)]), dura=dura, arma=arma)

estocadas("estocada_lanca", "spear", 1.5, 0.44)
estocadas("estocada_alabarda", "alabarda", 1.8, 0.46, 0.15)

GUARDA_R = com(giro=-6, bacia=-10, inclina=4, tomba=0, quad=(0, -0.13, 0), mao=(-14, 0.40, 1.10), lam=(2, 18), fio=0, esq=(120, 0.42, 1.36), cote=(0.4, -0.6, -0.8))
FIM_R1 = com(giro=14, bacia=6, inclina=11, quad=(0, -0.17, 0.05), mao=(-8, 0.44, 1.14), lam=(6, 8), fio=0, esq=(128, 0.42, 1.24))
for nome, a, z, alto, lado in (("estocada_florete", GUARDA_R, FIM_R1, 1.22, 0), ("estocada_florete_2", FIM_R1, GUARDA_R, 1.30, 4)):
    golpe(nome, 0.40, junto([
        (0.00, a),
        (0.18, com(giro=-28, bacia=-18, inclina=0, quad=(0, -0.14, -0.06), mao=(-52, 0.34, alto - 0.06), lam=(lado, 4), esq=(112, 0.40, 1.48), cot=(-0.4, -0.7, -0.6))),
        (0.32, com(giro=2, bacia=2, inclina=9, quad=(0, -0.18, 0.08), mao=(-18, 0.54, alto - 0.02), lam=(lado * 0.5, 1))),
        (0.40, com(giro=28, bacia=18, inclina=17, quad=(0, -0.26, 0.22), mao=(-2, 0.76, alto), lam=(0, -1), esq=(150, 0.52, 1.10), cot=(-0.5, -0.8, -0.1))),
        (0.54, com(giro=28, bacia=18, inclina=17, quad=(0, -0.26, 0.22), mao=(-2, 0.76, alto - 0.01), lam=(0, -1), esq=(152, 0.52, 1.08))),
        (1.00, com(z, cot=PADRAO["cot"])),
    ], ESTOCADA_PES if nome[-1] == "2" else [(0.0, DIR_NA_FRENTE), (0.18, com(pd=(-0.13, 0.27, -5, 0, 0), pe=(0.17, -0.23, 46, 0, 0))), (0.29, com(pd=(-0.13, 0.38, -4, 0.06, -10))), (0.38, com(pd=(-0.13, 0.52, -3, 0, 0), pe=(0.17, -0.28, 52, 0, 16))),
        (0.62, com(pd=(-0.13, 0.52, -3, 0, 0), pe=(0.17, -0.28, 52, 0, 16))), (0.84, com(pd=(-0.15, 0.05, -20, 0.03, 0), pe=(0.15, 0.02, 24, 0.03, 0))), (1.0, ESQ_NA_FRENTE)]), arma="florete", dura=1.2)

# ------------------------------------------------------------------------ marreta
GUARDA_T = com(giro=-14, bacia=-18, inclina=8, tomba=0, quad=(0, -0.13, 0), mao=(-6, 0.36, 1.02), lam=(8, 50), fio=0, duas=-0.22)
FIM_T1 = com(giro=22, bacia=14, inclina=24, tomba=0, quad=(0, -0.20, 0.05), mao=(26, 0.42, 0.90), lam=(34, -26), fio=30, duas=-0.22)
golpe("pancada_martelo", 0.52, junto([
    (0.00, GUARDA_T),
    (0.16, com(giro=-24, bacia=-20, inclina=0, mao=(-22, 0.32, 1.40), lam=(2, 88))),
    (0.32, com(giro=-18, bacia=-16, inclina=-15, quad=(0, -0.03, -0.08), mao=(-24, 0.16, 1.78), lam=(3, 140), fio=0, cot=(-0.9, 0.0, 0.5), cote=(0.9, 0.0, 0.5), queixo=-6)),
    (0.43, com(giro=-4, bacia=0, inclina=6, quad=(0, -0.10, 0.04), mao=(-10, 0.38, 1.66), lam=(2, 82), cot=(-0.8, -0.4, 0.2), cote=(0.8, -0.4, 0.2))),
    (0.52, com(giro=8, bacia=8, inclina=30, quad=(0, -0.26, 0.14), mao=(-2, 0.52, 1.06), lam=(0, 0), cot=(-0.6, -0.8, 0.0), cote=(0.6, -0.8, 0.0))),
    (0.59, com(giro=12, bacia=10, inclina=40, quad=(0, -0.33, 0.16), mao=(2, 0.46, 0.80), lam=(2, -30), fio=0)),
    (0.76, com(giro=12, bacia=10, inclina=39, quad=(0, -0.33, 0.15), mao=(4, 0.45, 0.79), lam=(4, -31), fio=0, queixo=-14)),
    (1.00, com(FIM_T1, queixo=-6, cot=PADRAO["cot"], cote=PADRAO["cote"])),
], [(0.0, ESQ_NA_FRENTE), (0.28, com(pd=(-0.17, -0.23, -42, 0, 16), pe=(0.13, 0.25, 6, 0, 0))), (0.40, com(pd=(-0.15, 0.06, -18, 0.10, 16))), (0.50, com(pd=(-0.15, 0.36, -8, 0, 0), pe=(0.18, -0.20, 44, 0, 22))), (0.8, com(pd=(-0.15, 0.36, -8, 0, 0), pe=(0.18, -0.20, 44, 0, 22))), (1.0, DIR_NA_FRENTE)]), dura=2.0, arma="martelo")
golpe("pancada_martelo_2", 0.50, junto([
    (0.00, com(FIM_T1, queixo=-6)),
    (0.26, com(giro=56, bacia=34, inclina=8, tomba=-5, quad=(0, -0.17, -0.04), mao=(66, 0.34, 1.04), lam=(140, 14), fio=-56, queixo=0)),
    (0.40, com(giro=30, bacia=10, inclina=12, quad=(0, -0.19, 0.02), mao=(34, 0.44, 1.08), lam=(80, 2), fio=-80)),
    (0.50, com(giro=-6, bacia=-8, inclina=16, tomba=4, quad=(0, -0.23, 0.09), mao=(-4, 0.50, 1.14), lam=(-2, 0), fio=-84)),
    (0.60, com(giro=-38, bacia=-26, inclina=13, mao=(-36, 0.44, 1.18), lam=(-72, 6), fio=-84)),
    (0.74, com(giro=-56, bacia=-34, inclina=7, tomba=5, quad=(0, -0.18, 0.04), mao=(-58, 0.36, 1.22), lam=(-122, 20), fio=-78)),
    (0.88, com(giro=-34, bacia=-26, mao=(-28, 0.35, 1.12), lam=(-46, 52), fio=-26)),
    (1.00, GUARDA_T),
], passada(0.24, 0.48, "pe", DIR_NA_FRENTE, ESQ_NA_FRENTE)), dura=2.0, arma="martelo")

# ------------------------------------------------------------------------- punhos
# Sempre o punho direito: é ele que a hitbox segue. `lam` sai do lado do polegar.
GUARDA_P = com(giro=-24, bacia=-28, inclina=9, tomba=0, quad=(0, -0.14, 0), mao=(-16, 0.34, 1.32), lam=(30, 62), fio=-20, esq=(14, 0.42, 1.36), cote=(0.3, -0.9, -0.1), cot=(-0.3, -0.9, -0.1))
FIM_P1 = com(giro=20, bacia=10, inclina=14, quad=(0, -0.18, 0.08), mao=(16, 0.42, 1.26), lam=(84, 34), fio=-20, esq=(40, 0.32, 1.34))
FIM_P2 = com(giro=-40, bacia=-30, inclina=12, quad=(0, -0.19, 0.0), mao=(-56, 0.36, 1.10), lam=(10, 54), fio=-30, esq=(8, 0.42, 1.34))
golpe("soco", 0.38, junto([
    (0.00, GUARDA_P),
    (0.16, com(giro=-46, bacia=-36, inclina=5, quad=(0, -0.15, -0.05), mao=(-58, 0.32, 1.26), lam=(20, 66), esq=(8, 0.46, 1.36))),
    (0.29, com(giro=-4, bacia=6, inclina=14, quad=(0, -0.18, 0.09), mao=(-18, 0.52, 1.30), lam=(58, 40), fio=-10)),
    (0.38, com(giro=38, bacia=26, inclina=19, quad=(0, -0.21, 0.17), mao=(-3, 0.74, 1.30), lam=(86, 6), fio=0, esq=(34, 0.28, 1.34))),
    (0.48, com(giro=40, bacia=26, inclina=19, quad=(0, -0.21, 0.17), mao=(0, 0.73, 1.29), lam=(88, 6), fio=0)),
    (1.00, FIM_P1),
], passada(0.14, 0.38, "pd", ESQ_NA_FRENTE, DIR_NA_FRENTE)), dura=1.0, esquerda="punho", arma=None)
golpe("soco_2", 0.40, junto([
    (0.00, FIM_P1),
    (0.18, com(giro=46, bacia=26, inclina=11, quad=(0, -0.17, 0.02), mao=(50, 0.32, 1.34), lam=(150, 40), fio=-40, esq=(50, 0.30, 1.30), cot=(-0.4, -0.1, 0.9))),
    (0.31, com(giro=22, bacia=2, inclina=14, mao=(24, 0.54, 1.36), lam=(96, 52), fio=-60)),
    (0.40, com(giro=-4, bacia=-10, inclina=15, quad=(0, -0.18, 0.12), mao=(-8, 0.72, 1.36), lam=(40, 72), fio=-60, esq=(40, 0.32, 1.30), cot=(-0.7, -0.5, 0.2))),
    (0.50, com(giro=-28, bacia=-20, mao=(-42, 0.66, 1.32), lam=(-10, 70), fio=-60)),
    (0.64, com(giro=-42, bacia=-28, inclina=12, quad=(0, -0.18, 0.05), mao=(-62, 0.50, 1.20), lam=(-10, 62), fio=-40, esq=(14, 0.40, 1.34), cot=(-0.4, -0.9, -0.2))),
    (1.00, FIM_P2),
], passada(0.14, 0.38, "pe", DIR_NA_FRENTE, ESQ_NA_FRENTE)), dura=1.0, esquerda="punho", arma=None)
golpe("soco_3", 0.44, junto([
    (0.00, FIM_P2),
    (0.22, com(giro=-52, bacia=-36, inclina=22, tomba=6, quad=(0, -0.30, -0.02), mao=(-70, 0.36, 0.90), lam=(20, 40), fio=-40, esq=(12, 0.42, 1.24), cot=(-0.3, -0.5, -0.9))),
    (0.35, com(giro=-4, bacia=6, inclina=16, tomba=0, quad=(0, -0.24, 0.10), mao=(-22, 0.50, 1.04), lam=(-60, 16), fio=-20)),
    (0.44, com(giro=36, bacia=26, inclina=6, tomba=-3, quad=(0, -0.10, 0.18), mao=(-4, 0.62, 1.40), lam=(-88, 6), fio=10, esq=(60, 0.30, 1.28), cot=(-0.3, -0.9, 0.2))),
    (0.54, com(giro=46, bacia=30, inclina=-2, quad=(0, -0.05, 0.17), mao=(6, 0.46, 1.66), lam=(-80, 6), fio=20)),
    (0.70, com(giro=36, bacia=22, inclina=2, quad=(0, -0.09, 0.12), mao=(8, 0.44, 1.56), lam=(-40, 20))),
    (1.00, com(GUARDA_P)),
], [(0.0, ESQ_NA_FRENTE), (0.20, com(pd=(-0.17, -0.23, -42, 0, 8), pe=(0.13, 0.25, 6, 0, 0))), (0.32, com(pd=(-0.14, 0.06, -20, 0.06, 14))), (0.42, com(pd=(-0.13, 0.32, -5, 0, 0), pe=(0.15, -0.16, 46, 0, 20))), (0.58, com(pd=(-0.13, 0.32, -5, 0, 10), pe=(0.15, -0.16, 46, 0, 26))), (0.84, com(pe=(0.14, 0.06, 20, 0.05, 10), pd=(-0.16, 0.06, -24, 0, 0))), (1.0, ESQ_NA_FRENTE)]), dura=1.2, esquerda="punho", arma=None)

# --------------------------------------------- giro, salto e investida (todas as armas)
# O jogo gira o corpo; aqui ele só abre o braço e fica firme, na ponta do pé esquerdo.
PES_GIRO = [(0.0, ESQ_NA_FRENTE), (0.20, com(pd=(-0.18, -0.16, -50, 0, 10), pe=(0.10, 0.16, 20, 0, 6))), (0.30, com(pd=(-0.17, -0.12, -40, 0.10, 34), pe=(0.05, 0.03, 10, 0, 22))), (0.64, com(pd=(-0.17, -0.12, -40, 0.10, 34), pe=(0.05, 0.03, 10, 0, 22))),
            (0.78, com(pd=(-0.18, -0.20, -44, 0, 6), pe=(0.12, 0.22, 8, 0, 0))), (1.0, ESQ_NA_FRENTE)]
def giros(sufixo, arma, guarda, mao, lam, mais, alto=0.04):
    fixo = com(giro=-14, bacia=-6, inclina=7, tomba=-5, quad=(0.03, -0.08, 0.02), mao=mao, lam=lam, fio=88, **mais)
    golpe("giro" + sufixo, 0.46, junto([
        (0.00, guarda),
        (0.20, com(giro=-52, bacia=-34, inclina=4, quad=(0, -0.20, -0.02), mao=(mao[0] - 36, mao[1] * 0.80, mao[2] + 0.04), lam=(lam[0] - 62, 10), fio=86)),
        (0.32, fixo), (0.62, fixo),
        (0.76, com(giro=30, bacia=14, inclina=12, tomba=0, quad=(0, -0.19, 0.03), mao=(mao[0] + 56, mao[1] * 0.8, mao[2] - 0.1), lam=(lam[0] + 90, -6), fio=70)),
        (1.00, guarda),
    ], PES_GIRO), dura=1.5, arma=arma)
giros("", "espada_larga", GUARDA, (-28, 0.60, 1.18), (-30, 0), {"esq": (118, 0.52, 1.24)})
giros("_duas", "montante", GUARDA_2, (-20, 0.46, 1.14), (-24, 0), {"duas": -0.14})
giros("_haste", "alabarda", GUARDA_F, (-52, 0.48, 1.12), (-10, 2), {"duas": 0.10})

SALTO_PES = [(0.0, ESQ_NA_FRENTE), (0.16, com(pd=(-0.17, -0.18, -36, 0, 10), pe=(0.13, 0.18, 6, 0, 8))), (0.27, com(pd=(-0.16, -0.12, -20, 0.10, 46), pe=(0.12, 0.14, 4, 0.12, 40))), (0.40, com(pd=(-0.16, -0.14, -12, 0.46, 60), pe=(0.13, 0.16, 4, 0.52, 26))),
             (0.52, com(pd=(-0.16, -0.08, -10, 0.26, 30), pe=(0.14, 0.26, 6, 0.20, 4))), (0.60, com(pd=(-0.18, -0.22, -34, 0, 24), pe=(0.15, 0.34, 6, 0, 0))), (0.80, com(pd=(-0.18, -0.22, -34, 0, 24), pe=(0.15, 0.34, 6, 0, 0))), (1.0, ESQ_NA_FRENTE)]
def saltos(sufixo, arma, guarda, mais, alto, frente=0.52, lado=0, bate={}):
    golpe("salto_golpe" + sufixo, 0.60, junto([
        (0.00, guarda),
        (0.16, com(giro=-22, bacia=-18, inclina=26, quad=(0, -0.34, -0.03), mao=(-40, 0.34, 0.94), lam=(-4, 40), fio=0, **mais)),
        (0.28, com(giro=-16, bacia=-10, inclina=0, quad=(0, 0.02, 0.02), mao=(-26, 0.30, 1.72), lam=(0, 96), cot=(-0.9, -0.1, 0.5), cote=(0.9, -0.1, 0.5))),
        (0.40, com(giro=-14, bacia=-8, inclina=-14, quad=(0, 0.36, 0.0), mao=(-24, 0.16, alto + 0.36), lam=(3, 144), queixo=8)),
        (0.51, com(giro=0, bacia=0, inclina=10, quad=(0, 0.12, 0.05), mao=(-8 + lado, 0.40, alto), lam=(1, 78))),
        (0.60, com(giro=8, bacia=6, inclina=32, quad=(0, -0.32, 0.10), mao=(-2 + lado, frente, 1.02), lam=(0, -2), cot=(-0.6, -0.8, 0.0), cote=(0.6, -0.8, 0.0), queixo=-6, **bate)),
        (0.66, com(giro=10, bacia=8, inclina=40, quad=(0, -0.42, 0.12), mao=(lado, frente - 0.04, 0.76), lam=(1, -26), queixo=-14)),
        (0.80, com(giro=10, bacia=8, inclina=38, quad=(0, -0.41, 0.12), mao=(1 + lado, frente - 0.04, 0.76), lam=(2, -26), fio=0, queixo=-14, **bate)),
        (1.00, com(guarda, queixo=0, cot=PADRAO["cot"], cote=PADRAO["cote"])),
    ], SALTO_PES), dura=1.8, arma=arma)
saltos("", "espada_larga", GUARDA, {"esq": (40, 0.40, 1.0)}, 1.72, 0.58)
saltos("_duas", "montante", GUARDA_2, {"duas": -0.14}, 1.66)
GUARDA_H = com(GUARDA_L, fio=0, cot=PADRAO["cot"])
saltos("_haste", "alabarda", GUARDA_H, {"duas": 0.34}, 1.62, 0.44, -34, {"duas": 0.10})

def investidas(sufixo, arma, guarda, puxada, estica):
    """Corre com a ponta à frente e crava. As pernas são as da corrida até o bote."""
    golpe("investida" + sufixo, 0.60, junto([
        (0.00, guarda),
        (0.12, com(giro=-34, bacia=-10, inclina=20, quad=(0, -0.12, 0.0), **puxada)),
        (0.44, com(giro=-36, bacia=-10, inclina=24, quad=(0, -0.12, 0.02), **puxada)),
        (0.60, com(giro=30, bacia=20, inclina=26, quad=(0, -0.28, 0.26), **estica)),
        (0.76, com(giro=30, bacia=20, inclina=25, quad=(0, -0.28, 0.25), **estica)),
        (1.00, com(guarda, cot=PADRAO["cot"])),
    ], [(0.0, ESQ_NA_FRENTE), (0.50, com(pd=(-0.14, 0.20, -8, 0.10, 0), pe=(0.14, 0.0, 20, 0, 20))), (0.60, com(pd=(-0.13, 0.52, -3, 0, 0), pe=(0.16, -0.30, 48, 0, 28))), (0.78, com(pd=(-0.13, 0.52, -3, 0, 0), pe=(0.16, -0.30, 48, 0, 28))),
        (0.90, com(pe=(0.14, 0.04, 22, 0.05, 10), pd=(-0.16, 0.08, -24, 0, 0))), (1.0, ESQ_NA_FRENTE)]), dura=1.5, arma=arma, pernas=("run", 0.40, 0.60, 2.3))
investidas("", "espada_larga", GUARDA, {"mao": (-66, 0.34, 1.12), "lam": (0, 2), "fio": 0, "esq": (22, 0.44, 1.18), "cot": (-0.4, -0.3, -0.9)}, {"mao": (0, 0.76, 1.18), "lam": (0, 0), "fio": 0, "esq": (124, 0.42, 0.98), "cot": (-0.5, -0.8, 0.0)})
investidas("_duas", "montante", GUARDA_2, {"mao": (-60, 0.32, 1.08), "lam": (2, 4), "fio": 0, "duas": -0.14, "cot": (-0.5, -0.3, -0.9)}, {"mao": (0, 0.60, 1.14), "lam": (0, 0), "fio": 0, "duas": -0.14, "cot": (-0.6, -0.8, 0.0)})
investidas("_haste", "spear", GUARDA_L, {"mao": (-88, 0.32, 1.04), "lam": (0, 2), "fio": 60, "duas": 0.60, "cot": (-0.5, -0.3, -0.9)}, {"mao": (-17, 0.70, 1.18), "lam": (0, 0), "fio": 60, "duas": 0.08, "cot": (-0.6, -0.7, -0.2)})

# Nomes gerais, de quem não tem golpe próprio.
GOLPES["attack"] = GOLPES["golpe_espada"]
GOLPES["stab"] = GOLPES["estocada_lanca"]


if __name__ == "__main__":
    nomes = [a for a in sys.argv[1:] if not a.startswith("--")] or list(GOLPES)
    op = dict((a[2:].split("=", 1) + [""])[:2] for a in sys.argv[1:] if a.startswith("--"))
    b = Boneco()
    for n in nomes:
        d = GOLPES[n]
        gravar_no_glb(b, n, *fazer(b, n, d))
        if "ver" in op:
            q = sorted(set(np.round(np.r_[0, .12, .24, .34, d["impacto"], d["impacto"] + .08, .62, .8, 1.0], 2)))
            folha(b, n, op.get("arma") or d.get("arma", "espada_larga"), q, op.get("vistas", "frente,lado,cima").split(","), d["impacto"], (230, 240), metros=float(op.get("metros", 3.1))).save(f"/tmp/heroi/{n}.png")
    if "ver" not in op:
        limpar(b.glb)
        b.glb.gravar(HEROI)
        t = json.loads(TABELA.read_text())
        m = t["modelos"]["aventureiro_psx"]
        for n in nomes: m[n] = round(GOLPES[n]["impacto"], 3)
        t["modelos"]["aventureiro_psx"] = dict(sorted(m.items()))
        TABELA.write_text(json.dumps(t, indent=1, ensure_ascii=False) + "\n")
        print(f"{len(nomes)} animações em {HEROI.name} ({HEROI.stat().st_size // 1024} KB)")
