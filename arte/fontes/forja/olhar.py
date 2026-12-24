"""Fotos rápidas de um .glb sem abrir a Godot (nem importar): pele, animação,
textura e a mesma luz de tests/perto_capture.gd, tudo na CPU.

python3 olhar.py saida.png a.glb[@anim:t[@giro]] b.glb ... [--altura=2.1] [--olha=1.0] [--col=4] [--giro=25] [--celula=400x500] [--cima=0.12] [--arma=x.glb]
"""
import io
import math
import sys

import numba as nb
import numpy as np
from PIL import Image

from malha import Glb


def quat(q):
    x, y, z, w = q / np.linalg.norm(q)
    return np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)], [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)], [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])


def quadro(g, anim, t):
    """Transformações de mundo de cada nó na fração t da animação."""
    G = g.g
    trs = []
    for n in G["nodes"]:
        trs.append([np.array(n.get("translation", (0, 0, 0)), float), np.array(n.get("rotation", (0, 0, 0, 1)), float), np.array(n.get("scale", (1, 1, 1)), float)])
    for a in G.get("animations", []):
        if a["name"] != anim:
            continue
        fim = max(G["accessors"][s["input"]]["max"][0] for s in a["samplers"])
        for c in a["channels"]:
            s = a["samplers"][c["sampler"]]
            k, v = g.ler(s["input"])[:, 0], g.ler(s["output"]).astype(float)
            i = int(np.clip(np.searchsorted(k, t * fim) - 1, 0, max(0, len(k) - 2)))
            j = min(i + 1, len(k) - 1)
            f = float(np.clip((t * fim - k[i]) / max(1e-6, k[j] - k[i]), 0, 1))
            p, q = v[i], v[j]
            if c["target"]["path"] == "rotation" and p @ q < 0:
                q = -q
            trs[c["target"]["node"]][{"translation": 0, "rotation": 1, "scale": 2}[c["target"]["path"]]] = p * (1 - f) + q * f
    M = [None] * len(trs)
    def desce(i, pai):
        L = np.eye(4); L[:3, :3] = quat(trs[i][1]) * trs[i][2]; L[:3, 3] = trs[i][0]
        if "matrix" in G["nodes"][i]:
            L = np.array(G["nodes"][i]["matrix"], float).reshape(4, 4).T
        M[i] = pai @ L
        for f in G["nodes"][i].get("children", []):
            desce(f, M[i])
    for r in G["scenes"][G.get("scene", 0)]["nodes"]:
        desce(r, np.eye(4))
    return M


