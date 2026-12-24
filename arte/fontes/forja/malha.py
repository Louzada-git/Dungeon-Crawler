"""Pequena oficina de malhas: monta peças low-poly com UV e cor por vértice e
grava .glb. Só precisa de numpy e Pillow (nada de Blender).

Eixos do cenário: metros, Y para cima, frente em +Z (como na Godot).
"""
import io
import json
import math
import struct
from pathlib import Path

import numpy as np

RAIZ = Path(__file__).resolve().parents[3]
SAIDA = RAIZ / "jogo/assets/regioes"
TEXTURAS = SAIDA / "texturas"
# Pedra molhada e metal devolvem um pouco da luz da tocha.
ASPERO = {"cis_piso": 0.42, "cis_parede": 0.62, "cis_bloco": 0.6, "cis_fundo": 0.3, "for_chapa": 0.55, "for_ferro": 0.5, "for_latao": 0.38, "com_ferro": 0.5, "com_aco": 0.35}


def rot(x=0.0, y=0.0, z=0.0):
    """Matriz de rotação em graus (ordem Y, X, Z)."""
    x, y, z = (math.radians(v) for v in (x, y, z))
    rx = np.array([[1, 0, 0], [0, math.cos(x), -math.sin(x)], [0, math.sin(x), math.cos(x)]])
    ry = np.array([[math.cos(y), 0, math.sin(y)], [0, 1, 0], [-math.sin(y), 0, math.cos(y)]])
    rz = np.array([[math.cos(z), -math.sin(z), 0], [math.sin(z), math.cos(z), 0], [0, 0, 1]])
    return ry @ rx @ rz


def eixo(a, b):
    """Rotação que leva +Y para a direção de a até b."""
    d = np.asarray(b, float) - np.asarray(a, float)
    n = np.linalg.norm(d)
    d = d / n if n > 1e-9 else np.array([0, 1, 0.0])
    aux = np.array([0, 0, 1.0]) if abs(d[2]) < 0.9 else np.array([1.0, 0, 0])
    s = np.cross(d, aux)
    s /= np.linalg.norm(s)
    return np.stack([s, d, np.cross(s, d)], axis=1), n


