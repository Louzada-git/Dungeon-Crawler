"""Esqueletos (Mixamo) e animações dos monstros, sem pele: base/<nome>.glb.
Os bichos de bichos.py andam, golpeiam e morrem com os do afogado; os de
originais.py, cada um com os seus. As animações do jogo vêm depois, de
monstros_mixamo.py: rode-o sempre que refizer um monstro.
"""
import numpy as np

from malha import RAIZ, Glb

BASE = RAIZ / "arte/fontes/forja/base"


def osso_curto(nome):
    return nome.replace("mixamorig_", "")


def esqueleto_vazio(nome="afogado"):
    """Um glb só com os ossos e as animações de base/<nome>.glb."""
    velho = Glb(BASE / (nome + ".glb"))
    novo = Glb()
    g = velho.g
    novo.g["nodes"] = [dict(n) for n in g["nodes"]]
    novo.g["scenes"] = g["scenes"]
    novo.g["scene"] = g.get("scene", 0)
    trocados = {}
    def copia(i):
        if i not in trocados:
            a = dict(g["accessors"][i])
            v = g["bufferViews"][a["bufferView"]]
            ini = v.get("byteOffset", 0)
            a["bufferView"] = novo.visao(bytes(velho.b[ini:ini + v["byteLength"]]))
            novo.g["accessors"].append(a)
            trocados[i] = len(novo.g["accessors"]) - 1
        return trocados[i]
    novo.g["animations"] = [{"name": a["name"], "channels": a["channels"], "samplers": [{**s, "input": copia(s["input"]), "output": copia(s["output"])} for s in a["samplers"]]} for a in g["animations"]]
    pele = dict(g["skins"][0])
    inv = velho.ler(pele["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1)
    pele["inverseBindMatrices"] = copia(pele["inverseBindMatrices"])
    novo.g["skins"] = [pele]
    P, J = {}, {}
    for i, j in enumerate(pele["joints"]):
        x, y, z = np.linalg.inv(inv[i])[:3, 3]
        n = osso_curto(g["nodes"][j]["name"])
        P[n] = np.array([y, z, x])   # lado, altura, frente
        J[n] = i
    return novo, P, J


LADOS = [("Left", 1), ("Right", -1)]
