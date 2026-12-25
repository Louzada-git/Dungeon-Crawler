extends RefCounted
class_name Techniques
## Habilidades (data/tecnicas.json). Each one exists once, with fixed traits,
## and has slots for objetos. The numbers start from the weapon in hand
## (CharacterSheet.weapon_stats); the habilidade's effects apply, then each
## objeto in slot order acts on what is already assembled to its left
## ("multiplica" scales current values, including what earlier objetos added;
## "soma" adds a fixed amount). Habilidades and objetos unlock by branch level;
## each level in an objeto's "copias" gives one more copy, and a copy sits in
## one habilidade at a time.
##
## A habilidade is a sequence of real movements ("golpes", the same steps as the
## combos in itens.json). The basic ones have none of their own: they play the
## combo of the weapon in hand. Effects may also act on the steps ("golpes":
## primeiro, ultimo or todos) and repeat the last one ("repete").
## Use step() to get the numbers of one step ready for the blow.

## Step fields that multiply the weapon's number (1 when absent); the others
## are amounts (0 when absent).
const STEP_MULTS := ["tempo", "depois", "dano", "empurra", "atordoa"]

static var RAW: Dictionary = _load()
static var FORMS: Dictionary = RAW.get("formas", {})
static var OBJECTS: Dictionary = RAW.get("objetos", {})
static var RULES: Dictionary = RAW.get("regras", {})

static func _load() -> Dictionary:
	return DataFile.read("res://data/tecnicas.json", "formas")

static func rule(key: String, fallback: float) -> float:
	return float(RULES.get(key, fallback))

static func bar_size() -> int:
	return int(rule("barra", 4))

## "punhos" for empty hands, else the weapon's attack style.
static func style_of(weapon_id: String) -> String:
	if weapon_id == "":
		return "punhos"
	return str(Items.info(weapon_id).get("style", "slash"))

static func form_name(form_id: String) -> String:
	return str(FORMS.get(form_id, {}).get("name", form_id))

static func object_name(id: String) -> String:
	return str(OBJECTS.get(id, {}).get("name", id))

## "Espada nível 4" for a requirement dictionary; "" when there is none.
static func requirement_text(req: Dictionary) -> String:
	var parts: PackedStringArray = []
	for branch in req:
		parts.append("%s nível %d" % [ProficiencyTree.display_name(branch), int(req[branch])])
	return ", ".join(parts)

static func meets(sheet: CharacterSheet, req: Dictionary) -> bool:
	for branch in req:
		if sheet.level(branch) < int(req[branch]):
			return false
	return true

static func form_unlocked(sheet: CharacterSheet, form_id: String) -> bool:
	return FORMS.has(form_id) and meets(sheet, FORMS[form_id].get("requer", {}))

## Is it one of the basic habilidades (the weapon's own blow, always open)?
static func basic(form_id: String) -> bool:
	return not FORMS.get(form_id, {}).has("requer")

## Does the weapon in hand fit the habilidade (style and, for some, weapon branch)?
static func form_fits(form_id: String, weapon_id: String) -> bool:
	var form: Dictionary = FORMS.get(form_id, {})
	if not style_of(weapon_id) in form.get("estilos", []):
		return false
	var branches = form.get("ramo_arma", [])
	if branches is String:
		branches = [branches]
	var path: Array = CharacterSheet.path_of(weapon_id)
	return branches.is_empty() or branches.any(func(b): return b in path)

static func object_fits(id: String, weapon_id: String) -> bool:
	var styles: Array = OBJECTS.get(id, {}).get("estilos", [])
	return styles.is_empty() or style_of(weapon_id) in styles

## Branch and level that open the objeto's copies.
static func object_branch(id: String) -> String:
	var req: Dictionary = OBJECTS.get(id, {}).get("requer", {})
	return str(req.keys()[0]) if not req.is_empty() else ""

## Copies the adventurer has of an objeto (one per level reached in "copias").
static func copies(sheet: CharacterSheet, id: String) -> int:
	var branch: String = object_branch(id)
	if branch == "":
		return 0
	var n: int = 0
	for lv in OBJECTS[id].get("copias", [OBJECTS[id]["requer"][branch]]):
		if sheet.level(branch) >= int(lv):
			n += 1
	return n

