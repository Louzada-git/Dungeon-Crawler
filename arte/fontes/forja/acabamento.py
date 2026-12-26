"""O que falta para a captura virar animação do jogo: ossos de pano e de torção
no esqueleto, pés que ficam onde pisam e o rosto virado para quem apanha.

Ossos novos (o jogo não precisa saber deles, as animações já os trazem prontos):
  LeftCape1..3, RightCape1..3            a capa, em duas tiras de três partes
  <lado>SkirtFront, SkirtSide, SkirtBack  a barra do gibão
  <lado>ForeArmTwist                     meio antebraço, reparte a torção do pulso
"""
import numpy as np
from scipy.spatial.transform import Rotation as R

from movimento import quadro, un

FPS = 30
LADOS = (("Left", 1), ("Right", -1))
CAPA = [f"{l}Cape{i}" for l, _ in LADOS for i in (1, 2, 3)]
BARRA = [f"{l}Skirt{p}" for l, _ in LADOS for p in ("Front", "Side", "Back")]
RODA = [("LeftSkirtFront", "LeftSkirtSide"), ("LeftSkirtSide", "LeftSkirtBack"), ("LeftSkirtBack", "RightSkirtBack"), ("RightSkirtBack", "RightSkirtSide"), ("RightSkirtSide", "RightSkirtFront"), ("RightSkirtFront", "LeftSkirtFront")]
TORCE = [f"{l}ForeArmTwist" for l, _ in LADOS]
NOVOS = CAPA + BARRA + TORCE
ABRE = (0.80, 0.64)                         # cosseno do quanto cada parte da capa pode abrir
ALTURAS = (1.345, 1.225, 1.110, 0.995)      # onde a capa dobra
EMENDA = 1.20                               # acima daqui a capa está costurada nas costas
CHAO = 0.02                                 # até onde o pano desce
BORDA = 0.835                               # até onde desce o gibão


def liso(a, b, x):
    x = np.clip((np.asarray(x, float) - a) / (b - a), 0, 1)
    return x * x * (3 - 2 * x)


# ============================================================== esqueleto

def lugares(b):
    """nome: (pai, lugar no repouso, ponta, para onde o pano olha)."""
    P, _ = b.mundo(*b.repouso()); meio = P[b.no["Hips"]][0]; q = {}
    for l, s in LADOS:
        x = lambda y: meio + s * (0.075 + (1.345 - y) * 0.06)
        z = lambda y: -0.175 if y > 1.3 else -0.192
        for i in range(3):
            y0, y1 = ALTURAS[i], ALTURAS[i + 1]
            q[f"{l}Cape{i + 1}"] = ("Spine2" if i == 0 else f"{l}Cape{i}", np.array([x(y0), y0, z(y0)]), np.array([x(y1), y1, z(y1)]), np.array([0, 0, -1.0]))
        for parte, ang in (("Front", 35), ("Side", 90), ("Back", 145)):
            a = np.radians(ang); fora = np.array([s * np.sin(a), 0, np.cos(a)]); c = np.array([meio, 0, 0.0])
            q[f"{l}Skirt{parte}"] = ("Hips", c + fora * [0.145, 0, 0.125] + [0, 0.985, 0], c + fora * [0.185, 0, 0.160] + [0, BORDA, 0], fora)
        f, m = P[b.no[l + "ForeArm"]], P[b.no[l + "Hand"]]
        q[l + "ForeArmTwist"] = (l + "ForeArm", f + (m - f) * 0.5, m, None)
    return q


def ossos_novos(b):
    """Acrescenta os ossos ao glb aberto e refaz os pesos da capa, da barra e dos antebraços."""
    g = b.glb.g; P, G = b.mundo(*b.repouso()); pele = b.pele(); skin = g["skins"][0]
    juntas = list(skin["joints"]); inv = pele[0]["inv"]
    M = np.eye(4); h = juntas[0]; M[:3, :3] = G[h]; M[:3, 3] = P[h]; M = M @ inv[0]     # da malha ao repouso
    no = dict(b.no); GG = {n: G[i] for n, i in no.items()}; PP = {n: P[i] for n, i in no.items()}; novas = list(inv)
    for n, (pai, onde, _, _) in lugares(b).items():
        GG[n] = GG[pai] if n in TORCE else np.eye(3); PP[n] = onde
        no[n] = len(g["nodes"])
        g["nodes"].append({"name": "mixamorig_" + n, "translation": (GG[pai].T @ (onde - PP[pai])).tolist(), "rotation": R.from_matrix(GG[pai].T @ GG[n]).as_quat().tolist()})
        g["nodes"][no[pai]].setdefault("children", []).append(no[n])
        m = np.eye(4); m[:3, :3] = GG[n]; m[:3, 3] = onde
        juntas.append(no[n]); novas.append(np.linalg.inv(m) @ M)
    skin["joints"] = juntas
    skin["inverseBindMatrices"] = b.glb.leitor(np.array(novas).transpose(0, 2, 1).reshape(-1, 16).astype(np.float32), "MAT4", 5126)
    J = {b.nome[j] if j < len(b.nome) else "": k for k, j in enumerate(juntas)}
    J.update({n: juntas.index(no[n]) for n in NOVOS})
    for pr, p in zip(g["meshes"][0]["primitives"], pele):
        v = p["v"] @ M[:3, :3].T + M[:3, 3]
        w = np.zeros((len(v), len(juntas)))
        for k in range(4): np.add.at(w, (np.arange(len(v)), p["ji"][:, k]), p["w"][:, k])
        if p is pele[0]:
            w = pesos_capa(b, p, v, w, J, PP); w = pesos_barra(p, v, w, J, PP)
        for l, _ in LADOS:              # a segunda metade do antebraço gira com a mão
            a, z = PP[l + "ForeArm"], PP[l + "Hand"]; t = (v - a) @ (z - a) / ((z - a) @ (z - a))
            passa = w[:, J[l + "ForeArm"]] * liso(0.15, 0.85, t); w[:, J[l + "ForeArm"]] -= passa; w[:, J[l + "ForeArmTwist"]] += passa
        top = np.argsort(-w, 1)[:, :4]; pw = np.take_along_axis(w, top, 1); pw /= pw.sum(1, keepdims=True)
        pr["attributes"]["JOINTS_0"] = b.glb.leitor(top.astype(np.uint16), "VEC4", 5123)
        pr["attributes"]["WEIGHTS_0"] = b.glb.leitor(pw.astype(np.float32), "VEC4", 5126)