class Malha:
    """Junta triângulos por material. Cada face tem normal própria (visual facetado)."""

    def __init__(self, escala_uv=0.5, semente=1):
        self.partes = {}
        self.escala_uv = escala_uv
        self.rng = np.random.default_rng(semente)
        self.osso = 0

    def poligono(self, mat, pontos, cor=(1, 1, 1), uv=None, cores=None, densidade=1.0):
        """Face convexa em leque, no sentido anti-horário visto de fora."""
        p = np.asarray(pontos, float)
        n = np.zeros(3)
        for i in range(len(p)):
            n += np.cross(p[i], p[(i + 1) % len(p)])
        tam = np.linalg.norm(n)
        if tam < 1e-10:
            return
        n /= tam
        if uv is None:
            k = int(np.argmax(np.abs(n)))
            u, v = [(2, 1), (0, 2), (0, 1)][k]
            uv = np.stack([p[:, u], -p[:, v] if v == 1 else p[:, v]], 1) * self.escala_uv * densidade
        cores = np.asarray(cores if cores is not None else [cor] * len(p), float)
        d = self.partes.setdefault(mat, {"p": [], "n": [], "uv": [], "c": [], "j": []})
        # glTF: face da frente no sentido anti-horário.
        for i in range(1, len(p) - 1):
            for k in (0, i, i + 1):
                d["p"].append(p[k]); d["n"].append(n); d["uv"].append(uv[k])
                d["c"].append(cores[k]); d["j"].append(self.osso)

    def caixa(self, mat, centro, tam, giro=None, cor=(1, 1, 1), chao=None, afina=1.0, densidade=1.0, torto=0.0, faces="xXyYzZ"):
        """Caixa. `afina` encolhe o topo; `chao` escurece a base; `torto` entorta os cantos."""
        g = giro if giro is not None else np.eye(3)
        c, t = np.asarray(centro, float), np.asarray(tam, float) / 2
        v = {}
        for x in (0, 1):
            for y in (0, 1):
                for z in (0, 1):
                    f = afina if y else 1.0
                    q = np.array([(2 * x - 1) * t[0] * f, (2 * y - 1) * t[1], (2 * z - 1) * t[2] * f])
                    if torto:
                        q += self.rng.uniform(-torto, torto, 3)
                    v[x, y, z] = c + g @ q
        cor = np.asarray(cor, float)
        base = cor * (chao if chao is not None else 1.0)
        lados = {
            "x": [(0, 0, 0), (0, 0, 1), (0, 1, 1), (0, 1, 0)], "X": [(1, 0, 1), (1, 0, 0), (1, 1, 0), (1, 1, 1)],
            "y": [(0, 0, 0), (1, 0, 0), (1, 0, 1), (0, 0, 1)], "Y": [(0, 1, 1), (1, 1, 1), (1, 1, 0), (0, 1, 0)],
            "z": [(1, 0, 0), (0, 0, 0), (0, 1, 0), (1, 1, 0)], "Z": [(0, 0, 1), (1, 0, 1), (1, 1, 1), (0, 1, 1)],
        }
        for f in faces:
            k = lados[f]
            self.poligono(mat, [v[i] for i in k], cores=[cor if i[1] else base for i in k], densidade=densidade)

    def torno(self, mat, perfil, lados=8, origem=(0, 0, 0), giro=None, cor=(1, 1, 1), chao=None, tampa=True, fase=0.5, achata=1.0, densidade=1.0):
        """Sólido de revolução em Y. perfil: [(raio, altura), ...] de baixo para cima."""
        g = giro if giro is not None else np.eye(3)
        o = np.asarray(origem, float)
        cor = np.asarray(cor, float)
        aneis = []
        for r, h in perfil:
            a = (np.arange(lados) + fase) * math.tau / lados
            aneis.append(np.stack([np.cos(a) * r, np.full(lados, h), np.sin(a) * r * achata], 1) @ g.T + o)
        alt = [h for _, h in perfil]
        faixa = max(1e-6, max(alt) - min(alt))
        def c(h):
            k = (h - min(alt)) / faixa
            return cor * ((chao if chao is not None else 1.0) * (1 - k) + k)
        acum = 0.0
        volta = max(1, round(max(r for r, _ in perfil) * math.tau * self.escala_uv * densidade * 2) / 2)
        for i in range(len(perfil) - 1):
            r0, h0 = perfil[i]; r1, h1 = perfil[i + 1]
            passo = math.hypot(r1 - r0, h1 - h0) * self.escala_uv * densidade
            for k in range(lados):
                q = (k + 1) % lados
                pts = [aneis[i][k], aneis[i + 1][k], aneis[i + 1][q], aneis[i][q]]
                uv = [(k / lados * volta, -acum), (k / lados * volta, -acum - passo), ((k + 1) / lados * volta, -acum - passo), ((k + 1) / lados * volta, -acum)]
                cs = [c(h0), c(h1), c(h1), c(h0)]
                if r0 < 1e-6:
                    pts, uv, cs = pts[:3], uv[:3], cs[:3]
                elif r1 < 1e-6:
                    pts, uv, cs = [pts[0], pts[1], pts[3]], [uv[0], uv[1], uv[3]], [cs[0], cs[1], cs[3]]
                self.poligono(mat, pts, uv=np.array(uv), cores=cs)
            acum += passo
        if tampa:
            if perfil[0][0] > 1e-6:
                self.poligono(mat, aneis[0], cor=c(perfil[0][1]), densidade=densidade)
            if perfil[-1][0] > 1e-6:
                self.poligono(mat, aneis[-1][::-1], cor=c(perfil[-1][1]), densidade=densidade)

    def haste(self, mat, a, b, r0, r1=None, lados=6, cor=(1, 1, 1), achata=1.0, tampa=True, meio=None):
        """Cone truncado de a até b; `meio` = raio no meio (ossos têm meio fino)."""
        g, n = eixo(a, b)
        r1 = r0 if r1 is None else r1
        perfil = [(r0, 0), (r1, n)] if meio is None else [(r0, 0), (meio, n * 0.18), (meio, n * 0.82), (r1, n)]
        self.torno(mat, perfil, lados, a, g, cor, tampa=tampa, achata=achata)

    def pedra(self, mat, centro, raio, cor=(1, 1, 1), giro=None, rugoso=0.18, detalhe=1, densidade=1.0):
        """Icosfera irregular; raio pode ser (x, y, z)."""
        f = (1 + 5 ** 0.5) / 2
        v = np.array([(-1, f, 0), (1, f, 0), (-1, -f, 0), (1, -f, 0), (0, -1, f), (0, 1, f), (0, -1, -f), (0, 1, -f), (f, 0, -1), (f, 0, 1), (-f, 0, -1), (-f, 0, 1)], float)
        tri = [(0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11), (1, 5, 9), (5, 11, 4), (11, 10, 2), (10, 7, 6), (7, 1, 8), (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9), (4, 9, 5), (2, 4, 11), (6, 2, 10), (8, 6, 7), (9, 8, 1)]
        v = [p / np.linalg.norm(p) for p in v]
        for _ in range(detalhe):
            meio, novo = {}, []
            def m(a, b):
                k = (min(a, b), max(a, b))
                if k not in meio:
                    q = v[a] + v[b]
                    meio[k] = len(v); v.append(q / np.linalg.norm(q))
                return meio[k]
            for a, b, c in tri:
                x, y, z = m(a, b), m(b, c), m(c, a)
                novo += [(a, x, z), (b, y, x), (c, z, y), (x, y, z)]
            tri = novo
        r = np.broadcast_to(np.asarray(raio, float), 3)
        g = giro if giro is not None else np.eye(3)
        p = [np.asarray(centro, float) + g @ (q * r * (1 + self.rng.uniform(-rugoso, rugoso))) for q in v]
        cor = np.asarray(cor, float)
        for a, b, c in tri:
            self.poligono(mat, [p[a], p[b], p[c]], cor=cor * self.rng.uniform(0.88, 1.08), densidade=densidade)

    def plano(self, mat, centro, lx, lz, cor=(1, 1, 1), densidade=1.0):
        x, y, z = centro
        self.poligono(mat, [(x - lx / 2, y, z + lz / 2), (x + lx / 2, y, z + lz / 2), (x + lx / 2, y, z - lz / 2), (x - lx / 2, y, z - lz / 2)], cor=cor, densidade=densidade)

    def triangulos(self):
        return sum(len(d["p"]) // 3 for d in self.partes.values())


class Glb:
    """Escritor de glTF binário."""
    subir = ""     # caminho da pasta da peça até assets/regioes/

    def __init__(self, base=None):
        if base is None:
            self.g = {"asset": {"version": "2.0", "generator": "Forja (arte/fontes/forja)"}, "scene": 0, "scenes": [{"nodes": [0]}],
                      "nodes": [], "meshes": [], "materials": [], "textures": [], "images": [], "samplers": [], "accessors": [], "bufferViews": []}
            self.b = bytearray()
        else:
            d = Path(base).read_bytes()
            n = struct.unpack("<I", d[12:16])[0]
            self.g = json.loads(d[20:20 + n])
            self.b = bytearray(d[20 + n + 8:])

    def visao(self, dados):
        while len(self.b) % 4:
            self.b.append(0)
        self.g["bufferViews"].append({"buffer": 0, "byteOffset": len(self.b), "byteLength": len(dados)})
        self.b += dados
        return len(self.g["bufferViews"]) - 1

    def leitor(self, a, tipo, comp, minmax=False, norm=False):
        ac = {"bufferView": self.visao(a.tobytes()), "componentType": comp, "count": len(a), "type": tipo}
        if minmax:
            ac["min"], ac["max"] = a.min(0).tolist(), a.max(0).tolist()
        if norm:
            ac["normalized"] = True
        self.g["accessors"].append(ac)
        return len(self.g["accessors"]) - 1

    def ler(self, i):
        a = self.g["accessors"][i]
        v = self.g["bufferViews"][a["bufferView"]]
        tipo = {5126: np.float32, 5123: np.uint16, 5121: np.uint8, 5125: np.uint32}[a["componentType"]]
        n = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}[a["type"]]
        return np.frombuffer(bytes(self.b), tipo, a["count"] * n, v.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(-1, n)

    def material(self, nome, brilha=0.0):
        """Material com a textura texturas/<nome>.png; `brilha` acende (fogo, brasa)."""
        for i, m in enumerate(self.g["materials"]):
            if m["name"] == nome:
                return i
        # As texturas ficam fora do glb: uma cópia só para todas as peças.
        def textura(arquivo):
            self.g.setdefault("samplers", []).append({"magFilter": 9728, "minFilter": 9984, "wrapS": 10497, "wrapT": 10497})
            self.g.setdefault("images", []).append({"name": arquivo, "uri": self.subir + "texturas/" + arquivo + ".png"})
            self.g.setdefault("textures", []).append({"sampler": len(self.g["samplers"]) - 1, "source": len(self.g["images"]) - 1})
            return {"index": len(self.g["textures"]) - 1}
        m = {"name": nome, "doubleSided": False, "pbrMetallicRoughness": {"baseColorTexture": textura(nome), "metallicFactor": 0.0, "roughnessFactor": ASPERO.get(nome, 0.92)}}
        if (TEXTURAS / (nome + "_relevo.png")).exists():
            m["normalTexture"] = textura(nome + "_relevo")
        if brilha:
            m["emissiveFactor"] = [brilha] * 3
            m["emissiveTexture"] = dict(m["pbrMetallicRoughness"]["baseColorTexture"])
        self.g["materials"].append(m)
        return len(self.g["materials"]) - 1

    def primitivas(self, malha, brilho=None, juntas=False):
        prims = []
        for mat, d in malha.partes.items():
            at = {"POSITION": self.leitor(np.array(d["p"], np.float32), "VEC3", 5126, True),
                  "NORMAL": self.leitor(np.array(d["n"], np.float32), "VEC3", 5126),
                  "TEXCOORD_0": self.leitor(np.array(d["uv"], np.float32), "VEC2", 5126),
                  "COLOR_0": self.leitor(np.concatenate([np.clip(np.array(d["c"], np.float32), 0, 1), np.ones((len(d["c"]), 1), np.float32)], 1), "VEC4", 5126)}
            if juntas:
                j = np.zeros((len(d["j"]), 4), np.uint16); j[:, 0] = d["j"]
                w = np.zeros((len(d["j"]), 4), np.float32); w[:, 0] = 1
                at["JOINTS_0"] = self.leitor(j, "VEC4", 5123)
                at["WEIGHTS_0"] = self.leitor(w, "VEC4", 5126)
            prims.append({"attributes": at, "material": self.material(mat, (brilho or {}).get(mat, 0.0)), "mode": 4})
        return prims

    def gravar(self, destino):
        while len(self.b) % 4:
            self.b.append(0)
        self.g["buffers"] = [{"byteLength": len(self.b)}]
        for k in [k for k, v in self.g.items() if v == []]:
            del self.g[k]
        j = json.dumps(self.g, separators=(",", ":")).encode()
        j += b" " * (-len(j) % 4)
        destino = Path(destino)
        destino.parent.mkdir(parents=True, exist_ok=True)
        destino.write_bytes(struct.pack("<4sII", b"glTF", 2, 28 + len(j) + len(self.b)) + struct.pack("<I4s", len(j), b"JSON") + j + struct.pack("<I4s", len(self.b), b"BIN\0") + bytes(self.b))


def gravar_peca(nome, malha, brilho=None, pasta=""):
    g = Glb()
    g.g["meshes"].append({"name": nome, "primitives": g.primitivas(malha, brilho)})
    g.g["nodes"].append({"name": nome + "_mesh", "mesh": 0})
    g.gravar(SAIDA / pasta / (nome + ".glb"))
    return malha.triangulos()
