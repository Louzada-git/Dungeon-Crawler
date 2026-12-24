"""Escultura por volume: o bicho é uma soma suave de massas (como argila), vira
malha low-poly e ganha uma textura só dele, pintada em 3D com sombra nas dobras,
luz nas quinas, sujeira e manchas.

Passos: campo de distância -> marching cubes -> redução -> UV (xatlas) -> pintura.
Precisa de: numpy scipy scikit-image xatlas fast-simplification numba pillow

Eixos: X lado (esquerda do bicho é +X), Y altura, Z frente.
"""
import io
import math

import fast_simplification
import numba as nb
import numpy as np
import xatlas
from PIL import Image
from scipy import ndimage
from scipy.sparse import coo_matrix
from scipy.spatial import cKDTree
from scipy.sparse.csgraph import connected_components
from skimage import measure

from malha import Glb, eixo, rot

CONE, BOLA, CAIXA, SAIA, DISCO = 0, 1, 2, 3, 4
LINHA = 24   # números por massa


@nb.njit(fastmath=True, cache=True)
def _dist(m, x, y, z):
    t = m[0]
    if t == 0:      # cone de pontas redondas: a(3) b(3) ra rb
        bx, by, bz = m[4] - m[1], m[5] - m[2], m[6] - m[3]
        px, py, pz = x - m[1], y - m[2], z - m[3]
        l = bx * bx + by * by + bz * bz
        h = min(1.0, max(0.0, (px * bx + py * by + pz * bz) / max(l, 1e-9)))
        # achatado na direção guardada em 9..11 (fator em 12)
        dx, dy, dz = px - bx * h, py - by * h, pz - bz * h
        if m[12] != 1.0:
            k = dx * m[9] + dy * m[10] + dz * m[11]
            e = k * (1.0 / m[12] - 1.0)
            dx += e * m[9]; dy += e * m[10]; dz += e * m[11]
            if m[14] > 0.5:     # exata: folha fina (lâmina, pena) sem mancha na pintura
                n2 = dx * dx + dy * dy + dz * dz
                q = k / m[12]
                g = math.sqrt(max(n2 + (1.0 / (m[12] * m[12]) - 1.0) * q * q, 1e-14) / max(n2, 1e-14))
                return (math.sqrt(n2) - (m[7] + (m[8] - m[7]) * h)) / g
        return math.sqrt(dx * dx + dy * dy + dz * dz) - (m[7] + (m[8] - m[7]) * h)
    px, py, pz = x - m[1], y - m[2], z - m[3]
    if t == 4:      # cone de pontas retas, mesmos números do outro, quina em 13
        bx, by, bz = m[4] - m[1], m[5] - m[2], m[6] - m[3]
        l = math.sqrt(bx * bx + by * by + bz * bz)
        bx /= l; by /= l; bz /= l
        h = px * bx + py * by + pz * bz
        dx, dy, dz = px - bx * h, py - by * h, pz - bz * h
        if m[12] != 1.0:
            k = dx * m[9] + dy * m[10] + dz * m[11]
            e = k * (1.0 / m[12] - 1.0)
            dx += e * m[9]; dy += e * m[10]; dz += e * m[11]
        r = m[7] + (m[8] - m[7]) * min(1.0, max(0.0, h / l))
        a = math.sqrt(dx * dx + dy * dy + dz * dz) - r + m[13]
        b = abs(h - l * 0.5) - l * 0.5 + m[13]
        return math.sqrt(max(a, 0.0) ** 2 + max(b, 0.0) ** 2) + min(max(a, b), 0.0) - m[13]
    if t == 3:      # saia: base(3) y1 r0 r1 dobras amplitude achata fase curva
        h = (y - m[2]) / m[4]
        hc = min(1.0, max(0.0, h))
        qz = pz / m[9]
        r = math.sqrt(px * px + qz * qz)
        a = math.atan2(qz, px)
        c = hc ** m[11]
        rr = m[5] + (m[6] - m[5]) * c
        rr += m[8] * (1.0 - hc) ** 1.3 * (math.sin(a * m[7] + m[10]) + 0.45 * math.sin(a * m[7] * 1.9 + 2.0 + m[10] * 2))
        d = (r - rr) * 0.82
        return max(d, max(-(y - m[2]), y - m[2] - m[4]))
    lx = m[7] * px + m[8] * py + m[9] * pz
    ly = m[10] * px + m[11] * py + m[12] * pz
    lz = m[13] * px + m[14] * py + m[15] * pz
    if t == 1:      # elipsoide: centro raios(4..6) giro(7..15)
        a, b, c = lx / m[4], ly / m[5], lz / m[6]
        k0 = math.sqrt(a * a + b * b + c * c)
        a, b, c = a / m[4], b / m[5], c / m[6]
        k1 = math.sqrt(a * a + b * b + c * c)
        return k0 * (k0 - 1.0) / max(k1, 1e-6)
    # caixa de quinas redondas: centro meias(4..6) giro(7..15) raio(16) afina(17)
    f = 1.0 - (1.0 - m[17]) * min(1.0, max(0.0, ly / m[5] * 0.5 + 0.5))
    a, b, c = abs(lx) - m[4] * f + m[16], abs(ly) - m[5] + m[16], abs(lz) - m[6] * f + m[16]
    fora = math.sqrt(max(a, 0.0) ** 2 + max(b, 0.0) ** 2 + max(c, 0.0) ** 2)
    return fora + min(max(a, max(b, c)), 0.0) - m[16]


