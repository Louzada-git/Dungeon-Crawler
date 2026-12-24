"""Tabela de balanço das armas contra os monstros, lida dos dados do jogo.

Uso (da pasta jogo/):
    python3 tools/tabela_balanco.py [itens.json] [inimigos.json] [proficiencias.json]

Para cada arma, no domínio 1 e sem talentos nem habilidades: o dano de cada
passo da sequência ("golpes"), alcance (nas armas corpo a corpo é o da hitbox,
medido por tools/medir_alcance.gd), preparo do primeiro passo, ciclo da
sequência inteira com o delay do peso, dano por segundo num monstro (com
sangramento) e em blindado, fôlego por golpe e quanto tempo um fôlego cheio
aguenta, a parte do dano que sobra a cada corpo a mais, e quantos golpes e
quanto tempo para derrubar cada monstro no 1º andar.
"""
import json
import math
import sys

ITENS = sys.argv[1] if len(sys.argv) > 1 else "data/itens.json"
INIMIGOS = sys.argv[2] if len(sys.argv) > 2 else "data/inimigos.json"
PROF = sys.argv[3] if len(sys.argv) > 3 else "data/proficiencias.json"

itens = json.load(open(ITENS, encoding="utf-8"))["itens"]
monstros = json.load(open(INIMIGOS, encoding="utf-8"))["inimigos"]
prof = json.load(open(PROF, encoding="utf-8"))
folego = prof.get("folego", {})
REGEN = float(folego.get("recuperacao", 16.0))

armas = {k: v for k, v in itens.items() if "style" in v}
punhos = dict(prof["punhos"])
armas["(punhos)"] = punhos

NOMES = {"corrompido": "Corr.", "espreitador": "Espr.", "guardiao": "Guard.", "brutamontes": "Brut.", "chefe": "Chefe"}


CORTE = {"slash": 0.8, "thrust": 0.65, "smash": 0.75}  # CharacterSheet.CUT
PESO = 0.1  # DungeonPlayer.DELAY_PER_KG: segundos a mais por kg, só para golpear de novo


def passos(a):
    """Preparo, golpe (até o próximo passo) e dano de cada passo da sequência ("golpes")."""
    w = float(a.get("windup", 0.22))
    depois = max(0.0, float(a.get("cooldown", 0.62)) - w)
    lista = []
    for g in a.get("golpes", [{}]):
        pw = w * float(g.get("tempo", 1))
        lista.append((pw, max(pw + depois * float(g.get("depois", 1)), pw + 0.15), float(a["damage"]) * float(g.get("dano", 1))))
    return lista


def derrubar(vida, seq, peso, mult):
    """Golpes e segundos até a vida acabar, tocando a sequência sem parar (o peso conta depois do último passo)."""
    t, n = 0.0, 0
    while True:
        for i, (w, golpe, dano) in enumerate(seq):
            n += 1
            vida -= dano * mult
            if vida <= 0:
                return n, t + w
            t += golpe + (peso if i == len(seq) - 1 else 0.0)


def linha(nome, a):
    seq = passos(a)
    peso = PESO * float(a.get("weight", 0.0))
    c = sum(g for _, g, _ in seq) + peso
    dano = sum(d for _, _, d in seq)
    sangra = float(a.get("bleed", {}).get("dps", 0.0))
    custo = float(a.get("cost", 10.0))
    # O fôlego volta nos últimos 10% do golpe final e no delay do peso.
    gasto = (custo * len(seq) - REGEN * (peso + 0.1 * seq[-1][1])) / c
    dura = "%.0f s" % (100.0 / gasto) if gasto > 1.0 else "sem fim"
    esmaga = float(a.get("crush", 1.0))
    mortes = []
    for m in ["corrompido", "espreitador", "guardiao", "brutamontes", "chefe"]:
        info = monstros[m]
        mortes.append("%d (%.1f s)" % derrubar(float(info["health"]), seq, peso, esmaga if info.get("armored") else 1.0))
    corte = "" if a["style"] == "shoot" else "%d%%" % round(100 * float(a.get("corte", CORTE[a["style"]])))
    return "| %s | %s | %.1f | %.2f | %.2f | %.0f | %.0f | %.1f | %s | %s | %s |" % (
        nome, "+".join("%.0f" % d for _, _, d in seq), float(a.get("range", 1.5)), seq[0][0], c, dano / c + sangra, dano * esmaga / c + sangra, custo, dura, corte, " | ".join(mortes))


print("| Arma | Sequência | Alcance | Preparo | Ciclo | DPS | DPS blind. | Fôlego | Dura | Atravessa | " + " | ".join(NOMES.values()) + " |")
print("|" + " --- |" * (10 + len(NOMES)))
for nome, a in armas.items():
    print(linha(nome, a))
print()
print("| Monstro | Vida | Dano | Preparo | Firmeza | Ataca a | Bote |")
print("| --- | --- | --- | --- | --- | --- | --- |")
for m, info in monstros.items():
    print("| %s | %.0f | %.0f | %.2f | %s | %.1f m | %.2f m |" % (m, info["health"], info["damage"], info.get("windup", 0.65), info.get("firmeza", "—"), info.get("reach", 1.8), info.get("lunge", 0.0)))
