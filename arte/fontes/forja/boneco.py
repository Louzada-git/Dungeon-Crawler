"""O esqueleto do aventureiro fora do jogo: lê o glb, põe em qualquer pose de
qualquer animação, veste a pele, põe a arma na mão e fotografa (sem placa de
vídeo, sem Godot). Serve para fazer e conferir animações e modelo depressa.

Eixos: X para a esquerda do boneco, Y para cima, Z para a frente.

python3 boneco.py golpe_espada_2 --arma=espada_larga --saida=/tmp/x.png
"""
import io
import math
import sys
from pathlib import Path

import numba as nb
import numpy as np
from PIL import Image, ImageDraw
from scipy.spatial.transform import Rotation as R

from malha import RAIZ, Glb

HEROI = RAIZ / "jogo/assets/originais/aventureiro_psx.glb"
ARMAS = RAIZ / "jogo/assets/armas"
# O mesmo de DungeonPlayer.MOUNTS: a arma dentro do punho fechado.
PEGA = {
    "RightHand": (R.from_quat([0.63048505783081, 0.77200245857239, -0.05100067332387, 0.06244818121195]), np.array([-0.03210743889213, 0.06280439347029, 0.02609892003238])),
    "LeftHand": (R.from_quat([0.67360925674438, 0.73670476675034, -0.0400165617466, 0.04376482963562]), np.array([-0.03327637538314, 0.06309830397367, -0.02205528132617])),
}
CABO = np.array([0, 0.035, 0.0])


def curto(n):
    return n.replace("mixamorig_", "")