def pesos_capa(b, p, v, w, J, PP):
    f = p["f"]; meio = PP["Hips"][0]
    _, u = np.unique(v.round(4), axis=0, return_inverse=True); u = u.ravel(); n = u.max() + 1
    pos = np.zeros((n, 3)); pos[u] = v; f = u[f]
    e = np.concatenate([f[:, [0, 1]], f[:, [1, 2]], f[:, [2, 0]]]); e = np.concatenate([e, e[:, ::-1]])
    # Abaixo da emenda o pano é um pedaço solto da malha: o que fica mais para trás.
    baixo = pos[:, 1] < EMENDA; solto = np.full(n, -1); grupo = 0
    viz = [[] for _ in range(n)]
    for a, z in e:
        if baixo[a] and baixo[z]: viz[a].append(z)
    for a in np.where(baixo)[0]:
        if solto[a] >= 0: continue
        fila = [a]; solto[a] = grupo
        while fila:
            for z in viz[fila.pop()]:
                if solto[z] < 0: solto[z] = grupo; fila.append(z)
        grupo += 1
    capa = [q for q in range(grupo) if (solto == q).sum() > 40 and pos[solto == q][:, 2].max() < -0.12]
    dentro = np.isin(solto, capa)
    # Da emenda para cima a força do pano some aos poucos pela malha, sem rasgar.
    livre = ~baixo & (pos[:, 1] < 1.38) & (pos[:, 2] < -0.125); k = dentro.astype(float)
    conta = np.maximum(np.bincount(e[:, 0], minlength=n), 1)
    for _ in range(400): k = np.where(livre, np.bincount(e[:, 0], k[e[:, 1]], n) / conta, k)
    k = np.clip(k, 0, 1)[u]
    print(f"  capa: {int(dentro.sum())} pontos soltos, {int((livre & (np.bincount(u, k, n) > 0.01)).sum())} na emenda")
    lado = liso(-0.10, 0.10, v[:, 0] - meio)
    parte = np.stack([1 - liso(1.255, 1.190, v[:, 1]), liso(1.255, 1.190, v[:, 1]) - liso(1.145, 1.075, v[:, 1]), liso(1.145, 1.075, v[:, 1])], 1)
    w = w * (1 - k[:, None])
    for l, q in (("Left", lado), ("Right", 1 - lado)):
        for i in range(3): w[:, J[f"{l}Cape{i + 1}"]] += k * q * parte[:, i]
    return w