## Level of the branch where the next copy comes; -1 when there is no more.
static func next_copy_level(sheet: CharacterSheet, id: String) -> int:
	var branch: String = object_branch(id)
	for lv in OBJECTS.get(id, {}).get("copias", []):
		if sheet.level(branch) < int(lv):
			return int(lv)
	return -1

## Level that grows a habilidade's slots: weapon mastery for the basic ones,
## else the branch that unlocked it.
static func slot_level(sheet: CharacterSheet, form_id: String, weapon_id: String) -> int:
	if basic(form_id):
		var path: Array = CharacterSheet.path_of(weapon_id)
		return sheet.mastery(path) if not path.is_empty() else 1
	var req: Dictionary = FORMS[form_id]["requer"]
	return sheet.level(str(req.keys()[0]))

## Level where the habilidade starts counting slots (1 for the basic ones).
static func start_level(form_id: String) -> int:
	var req: Dictionary = FORMS.get(form_id, {}).get("requer", {})
	return int(req.values()[0]) if not req.is_empty() else 1

static func slot_step(form_id: String) -> int:
	return maxi(1, int(FORMS.get(form_id, {}).get("slot_a_cada", rule("slot_a_cada_basica", 5))))

static func open_slots(sheet: CharacterSheet, form_id: String, weapon_id: String) -> int:
	var lv: int = slot_level(sheet, form_id, weapon_id)
	@warning_ignore("integer_division")
	return clampi(1 + maxi(0, lv - start_level(form_id)) / slot_step(form_id), 1, int(FORMS.get(form_id, {}).get("slots", 1)))

## Level (of the habilidade's own measure) that opens slot n (1-based).
static func level_for_slot(form_id: String, n: int) -> int:
	return start_level(form_id) + (n - 1) * slot_step(form_id)

## Habilidades for a weapon style, basic first.
static func forms_for(weapon_id: String) -> Array:
	var out: Array = []
	for id in FORMS:
		if form_fits(id, weapon_id):
			out.append(id)
	return out

## Why a habilidade cannot be used with this weapon now; "" when it can.
static func problem(sheet: CharacterSheet, book, form_id: String, weapon_id: String) -> String:
	if not FORMS.has(form_id):
		return "Habilidade desconhecida."
	var form: Dictionary = FORMS[form_id]
	if not form_unlocked(sheet, form_id):
		return "%s ainda trancada: precisa de %s." % [form_name(form_id), requirement_text(form.get("requer", {}))]
	if not form_fits(form_id, weapon_id):
		return "%s não serve para %s." % [form_name(form_id), "as mãos vazias" if weapon_id == "" else str(Items.info(weapon_id).get("name", weapon_id)).to_lower()]
	var objs: Array = book.objects(form_id)
	var slots: int = open_slots(sheet, form_id, weapon_id)
	if objs.size() > slots:
		return "%s tem %d %s agora; tire objetos." % [form_name(form_id), slots, "slot" if slots == 1 else "slots"]
	for id in objs:
		if not OBJECTS.has(id):
			return "Objeto desconhecido."
		if not object_fits(id, weapon_id):
			return "%s não faz sentido com esta arma." % object_name(id)
		var have: int = copies(sheet, id)
		var used: int = book.in_use(id)
		if used > have:
			return "%s: você tem %d %s e usa %d." % [object_name(id), have, "cópia" if have == 1 else "cópias", used]
	return ""