def pecas(g, anim, t):
    """(vértices, normais, uv, triângulos, textura, luz) de cada primitiva, já na pose."""
    G, M = g.g, quadro(g, anim, t)
    def imagem(i):
        im = G["images"][G["textures"][i]["source"]]
        if "bufferView" not in im:
            return None
        v = G["bufferViews"][im["bufferView"]]; o = v.get("byteOffset", 0)
        return np.asarray(Image.open(io.BytesIO(bytes(g.b[o:o + v["byteLength"]]))).convert("RGB"), np.float64) / 255
    for i, n in enumerate(G["nodes"]):
        if "mesh" not in n:
            continue
        for p in G["meshes"][n["mesh"]]["primitives"]:
            at = p["attributes"]
            P, N = g.ler(at["POSITION"]).astype(float), g.ler(at["NORMAL"]).astype(float)
            uv = g.ler(at["TEXCOORD_0"]).astype(float) if "TEXCOORD_0" in at else np.zeros((len(P), 2))
            F = g.ler(p["indices"]).reshape(-1, 3).astype(np.int64) if "indices" in p else np.arange(len(P)).reshape(-1, 3)
            if "skin" in n and "JOINTS_0" in at:
                s = G["skins"][n["skin"]]
                inv = g.ler(s["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1)
                Q = np.array([M[j] @ inv[k] for k, j in enumerate(s["joints"])])
                T = np.einsum("nk,nkab->nab", g.ler(at["WEIGHTS_0"]).astype(float), Q[g.ler(at["JOINTS_0"]).astype(int)])
            else:
                T = np.broadcast_to(M[i], (len(P), 4, 4))
            P = np.einsum("nab,nb->na", T[:, :3, :3], P) + T[:, :3, 3]
            N = np.einsum("nab,nb->na", T[:, :3, :3], N); N /= np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-9)
            mat = G["materials"][p["material"]] if "material" in p else {}
            pbr = mat.get("pbrMetallicRoughness", {})
            img = imagem(pbr["baseColorTexture"]["index"]) if "baseColorTexture" in pbr else None
            if img is None:
                img = np.ones((1, 1, 3)) * np.array(pbr.get("baseColorFactor", (1, 1, 1, 1)))[:3]
            luz = imagem(mat["emissiveTexture"]["index"]) if "emissiveTexture" in mat else np.zeros((1, 1, 3))
            yield P, N, uv, F, img, luz if luz is not None else np.zeros((1, 1, 3))


@nb.njit(cache=True)
def desenha(tela, zb, S, W, N, uv, F, img, luz, sois, cores, amb):
    H, L = zb.shape
    for t in range(len(F)):
        a, b, c = F[t]
        ax, ay, bx, by, cx, cy = S[a, 0], S[a, 1], S[b, 0], S[b, 1], S[c, 0], S[c, 1]
        ar = (bx - ax) * (cy - ay) - (cx - ax) * (by - ay)
        if ar >= -1e-9:
            continue
        for y in range(max(0, int(min(ay, by, cy))), min(H - 1, int(max(ay, by, cy)) + 1) + 1):
            for x in range(max(0, int(min(ax, bx, cx))), min(L - 1, int(max(ax, bx, cx)) + 1) + 1):
                px, py = x + 0.5, y + 0.5
                u = ((bx - px) * (cy - py) - (cx - px) * (by - py)) / ar
                v = ((cx - px) * (ay - py) - (ax - px) * (cy - py)) / ar
                w = 1 - u - v
                if u < 0 or v < 0 or w < 0:
                    continue
                iz = u * W[a] + v * W[b] + w * W[c]
                if iz <= zb[y, x]:
                    continue
                zb[y, x] = iz
                u, v, w = u * W[a] / iz, v * W[b] / iz, w * W[c] / iz
                tu = u * uv[a, 0] + v * uv[b, 0] + w * uv[c, 0]; tv = u * uv[a, 1] + v * uv[b, 1] + w * uv[c, 1]
                iy = min(img.shape[0] - 1, max(0, int((tv % 1.0 if tv != 1.0 else 1.0) * img.shape[0]))); ix = min(img.shape[1] - 1, max(0, int((tu % 1.0 if tu != 1.0 else 1.0) * img.shape[1])))
                ly = min(luz.shape[0] - 1, max(0, int(tv * luz.shape[0]))); lx = min(luz.shape[1] - 1, max(0, int(tu * luz.shape[1])))
                n0 = u * N[a, 0] + v * N[b, 0] + w * N[c, 0]; n1 = u * N[a, 1] + v * N[b, 1] + w * N[c, 1]; n2 = u * N[a, 2] + v * N[b, 2] + w * N[c, 2]
                m = max(1e-9, math.sqrt(n0 * n0 + n1 * n1 + n2 * n2))
                for k in range(3):
                    s = amb[k]
                    for i in range(len(sois)):
                        s += cores[i, k] * max(0.0, (n0 * sois[i, 0] + n1 * sois[i, 1] + n2 * sois[i, 2]) / m)
                    # sRGB para linear e de volta, como o renderizador.
                    tela[y, x, k] = min(1.0, (img[iy, ix, k] ** 2.2 * s + luz[ly, lx, k] ** 2.2) ** (1 / 2.2))


def cor(h):
    return np.array([int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]) ** 2.2


def na_mao(g, anim, t):
    """Onde fica a arma: o punho direito com a correção de DungeonPlayer.MOUNTS."""
    M = quadro(g, anim, t)
    i = [n.get("name", "") for n in g.g["nodes"]].index("mixamorig_RightHand")
    L = np.eye(4); L[:3, :3] = quat(np.array([0.63048505783081, 0.77200245857239, -0.05100067332387, 0.06244818121195])); L[:3, 3] = [-0.03210743889213, 0.06280439347029, 0.02609892003238]
    B = np.eye(4); B[1, 3] = 0.035
    return M[i] @ L @ B


def foto(arq, anim="idle", t=0.2, giro=25.0, altura=2.1, olha=1.0, tam=(400, 500), cima=0.12, rolo=0.0, arma=""):
    L, H = tam[0] * 2, tam[1] * 2
    tela = np.ones((H, L, 3)) * np.array([0x22, 0x26, 0x2b]) / 255
    zb = np.zeros((H, L))
    d = altura / (2 * math.tan(math.radians(15))) * max(1.0, H / L)
    olho, alvo = np.array([0, olha + d * cima, d]), np.array([0, olha, 0.0])
    f = alvo - olho; f /= np.linalg.norm(f); r = np.cross(f, [0, 1, 0]); r /= np.linalg.norm(r); up = np.cross(r, f)
    def sol(x, y):
        x, y = math.radians(x), math.radians(y)
        return np.array([math.sin(y) * math.cos(x), -math.sin(x), math.cos(y) * math.cos(x)])
    sois = np.array([sol(-38, 35), sol(-15, -130)])
    cores = np.array([cor("ffe2bd") * 1.0, cor("7fa6d0") * 0.45])
    a = math.radians(giro); R = np.array([[math.cos(a), 0, math.sin(a)], [0, 1, 0], [-math.sin(a), 0, math.cos(a)]])
    b = math.radians(rolo); R = R @ np.array([[math.cos(b), -math.sin(b), 0], [math.sin(b), math.cos(b), 0], [0, 0, 1]])
    foco = H / 2 / math.tan(math.radians(15))
    todas = list(pecas(Glb(arq), anim, t))
    if arma:
        W = na_mao(Glb(arq), anim, t)
        todas += [(P @ W[:3, :3].T + W[:3, 3], N @ W[:3, :3].T, *resto) for P, N, *resto in pecas(Glb(arma), "", 0.0)]
    for P, N, uv, F, img, luz in todas:
        P, N = P @ R.T, N @ R.T
        q = P - olho; z = q @ f
        S = np.stack([L / 2 + q @ r / z * foco, H / 2 - q @ up / z * foco], 1)
        desenha(tela, zb, S, 1 / z, N, uv, F, img, luz, sois, cores, cor("aab4c0") * 0.55)
    return (tela.reshape(H // 2, 2, L // 2, 2, 3).mean((1, 3)) * 255).astype(np.uint8)


if __name__ == "__main__":
    op = {"altura": "2.1", "olha": "1.0", "col": "4", "giro": "25", "celula": "400x500", "cima": "0.12", "rolo": "0", "arma": ""}
    arqs = []
    for a in sys.argv[2:]:
        if a.startswith("--"):
            k, v = a[2:].split("="); op[k] = v
        else:
            arqs.append(a)
    tam = tuple(int(v) for v in op["celula"].split("x"))
    col = min(int(op["col"]), len(arqs))
    folha = np.zeros((tam[1] * math.ceil(len(arqs) / col), tam[0] * col, 3), np.uint8)
    for i, a in enumerate(arqs):
        p = a.split("@")
        anim, t = (p[1].split(":") + ["0.2"])[:2] if len(p) > 1 else ("idle", "0.2")
        f = foto(p[0], anim, float(t), float(p[2]) if len(p) > 2 else float(op["giro"]), float(op["altura"]), float(op["olha"]), tam, float(op["cima"]), float(op["rolo"]), op["arma"])
        y, x = i // col * tam[1], i % col * tam[0]
        folha[y:y + tam[1], x:x + tam[0]] = f
    Image.fromarray(folha).save(sys.argv[1])
