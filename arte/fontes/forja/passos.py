"""Pernas e tronco sob medida, para quando a captura não serve: joelho no chão,
agachamento de dança, pernas cruzadas, corpo congelado. Vale para o herói e para
os monstros (mesmos nomes de osso).

As pernas saem de uma postura parada, dão um passo com o pé da frente, a bacia
desce e avança com o golpe, o calcanhar de trás sobe, e tudo volta ao lugar.
O tronco e os braços continuam sendo os da captura.
"""
import numpy as np
from scipy.spatial.transform import Rotation as R

from acabamento import LADOS, gauss, mundos, pernas


def passa(k, a, z):
    x = np.clip((np.asarray(k, float) - a) / (z - a), 0, 1); return x * x * (3 - 2 * x)


def segue(Q):
    for i in range(1, len(Q)):
        s = np.sum(Q[i] * Q[i - 1], 1) < 0; Q[i][s] *= -1
    return Q


def macio(x, lim):
    """Deixa passar o que é pequeno e aperta aos poucos o que chega perto de lim."""
    x = np.asarray(x, float); livre = lim * 0.6; f = np.abs(x); sobra = lim - livre
    return np.sign(x) * np.where(f < livre, f, livre + sobra * np.tanh((f - livre) / sobra))


def angulos(M):
    """Giro do osso em (volta, inclinação para a frente, tombo), em graus e sem saltos."""
    a = R.from_matrix(M).as_euler("YXZ"); return np.degrees(np.unwrap(a, axis=0))


def dos_angulos(a):
    return R.from_euler("YXZ", a, degrees=True).as_matrix()


def do_osso(b, G, o):
    _, G0 = b.mundo(*b.repouso()); return G[:, b.no[o]] @ G0[b.no[o]].T


def pes(b, t, q):
    """Ponta e giro de cada pé numa pose."""
    P, G = mundos(b, t[None], q[None]); return {l: (P[0, b.no[l + "ToeBase"]], G[0, b.no[l + "Foot"]]) for l, _ in LADOS}



def sobe_pe(b, l, g, graus):
    """g (n, 3, 3) com o calcanhar levantado de tantos graus sobre a ponta do pé."""
    _, G0 = b.mundo(*b.repouso()); d = np.einsum("tij,j->ti", g @ G0[b.no[l + "Foot"]].T, np.array([0, 0, 1.0])); eixo = np.stack([d[:, 2], 0 * d[:, 0], -d[:, 0]], 1)
    eixo /= np.maximum(np.linalg.norm(eixo, axis=1, keepdims=True), 1e-6); return R.from_rotvec(eixo * np.radians(graus)[:, None]).as_matrix() @ g


def tronco_de(b, T, Q):
    _, G = mundos(b, T, Q); return angulos(do_osso(b, G, "Spine2"))


def monta(b, Q, Tp, Qp, tronco):
    """O tronco nos ângulos dados sobre as pernas de Tp, Qp; braços e cabeça seguem o peito como em Q."""
    no = b.no; _, Gp = mundos(b, Tp, Qp); _, G0 = b.mundo(*b.repouso()); Q = Q.copy()
    H = R.from_matrix(do_osso(b, Gp, "Hips")); C = R.from_matrix(dos_angulos(tronco)); dif = (H.inv() * C).as_rotvec(); pai = Gp[:, no["Hips"]]
    for o in ["Hips"] + [l + x for l, _ in LADOS for x in ("UpLeg", "Leg", "Foot", "ToeBase")]: Q[:, no[o]] = Qp[:, no[o]]
    for o, k in (("Spine", 0.33), ("Spine1", 0.67), ("Spine2", 1.0)):
        g = (H * R.from_rotvec(dif * k)).as_matrix() @ G0[no[o]]; Q[:, no[o]] = R.from_matrix(np.swapaxes(pai, 1, 2) @ g).as_quat(); pai = g
    return Tp.copy(), segue(Q)


# passo: metros que o pé da frente avança; frente, desce, recuo: a bacia; gira: quanto a bacia acompanha a
# volta do peito; pe: graus do calcanhar de trás; abre: metros que os pés abrem para os lados;
# tronco: até onde vão (volta, inclinação, tombo) do peito; soma: graus a mais no impacto
GOLPE = {"passo": 0.24, "frente": 0.13, "desce": 0.12, "recuo": 0.05, "gira": 0.4, "pe": 30, "abre": 0.03, "tronco": (72, 34, 16), "soma": (0, 0, 0)}