## Final numbers with this weapon: weapon_stats + habilidade + objetos in order.
## "sequencia" marks that one press plays every step and pays "cost" once.
static func stats(sheet: CharacterSheet, form_id: String, objs: Array, weapon_id: String) -> Dictionary:
	var s: Dictionary = sheet.weapon_stats(weapon_id).duplicate(true)
	if not s.has("damage"):
		return s
	s["hits"] = 1
	s["sequencia"] = true
	var style: String = style_of(weapon_id)
	var form: Dictionary = FORMS.get(form_id, {})
	var own: Array = s.get("golpes", [{}])
	if form.has("golpes"):
		s["golpes"] = _named_steps(form["golpes"], own, str(s.get("animacao", "")))
	else:
		s["golpes"] = own
		if own.size() > 1:
			s["cost"] = float(s.get("cost", 10.0)) * own.size() * rule("folego_sequencia", 0.8)
	var swap: Dictionary = form.get("troca", {})
	for key in swap:
		s[key] = weapon_id if str(swap[key]) == "@arma" else swap[key]
	for effect in form.get("efeitos", []):
		apply(s, effect, style)
	for id in objs:
		for effect in OBJECTS.get(id, {}).get("efeitos", []):
			apply(s, effect, style)
	if form.has("contra"):
		s["contra"] = float(form["contra"])
	s["recarga"] = float(form.get("recarga", 1.5)) + rule("recarga_por_objeto", 0.75) * objs.size()
	s["technique"] = form_name(form_id)
	s["cost"] = maxf(1.0, float(s.get("cost", 10.0)))
	s["windup"] = maxf(0.05, float(s.get("windup", 0.22)))
	if s.has("corte"):
		s["corte"] = clampf(float(s["corte"]), 0.0, 1.0)
	return s

## Copies of the habilidade's steps with "@1", "@2" and "@ultimo" turned into
## the animations of the weapon's own combo.
static func _named_steps(steps: Array, own: Array, base: String) -> Array:
	var out: Array = steps.duplicate(true)
	for one in out:
		var wanted: String = str(one.get("animacao", ""))
		if wanted == "":
			one["animacao"] = base
		elif wanted.begins_with("@"):
			var at: int = own.size() - 1 if wanted == "@ultimo" else clampi(int(wanted.substr(1)) - 1, 0, own.size() - 1)
			one["animacao"] = str(own[at].get("animacao", base))
			# The blow of a pair says which hand it is.
			if own[at].has("mao"):
				one["mao"] = own[at]["mao"]
	return out

## Steps of a weapon or habilidade, as written in the data (one plain step when
## it has no "golpes").
static func steps(s: Dictionary) -> Array:
	var list: Array = s.get("golpes", [])
	return list if not list.is_empty() else [{}]

## The numbers of step `index` ready for one blow: damage, windup, cooldown,
## knockback and stagger already multiplied, plus the step's own fields
## (passo, giro, janela, corre, salto, puxa, derruba, abre, punho). "indice" and
## "ultimo" say where it is in the sequence. The weapon's weight only holds the
## next blow after the last step, otherwise no sequence would flow.
static func step(s: Dictionary, index: int) -> Dictionary:
	var out: Dictionary = s.duplicate(true)
	var list: Array = steps(s)
	var n: int = list.size()
	index = clampi(index, 0, n - 1)
	var one: Dictionary = list[index]
	var windup: float = float(s.get("windup", 0.22))
	var after: float = maxf(0.0, float(s.get("cooldown", 0.62)) - windup)
	out["windup"] = maxf(0.05, windup * float(one.get("tempo", 1.0)))
	out["cooldown"] = float(out["windup"]) + after * float(one.get("depois", 1.0))
	out["damage"] = float(s.get("damage", 9.0)) * float(one.get("dano", 1.0))
	if one.has("empurra") or s.has("knockback"):
		out["knockback"] = float(s.get("knockback", 3.0)) * float(one.get("empurra", 1.0))
	if one.has("atordoa") or s.has("stagger"):
		out["stagger"] = float(s.get("stagger", 0.25)) * float(one.get("atordoa", 1.0))
	# Weapon's animation: what to play when the rig does not have the step's.
	out["animacao_base"] = "soco" if one.get("punho", false) else str(s.get("animacao", ""))
	for key in one:
		if not key in STEP_MULTS:
			out[key] = one[key]
	if one.has("alinhar"):
		out["alinhar_ao_golpe"] = bool(one["alinhar"])
	out["indice"] = index
	out["ultimo"] = index == n - 1
	if index < n - 1:
		out["weight"] = 0.0
	return out

