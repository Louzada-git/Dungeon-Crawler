extends RefCounted
class_name Combo
## The steps of a sequence of blows, ready for DungeonPlayer: the numbers come
## from Techniques.step ("golpes" of the item for the normal attack, of the
## habilidade for its own) and here they get an animation the hero really has.
## A weapon without "golpes" gets the sequence of its animation, below.

## The finisher of these sequences.
const FINISHER := {"dano": 1.25, "depois": 1.4, "empurra": 1.6}
## Share of the way to the impact skipped when a step repeats the animation
## before it: the weapon is already up.
const REPEAT_ENTRY := 0.25

## A list in "animacao" is a preference: the first one the hero has.
const DEFAULTS := {
	"golpe_espada": [{"passo": 0.3}, {"animacao": ["golpe_espada_2", "attack"], "tempo": 0.85, "depois": 0.8, "passo": 0.3}, {"animacao": ["golpe_espada_3"], "tempo": 1.15, "passo": 0.55}],
	"golpe_katana": [{"passo": 0.4}, {"animacao": ["golpe_katana_2", "golpe_espada"], "tempo": 0.9, "depois": 0.8, "passo": 0.3}, {"tempo": 1.2, "passo": 0.8}],
	"golpe_adaga": [{"passo": 0.25}, {"animacao": ["golpe_adaga_2", "stab"], "tempo": 0.9, "depois": 0.8, "passo": 0.2}, {"tempo": 0.9, "depois": 0.8, "passo": 0.2}, {"animacao": ["golpe_adaga_3", "stab"], "tempo": 1.2, "passo": 0.5}],
	"estocada_florete": [{"passo": 0.4}, {"tempo": 0.85, "depois": 0.8, "passo": 0.3}, {"tempo": 1.2, "passo": 0.8}],
	"golpe_montante": [{"passo": 0.4}, {"animacao": ["golpe_montante_2"], "tempo": 0.85, "passo": 0.4}, {"animacao": ["golpe_montante_3"], "tempo": 1.1, "passo": 0.55}],
	"golpe_machado": [{"passo": 0.3}, {"animacao": ["golpe_machado_2", "attack"], "tempo": 0.9, "depois": 0.8, "passo": 0.3}, {"tempo": 1.2, "passo": 0.5}],
	"golpe_maca": [{"passo": 0.3}, {"animacao": ["golpe_maca_2", "golpe_machado"], "tempo": 0.9, "depois": 0.8, "passo": 0.3}, {"tempo": 1.2, "passo": 0.5, "atordoa": 1.6}],
	"golpe_foice": [{"passo": 0.35}, {"animacao": ["golpe_foice_2"], "tempo": 0.9, "passo": 0.5}],
	"estocada_lanca": [{"passo": 0.3}, {"animacao": ["estocada_lanca_2"], "tempo": 0.85, "depois": 0.8, "passo": 0.3}, {"tempo": 1.15, "passo": 0.8}],
	"estocada_alabarda": [{"passo": 0.35}, {"animacao": ["estocada_alabarda_2"], "tempo": 0.95, "passo": 0.6}],
	"pancada_martelo": [{"passo": 0.35}, {"animacao": ["pancada_martelo_2"], "tempo": 0.95, "passo": 0.5}],
	"soco": [{"passo": 0.25}, {"animacao": ["soco_2"], "tempo": 0.85, "depois": 0.8, "passo": 0.25}, {"animacao": ["soco_3"], "tempo": 1.2, "passo": 0.5}],
}

## The stats of every step, each with an existing "animacao", "entrada" (share
## of the animation already past when it starts) and "peso" (the real weight:
## Techniques.step takes "weight" off the steps that do not hold the next blow).
static func steps(weapon: Dictionary, animator: AnimationPlayer, technique: bool = false) -> Array:
	var whole: Dictionary = _with_steps(weapon, animator, technique)
	var out: Array = []
	var before: String = ""
	for i in whole["golpes"].size():
		var s: Dictionary = _step(whole, i)
		s["animacao"] = pick(str(s.get("animacao", "")), s, weapon, animator)
		if s["animacao"] == before:
			var share: float = REPEAT_ENTRY * Animacoes.impact(DungeonPlayer.MODEL, before, float(weapon.get("impacto", 0.39)))
			var live = s.get("janela")
			s["entrada"] = minf(share, float(live[0]) * 0.8) if live is Array and live.size() == 2 else share
		if weapon.has("weight"):
			s["peso"] = float(weapon["weight"])
		before = s["animacao"]
		out.append(s)
	return out

