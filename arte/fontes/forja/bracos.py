"""Os braços do aventureiro atrás da arma.

A arma tem um caminho (lugar e giro por quadro). Antes de tudo ele desvia do
corpo e do chão; depois cada braço acha, olhando o golpe inteiro de uma vez, o
cotovelo e a volta da mão no cabo que menos dobram e torcem o pulso, sem salto
de um quadro para o outro.
"""
import numpy as np
from scipy.spatial.transform import Rotation as R

from acabamento import gauss, mundos
from boneco import CABO, PEGA, arma

POLO = {"Right": np.array([-0.55, -0.75, -0.35]), "Left": np.array([0.55, -0.75, -0.35])}
VOLTAS = np.radians(np.arange(0, 360, 15))      # do cotovelo em volta da linha ombro-pulso


def un(v):
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-9)


def quadros(d, n):
    d = un(d); n = un(n - d * np.sum(n * d, -1, keepdims=True))
    return np.stack([d, n, np.cross(d, n)], -1)


def em_y(phi):
    c, s = np.cos(phi), np.sin(phi); o, z = np.ones_like(phi), np.zeros_like(phi)
    return np.stack([np.stack([c, z, s], -1), np.stack([z, o, z], -1), np.stack([-s, z, c], -1)], -2)


def pose(az, el, fio=0.0):
    """Giro da arma: para onde a ponta vai e para onde o fio olha (0 = baixo, 90 = esquerda)."""
    g = R.from_euler("y", az, degrees=True).as_matrix(); e, f = np.radians(el), np.radians(fio)
    lam = g @ [0, np.sin(e), np.cos(e)]; baixo = g @ [0, -np.cos(e), np.sin(e)]; lado = g @ [1.0, 0, 0]
    x = baixo * np.cos(f) + lado * np.sin(f)
    return np.stack([x, lam, np.cross(x, lam)], 1)


def pontos(nomes, por=70):
    """Pontos espalhados pelas armas (sem o punho) e o punho."""
    fora = []
    for n in nomes:
        v = arma(n)[0]; v = v[np.abs(v[:, 1]) > 0.14]; ordem = np.argsort(v[:, 1])
        fora.append(v[ordem[np.linspace(0, len(v) - 1, por).astype(int)]])
    return np.concatenate(fora)


# ------------------------------------------------------------------ desviar

def capsulas(b, P, G):
    """O corpo em cápsulas: (ponta a, ponta b, raio), por quadro."""
    no = b.no; _, G0 = b.mundo(*b.repouso()); lado = lambda o, x: np.einsum("tij,j->ti", G[:, no[o]] @ G0[no[o]].T, np.array(x, float)); c = []
    for s in (-1, 1):
        c.append((P[:, no["Hips"]] + lado("Hips", [s * 0.06, -0.06, 0]), P[:, no["Spine2"]] + lado("Spine2", [s * 0.07, 0.04, 0]), 0.115))
    c.append((P[:, no["Neck"]], P[:, no["Head"]] + lado("Head", [0, 0.10, 0.02]), 0.105))
    for l in ("Left", "Right"):
        c.append((P[:, no[l + "UpLeg"]] + lado(l + "UpLeg", [0, -0.05, 0]), P[:, no[l + "Leg"]], 0.080)); c.append((P[:, no[l + "Leg"]], P[:, no[l + "Foot"]], 0.062))
    return c


def fundo(X, a, z, r):
    """Quanto cada ponto (t, k, 3) entra na cápsula e para que lado sai."""
    e = z - a; u = np.clip(np.einsum("tki,ti->tk", X - a[:, None], e) / np.sum(e * e, 1)[:, None], 0, 1)
    d = X - (a[:, None] + u[..., None] * e[:, None]); m = np.linalg.norm(d, axis=2)
    return r - m, d / np.maximum(m, 1e-6)[..., None]