## Seconds from the press to the end of the last step.
static func duration(s: Dictionary) -> float:
	var total: float = 0.0
	for i in steps(s).size():
		var one: Dictionary = step(s, i)
		total += maxf(float(one["cooldown"]), float(one["windup"]) + 0.15)
	return total

## One effect on the running numbers. "campo" may be "group.key" (bleed.dps).
static func apply(s: Dictionary, effect: Dictionary, style: String) -> void:
	var only: String = str(effect.get("so", ""))
	if only != "" and (only == "disparo") != (style == "shoot"):
		return
	if effect.has("repete"):
		_repeat(s, effect)
		return
	if effect.has("golpes"):
		_apply_steps(s, effect)
		return
	var field: String = str(effect.get("campo", ""))
	var target: Dictionary = s
	var key: String = field
	if field.contains("."):
		var parts: PackedStringArray = field.split(".")
		if not s.has(parts[0]) or not s[parts[0]] is Dictionary:
			if effect.has("multiplica"):
				return
			s[parts[0]] = {}
		target = s[parts[0]]
		key = parts[1]
	var has_value: bool = target.has(key)
	var current: float = float(target.get(key, effect.get("base", 0.0)))
	if effect.has("define"):
		current = float(effect["define"])
	elif effect.has("soma"):
		var amount: float = float(effect["soma"])
		if style == "shoot" and effect.has("disparo"):
			amount = float(effect["disparo"])
		current += amount
	elif effect.has("multiplica"):
		if not has_value and not effect.has("base"):
			return
		current *= float(effect["multiplica"])
	elif effect.has("minimo"):
		current = maxf(current, float(effect["minimo"]))
	if key in ["pierce", "hits"]:
		target[key] = roundi(current)
	else:
		target[key] = current

## An effect on the steps: "golpes" is primeiro, ultimo or todos.
static func _apply_steps(s: Dictionary, effect: Dictionary) -> void:
	var list: Array = s.get("golpes", [])
	if list.is_empty():
		list = [{}]
		s["golpes"] = list
	var chosen: Array = list
	match str(effect["golpes"]):
		"primeiro":
			chosen = [list[0]]
		"ultimo":
			chosen = [list[-1]]
	var key: String = str(effect.get("campo", ""))
	for one in chosen:
		var value: float = float(one.get(key, 1.0 if key in STEP_MULTS else 0.0))
		var amount: float = float(effect.get("soma", 0.0))
		if key == "passo" and value < 0.0:
			# A retreating step retreats farther.
			amount = -amount
		elif key == "giro" and value >= 360.0:
			# Already the whole way round.
			amount = 0.0
		one[key] = value * float(effect.get("multiplica", 1.0)) + amount

## Repeats the last step, with its multipliers scaled by the effect's.
static func _repeat(s: Dictionary, effect: Dictionary) -> void:
	var list: Array = s.get("golpes", [])
	if list.is_empty():
		list = [{}]
	for i in int(effect["repete"]):
		var again: Dictionary = list[-1].duplicate(true)
		for key in STEP_MULTS:
			if effect.has(key):
				again[key] = float(again.get(key, 1.0)) * float(effect[key])
		list.append(again)
	s["golpes"] = list