def golpe(b, T, Q, k, onde, parado, **mais):
    """Refaz pernas, bacia e tronco de um golpe a partir da postura parada (T, Q de um quadro)."""
    m = {**GOLPE, **mais}; n = len(k); tp, qp = parado; p0 = pes(b, tp, qp); fim = 1 - onde; e = b.altura if hasattr(b, "altura") else 1.0
    # A frente é o pé que já está na frente.
    frente = max(p0, key=lambda l: p0[l][0][2]); tras = "Right" if frente == "Left" else "Left"; lado = {l: s for l, s in LADOS}
    vai = passa(k, onde * 0.30, onde * 0.93); volta = passa(k, onde + fim * 0.42, onde + fim * 0.86); passo = vai - volta
    peso = passa(k, onde * 0.42, onde * 1.02) - passa(k, onde + fim * 0.30, onde + fim * 0.95)
    arma = np.sin(np.pi * np.clip(k / (onde * 0.80), 0, 1)) ** 2
    ang = tronco_de(b, T, Q) if m.get("angulos") is None else m["angulos"]
    ang = np.stack([macio(ang[:, i], m["tronco"][i]) for i in range(3)], 1) + peso[:, None] * np.array(m["soma"], float)
    alvo, giro = {}, {}
    for l, s in LADOS:
        a, g = p0[l]; A = np.tile(a, (n, 1)); A[:, 0] += s * m["abre"] * e * passo; g = np.tile(g, (n, 1, 1))
        if l == frente:
            alto = min(0.09, 0.02 + 0.22 * m["passo"]) * e; A[:, 2] += m["passo"] * e * passo
            A[:, 1] += alto * (np.sin(np.pi * vai) + 0.7 * np.sin(np.pi * volta)) * (passo > 0) * (m["passo"] > 0.02)
        else: g = sobe_pe(b, l, g, m["pe"] * (peso * 0.9 + 0.25 * passo * (1 - peso)))
        alvo[l], giro[l] = A, g
    Tp = np.tile(tp, (n, 1)); Tp[:, 2] += (m["frente"] * peso - m["recuo"] * arma) * e; Tp[:, 1] -= (m["desce"] * peso + 0.035 * arma) * e
    _, G = mundos(b, tp[None], qp[None]); h0 = angulos(do_osso(b, G, "Hips"))[0]; entra = passa(k, -0.05, onde * 0.25) - passa(k, onde + fim * 0.42, 1.0)
    h = np.tile(h0, (n, 1)); h[:, 0] += np.clip((ang[:, 0] - ang[-1, 0]) * m["gira"], -38, 38); h[:, 1] += 6 * peso
    if n > 8: h = gauss(h, 1.2); h[-1] = h0
    Qp = np.tile(qp, (n, 1, 1)); pai = b.pai[b.no["Hips"]]; _, G0 = b.mundo(*b.repouso()); base = G0[pai] if pai >= 0 else np.eye(3)
    Qp[:, b.no["Hips"]] = R.from_matrix(base.T @ dos_angulos(h) @ G0[b.no["Hips"]]).as_quat()
    Tp, Qp = pernas(b, Tp, segue(Qp), alvo, giro)
    # Na volta o tronco já chega na postura parada: o fim não muda.
    return monta(b, Q, Tp, Qp, ang)


def salto(b, T, Q, k, onde, parado, tronco=(60, 36, 14)):
    """Quem sobe é o jogo (0,92 do preparo): aqui ele empurra o chão, encolhe as pernas e cai firme."""
    n = len(k); tp, qp = parado; p0 = pes(b, tp, qp); s = k / (onde * 0.92); f = 1 - onde
    ang = tronco_de(b, T, Q); ang = np.stack([macio(ang[:, i], tronco[i]) for i in range(3)], 1)
    ar = passa(s, 0.04, 0.34) - passa(s, 0.62, 0.98); caiu = passa(s, 0.45, 0.95); volta = passa(k, onde + f * 0.40, onde + f * 0.85)
    alvo, giro = {}, {}
    for l, lado in LADOS:
        a, g = p0[l]; frente = l == "Left"; A = np.tile(a, (n, 1)); pousa = np.array([lado * 0.05, 0, 0.16 if frente else -0.06])
        A += pousa * (caiu - volta)[:, None]; A[:, 1] += ar * (0.40 if frente else 0.27); A[:, 2] += ar * (-0.02 if frente else -0.26)
        A[:, 1] += 0.05 * np.sin(np.pi * volta) * (frente and 1 or 0)
        peso = passa(k, onde * 0.93, onde + 0.05) - passa(k, onde + f * 0.3, onde + f * 0.8)
        g = sobe_pe(b, l, np.tile(g, (n, 1, 1)), ar * (28 if frente else 50) + (0 if frente else 26 * peso) + 30 * passa(-s, -0.16, 0.0)); alvo[l], giro[l] = A, g
    Tp = np.tile(tp, (n, 1)); peso = passa(k, onde * 0.90, onde + 0.05) - passa(k, onde + f * 0.22, onde + f * 0.85)
    Tp[:, 1] += -0.14 * (1 - passa(s, 0.0, 0.22)) - 0.05 * ar - 0.25 * peso; Tp[:, 2] += 0.10 * peso
    _, G = mundos(b, tp[None], qp[None]); h0 = angulos(do_osso(b, G, "Hips"))[0]; h = np.tile(h0, (n, 1)); h[:, 0] += np.clip((ang[:, 0] - ang[-1, 0]) * 0.4, -30, 30); h[:, 1] += 8 * peso + 6 * ar
    h = gauss(h, 1.2); h[-1] = h0; _, G0 = b.mundo(*b.repouso()); pai = b.pai[b.no["Hips"]]; base = G0[pai] if pai >= 0 else np.eye(3); Qp = np.tile(qp, (n, 1, 1)); Qp[:, b.no["Hips"]] = R.from_matrix(base.T @ dos_angulos(h) @ G0[b.no["Hips"]]).as_quat()
    Tp, Qp = pernas(b, Tp, segue(Qp), alvo, giro); return monta(b, Q, Tp, Qp, ang)