@nb.njit(fastmath=True, cache=True)
def _hash(ix, iy, iz):
    n = (ix * 374761393 + iy * 668265263 + iz * 1274126177) & 0xffffffff
    n = ((n ^ (n >> 13)) * 1274126177) & 0xffffffff
    return ((n ^ (n >> 16)) & 0xffff) / 32767.5 - 1.0


@nb.njit(fastmath=True, cache=True)
def _ruido(x, y, z):
    ix, iy, iz = math.floor(x), math.floor(y), math.floor(z)
    fx, fy, fz = x - ix, y - iy, z - iz
    fx = fx * fx * (3 - 2 * fx); fy = fy * fy * (3 - 2 * fy); fz = fz * fz * (3 - 2 * fz)
    ix, iy, iz = int(ix), int(iy), int(iz)
    r = 0.0
    for a in range(2):
        for b in range(2):
            for c in range(2):
                r += _hash(ix + a, iy + b, iz + c) * (fx if a else 1 - fx) * (fy if b else 1 - fy) * (fz if c else 1 - fz)
    return r


@nb.njit(parallel=True, fastmath=True, cache=True)
def ruido3(p, escala, oitavas, semente):
    out = np.empty(len(p))
    for i in nb.prange(len(p)):
        s, a, f = 0.0, 1.0, escala
        t = 0.0
        for o in range(oitavas):
            s += a * _ruido(p[i, 0] * f + semente * 7.1 + o * 13.7, p[i, 1] * f + 3.3 * o, p[i, 2] * f - semente * 3.7)
            t += a; a *= 0.5; f *= 2.03
        out[i] = s / t
    return out


@nb.njit(fastmath=True, cache=True)
def _campo(M, x, y, z, rugas):
    """Distância e a massa que manda no ponto (para o material)."""
    d = 1.0
    dono = 0
    melhor = 9.0
    for i in range(len(M)):
        m = M[i]
        # Fora do alcance da massa: pula a conta cara.
        cx, cy, cz, cr = m[18], m[19], m[20], m[21]
        q = (x - cx) ** 2 + (y - cy) ** 2 + (z - cz) ** 2
        lim = cr + max(0.0, d) + 0.12
        if q > lim * lim:
            continue
        e = _dist(m, x, y, z)
        k = m[22]
        if m[23] < 0.5:
            # Massa posta depois de um corte volta a mandar onde aparece.
            if e < melhor or e < d:
                melhor = e; dono = i
            if k > 1e-6:
                h = max(k - abs(d - e), 0.0) / k
                d = min(d, e) - h * h * k * 0.25
            else:
                d = min(d, e)
        else:       # tira
            e = -e
            if e > d - k * 0.5 and e > -0.012:
                dono = i; melhor = -9.0 if e > d else melhor
            if k > 1e-6:
                h = max(k - abs(d - e), 0.0) / k
                d = max(d, e) + h * h * k * 0.25
            else:
                d = max(d, e)
    if rugas > 0.0 and abs(d) < 0.05:
        d += rugas * (_ruido(x * 21, y * 21, z * 21) * 0.6 + _ruido(x * 47, y * 47, z * 47) * 0.4)
    return d, dono