def desvia(b, T, Q, o, g, nomes, chao=0.0, voltas=60, repete=False, folga=0.0, fixo=None):
    """Tira a arma de dentro do corpo e do chão com o menor desvio, sem solavanco."""
    P, G = mundos(b, T, Q); caps = capsulas(b, P, G); V = pontos(nomes); n = len(o); L = np.zeros((n, 3)); W = np.zeros((n, 3)); peso = np.ones(n) if fixo is None else 1 - fixo
    punho = np.array([[0, y, 0] for y in (-0.06, 0.0, 0.06)])
    for v in range(voltas):
        gg = R.from_rotvec(W).as_matrix() @ g; oo = o + L; X = oo[:, None] + np.einsum("tij,kj->tki", gg, V); H = oo[:, None] + np.einsum("tij,kj->tki", gg, punho)
        dl, dw = np.zeros((n, 3)), np.zeros((n, 3)); pior = np.zeros(n)
        def soma(X, entra, sai, so_leva=False):
            nonlocal dl, dw, pior
            i = entra.argmax(1); t = np.arange(n); f = np.maximum(entra[t, i], 0); s = sai[t, i]; r = X[t, i] - oo
            pior = np.maximum(pior, f); q = np.linalg.norm(r, axis=1)
            leva = np.ones(n) if so_leva else np.clip(1 - q / 0.9, 0.25, 1)
            dl += s * (f * leva)[:, None]
            if not so_leva: dw += np.cross(r, s) * (f * (1 - leva) / np.maximum(q * q, 0.02))[:, None]
        for a, z, r in caps: soma(X, *fundo(X, a, z, r + folga))
        for a, z, r in caps[:3]: soma(H, *fundo(H, a, z, r + 0.055 + folga), True)
        soma(X, chao - X[..., 1], np.tile([0, 1.0, 0], (n, X.shape[1], 1)))
        if pior.max() < 0.008: break
        k = 0.7; L += dl * k * peso[:, None]; W += dw * k * peso[:, None]
        if v < voltas - 12 and n > 4: L, W = np.where(np.linalg.norm(gauss(L, 1.5, repete), axis=1)[:, None] > 0, gauss(L, 1.0, repete), L), gauss(W, 1.0, repete)
    if n > 4: L, W = gauss(L, 1.0, repete), gauss(W, 1.0, repete)
    return o + L, R.from_rotvec(W).as_matrix() @ g, float(pior.max()), float(np.linalg.norm(L, axis=1).max()), float(np.degrees(np.linalg.norm(W, axis=1).max()))


# ------------------------------------------------------------------- braço