def vivo(b, T, Q, forca=1.0, voltas=1):
    """Respiração e peso por cima de um laço parado: o peito enche, os ombros sobem, o corpo passa de um pé ao outro."""
    n = len(T); a = np.linspace(0, 2 * np.pi * voltas, n); lento = np.linspace(0, 2 * np.pi, n); T, Q = T.copy(), Q.copy(); P, G = mundos(b, T, Q)
    alvo = {l: P[:, b.no[l + "ToeBase"]].copy() for l, _ in LADOS}; giro = {l: G[:, b.no[l + "Foot"]] for l, _ in LADOS}
    T[:, 1] += forca * (0.011 * np.sin(a) - 0.012); T[:, 0] += forca * 0.016 * np.sin(lento + 0.9); T[:, 2] += forca * 0.008 * np.sin(lento + 2.2)
    _, G0 = b.mundo(*b.repouso()); no = b.no
    def torce(o, eixo, graus):
        """Gira o osso em volta de um eixo do mundo no repouso."""
        i = no[o]; e = G0[i].T @ np.array(eixo, float); Q[:, i] = (R.from_quat(Q[:, i]) * R.from_rotvec(np.radians(graus)[:, None] * e)).as_quat()
    x, z = (1.0, 0, 0), (0, 0, 1.0); enche = np.sin(a - 0.5)
    torce("Hips", z, forca * 0.8 * np.sin(lento + 0.9)); torce("Spine", z, -forca * 1.0 * np.sin(lento + 0.7)); torce("Spine", x, -forca * 0.9 * enche)
    torce("Spine1", x, -forca * 1.5 * enche); torce("Spine2", x, -forca * 1.4 * enche); torce("Neck", x, forca * 2.2 * np.sin(a - 0.9)); torce("Head", (0, 1.0, 0), forca * 1.8 * np.sin(lento + 2.6))
    for l, s in LADOS: torce(l + "Shoulder", z, s * forca * 2.0 * enche); torce(l + "Arm", z, s * forca * 1.6 * np.sin(a - 1.1)); torce(l + "ForeArm", x, -forca * 2.0 * np.sin(a - 1.4))
    return pernas(b, T, segue(Q), alvo, giro, True)


def joelhos(b, T, Q, minimo=0.27, voltas=5):
    """Ninguém arrasta o joelho: onde ele passa perto do chão a bacia sobe e o pé de trás chega mais perto."""
    no = b.no; T = T.copy(); P, G = mundos(b, T, Q); alvo = {l: P[:, no[l + "ToeBase"]].copy() for l, _ in LADOS}; giro = {l: G[:, no[l + "Foot"]].copy() for l, _ in LADOS}
    for _ in range(voltas):
        P, _ = mundos(b, T, Q); falta = {l: np.maximum(0, minimo - P[:, no[l + "Leg"], 1]) for l, _ in LADOS}; f = np.maximum(falta["Left"], falta["Right"])
        if f.max() < 0.01: break
        s = np.maximum(gauss(f, 2.0), f) if len(f) > 4 else f; T[:, 1] += 0.7 * s
        for l, _ in LADOS:
            g = np.maximum(gauss(falta[l], 2.5), falta[l]) if len(f) > 4 else falta[l]; d = T[:, [0, 2]] - alvo[l][:, [0, 2]]; alvo[l][:, [0, 2]] += d * np.clip(g * 0.9 / max(minimo / 0.27, 1), 0, 0.3)[:, None]
        T, Q = pernas(b, T, Q, alvo, giro)
    return T, Q