@nb.njit(parallel=True, fastmath=True, cache=True)
def _grade(M, o, n, passo, rugas):
    out = np.empty((n[0], n[1], n[2]), np.float32)
    for i in nb.prange(n[0]):
        for j in range(n[1]):
            for k in range(n[2]):
                out[i, j, k] = _campo(M, o[0] + i * passo, o[1] + j * passo, o[2] + k * passo, rugas)[0]
    return out


@nb.njit(parallel=True, fastmath=True, cache=True)
def _amostra(M, p, rugas):
    d = np.empty(len(p)); q = np.empty(len(p), np.int64)
    for i in nb.prange(len(p)):
        a, b = _campo(M, p[i, 0], p[i, 1], p[i, 2], rugas)
        d[i] = a; q[i] = b
    return d, q


@nb.njit(parallel=True, fastmath=True, cache=True)
def _pesos(M, ossos, nossos, p, maciez):
    w = np.zeros((len(p), nossos))
    for i in nb.prange(len(p)):
        menor = 9.0
        for j in range(len(M)):
            if M[j, 23] < 0.5:
                e = _dist(M[j], p[i, 0], p[i, 1], p[i, 2])
                menor = min(menor, e)
        for j in range(len(M)):
            if M[j, 23] < 0.5:
                e = _dist(M[j], p[i, 0], p[i, 1], p[i, 2]) - menor
                v = math.exp(-e / maciez)
                if v > w[i, ossos[j]]:
                    w[i, ossos[j]] = v
    return w


@nb.njit(cache=True)
def _rasteriza(uv, tri, P, N, tam):
    pos = np.zeros((tam, tam, 3)); nor = np.zeros((tam, tam, 3)); cheio = np.zeros((tam, tam), np.uint8)
    for t in range(len(tri)):
        a, b, c = tri[t]
        ax, ay = uv[a]; bx, by = uv[b]; cx, cy = uv[c]
        area = (bx - ax) * (cy - ay) - (cx - ax) * (by - ay)
        if abs(area) < 1e-12:
            continue
        x0 = max(0, int(min(ax, bx, cx)) - 1); x1 = min(tam - 1, int(max(ax, bx, cx)) + 1)
        y0 = max(0, int(min(ay, by, cy)) - 1); y1 = min(tam - 1, int(max(ay, by, cy)) + 1)
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                px, py = x + 0.5, y + 0.5
                u = ((bx - px) * (cy - py) - (cx - px) * (by - py)) / area
                v = ((cx - px) * (ay - py) - (ax - px) * (cy - py)) / area
                w = 1 - u - v
                if u < -0.02 or v < -0.02 or w < -0.02:
                    if cheio[y, x] or u < -0.35 or v < -0.35 or w < -0.35:
                        continue
                    marca = 1
                else:
                    marca = 2
                if marca >= cheio[y, x]:
                    cheio[y, x] = marca
                    for k in range(3):
                        pos[y, x, k] = P[a, k] * u + P[b, k] * v + P[c, k] * w
                        nor[y, x, k] = N[a, k] * u + N[b, k] * v + N[c, k] * w
    return pos, nor, cheio