def pesos_barra(p, v, w, J, PP):
    """A barra é o que heroi.py soltou da bacia para as coxas: dá para reconhecer pela conta dos pesos."""
    _, u = np.unique(v.round(4), axis=0, return_inverse=True); u = u.ravel(); n = u.max() + 1; conta = np.bincount(u, minlength=n)
    pos = np.zeros((n, 3)); pos[u] = v; W = np.zeros((n, w.shape[1])); np.add.at(W, u, w); W /= conta[:, None]
    f = u[p["f"]]; e = np.concatenate([f[:, [0, 1]], f[:, [1, 2]], f[:, [2, 0]]]); e = np.concatenate([e, e[:, ::-1]]); e = e[e[:, 0] != e[:, 1]]
    q = PP["Hips"]; k = np.clip((q[1] - 0.01 - pos[:, 1]) / 0.20, 0, 1) * 0.72; lado = np.clip(pos[:, 0] / 0.07 * 0.5 + 0.5, 0, 1)
    certo = np.zeros_like(W); certo[:, J["Hips"]] = 1 - k; certo[:, J["LeftUpLeg"]] = k * lado; certo[:, J["RightUpLeg"]] = k * (1 - lado)
    pano = (np.abs(certo - W).max(1) < 0.05) & (k > 0.001)
    # Um ponto cercado de pano é pano também; sem isto a barra abre em bicos.
    viz = np.maximum(np.bincount(e[:, 0], minlength=n), 1); raio = np.hypot((pos[:, 0] - q[0]) / 1.1, pos[:, 2])
    for _ in range(3): pano |= (np.bincount(e[:, 0], pano[e[:, 1]].astype(float), n) / viz > 0.5) & (pos[:, 1] > BORDA - 0.03) & (raio > 0.10)
    solta = pano * liso(0.990, 0.880, pos[:, 1]) * liso(0.05, 0.12, raio)
    ang = np.degrees(np.arctan2(pos[:, 0] - q[0], pos[:, 2])); nomes = {35: "LeftSkirtFront", 90: "LeftSkirtSide", 145: "LeftSkirtBack", -145: "RightSkirtBack", -90: "RightSkirtSide", -35: "RightSkirtFront"}
    # O avesso, no meio das pernas, continua com a bacia e as coxas.
    novo = W.copy(); novo[pano] = certo[pano] * (1 - solta[pano, None]); novo[pano, J["Hips"]] = 1 - solta[pano]
    dentro = pano & (raio < 0.12); t = liso(0.12, 0.05, raio)[:, None]; novo[dentro] = (novo * (1 - t) + certo * t)[dentro]
    voltas = np.array(sorted(nomes)); m = len(voltas)
    for i in range(m):
        a, z = voltas[i], voltas[(i + 1) % m]; vao = (z - a) % 360; t = ((ang - a) % 360) / vao; d = t < 1
        novo[:, J[nomes[a]]] += d * solta * (1 - t); novo[:, J[nomes[z]]] += d * solta * t
    novo /= novo.sum(1, keepdims=True)
    # Alisa pela malha: vizinhos andam quase juntos.
    perto = (pos[:, 1] > 0.80) & (pos[:, 1] < 0.985)
    for _ in range(4):
        media = np.stack([np.bincount(e[:, 0], novo[e[:, 1], c], n) for c in range(w.shape[1])], 1) / viz[:, None]
        novo = np.where(perto[:, None], novo * 0.5 + media * 0.5, novo)
    print(f"  barra: {int(pano.sum())} pontos")
    return np.where(perto[u, None] | pano[u, None], novo[u], w)


# ==================================================================== pés

def mundos(b, T, Q):
    out = []; t0, _ = b.repouso()
    for t, q in zip(T, Q):
        t0[b.no["Hips"]] = t; out.append(b.mundo(t0, q))
    return np.array([p for p, _ in out]), np.array([g for _, g in out])


def gauss(x, s, volta=False):
    """Alisa no tempo; `volta` para o que repete (último quadro igual ao primeiro)."""
    if volta:
        y = x[:-1]; n = len(y); d = np.abs(np.arange(n)[:, None] - np.arange(n)[None]); d = np.minimum(d, n - d)
        k = np.exp(-0.5 * (d / s) ** 2); y = np.tensordot(k / k.sum(1, keepdims=True), y, 1); return np.concatenate([y, y[:1]])
    d = np.arange(len(x)); k = np.exp(-0.5 * ((d[:, None] - d[None]) / s) ** 2)
    return np.tensordot(k / k.sum(1, keepdims=True), x, 1)