## Short lines describing the result for the editor and tooltips.
static func summary(s: Dictionary, _held: Dictionary = {}) -> Array:
	var rows: Array = []
	if not s.has("damage"):
		return rows
	var n: int = steps(s).size()
	var shoots: bool = str(s.get("style", "slash")) == "shoot"
	var hits: int = int(s.get("hits", 1)) if shoots else 1
	var blows: PackedStringArray = []
	var total: float = 0.0
	for i in n:
		var damage: float = float(step(s, i)["damage"])
		total += damage * hits
		blows.append(("%d × %s" % [hits, UiStyle.fmt(damage)]) if hits > 1 else UiStyle.fmt(damage))
	rows.append(["Dano", " + ".join(blows) + ("  =  %s" % UiStyle.fmt(total) if n > 1 else "")])
	rows.append(["Alcance", "%s m%s" % [UiStyle.fmt(s.get("range", 1.5)), "" if shoots else " da arma"]])
	if shoots:
		if int(s.get("pierce", 1)) > 1:
			rows.append(["Atravessa", "%d inimigos" % int(s["pierce"])])
	elif s.has("corte"):
		rows.append(["Atravessa", "%d%% do dano em cada corpo a mais" % roundi(float(s["corte"]) * 100)])
	rows.append(["Fôlego", UiStyle.num(s["cost"])])
	rows.append(["Tempo", "acerta em %s s%s, recarga de %s s" % [UiStyle.fmt(step(s, 0)["windup"], 2), ", dura %s s" % UiStyle.fmt(duration(s)) if n > 1 else "", UiStyle.fmt(s.get("recarga", 0.0))]])
	var extra: PackedStringArray = []
	if s.has("contra"):
		extra.append("só até %s s depois de aparar" % UiStyle.fmt(s["contra"]))
	if s.get("bleed") is Dictionary and float(s["bleed"].get("dps", 0.0)) > 0.0:
		extra.append("sangra %s/s por %s s" % [UiStyle.fmt(s["bleed"]["dps"]), UiStyle.fmt(s["bleed"].get("time", 4.0), 0)])
	if s.has("sneak_mult"):
		extra.append("×%s em desprevenido" % UiStyle.fmt(s["sneak_mult"]))
	if float(s.get("stagger", 0.0)) > 0.0:
		extra.append("atordoa %s s" % UiStyle.fmt(s["stagger"]))
	if s.has("crush"):
		extra.append("×%s em blindado" % UiStyle.fmt(s["crush"]))
	if float(s.get("cura", 0.0)) > 0.0:
		extra.append("cura %s por acerto" % UiStyle.fmt(s["cura"]))
	var shape: Dictionary = s.get("forma", {})
	if float(shape.get("largura", 0.0)) > 0.0:
		extra.append("cabeça %s cm mais larga de cada lado" % UiStyle.fmt(float(shape["largura"]) * 100.0, 0))
	if not extra.is_empty():
		rows.append(["Efeitos", ", ".join(extra)])
	return rows

## What the body and the weapon do in one step, in a few words ("" when the
## step is only the blow): "avança 0,3 m, gira 360°, derruba por 1,2 s".
static func step_text(s: Dictionary, index: int) -> String:
	var one: Dictionary = step(s, index)
	var parts: PackedStringArray = []
	var forward: float = float(one.get("passo", 0.0))
	if one.has("salto"):
		parts.append("salta %s m para a frente" % UiStyle.fmt(forward))
	elif forward >= 0.05:
		parts.append("%s %s m" % ["corre" if one.get("corre", false) else "avança", UiStyle.fmt(forward, 2)])
	elif forward <= -0.05:
		parts.append("recua %s m" % UiStyle.fmt(-forward, 2))
	if one.get("punho", false):
		parts.append("bate com o punho da arma")
	if float(one.get("giro", 0.0)) >= 360.0:
		parts.append("dá a volta inteira")
	elif float(one.get("giro", 0.0)) > 0.0:
		parts.append("gira %d°" % roundi(one["giro"]))
	if float(one.get("puxa", 0.0)) > 0.0:
		parts.append("puxa %s m" % UiStyle.fmt(one["puxa"]))
	if float(one.get("derruba", 0.0)) > 0.0:
		parts.append("derruba por %s s" % UiStyle.fmt(one["derruba"]))
	if float(one.get("abre", 0.0)) > 0.0:
		parts.append("abre a guarda por %s s" % UiStyle.fmt(one["abre"]))
	if float(steps(s)[index].get("empurra", 1.0)) >= 1.5:
		parts.append("empurra longe")
	return ", ".join(parts)

## One line per step: "1º  20 de dano, avança 0,25 m".
static func step_lines(s: Dictionary) -> Array:
	var out: Array = []
	var hits: int = int(s.get("hits", 1)) if str(s.get("style", "")) == "shoot" else 1
	for i in steps(s).size():
		var what: String = step_text(s, i)
		var damage: String = UiStyle.fmt(step(s, i)["damage"])
		out.append("%dº  %s de dano%s" % [i + 1, ("%d × %s" % [hits, damage]) if hits > 1 else damage, ", " + what if what != "" else ""])
	return out