class Braco:
    def __init__(self, b, lado):
        self.b, self.lado = b, lado; no = b.no; self.T0, self.Q0 = b.repouso(); self.P0, self.G0 = b.mundo(self.T0, self.Q0)
        self.c, self.a, self.m, self.f = (no[lado + n] for n in ("Shoulder", "Arm", "ForeArm", "Hand"))
        self.l1, self.l2 = np.linalg.norm(self.T0[self.m]), np.linalg.norm(self.T0[self.f])
        q, self.dd = PEGA[lado + "Hand"]; self.pega = q.as_matrix()
        d1, d2 = self.P0[self.m] - self.P0[self.a], self.P0[self.f] - self.P0[self.m]
        self.B1 = quadros(d1, np.cross([0, 0, -1.0], un(d1))).T @ self.G0[self.a]; self.B2 = quadros(d2, np.cross([0, 0, -1.0], un(d2))).T @ self.G0[self.m]
        self.mao0 = self.G0[self.m].T @ self.G0[self.f]

    def na_arma(self, o, g, onde, phi):
        """Pulso e giro da mão que segura a arma no ponto `onde` do cabo, girada de phi em volta dele."""
        ga = g @ em_y(phi); gm = ga @ self.pega.T
        return o + g[..., :, 1] * onde - np.einsum("...ij,j->...i", ga, CABO) - np.einsum("...ij,j->...i", gm, self.dd), gm

    def da_arma(self, pulso, gm):
        ga = gm @ self.pega
        return pulso + np.einsum("...ij,j->...i", gm, self.dd) + np.einsum("...ij,j->...i", ga, CABO), ga

    def ombro(self, P, G, W):
        """Clavícula e ombro para um pulso em W (t, m, 3): a clavícula acompanha a mão."""
        p = self.b.pai[self.c]; base = G[:, p] @ self.G0[p].T @ self.G0[self.c]; C = P[:, p] + np.einsum("tij,j->ti", G[:, p], self.T0[self.c])
        neutro = np.einsum("tij,j->ti", base, un(self.T0[self.a])); quer = un(W - C[:, None]); eixo = np.cross(neutro[:, None], quer)
        ang = np.arccos(np.clip(np.einsum("ti,tmi->tm", neutro, quer), -1, 1)); giro = np.minimum(np.radians(20), ang * 0.22)
        Gc = R.from_rotvec((un(eixo) * giro[..., None]).reshape(-1, 3)).as_matrix().reshape(*W.shape, 3) @ base[:, None]
        return Gc, C[:, None] + np.einsum("tmij,j->tmi", Gc, self.T0[self.a])

    def dobra(self, A, W, polo, theta):
        """Cotovelo e giros do braço; tudo já na mesma forma."""
        d = W - A; n = np.clip(np.linalg.norm(d, axis=-1, keepdims=True), abs(self.l1 - self.l2) + 0.05, (self.l1 + self.l2) * 0.993); t = un(d)
        al = (self.l1 ** 2 - self.l2 ** 2 + n * n) / (2 * n); up = np.sqrt(np.maximum(0, self.l1 ** 2 - al * al))
        p0 = un(polo - t * np.sum(polo * t, -1, keepdims=True)); q0 = np.cross(t, p0); p = p0 * np.cos(theta)[..., None] + q0 * np.sin(theta)[..., None]
        E = A + t * al + p * up; F = A + t * n; nor = np.cross(p, t)
        return E, F, quadros(E - A, nor) @ self.B1, quadros(F - E, nor) @ self.B2

    def pulso(self, E, F, Gm, gm):
        """Quanto o pulso dobra e torce (graus) em relação à mão relaxada."""
        eixo = un(F - E); D = gm @ np.swapaxes(Gm @ self.mao0, -1, -2); q = R.from_matrix(D.reshape(-1, 3, 3)).as_quat().reshape(*D.shape[:-2], 4)
        s = np.sum(q[..., :3] * eixo, -1); tor = np.degrees(2 * np.arctan2(s, q[..., 3])); tor = (tor + 180) % 360 - 180
        return np.degrees(2 * np.arccos(np.clip(np.hypot(s, q[..., 3]), 0, 1))), tor

    def resolve(self, T, Q, cand, custo, dphi, polo=None, repete=False, zelo=1.0, chega=False):
        """cand(phi (t, m)) -> pulso (t, m, 3), mão (t, m, 3, 3). Grava o braço em Q e devolve phi.
        custo(phi) -> (t, m). dphi: as voltas possíveis da mão. zelo: quanto o cotovelo gosta do polo."""
        b = self.b; no = b.no; P, G = mundos(b, T, Q); n = len(T); M = len(dphi); K = len(VOLTAS)
        gt = G[:, no["Spine2"]] @ self.G0[no["Spine2"]].T
        if polo is None: polo = np.einsum("tij,j->ti", gt, un(POLO[self.lado]))
        phi = np.tile(dphi, (n, 1)); W, gm = cand(phi); Gc, A = self.ombro(P, G, W)
        ex = lambda x: np.repeat(x[:, :, None], K, 2); th = np.tile(VOLTAS, (n, M, 1)); po = np.tile(polo[:, None, None], (1, M, K, 1))
        E, F, Ga, Gm = self.dobra(ex(A), ex(W), po, th); dob, tor = self.pulso(E, F, Gm, ex(gm))
        falta = np.maximum(0, np.linalg.norm(W - A, axis=2) - (self.l1 + self.l2) * 0.993)
        c = (dob / 42) ** 2 + (np.maximum(0, dob - 62) / 9) ** 2 + (tor / 85) ** 2 + (np.maximum(0, np.abs(tor) - 95) / 14) ** 2
        c = c + zelo * (1 - np.cos(th)) * 0.9 + custo(phi)[..., None] + (falta[..., None] / 0.03) ** 2
        # Cotovelo dentro do tronco ou lá no alto não serve.
        for a, z, r in capsulas(b, P, G)[:3]:
            for X in (E, (E + F) / 2):
                f, _ = fundo(X.reshape(n, -1, 3), a, z, r + 0.01); c = c + (np.maximum(0, f.reshape(n, M, K)) / 0.03) ** 2
        c = c + (np.maximum(0, E[..., 1] - ex(A)[..., 1] - 0.04) / 0.10) ** 2
        # No fim do golpe o cotovelo e o pulso já estão como ficam com ele parado.
        if chega:
            a = ex(gm)[-1]; z = G[-1, self.f]; perto = np.arccos(np.clip((np.einsum("...ij,ij->...", a, z) - 1) / 2, -1, 1))
            c[-1] = c[-1] * 0.05 + (np.linalg.norm(E[-1] - P[-1, self.m], axis=-1) / 0.02) ** 2 + (perto / 0.2) ** 2
        # O caminho mais barato pelo golpe inteiro.
        S = M * K; c = c.reshape(n, S); X = E.reshape(n, S, 3); To = tor.reshape(n, S); ph = np.repeat(dphi, K)
        dif = np.abs((ph[:, None] - ph[None] + np.pi) % (2 * np.pi) - np.pi); muda = (dif / np.radians(22)) ** 2
        ordem = list(range(n)) * (3 if repete else 1); soma = c[0].copy(); veio = []
        for i, j in zip(ordem[:-1], ordem[1:]):
            if i == n - 1 and j == 0: veio.append(np.arange(S)); continue    # o último quadro do laço é o primeiro
            d2 = np.maximum(0, np.sum(X[j] ** 2, 1)[:, None] + np.sum(X[i] ** 2, 1)[None] - 2 * X[j] @ X[i].T)
            t = soma[None] + d2 / 0.05 ** 2 + muda + ((To[j][:, None] - To[i][None]) / 40) ** 2
            k = t.argmin(1); veio.append(k); soma = t[np.arange(S), k] + c[j]
        s = int(soma.argmin()); trilha = [s]
        for v in reversed(veio): s = int(v[s]); trilha.append(s)
        trilha = np.array(trilha[::-1]); trilha = trilha[n:2 * n] if repete else trilha
        fi = np.unwrap(ph[trilha]); te = np.unwrap(np.tile(VOLTAS, M)[trilha])
        if repete: fi = fi - (fi[-1] - fi[0]) * np.linspace(0, 1, n); te = te - (te[-1] - te[0]) * np.linspace(0, 1, n)
        if n > 4: fi, te = gauss(fi[:, None], 1.6, repete)[:, 0], gauss(te[:, None], 1.6, repete)[:, 0]
        W, gm = cand(fi[:, None]); Gc, A = self.ombro(P, G, W); E, F, Ga, Gm = self.dobra(A, W, polo[:, None], te[:, None]); dob, tor = self.pulso(E, F, Gm, gm); tor = np.degrees(np.unwrap(np.radians(tor[:, 0])))
        eixo = un(F - E)[:, 0]; Gm = R.from_rotvec(eixo * np.radians(np.clip(tor, -150, 150) * 0.35)[:, None]).as_matrix() @ Gm[:, 0]
        p = b.pai[self.c]; Q = Q.copy(); cola = lambda A_, B_: R.from_matrix(np.swapaxes(A_, 1, 2) @ B_).as_quat()
        Q[:, self.c] = cola(G[:, p], Gc[:, 0]); Q[:, self.a] = cola(Gc[:, 0], Ga[:, 0]); Q[:, self.m] = cola(Ga[:, 0], Gm); Q[:, self.f] = cola(Gm, gm[:, 0])
        for i in range(1, n):
            s = np.sum(Q[i] * Q[i - 1], 1) < 0; Q[i][s] *= -1
        self.nota = (float(dob.max()), float(np.abs(tor).max()), float((np.linalg.norm(W - A, axis=2) - (self.l1 + self.l2) * 0.993).max()))
        return Q, fi