def pernas(b, T, Q, alvo, giro, repete=False):
    """Põe a ponta de cada pé em `alvo[lado]` com o pé no giro dado; a bacia desce se a perna não chega.
    O joelho dobra para onde o pé aponta, puxado para onde a captura o tinha."""
    no = b.no; T = T.copy(); Q = Q.copy(); T0, Q0 = b.repouso(); P0, G0 = b.mundo(T0, Q0); P, G = mundos(b, T, Q); n = len(T)
    torn = {l: alvo[l] - np.einsum("tij,j->ti", giro[l], T0[no[l + "ToeBase"]]) for l, _ in LADOS}
    # O calcanhar nunca entra no chão.
    for l, _ in LADOS:
        calc = np.array([0, 0, -0.05]) + P0[no[l + "Foot"]] * [1, 0, 1] - P0[no[l + "Foot"]]
        fundo = (torn[l] + np.einsum("tij,j->ti", giro[l] @ G0[no[l + "Foot"]].T, calc))[:, 1]; torn[l][:, 1] += np.maximum(0, -fundo)
    desce = np.zeros(n)
    for l, _ in LADOS:
        L = (np.linalg.norm(T0[no[l + "Leg"]]) + np.linalg.norm(T0[no[l + "Foot"]])) * 0.985
        d = P[:, no[l + "UpLeg"]] - torn[l]; plano = np.minimum(np.hypot(d[:, 0], d[:, 2]), L * 0.97)
        desce = np.maximum(desce, d[:, 1] - np.sqrt(L * L - plano ** 2))
    desce = np.clip(desce, 0, 0.30)
    if n > 4: desce = np.maximum(gauss(desce, 1.6, repete), desce * 0.85)
    T[:, 1] -= desce; P[:, :, 1] -= desce[:, None]
    N = lambda v: v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-9)
    Qd = lambda d, k: np.stack([N(d), N(k - N(d) * np.sum(k * N(d), -1, keepdims=True)), np.cross(N(d), N(k - N(d) * np.sum(k * N(d), -1, keepdims=True)))], -1)
    for l, _ in LADOS:
        a, m, f, t = (no[l + x] for x in ("UpLeg", "Leg", "Foot", "ToeBase")); l1, l2 = np.linalg.norm(T0[m]), np.linalg.norm(T0[f]); pai = b.pai[a]
        o = P[:, a]; d = torn[l] - o; k = np.clip(np.linalg.norm(d, axis=1), abs(l1 - l2) + 0.05, (l1 + l2) * 0.995)[:, None]; u = N(d)
        lado = np.einsum("tij,j->ti", giro[l] @ G0[f].T, np.array([1.0, 0, 0])); frente = N(np.cross(u, lado))
        # Para onde o joelho da captura apontava; perna quase reta não diz nada.
        ve = N(P[:, f] - o); j = P[:, m] - o; j = j - ve * np.sum(j * ve, 1, keepdims=True); forca = np.clip(np.linalg.norm(j, axis=1, keepdims=True) / 0.12, 0, 1)
        p = N(j) * forca * 0.9 + frente
        if n > 4: p = gauss(p, 1.3, repete)
        p = N(p - u * np.sum(p * u, 1, keepdims=True)); eixo = np.cross(frente, p); ang = np.arctan2(np.sum(eixo * u, 1), np.sum(frente * p, 1)); ang = np.clip(ang, -0.6, 0.6)
        p = frente * np.cos(ang)[:, None] + np.cross(u, frente) * np.sin(ang)[:, None]
        al = (l1 * l1 - l2 * l2 + k * k) / (2 * k); E = o + u * al + p * np.sqrt(np.maximum(0, l1 * l1 - al * al)); F = o + u * k; nor = np.cross(p, u)
        d1, d2 = P0[m] - P0[a], P0[f] - P0[m]; Z = np.array([0, 0, 1.0])
        Ga = Qd(E - o, nor) @ Qd(d1, np.cross(Z, N(d1))).T @ G0[a]; Gm = Qd(F - E, nor) @ Qd(d2, np.cross(Z, N(d2))).T @ G0[m]
        # Os dedos ficam rente ao chão quando o calcanhar sobe.
        Gt = giro[l] @ R.from_quat(Q0[t]).as_matrix(); D = np.einsum("tij,j->ti", Gt @ G0[t].T, Z); baixo = np.clip(1 - (alvo[l][:, 1] - P0[t][1]) / 0.06, 0, 1) * (D[:, 1] < 0)
        reto = np.stack([D[:, 0], D[:, 1] * (1 - baixo), D[:, 2]], 1); ex = np.cross(N(D), N(reto)); se = np.linalg.norm(ex, axis=1, keepdims=True); an = np.arctan2(se[:, 0], np.sum(N(D) * N(reto), 1))
        Gt = R.from_rotvec(ex / np.maximum(se, 1e-9) * np.minimum(an, 1.1)[:, None]).as_matrix() @ Gt
        cola = lambda A, B: R.from_matrix(np.swapaxes(A, 1, 2) @ B).as_quat()
        Q[:, a] = cola(G[:, pai], Ga); Q[:, m] = cola(Ga, Gm); Q[:, f] = cola(Gm, giro[l]); Q[:, t] = cola(giro[l], Gt)
    for i in range(1, n):
        s = np.sum(Q[i] * Q[i - 1], 1) < 0; Q[i][s] *= -1
    return T, Q


def anda(b, T, Q, v, alto=0.0):
    """Laço de andar: o pé no chão recua exatamente na velocidade do jogo (v, m/s). `alto`: quanto o pé no ar sobe a mais."""
    no = b.no; P, G = mundos(b, T, Q); P0, _ = b.mundo(*b.repouso()); n = len(T) - 1; alvo, giro = {}, {}
    for l, _ in LADOS:
        p = P[:, no[l + "ToeBase"]].copy(); vel = np.gradient(p[:, 2]) * FPS
        chao = (p[:-1, 1] < p[:, 1].min() + 0.045) & (vel[:-1] < 0)
        ini = max(range(n), key=lambda i: sum(all(chao[(i + k) % n] for k in range(j + 1)) for j in range(n)))
        dura = next((j for j in range(n) if not chao[(ini + j) % n]), n); ap = [(ini + j) % n for j in range(dura)]
        z = p[ap, 2]; x = p[ap, 0].mean(); t = (np.arange(dura) - (dura - 1) / 2) / FPS
        falta = np.zeros((n, 3)); certo = np.stack([np.full(dura, x), np.full(dura, P0[no[l + "ToeBase"]][1]), z.mean() - v * t], 1)
        falta[ap] = certo - p[ap]
        ar = n - dura                       # no ar a correção passa de uma pisada à outra
        for j in range(ar):
            k = (j + 1) / (ar + 1); s = k * k * (3 - 2 * k); falta[(ini + dura + j) % n] = falta[ap[-1]] * (1 - s) + falta[ap[0]] * s + [0, alto * np.sin(np.pi * k), 0]
        a = p[:-1] + falta; a[:, 1] = np.maximum(a[:, 1], P0[no[l + "ToeBase"]][1])
        alvo[l] = np.concatenate([a, a[:1]]); giro[l] = G[:, no[l + "Foot"]]
    return pernas(b, T, Q, alvo, giro, True)