## The stats with their "golpes": their own, the usual ones of the weapon's
## animation, or one plain blow. Old data asked for "hits" and "dash".
static func _with_steps(weapon: Dictionary, animator: AnimationPlayer, technique: bool) -> Dictionary:
	var s: Dictionary = weapon.duplicate()
	var shooting: bool = str(s.get("style", "slash")) == "shoot"
	var own: Variant = s.get("golpes")
	if own is Array and not own.is_empty():
		return s
	var list: Array = [{}]
	if technique and not shooting:
		for i in maxi(1, int(s.get("hits", 1))) - 1:
			list.append({"tempo": 0.6})
		if float(s.get("dash", 0.0)) > 0.0:
			list[0] = {"passo": float(s["dash"]), "corre": true}
		s.erase("hits")
	elif not shooting and DEFAULTS.has(str(s.get("animacao", ""))):
		list = DEFAULTS[str(s["animacao"])].duplicate(true)
		list[-1].merge(FINISHER)
		for one in list:
			for id in one.get("animacao", []):
				if animator and animator.has_animation(id):
					one["animacao"] = id
					break
			if one.get("animacao") is Array:
				one["animacao"] = str(s["animacao"])
	s["golpes"] = list
	return s

static var _shared: int = -1

## Techniques.step, or the same rules while the project does not have it.
static func _step(s: Dictionary, index: int) -> Dictionary:
	var rules: Script = Techniques
	if _shared < 0:
		_shared = 1 if rules.get_script_method_list().any(func(m): return m["name"] == "step") else 0
	if _shared == 1:
		return rules.call("step", s, index)
	var one: Dictionary = s["golpes"][index]
	var out: Dictionary = s.duplicate(true)
	var windup: float = float(s.get("windup", 0.22))
	out["windup"] = maxf(0.05, windup * float(one.get("tempo", 1.0)))
	out["cooldown"] = float(out["windup"]) + maxf(0.0, float(s.get("cooldown", 0.62)) - windup) * float(one.get("depois", 1.0))
	out["damage"] = float(s.get("damage", 9.0)) * float(one.get("dano", 1.0))
	if one.has("empurra"):
		out["knockback"] = float(s.get("knockback", 3.0)) * float(one["empurra"])
	if one.has("atordoa"):
		out["stagger"] = float(s.get("stagger", 0.25)) * float(one["atordoa"])
	for key in one:
		if not key in ["tempo", "depois", "dano", "empurra", "atordoa"]:
			out[key] = one[key]
	out["indice"] = index
	out["ultimo"] = index == s["golpes"].size() - 1
	if not out["ultimo"]:
		out["weight"] = 0.0
	return out

## `wanted` when the hero has it; else the one it varies ("golpe_espada_2" →
## "golpe_espada"); else the one of the weapon.
static func pick(wanted: String, step: Dictionary, weapon: Dictionary, animator: AnimationPlayer) -> String:
	if animator == null:
		return DungeonPlayer.attack_animation_for(weapon, animator)
	var cut: int = wanted.rfind("_")
	var plain: String = wanted.substr(0, cut) if cut > 0 and wanted.substr(cut + 1).is_valid_int() else ""
	# Poles and two-handed weapons have their own giro, salto_golpe and investida.
	var carried: String = wanted + "_" + str(weapon.get("porte", "")) if wanted != "" and weapon.has("porte") else ""
	for id in [carried, wanted, plain, str(step.get("animacao_base", ""))]:
		if id != "" and animator.has_animation(id):
			return id
	return DungeonPlayer.attack_animation_for(weapon, animator)