class Boneco:
    def __init__(self, arquivo=HEROI):
        self.glb = Glb(arquivo)
        g = self.glb.g
        self.nos = g["nodes"]
        self.nome = [curto(n.get("name", "")) for n in self.nos]
        self.no = {n: i for i, n in enumerate(self.nome)}
        self.pai = [-1] * len(self.nos)
        for i, n in enumerate(self.nos):
            for f in n.get("children", []):
                self.pai[f] = i
        self.ordem = []
        fila = [i for i, p in enumerate(self.pai) if p < 0]
        while fila:
            i = fila.pop(0); self.ordem.append(i); fila += self.nos[i].get("children", [])
        self.t0 = np.array([n.get("translation", [0, 0, 0]) for n in self.nos], float)
        self.r0 = R.from_quat([n.get("rotation", [0, 0, 0, 1]) for n in self.nos])
        self.anims = {a["name"]: a for a in g.get("animations", [])}

    # ---------------------------------------------------------------- poses
    def repouso(self):
        return self.t0.copy(), self.r0.as_quat()

    def pose(self, anim, t):
        """Posições e giros locais da animação no tempo t (segundos)."""
        T, Q = self.repouso()
        a = self.anims[anim]
        for c in a["channels"]:
            s = a["samplers"][c["sampler"]]
            x = self.glb.ler(s["input"])[:, 0]; y = self.glb.ler(s["output"]).astype(float)
            i = int(np.clip(np.searchsorted(x, t) - 1, 0, len(x) - 2))
            k = float(np.clip((t - x[i]) / max(1e-6, x[i + 1] - x[i]), 0, 1))
            p, q = y[i], y[i + 1]
            n = c["target"]["node"]
            if c["target"]["path"] == "translation":
                T[n] = p + (q - p) * k
            elif c["target"]["path"] == "rotation":
                if p @ q < 0: q = -q
                v = p + (q - p) * k
                Q[n] = v / np.linalg.norm(v)
        return T, Q

    def dura(self, anim):
        return max(float(self.glb.ler(s["input"])[-1, 0]) for s in self.anims[anim]["samplers"])

    def mundo(self, T, Q):
        """Posição e giro de cada osso no espaço do boneco."""
        P = np.zeros((len(self.nos), 3)); G = np.tile(np.eye(3), (len(self.nos), 1, 1))
        L = R.from_quat(Q).as_matrix()
        for i in self.ordem:
            p = self.pai[i]
            if p < 0:
                P[i], G[i] = T[i], L[i]
            else:
                P[i] = P[p] + G[p] @ T[i]; G[i] = G[p] @ L[i]
        return P, G

    def cabo(self, P, G, mao="RightHand"):
        """Origem e giro da arma presa na mão."""
        q, d = PEGA[mao]
        i = self.no[mao]
        g = G[i] @ q.as_matrix()
        return P[i] + G[i] @ d + g @ CABO, g

    # ----------------------------------------------------------------- pele
    def pele(self):
        """Vértices, triângulos, uv, cor de cada primitiva, com juntas e pesos."""
        g = self.glb.g
        s = g["skins"][0]
        inv = self.glb.ler(s["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1).astype(float)
        out = []
        for m in g["meshes"][0]["primitives"]:
            a = m["attributes"]
            v = self.glb.ler(a["POSITION"]).astype(float)
            j = self.glb.ler(a["JOINTS_0"]).astype(int); w = self.glb.ler(a["WEIGHTS_0"]).astype(float)
            f = self.glb.ler(m["indices"]).reshape(-1, 3).astype(int)
            uv = self.glb.ler(a["TEXCOORD_0"]).astype(float)
            tx = g["textures"][g["materials"][m["material"]]["pbrMetallicRoughness"]["baseColorTexture"]["index"]]["source"]
            b = g["bufferViews"][g["images"][tx]["bufferView"]]
            img = np.array(Image.open(io.BytesIO(bytes(self.glb.b[b.get("byteOffset", 0):b.get("byteOffset", 0) + b["byteLength"]]))).convert("RGB"))
            out.append({"v": v, "f": f, "uv": uv, "img": img, "j": np.array(s["joints"])[j], "ji": j, "w": w / w.sum(1, keepdims=True), "inv": inv})
        return out

    def veste(self, pele, P, G):
        v, w = pele["v"], pele["w"]
        out = np.zeros_like(v)
        for k in range(pele["j"].shape[1]):
            n = pele["j"][:, k]; m = pele["inv"][pele["ji"][:, k]]
            q = np.einsum("nij,nj->ni", m[:, :3, :3], v) + m[:, :3, 3]
            out += w[:, k:k + 1] * (np.einsum("nij,nj->ni", G[n], q) + P[n])
        return out


_armas = {}


def arma(nome, escala=1.0):
    """Vértices e triângulos de uma arma (cabo na origem, +Y ponta)."""
    if nome not in _armas:
        import trimesh
        c = trimesh.load(ARMAS / (nome + ".glb"))
        m = c.to_geometry() if hasattr(c, "to_geometry") else c
        _armas[nome] = (np.array(m.vertices, float), np.array(m.faces))
    v, f = _armas[nome]
    return v * escala, f


# --------------------------------------------------------------- fotografia
@nb.njit(cache=True)
def _pinta(img, z, x, y, d, luz, uv, tex, cor):
    H, W = z.shape
    for t in range(len(x)):
        ax, bx, cx = x[t]; ay, by, cy = y[t]
        ar = (bx - ax) * (cy - ay) - (cx - ax) * (by - ay)
        if abs(ar) < 1e-9: continue
        for j in range(max(0, int(min(ay, by, cy))), min(H - 1, int(max(ay, by, cy)) + 1) + 1):
            for i in range(max(0, int(min(ax, bx, cx))), min(W - 1, int(max(ax, bx, cx)) + 1) + 1):
                px, py = i + 0.5, j + 0.5
                u = ((bx - px) * (cy - py) - (cx - px) * (by - py)) / ar
                v = ((cx - px) * (ay - py) - (ax - px) * (cy - py)) / ar
                w = 1 - u - v
                if u < 0 or v < 0 or w < 0: continue
                q = u * d[t, 0] + v * d[t, 1] + w * d[t, 2]
                if q <= z[j, i]: continue
                z[j, i] = q
                if len(tex) > 1:
                    a = (u * uv[t, 0, 0] + v * uv[t, 1, 0] + w * uv[t, 2, 0]) % 1.0
                    b = (u * uv[t, 0, 1] + v * uv[t, 1, 1] + w * uv[t, 2, 1]) % 1.0
                    for k in range(3): img[j, i, k] = tex[int(b * tex.shape[0]), int(a * tex.shape[1]), k] * luz[t]
                else:
                    for k in range(3): img[j, i, k] = cor[k] * luz[t]


VISTAS = {"frente": (0, 0), "costas": (180, 0), "lado": (-90, 0), "esquerda": (90, 0), "cima": (180, 89.9), "iso": (-35, 45), "tres": (150, 14), "rosto": (25, 5)}


class Foto:
    def __init__(self, vista, larg=260, alt=300, centro=(0, 0.95, 0.25), metros=2.7, fundo=(52, 56, 62)):
        gx, el = VISTAS[vista] if isinstance(vista, str) else vista
        self.g = (R.from_euler("x", el, degrees=True) * R.from_euler("y", -gx, degrees=True)).as_matrix()
        self.c = self.g @ np.array(centro, float); self.k = alt / metros
        self.W, self.H = larg, alt
        self.img = np.full((alt, larg, 3), fundo, np.float32); self.z = np.full((alt, larg), -99.0)
        self.linhas = []

    def ponto(self, p):
        q = np.asarray(p) @ self.g.T - self.c
        return self.W / 2 + q[..., 0] * self.k, self.H / 2 - q[..., 1] * self.k, q[..., 2]

    def malha(self, v, f, cor=(200, 200, 205), uv=None, tex=None):
        x, y, d = self.ponto(v)
        t = v[f]
        n = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0]); n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)
        nv = n @ self.g.T
        luz = 0.52 + 0.38 * np.clip(nv @ np.array([-0.35, 0.65, 0.67]), 0, 1) + 0.22 * np.clip(nv[:, 2], 0, 1)
        if uv is None:
            uv, tex = np.zeros((len(v), 2)), np.zeros((1, 1, 3), np.uint8)
        _pinta(self.img, self.z, x[f], y[f], d[f], luz, uv[f], tex, np.array(cor, float))

    def linha(self, pts, cor, larg=2):
        x, y, _ = self.ponto(np.array(pts))
        self.linhas.append((list(zip(x, y)), cor, larg))

    def pronta(self, texto=""):
        im = Image.fromarray(np.clip(self.img, 0, 255).astype(np.uint8)); d = ImageDraw.Draw(im)
        for p, c, l in self.linhas:
            if len(p) > 1: d.line(p, fill=c, width=l)
            for a in p: d.ellipse([a[0] - l, a[1] - l, a[0] + l, a[1] + l], fill=c)
        d.text((4, 3), texto, fill=(255, 235, 170))
        return im