def pisadas(p, base, impacto):
    """Trechos em que o pé troca de lugar: [(começo, fim)] em quadros."""
    n = len(p); d = np.zeros(n); d[1:] = np.linalg.norm(np.diff(p[:, [0, 2]], axis=0), axis=1) * FPS; d = gauss(d, 1.0)
    move = (d > 0.40) | (p[:, 1] > base + 0.06); s = []; i = 0
    while i < n:
        if move[i]:
            j = i
            while j + 1 < n and move[j + 1]: j += 1
            s.append([max(0, i - 1), min(n - 1, j + 1)]); i = j
        i += 1
    junta = []
    for a, z in s:
        if junta and a - junta[-1][1] < 3: junta[-1][1] = z
        else: junta.append([a, z])
    return [(a, z) for a, z in junta if np.linalg.norm((p[z] - p[a])[[0, 2]]) > 0.03 or p[a:z + 1, 1].max() > base + 0.06]


def planta(b, T, Q, onde=0.42):
    """Golpe: cada pé fica parado onde pisa e, para trocar de lugar, dá um passo."""
    no = b.no; P, G = mundos(b, T, Q); P0, _ = b.mundo(*b.repouso()); n = len(T); imp = int(onde * (n - 1)); alvo, giro = {}, {}
    passos = {l: pisadas(P[:, no[l + "ToeBase"]], P0[no[l + "ToeBase"]][1], imp) for l, _ in LADOS}
    novos = {l: [list(s) for s in v] for l, v in passos.items()}
    # Os dois pés nunca trocam de lugar juntos: vai um, depois o outro.
    anda = lambda l, k: np.linalg.norm((P[passos[l][k][1], no[l + "ToeBase"]] - P[passos[l][k][0], no[l + "ToeBase"]])[[0, 2]])
    for ka, a in enumerate(novos["Left"]):
        for kc, c in enumerate(novos["Right"]):
            junto = min(a[1], c[1]) - max(a[0], c[0])
            if junto <= max(2, 0.25 * min(a[1] - a[0], c[1] - c[0])): continue
            i, f = min(a[0], c[0]), max(a[1], c[1])
            um, dois = (a, c) if a[0] < c[0] - 2 or (abs(a[0] - c[0]) <= 2 and anda("Left", ka) > anda("Right", kc)) else (c, a)
            meio = i + (f - i) * 0.52
            if f - i >= 8: um[0], um[1], dois[0], dois[1] = i, int(meio + 1), int(meio - 1), f
    for l, _ in LADOS:
        i0 = no[l + "ToeBase"]; base = P0[i0][1]; p = P[:, i0]; g = G[:, no[l + "Foot"]]; A = p.copy(); W = np.arange(n, dtype=float)
        marcos = [0]
        for s in passos[l]: marcos += list(s)
        marcos.append(n - 1); novo = [0]
        for s in novos[l]: novo += list(s)
        novo.append(n - 1)
        fica = [p[marcos[2 * k]:marcos[2 * k + 1] + 1].mean(0) for k in range(len(marcos) // 2)]
        for k in range(len(fica)):
            a, z = novo[2 * k], novo[2 * k + 1]; A[a:z + 1] = fica[k]; A[a:z + 1, 1] = np.minimum(base, 1.0)
            W[a:z + 1] = np.clip(np.arange(a, z + 1), marcos[2 * k], marcos[2 * k + 1])
        for k, (a, z) in enumerate(novos[l]):
            va, vz = passos[l][k]; q = np.arange(a, z + 1); s = (q - a) / max(1, z - a); W[a:z + 1] = va + s * (vz - va)
            m = s ** 3 * (10 - 15 * s + 6 * s * s); d = np.linalg.norm((fica[k + 1] - fica[k])[[0, 2]])
            A[a:z + 1] = fica[k] + (fica[k + 1] - fica[k]) * m[:, None]
            alto = np.interp(W[a:z + 1], np.arange(n), p[:, 1]) - base
            A[a:z + 1, 1] = base + np.maximum(np.sin(np.pi * s) * min(0.10, 0.02 + 0.16 * d), alto * np.sin(np.pi * s) ** 0.5)
        alvo[l] = A; r = R.from_matrix(g); i = np.clip(np.floor(W).astype(int), 0, n - 2); f = W - i
        giro[l] = (r[i] * R.from_rotvec((r[i].inv() * r[i + 1]).as_rotvec() * f[:, None])).as_matrix()
    # Quem golpeia não voa: o pé mais baixo encosta.
    ar = np.minimum(alvo["Left"][:, 1] - P0[no["LeftToeBase"]][1], alvo["Right"][:, 1] - P0[no["RightToeBase"]][1])
    for l, _ in LADOS: alvo[l][:, 1] -= ar
    return pernas(b, T, Q, alvo, giro)


def aterra(b, T, Q):
    """Quem salta agachado não começa enterrado: joelhos e pés sobem até o chão."""
    no = b.no; P, G = mundos(b, T, Q); P0, _ = b.mundo(*b.repouso()); T = T.copy()
    fundo = np.min([P[:, no[l + "Leg"], 1] - 0.065 for l, _ in LADOS] + [P[:, no[l + "ToeBase"], 1] - P0[no[l + "ToeBase"]][1] for l, _ in LADOS] + [P[:, no[l + "Foot"], 1] - 0.05 for l, _ in LADOS], 0)
    falta = np.maximum(0, -fundo); T[:, 1] += np.maximum(gauss(falta, 1.5), falta)
    P, G = mundos(b, T, Q)
    return pernas(b, T, Q, {l: np.maximum(P[:, no[l + "ToeBase"]], [-9, P0[no[l + "ToeBase"]][1], -9]) for l, _ in LADOS}, {l: G[:, no[l + "Foot"]] for l, _ in LADOS})


def respira(b, t, q, segundos=2.0):
    """Uma pose parada vira um laço vivo: o peito enche, o peso sobe e desce, os pés ficam."""
    n = int(segundos * FPS) + 1; a = np.linspace(0, 2 * np.pi, n); T, Q = np.tile(t, (n, 1)), np.tile(q, (n, 1, 1)); P, G = mundos(b, T, Q)
    alvo = {l: P[:, b.no[l + "ToeBase"]] for l, _ in LADOS}; giro = {l: G[:, b.no[l + "Foot"]] for l, _ in LADOS}
    T[:, 1] += 0.008 * np.sin(a) - 0.010; T[:, 0] += 0.006 * np.sin(a + 1.2)
    for o, g in (("Spine", 0.6), ("Spine1", 0.9), ("Spine2", 0.9), ("Neck", -1.2), ("LeftArm", 1.6), ("RightArm", 1.6)):
        i = b.no[o]; eixo = R.from_quat(Q[:, i]); Q[:, i] = (eixo * R.from_rotvec(np.array([-np.radians(g), 0, 0]) * np.sin(a - 0.4)[:, None])).as_quat()
    return pernas(b, T, Q, alvo, giro, True)


def desliza(b, T, Q):
    """Quantos metros o pior pé anda encostado no chão (para conferir)."""
    P, _ = mundos(b, T, Q); pior = 0
    for l, _ in LADOS:
        t = P[:, b.no[l + "ToeBase"]]; c = (t[1:, 1] < 0.03) & (t[:-1, 1] < 0.03); pior = max(pior, (np.linalg.norm(np.diff(t[:, [0, 2]], axis=0), axis=1) * c).sum())
    return pior


# ================================================================== rosto

def olha(b, T, Q, quanto=0.65, baixo=-24, alto=12):
    """O corpo gira com o golpe, o rosto continua no inimigo."""
    no = b.no; Q = Q.copy(); _, G = mundos(b, T, Q); _, G0 = b.mundo(*b.repouso()); n = len(T)
    dir_ = lambda o: np.einsum("tij,j->ti", G[:, no[o]] @ G0[no[o]].T, np.array([0, 0, 1.0]))
    peito = np.degrees(np.arctan2(*dir_("Spine2")[:, [0, 2]].T)); d = dir_("Head"); incl = np.degrees(np.arcsin(np.clip(d[:, 1], -1, 1)))
    cab = np.degrees(np.arctan2(d[:, 0], d[:, 2])); cab = peito + (cab - peito + 180) % 360 - 180
    quer = np.clip(cab * (1 - quanto), peito - 62, peito + 62); quer = np.clip(quer, -75, 75); sobe = np.clip(incl, baixo, alto)
    if n > 4: quer, sobe = gauss(quer, 1.5), gauss(sobe, 1.5)
    topo = np.einsum("tij,j->ti", G[:, no["Head"]] @ G0[no["Head"]].T, np.array([0, 1.0, 0]))
    ca, sa, ce, se = np.cos(np.radians(quer)), np.sin(np.radians(quer)), np.cos(np.radians(sobe)), np.sin(np.radians(sobe)); alvo = np.stack([sa * ce, se, ca * ce], 1)
    for i in range(n):
        # A cabeça inteira olha para o alvo e guarda metade do tombo que tinha.
        cima = topo[i] * 0.5 + np.array([0, 1.0, 0]); novo = quadro(alvo[i], cima) @ quadro(np.array([0, 0, 1.0]), np.array([0, 1.0, 0])).T @ G0[no["Head"]]
        pai = G[i, b.pai[no["Neck"]]]; velho = G[i, no["Neck"]]; ro = (R.from_matrix(novo @ G0[no["Head"]].T) * R.from_matrix(pai @ G0[b.pai[no["Neck"]]].T).inv()).as_rotvec()
        nk = R.from_rotvec(ro * 0.5).as_matrix() @ pai @ G0[b.pai[no["Neck"]]].T @ G0[no["Neck"]]
        Q[i, no["Neck"]] = R.from_matrix(pai.T @ nk).as_quat(); Q[i, no["Head"]] = R.from_matrix(nk.T @ novo).as_quat()
    for i in range(1, len(Q)):
        s = np.sum(Q[i] * Q[i - 1], 1) < 0; Q[i][s] *= -1
    return Q


def debruca(b, T, Q, graus, frente=0.0, desce=0.0):
    """O tronco vai para a frente com o golpe (graus por quadro), os pés e o rosto ficam onde estão
    e os braços apontam para onde apontavam."""
    no = b.no; P, G = mundos(b, T, Q); T = T + np.outer(graus / max(1e-6, np.abs(graus).max()), [0, -desce, frente]); Q = Q.copy(); Gn = G.copy()
    for o, k in (("Spine", 0.4), ("Spine1", 0.7), ("Spine2", 1.0), ("Neck", 0.5), ("LeftShoulder", 1.0), ("RightShoulder", 1.0)):
        Gn[:, no[o]] = R.from_rotvec(np.outer(np.radians(graus * k), [1.0, 0, 0])).as_matrix() @ G[:, no[o]]
    for o in ("Spine", "Spine1", "Spine2", "Neck", "Head", "LeftShoulder", "RightShoulder", "LeftArm", "RightArm"):
        i = no[o]; Q[:, i] = R.from_matrix(np.swapaxes(Gn[:, b.pai[i]], 1, 2) @ Gn[:, i]).as_quat()
    for i in range(1, len(Q)):
        s = np.sum(Q[i] * Q[i - 1], 1) < 0; Q[i][s] *= -1
    return pernas(b, T, Q, {l: P[:, no[l + "ToeBase"]].copy() for l, _ in LADOS}, {l: G[:, no[l + "Foot"]] for l, _ in LADOS})


def outras_pernas(b, T, Q, Tp, Qp):
    """O tronco de uma captura sobre as pernas de outra; a coluna reparte a diferença."""
    no = b.no; _, G = mundos(b, T, Q); _, Gp = mundos(b, Tp, Qp); _, G0 = b.mundo(*b.repouso()); Q = Q.copy(); n = len(T)
    H = R.from_matrix(Gp[:, no["Hips"]] @ G0[no["Hips"]].T); C = R.from_matrix(G[:, no["Spine2"]] @ G0[no["Spine2"]].T); dif = (H.inv() * C).as_rotvec(); pai = Gp[:, no["Hips"]]
    for o in ["Hips"] + [l + x for l, _ in LADOS for x in ("UpLeg", "Leg", "Foot", "ToeBase")]: Q[:, no[o]] = Qp[:, no[o]]
    for o, k in (("Spine", 0.33), ("Spine1", 0.67), ("Spine2", 1.0)):
        g = (H * R.from_rotvec(dif * k)).as_matrix() @ G0[no[o]]; Q[:, no[o]] = R.from_matrix(np.swapaxes(pai, 1, 2) @ g).as_quat(); pai = g
    for i in range(1, n):
        s = np.sum(Q[i] * Q[i - 1], 1) < 0; Q[i][s] *= -1
    return Tp.copy(), Q


def fino(x, T, Q, repete=False, vezes=2):
    """Mais quadros por segundo por curva, e não por reta: o golpe rápido não fica quebrado."""
    from scipy.interpolate import CubicSpline
    n = len(x); y = np.linspace(x[0], x[-1], (n - 1) * vezes + 1)
    if n < 4: return x, T, Q
    if repete:
        T = T.copy(); Q = Q.copy(); T[-1] = T[0]; s = np.sum(Q[-1] * Q[0], 1) < 0; Q[-1] = Q[0]; Q[-1][s] *= -1
        d = x[-1] - x[0]; k = min(6, n - 2); xs = np.concatenate([x[-1 - k:-1] - d, x, x[1:k + 1] + d]); junta = lambda A: np.concatenate([A[-1 - k:-1], A, A[1:k + 1]])
        T, Q = junta(T), junta(Q); x = xs
        for i in range(1, len(Q)):
            s = np.sum(Q[i] * Q[i - 1], 1) < 0; Q[i][s] *= -1
    To = CubicSpline(x, T)(y); Qo = CubicSpline(x, Q)(y); return y, To, Qo / np.linalg.norm(Qo, axis=2, keepdims=True)


# =================================================================== pano

def torcao(b, Q):
    T0, Q0 = b.repouso()
    for l, _ in LADOS:
        m = b.no[l + "Hand"]; e = un(T0[m]); D = (R.from_quat(Q[:, m]) * R.from_quat(Q0[m]).inv()).as_quat()
        a = 2 * np.arctan2(D[:, :3] @ e, D[:, 3]); a = np.unwrap((a + np.pi) % (2 * np.pi) - np.pi)
        Q[:, b.no[l + "ForeArmTwist"]] = R.from_rotvec(np.clip(a, -2.4, 2.4)[:, None] * 0.6 * e).as_quat()


def pano(b, T, Q, repete=False, vento=0.0, dt=1 / FPS):
    """Capa e barra: pontos com peso, presos por cima, que batem no corpo e nas coxas."""
    no = b.no; q = lugares(b); P, G = mundos(b, T, Q); P0, G0 = b.mundo(*b.repouso()); n = len(T)
    giro = lambda o: G[:, no[o]] @ G0[no[o]].T
    no_corpo = lambda o, p: P[:, no[o]] + np.einsum("tij,j->ti", giro(o), p - P0[no[o]])
    nomes = CAPA + BARRA; k = len(nomes)
    ancora = np.zeros((n, k, 3)); reto = np.zeros((n, k, 3)); dono = []
    for j, m in enumerate(nomes):
        o = {"1": "Spine2", "2": "Spine1", "3": "Spine"}.get(m[-1], "Hips"); dono.append(o)
        ancora[:, j] = no_corpo(q[m][0] if "Skirt" in m else "Spine2", q[m][1]); reto[:, j] = np.einsum("tij,j->ti", giro("Spine2" if "Cape" in m else "Hips"), q[m][2] - q[m][1])
    comp = np.array([np.linalg.norm(q[m][2] - q[m][1]) for m in nomes]); capa = np.array(["Cape" in m for m in nomes]); prende = np.array([m[-1] in "23" for m in nomes])
    Go = np.stack([giro(o) for o in dono], 1); Po = np.stack([P[:, no[o]] for o in dono], 1); P0o = np.array([P0[no[o]] for o in dono])
    ponta0 = np.array([q[m][2] for m in nomes]); fora = np.array([q[m][3] for m in nomes])
    coxas = [(P[:, no[l + "UpLeg"]], P[:, no[l + "Leg"]]) for l, _ in LADOS]
    voltas = 6 if repete else 1; espera = 0 if repete else 24; passos = 6; h = dt / passos
    ordem = [0] * espera + (list(range(n - 1)) * voltas + [n - 1] if repete else list(range(n)))
    x = ancora[0] + reto[0]; ant = x.copy(); saida = np.zeros((n, k, 3)); antes = np.zeros((n, k, 3))
    def em(A, i, j, t): return A[i] + (A[j] - A[i]) * t
    def topo(A):
        c = A.copy(); c[prende] = x[np.where(prende)[0] - 1]; return c
    feitos = 0
    for c, i in enumerate(ordem):
        if c >= len(ordem) - n: saida[i] = x - topo(ancora[i])
        if repete and len(ordem) - 2 * n < c < len(ordem) - n + 1: antes[c - len(ordem) + 2 * n - 1] = x - topo(ancora[i])
        if c + 1 == len(ordem): break
        j = ordem[c + 1]; de = i if j != 0 or i == 0 else 0
        for s in range(1, passos + 1):
            t = s / passos; A, r, go, po = em(ancora, de, j, t), em(reto, de, j, t), em(Go, de, j, t), em(Po, de, j, t)
            vel = (x - ant) / h; ar = np.array([0, 0.15 * vento, -vento]) * np.where(capa, 1.0, 0.45)[:, None]
            f = np.array([0, -9.8, 0]) + (ar - vel) * np.where(capa, 1.5, 5.0)[:, None]
            alvo = topo(A) + r; f = f + (alvo - x) * np.where(capa, 45.0, 130.0)[:, None]
            ant, x = x, x + np.clip(vel, -9, 9) * h + f * h * h
            for _ in range(3):
                for a, z in RODA:           # as abas são um pano só: vizinhas andam juntas
                    a, z = nomes.index(a), nomes.index(z); d = (x[z] - A[z] - r[z]) - (x[a] - A[a] - r[a]); x[a] += d * 0.12; x[z] -= d * 0.12
                # O corpo: o pano não fica mais para dentro do que na pose de repouso.
                loc = np.einsum("kji,kj->ki", go, x - po) + P0o; dentro = np.sum((ponta0 - loc) * fora, 1); dentro = np.maximum(0, dentro - np.where(capa, 0.0, 0.012))
                x = x + np.einsum("kij,kj->ki", go, fora * dentro[:, None])
                for a, z in coxas:
                    a, z = em(a, de, j, t), em(z, de, j, t); e = z - a; u = np.clip((x - a) @ e / (e @ e), 0, 1); d = x - (a + u[:, None] * e); m = np.linalg.norm(d, axis=1)
                    # Empurra para o lado de fora da barra, e não para o meio das pernas.
                    d = d + np.einsum("kij,kj->ki", go, fora) * 0.05; d /= np.linalg.norm(d, axis=1, keepdims=True)
                    x = x + d * np.where(capa, 0, np.maximum(0, 0.108 - m))[:, None]
                for w in range(k):              # de cima para baixo, para a tira não esticar
                    o = x[w - 1] if prende[w] else A[w]; d = un(x[w] - o); r0 = r[w] / comp[w]; c0 = d @ r0; lim = ABRE[int(prende[w])] if capa[w] else 0.35
                    if c0 < lim: d = r0 * lim + un(d - r0 * c0 + 1e-9) * np.sqrt(1 - lim * lim)
                    x[w] = o + d * comp[w]
                    if x[w, 1] < CHAO:      # o pano para no chão e se deita nele
                        x[w, 1] = CHAO; d = x[w] - o; y = np.clip(d[1], -comp[w], comp[w]); h = np.hypot(d[0], d[2]); x[w] = o + np.array([d[0], 0, d[2]]) * (np.sqrt(comp[w] ** 2 - y * y) / max(h, 1e-6)) + [0, y, 0]
    # Dos pontos para os giros.
    if repete:                              # o fim desta volta é o começo dela: passa de uma volta à anterior
        s = np.linspace(0, 1, n)[:, None, None]; saida = saida * (1 - s) + antes * s
    saida = gauss(saida, 0.7 * max(1, 1 / FPS / dt) ** 1.3, repete); feito = {}; Gm = {}
    for w, m in enumerate(nomes):
        pai = q[m][0]; Gp = Gm[pai] if pai in Gm else G[:, no[pai]]; base = giro("Spine2" if capa[w] else "Hips"); d0 = q[m][2] - q[m][1]; g = np.zeros((n, 3, 3))
        for i in range(n):
            d = saida[i, w]; r = base[i] @ d0; g[i] = R.align_vectors(un(d)[None], un(r)[None])[0].as_matrix() @ base[i]
        Gm[m] = g; Q[:, no[m]] = R.from_matrix(np.einsum("tji,tjk->tik", Gp, g)).as_quat()
    if repete: Q[-1] = Q[0]
    for i in range(1, n):
        s = np.sum(Q[i] * Q[i - 1], 1) < 0; Q[i][s] *= -1
    return Q