def desliza_mao(b, T, Q, o, g, esq, repete=False, perto=0.16):
    """Quando o braço esquerdo não chega ao lugar dele no cabo, a mão corre pelo cabo até onde chega."""
    onde, peso = esq; P, G = mundos(b, T, Q); E = Braco(b, "Left"); L = (E.l1 + E.l2) * 0.95; n = len(T); zero = np.zeros((n, 1))
    ss = np.linspace(onde, np.sign(onde) * perto, 15) if abs(onde) > perto else np.array([onde]); melhor = np.full(n, ss[-1]); falta = np.full(n, 9.0)
    for s in ss:
        W = E.na_arma(o[:, None], g[:, None], s, zero)[0]; _, A = E.ombro(P, G, W); f = np.maximum(0, np.linalg.norm(A - W, axis=2)[:, 0] - L); m = f < falta - 0.004; melhor[m] = s; falta[m] = f[m]
    m = melhor[:, None]
    if n > 4: m = np.sign(onde) * np.minimum(np.abs(m), np.abs(gauss(m, 2.0, repete)) + 0.02); m = gauss(m, 1.5, repete)
    return m[:, :, None], peso


def alcanca(b, T, Q, o, g, esq, repete=False):
    """Traz a arma para onde os dois braços chegam. esq: (lugar da esquerda no cabo, 0..1 quanto ela segura)."""
    P, G = mundos(b, T, Q); D, E = Braco(b, "Right"), Braco(b, "Left"); o = o.copy(); zero = np.zeros((len(T), 1)); L = (D.l1 + D.l2) * 0.982
    for _ in range(14):
        maior = 0.0
        for B, onde, peso in ((D, 0.0, None), (E, esq[0], esq[1])) if esq is not None else ((D, 0.0, None),):
            W = B.na_arma(o[:, None], g[:, None], onde, zero)[0]; _, A = B.ombro(P, G, W); d = (A - W)[:, 0]; m = np.linalg.norm(d, axis=1); f = np.maximum(0, m - L)
            if peso is not None: f = f * peso
            f = np.maximum(f, gauss(f, 1.5, repete)) if len(f) > 4 else f
            o += d / m[:, None] * f[:, None]; maior = max(maior, f.max())
        if maior < 0.002: break
    return o