class Escultura:
    def __init__(self, ossos=None, rugas=0.0):
        self.M, self.mats, self.oss = [], [], []
        self.ossos = ossos or {"raiz": 0}
        self.osso = 0
        self.rugas = rugas
        # Cone mais curto que `chato` vezes o raio ganha pontas retas (aro, roda, tampa).
        self.chato = 0.0
        self.exato = False      # mede certo a massa muito achatada (lâminas)
        self._emenda = False

    def _massa(self, tipo, dados, mat, k, centro, alcance, tira):
        linha = np.zeros(LINHA)
        linha[0] = tipo
        linha[1:1 + len(dados)] = dados
        linha[18:21] = centro
        linha[21] = alcance
        linha[22] = k
        linha[23] = 1.0 if tira else 0.0
        self.M.append(linha); self.mats.append(mat); self.oss.append(self.osso)

    def cone(self, mat, a, b, ra, rb=None, k=0.03, achata=1.0, eixo_achata=(0, 0, 1), tira=False):
        a, b = np.asarray(a, float), np.asarray(b, float)
        rb = ra if rb is None else rb
        e = np.asarray(eixo_achata, float); e = e / np.linalg.norm(e)
        l = np.linalg.norm(b - a)
        if l < self.chato * max(ra, rb):
            quina = 0.001 if self._emenda else min(0.010, l * 0.3, max(min(ra, rb), 0.001) * 0.5)
            self._massa(DISCO, [*a, *b, ra, rb, *e, achata, quina], mat, k, (a + b) / 2, l / 2 + max(ra, rb) * max(1, achata), tira)
            return
        self._massa(CONE, [*a, *b, ra, rb, *e, achata, 0.0, float(self.exato)], mat, k, (a + b) / 2, np.linalg.norm(b - a) / 2 + max(ra, rb) * max(1, achata), tira)

    def tubo(self, mat, pontos, raios, k=0.02, **o):
        antes = self.chato
        self.chato, self._emenda = min(antes, 1.25), True
        for i in range(len(pontos) - 1):
            self.cone(mat, pontos[i], pontos[i + 1], raios[i], raios[i + 1], k, **o)
        self.chato, self._emenda = antes, False

    def bola(self, mat, c, r, giro=None, k=0.03, tira=False):
        r = np.broadcast_to(np.asarray(r, float), 3)
        g = np.eye(3) if giro is None else giro
        self._massa(BOLA, [*c, *r, *g.T.reshape(-1)], mat, k, c, max(r), tira)

    def caixa(self, mat, c, t, giro=None, r=0.01, k=0.0, afina=1.0, tira=False):
        t = np.asarray(t, float) / 2
        g = np.eye(3) if giro is None else giro
        self._massa(CAIXA, [*c, *t, *g.T.reshape(-1), min(r, min(t) * 0.98), afina], mat, k, c, np.linalg.norm(t) * max(1, afina), tira)

    def saia(self, mat, base, alto, r0, r1, dobras=9, amp=0.02, achata=0.9, fase=0.0, curva=0.8, k=0.02, tira=False):
        c = np.array(base, float) + [0, alto / 2, 0]
        self._massa(SAIA, [*base, alto, r0, r1, dobras, amp, achata, fase, curva], mat, k, c, math.hypot(alto / 2, max(r0, r1) + amp * 1.5) + 0.02, tira)

    # -------------------------------------------------------------- malha
    def esculpir(self, triangulos=2200, passo=0.009, caprichos=0.6):
        M = np.array(self.M)
        lo = np.min([m[18:21] - m[21] for m in M if m[23] < 0.5], 0) - 0.03
        hi = np.max([m[18:21] + m[21] for m in M if m[23] < 0.5], 0) + 0.03
        n = np.ceil((hi - lo) / passo).astype(np.int64) + 1
        g = _grade(M, lo, n, passo, self.rugas)
        v, f, _, _ = measure.marching_cubes(g, 0.0)
        v = v * passo + lo
        f = self._so_por_fora(v, f.astype(np.int64), passo)
        alvo = max(0.0, 1.0 - triangulos / len(f))
        v = v[:f.max() + 1]
        v2, f2 = fast_simplification.simplify(v.astype(np.float32), f.astype(np.int32), alvo, agg=3)
        # Muita quina junta trava a redução: passes repetidos, sem forçar, soltam.
        for _ in range(4):
            if len(f2) > triangulos * 1.4:
                v2, f2 = fast_simplification.simplify(v2, f2, 1.0 - triangulos * 1.3 / len(f2), agg=3)
        v2 = v2.astype(np.float64)
        # A redução às vezes atira um vértice longe: volta para o ponto mais perto da malha cheia.
        longe, perto = cKDTree(v).query(v2)
        fora = longe > passo * 2.5
        v2[fora] = v[perto[fora]]
        v2 = self._encosta(M, v2, 2)
        N = self._normal(M, v2)
        fn = np.cross(v2[f2[:, 1]] - v2[f2[:, 0]], v2[f2[:, 2]] - v2[f2[:, 0]])
        if np.sum(np.einsum("ij,ij->i", fn, N[f2].mean(1))) < 0:
            f2 = f2[:, ::-1]
        self.v, self.f, self.N, self._M = v2, f2, N, M
        return self

    @staticmethod
    def _so_por_fora(v, f, passo):
        """Tira os vãos fechados entre as massas (ninguém vê) e as migalhas."""
        a = coo_matrix((np.ones(len(f) * 2), (np.r_[f[:, 0], f[:, 1]], np.r_[f[:, 1], f[:, 2]])), shape=(len(v), len(v)))
        n, qual = connected_components(a, directed=False)
        vol = np.einsum("ij,ij->i", v[f[:, 0]], np.cross(v[f[:, 1]], v[f[:, 2]])) / 6
        soma = np.bincount(qual[f[:, 0]], vol, n)
        sinal = np.sign(soma[np.argmax(np.abs(soma))])
        bom = soma * sinal > (passo * 2.2) ** 3
        f = f[bom[qual[f[:, 0]]]]
        usados, novo = np.unique(f, return_inverse=True)
        v[:len(usados)] = v[usados]
        return novo.reshape(-1, 3)

    def _normal(self, M, p, h=0.004):
        g = np.stack([_amostra(M, p + e, self.rugas)[0] - _amostra(M, p - e, self.rugas)[0] for e in np.eye(3) * h], 1)
        return g / np.maximum(np.linalg.norm(g, axis=1, keepdims=True), 1e-9)

    def _encosta(self, M, p, vezes=3):
        for _ in range(vezes):
            d, _q = _amostra(M, p, self.rugas)
            p = p - self._normal(M, p) * np.clip(d, -0.02, 0.02)[:, None]
        return p

    # -------------------------------------------------------------- pintura
    def pintar(self, tintas, tam=256, luzes=(), chao=None, contraste=1.0):
        """tintas: {material: função(Ponto) -> rgb}. `luzes`: materiais que brilham."""
        atlas = xatlas.Atlas()
        atlas.add_mesh(self.v.astype(np.float32), self.f.astype(np.uint32))
        op = xatlas.PackOptions(); op.resolution = tam; op.padding = 2; op.bilinear = True
        ch = xatlas.ChartOptions(); ch.max_iterations = 2
        atlas.generate(chart_options=ch, pack_options=op)
        mapa, tri, uv = atlas[0]
        self.V, self.F, self.VN = self.v[mapa], tri.astype(np.int64), self.N[mapa]
        self.UV = uv.astype(np.float64)
        pos, nor, cheio = _rasteriza(self.UV * tam, self.F, self.V, self.VN, tam)
        sel = cheio > 0
        p = pos[sel]
        M = self._M
        p = self._encosta(M, p, 3)
        n = self._normal(M, p, 0.003)
        _, dono = _amostra(M, p, self.rugas)
        # Oclusão: quanto a massa em volta fecha o ponto. Quina: o contrário, bem de perto.
        ao = np.zeros(len(p)); peso = 0.0
        for h, w in ((0.012, 1.0), (0.03, 1.0), (0.065, 0.9), (0.12, 0.7), (0.2, 0.5)):
            d, _q = _amostra(M, p + n * h, 0.0)
            ao += w * np.clip(d / h, 0, 1); peso += w
        ao = np.clip(ao / peso, 0, 1)
        lap = np.zeros(len(p))
        for e in np.eye(3) * 0.007:
            lap += _amostra(M, p + e, self.rugas)[0] + _amostra(M, p - e, self.rugas)[0]
        quina = np.clip(lap / 0.007 * 1.6, -1, 1)
        pt = Ponto(p, n, ao, quina)
        mats = np.array(self.mats)[dono]
        cor = np.zeros((len(p), 3)); brilho = np.zeros((len(p), 3))
        for m in np.unique(mats):
            q = mats == m
            c = tintas[m](pt.parte(q))
            cor[q] = c
            if m in luzes:
                brilho[q] = c
        # Luz pintada: de cima, com sombra fria nas dobras e quina gasta mais clara.
        luz = 0.66 + 0.26 * n[:, 1] + 0.10 * n[:, 2]
        sombra = np.clip(ao, 0, 1) ** (1.35 * contraste)
        k = (luz * (0.34 + 0.72 * sombra))[:, None]
        frio = np.array([0.86, 0.94, 1.08])
        tom = cor * k * (1 + 0.26 * np.clip(quina, 0, 1) ** 1.2 - 0.30 * np.clip(-quina, 0, 1))[:, None]
        tom = tom * (1 - (1 - sombra)[:, None] * (1 - frio) * 0.8)
        if chao is not None:
            y0 = self.v[:, 1].min()
            suja = np.clip(1 - (p[:, 1] - y0) / 0.42, 0, 1) * (0.45 + 0.4 * pt.ruido(9, 3, 5))
            tom = tom * (1 - np.clip(suja, 0, 0.8)[:, None]) + np.asarray(chao) * k * np.clip(suja, 0, 0.8)[:, None]
        acesa = brilho.sum(1) > 0
        tom[acesa] = cor[acesa]
        self.img = self._folha(tom, sel, cheio, tam)
        self.luz = self._folha(brilho, sel, cheio, tam) if len(luzes) else None
        return self

    def _folha(self, c, sel, cheio, tam):
        img = np.zeros((tam, tam, 3)); img[sel] = np.clip(c, 0, 1)
        idx = ndimage.distance_transform_edt(~sel, return_distances=False, return_indices=True)
        img = img[idx[0], idx[1]]
        # 5 bits por cor com pontilhado leve, como nas texturas do PS1.
        b = np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]) / 16 - 0.47
        img = np.floor(np.clip(img + np.tile(b, (tam // 4, tam // 4))[..., None] / 40, 0, 1) * 40 + 0.5) / 40
        return (img * 255).astype(np.uint8)

    # -------------------------------------------------------------- saída
    def pesar(self, maciez):
        """Quanto cada osso puxa cada vértice: a massa mais perto manda."""
        return _pesos(self._M, np.array(self.oss, np.int64), len(self.ossos), self.V, maciez)

    def primitiva(self, glb, juntas=False, maciez=0.018):
        """Acrescenta malha, material e texturas ao glb; devolve a primitiva."""
        def png(a):
            b = io.BytesIO(); Image.fromarray(a).save(b, "PNG"); return b.getvalue()
        g = glb.g
        for ch in ("samplers", "images", "textures", "materials"):
            g.setdefault(ch, [])
        g["samplers"].append({"magFilter": 9728, "minFilter": 9984, "wrapS": 33071, "wrapT": 33071})
        s = len(g["samplers"]) - 1
        def textura(a, nome):
            g["images"].append({"name": nome, "mimeType": "image/png", "bufferView": glb.visao(png(a))})
            g["textures"].append({"sampler": s, "source": len(g["images"]) - 1})
            return len(g["textures"]) - 1
        nome = "escultura%d" % len(g["materials"])
        m = {"name": nome, "doubleSided": False, "pbrMetallicRoughness": {"baseColorTexture": {"index": textura(self.img, nome)}, "metallicFactor": 0.0, "roughnessFactor": 0.95}}
        if self.luz is not None:
            m["emissiveFactor"] = [1.0, 1.0, 1.0]
            m["emissiveTexture"] = {"index": textura(self.luz, nome + "_luz")}
        g["materials"].append(m)
        # O bicho tem outro sentido de eixos: (lado, altura, frente) -> (frente, lado, altura).
        P = self.V[:, [2, 0, 1]] if juntas else self.V
        N = self.VN[:, [2, 0, 1]] if juntas else self.VN
        at = {"POSITION": glb.leitor(P.astype(np.float32), "VEC3", 5126, True), "NORMAL": glb.leitor(N.astype(np.float32), "VEC3", 5126),
              "TEXCOORD_0": glb.leitor(self.UV.astype(np.float32), "VEC2", 5126)}
        if juntas:
            w = self.pesar(maciez)
            top = np.argsort(-w, 1)[:, :4]
            pw = np.take_along_axis(w, top, 1)
            pw = np.where(pw < 0.04, 0, pw); pw /= pw.sum(1, keepdims=True)
            at["JOINTS_0"] = glb.leitor(top.astype(np.uint16), "VEC4", 5123)
            at["WEIGHTS_0"] = glb.leitor(pw.astype(np.float32), "VEC4", 5126)
        return {"attributes": at, "indices": glb.leitor(self.F.reshape(-1).astype(np.uint32), "SCALAR", 5125), "material": len(g["materials"]) - 1, "mode": 4}


class Ponto:
    """O que a tinta sabe de cada ponto da superfície."""

    def __init__(self, p, n, ao, quina):
        self.p, self.n, self.ao, self.quina = p, n, ao, quina

    def parte(self, q):
        return Ponto(self.p[q], self.n[q], self.ao[q], self.quina[q])

    def ruido(self, escala, oitavas=3, semente=1):
        return ruido3(self.p, escala, oitavas, semente)

    def esticado(self, escala, estica, oitavas=3, semente=1):
        return ruido3(self.p * np.asarray(estica, float), escala, oitavas, semente)


# ------------------------------------------------------------------ tintas

def rgb(h):
    return np.array([int(h[i:i + 2], 16) for i in (0, 2, 4)]) / 255


def mistura(a, b, k):
    k = np.clip(k, 0, 1)
    k = k[:, None] if np.ndim(k) == 1 else k
    return a * (1 - k) + b * k


def tinta(base, escuro, claro, mancha=None, escala=9, forca=0.7, grao=0.12, risco=None, semente=1, gasto=0.35, sujo=0.6, pinga=None):
    """Tinta geral: nuvens entre escuro e claro, dobra suja, quina gasta, manchas."""
    base, escuro, claro = rgb(base), rgb(escuro), rgb(claro)

    def f(t):
        a = t.ruido(escala, 4, semente)
        c = np.broadcast_to(base, (len(t.p), 3))
        c = mistura(c, escuro, np.clip(-a * 1.7, 0, 1) * forca)
        c = mistura(c, claro, np.clip(a * 1.7, 0, 1) * forca * 0.8)
        if risco is not None:
            r = t.esticado(risco[0], risco[1], 3, semente + 4)
            c = c * (1 + risco[2] * r)[:, None]
        c = mistura(c, escuro * 0.55, (1 - t.ao) ** 1.6 * sujo * (0.8 + 0.5 * a))
        c = mistura(c, claro * 1.12, np.clip(t.quina, 0, 1) ** 1.5 * gasto)
        if mancha is not None:
            m = t.ruido(mancha[1], 3, semente + 9)
            c = mistura(c, rgb(mancha[0]), np.clip((m - mancha[2]) * 5, 0, 1) * mancha[3])
        if pinga is not None:
            m = t.esticado(pinga[1], (1, 0.16, 1), 3, semente + 15)
            c = mistura(c, rgb(pinga[0]), np.clip((m - pinga[2]) * 6, 0, 1) * pinga[3])
        return c * (1 + grao * t.ruido(95, 2, semente + 2))[:, None]
    return f


def brasa(base="1c1413", quente="ff7a1c", clara="ffe08a", escala=7, largura=0.09, semente=3, casca=0.5):
    """Crosta escura com rachaduras acesas: devolve a tinta e a tinta só da luz."""
    b, q, cl = rgb(base), rgb(quente), rgb(clara)

    def racha(t):
        v = np.minimum(np.abs(t.ruido(escala, 2, semente)), np.abs(t.ruido(escala * 1.7, 2, semente + 5)) * 1.25)
        return np.clip(1 - v / largura, 0, 1) * np.clip(0.75 + t.ruido(2.6, 2, semente + 8) * 1.6, 0, 1)

    def f(t):
        k = racha(t)
        c = b * (1 + casca * t.ruido(26, 3, semente + 1))[:, None] * (0.6 + 0.6 * t.ao)[:, None]
        c = mistura(c, q * 0.35, np.clip(k * 3, 0, 1) * 0.6)
        c = mistura(c, q, k * 1.3)
        return mistura(c, cl, (k - 0.6) * 2.4)
    return f


def liso(h):
    c = rgb(h)
    return lambda t: np.broadcast_to(c, (len(t.p), 3)).copy()