def junta(linhas):
    W = max(sum(i.width for i in l) for l in linhas); H = sum(l[0].height for l in linhas)
    out = Image.new("RGB", (W, H)); y = 0
    for l in linhas:
        x = 0
        for i in l: out.paste(i, (x, y)); x += i.width
        y += l[0].height
    return out


def folha(b, anim, nome_arma=None, quando=None, vistas=("frente", "lado", "cima"), impacto=None, tam=(230, 250), escala=1.0, mao="RightHand", metros=2.9):
    """Folha de poses: uma coluna por momento, uma linha por vista, com o caminho da ponta."""
    L = b.dura(anim); pele = b.pele()
    quando = np.linspace(0, 1, 9) if quando is None else quando
    va, fa = arma(nome_arma, escala) if nome_arma else (None, None)
    ponta = va[:, 1].max() if nome_arma else 0.12
    rastro = []
    for k in np.linspace(0, 1, 61):
        P, G = b.mundo(*b.pose(anim, k * L)); o, g = b.cabo(P, G, mao); rastro.append(o + g[:, 1] * ponta)
    linhas = []
    for vista in vistas:
        l = []
        for k in quando:
            P, G = b.mundo(*b.pose(anim, k * L))
            f = Foto(vista, *tam, metros=metros)
            f.malha(np.array([[-.45, 0, -.45], [.45, 0, -.45], [.45, 0, .45], [-.45, 0, .45]]), np.array([[0, 2, 1], [0, 3, 2]]), (80, 82, 86))
            for p in pele: f.malha(b.veste(p, P, G), p["f"], uv=p["uv"], tex=p["img"])
            if nome_arma:
                o, g = b.cabo(P, G, mao); f.malha(va @ g.T + o, fa, (215, 218, 225))
            i = impacto or 0.42
            for a in range(60):
                m = (a + 0.5) / 60
                cor = (255, 90, 60) if abs(m - i) < 0.12 else ((120, 150, 210) if m < i else (120, 190, 130))
                f.linhas.append((list(zip(*[c for c in f.ponto(np.array(rastro[a:a + 2]))[:2]])), cor, 1))
            l.append(f.pronta(f"{anim} {k:.2f}{' *' if impacto and abs(k - impacto) < 0.011 else ''}"))
        linhas.append(l)
    return junta(linhas)


if __name__ == "__main__":
    o = dict(a[2:].split("=", 1) for a in sys.argv[1:] if a.startswith("--"))
    b = Boneco(o.get("glb", HEROI))
    for n in [a for a in sys.argv[1:] if not a.startswith("--")]:
        s = o.get("saida", "/tmp/heroi/%s.png" % n)
        folha(b, n, o.get("arma")).save(s); print(s)