GIRA = np.radians(np.arange(0, 360, 20))


def arma_nas_maos(b, T, Q, o, g, nomes, volta=25.0, esq=None, livre=None, chao=0.0, repete=False, polo=None, zelo=1.0, desviar=True, folga=0.0, chega=False):
    """Leva a arma pelo caminho (o, g) com o corpo dado em T, Q.
    volta: quantos graus a arma pode girar em volta do cabo (None = qualquer: haste, martelo).
    esq: (lugar no cabo, peso por quadro 0..1) da mão esquerda; livre: (pulso, mão) dela quando solta."""
    pior = (0, 0, 0); fim_ = Q[-1].copy()
    o0 = o.copy(); pega = esq
    for vez in range(4 if desviar else 0):      # sair do corpo e caber no braço, um depois do outro
        o, g, *pior = desvia(b, T, Q, o, g, nomes, chao, repete=repete, folga=folga)
        if pega is not None and pega[0] > 0: esq = desliza_mao(b, T, Q, o, g, pega, repete)
        o = alcanca(b, T, Q, o, g, esq, repete)
        if pior[0] < 0.01 and vez: break
    if desviar and len(o) > 4: o = o0 + gauss(o - o0, 1.6, repete)
    o = alcanca(b, T, Q, o, g, esq, repete); pior = (pior[0], float(np.linalg.norm(o - o0, axis=1).max()), pior[2]); D = Braco(b, "Right")
    d = GIRA if volta is None else np.radians([0.0]) if volta == 0 else np.radians(np.linspace(-1.6, 1.6, max(7, int(3.2 * volta / 14) // 2 * 2 + 1)) * volta)
    custo = (lambda f: 0.02 * (1 - np.cos(f))) if volta is None else (lambda f: (f / np.radians(max(volta, 1))) ** 2 * 0.8)
    Q, fi = D.resolve(T, Q, lambda f: D.na_arma(o[:, None], g[:, None], 0.0, f), custo, d, polo, repete, zelo, chega)
    g = g @ em_y(fi); nota = [D.nota]
    if esq is not None:
        E = Braco(b, "Left"); onde, peso = esq; w = peso[:, None]
        def cand(f):
            W, gm = E.na_arma(o[:, None], g[:, None], onde, f)
            if livre is None: return W, gm
            Wl, gl = livre; W = W * w[..., None] + Wl[:, None] * (1 - w[..., None]) + np.array([0.07, 0, 0.13]) * (4 * w * (1 - w))[..., None]; forma = gm.shape
            A = R.from_matrix(np.broadcast_to(gl[:, None], forma).reshape(-1, 3, 3)); B_ = R.from_matrix(gm.reshape(-1, 3, 3)); k = np.broadcast_to(w, forma[:2]).reshape(-1, 1)
            return W, (A * R.from_rotvec((A.inv() * B_).as_rotvec() * k)).as_matrix().reshape(forma)
        Q, _ = E.resolve(T, Q, cand, lambda f: 0 * f, GIRA, None, repete, 1.0, chega); nota.append(E.nota)
    if chega: Q = pousa(b, Q, fim_, ("Right", "Left") if esq is not None else ("Right",))
    return Q, nota, pior


def pousa(b, Q, R0, lados):
    """Nos últimos quadros o braço encosta exatamente na pose de quem está parado: quanto mais longe acabou, mais cedo começa."""
    longe = max(np.degrees((R.from_quat(Q[-1, b.no[l + o]]).inv() * R.from_quat(R0[b.no[l + o]])).magnitude()) for l in lados for o in ("Shoulder", "Arm", "ForeArm", "Hand"))
    n = len(Q); quadros = int(np.clip(round(longe / 8), 2, 6)); x = np.clip((np.arange(n) - (n - 1 - quadros)) / quadros, 0, 1); x = x * x * (3 - 2 * x)
    for l in lados:
        for o in ("Shoulder", "Arm", "ForeArm", "Hand"):
            i = b.no[l + o]; A = R.from_quat(Q[:, i]); Q[:, i] = (A * R.from_rotvec((A.inv() * R.from_quat(R0[i])).as_rotvec() * x[:, None])).as_quat()
    for i in range(1, n):
        s = np.sum(Q[i] * Q[i - 1], 1) < 0; Q[i][s] *= -1
    return Q


def solta(b, T, Q, lado="Left"):
    """Onde a mão está e como, no corpo dado: (pulso, mão)."""
    P, G = mundos(b, T, Q); return P[:, b.no[lado + "Hand"]], G[:, b.no[lado + "Hand"]]


def na_mao(b, T, Q, lado="Right"):
    B = Braco(b, lado); return B.da_arma(*solta(b, T, Q, lado))
