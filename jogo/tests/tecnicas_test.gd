extends SceneTree
# Weapon combos, habilidades and objetos: data, numbers, texts and the effects
# of technique_moves.gd. Prints the balance table of every weapon.
#   godot --headless --path . -s res://tests/tecnicas_test.gd -- --seed=777
# With --integrado it also plays the sequences through the player (needs the
# hooks of technique_moves.gd, the body turn of Swing and the steps in player.gd).

const OLD := ["angle", "area_radius", "area_offset", "targets", "width", "dash"]
const STEP_FIELDS := ["mao", "animacao", "tempo", "depois", "dano", "passo", "giro", "empurra", "atordoa", "janela", "corre", "salto", "punho", "alinhar", "puxa", "derruba", "abre"]
## Animations the rig may still not have: the blow falls back to the weapon's own.
const NEW_ANIMS := ["golpe_espada_2", "golpe_espada_3", "golpe_montante_2", "golpe_montante_3", "golpe_machado_2", "golpe_maca_2", "golpe_adaga_2", "golpe_adaga_3", "golpe_katana_2", "golpe_foice_2", "estocada_lanca_2", "estocada_alabarda_2", "pancada_martelo_2", "soco_2", "soco_3", "giro", "salto_golpe", "investida"]

var checks: int = 0
var failures: Array[String] = []
var game: DungeonGame
var p: DungeonPlayer

func check(condition: bool, note: String) -> void:
	checks += 1
	if condition:
		print("PASS: " + note)
	else:
		failures.append(note)
		print("TEST FAIL: " + note)

## One line for a whole group: passes when nothing is in the list of problems.
func none(problems: Array, note: String) -> void:
	check(problems.is_empty(), note + ("" if problems.is_empty() else "  → " + "; ".join(problems.slice(0, 8).map(func(x): return str(x)))))

func _initialize() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	game.save_path = "user://teste_tecnicas.json"
	game.knowledge_path = "user://teste_tecnicas_conhecimento.json"
	game.settings_path = "user://teste_tecnicas.cfg"
	root.add_child(game)
	run()

func frames(n: int) -> void:
	for i in n:
		await physics_frame

func weapons(melee_only: bool = false) -> Array:
	var out: Array = [""]
	for id in Items.DATA:
		if Items.DATA[id].has("style") and not (melee_only and Items.DATA[id]["style"] == "shoot"):
			out.append(id)
	return out

func weapon_name(id: String) -> String:
	return "punhos" if id == "" else id

func run() -> void:
	await frames(5)
	p = game.player
	if game.choosing_character:
		game.ui.creation_panel.confirmed.emit(game.ui.creation_panel.choice())
	game.change_floor(2, true)
	await frames(4)
	for e in game.enemies:
		e.set_physics_process(false)
	p.set_physics_process(false)
	no_area()
	combos()
	forms()
	requirements()
	objects()
	perks()
	balance()
	texts()
	old_saves()
	windows()
	await moves()
	await thrown()
	if "--integrado" in OS.get_cmdline_user_args():
		await played()
	for path in [game.save_path, game.knowledge_path, game.settings_path, SaveSystem.backup(game.save_path)]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	print("RESULT: %d checks, %d failures" % [checks, failures.size()])
	for f in failures:
		print("  - " + f)
	quit(0 if failures.is_empty() else 1)

# --- data ------------------------------------------------------------------------

func _old_fields(value, where: String, out: Array) -> void:
	if value is Dictionary:
		for key in value:
			if str(key) in OLD:
				out.append("%s.%s" % [where, key])
			_old_fields(value[key], "%s.%s" % [where, key], out)
		if value.has("campo") and str(value["campo"]) in OLD:
			out.append("%s: campo %s" % [where, value["campo"]])
	elif value is Array:
		for i in value.size():
			_old_fields(value[i], "%s[%d]" % [where, i], out)

func no_area() -> void:
	for file in ["itens", "tecnicas", "proficiencias"]:
		var left: Array = []
		_old_fields(DataFile.read("res://data/%s.json" % file, ""), file, left)
		none(left, "%s.json sem ângulo, área, alvos nem largura" % file)

func _step_problems(list: Array, where: String) -> Array:
	var out: Array = []
	for i in list.size():
		var one: Dictionary = list[i]
		for key in one:
			if not key in STEP_FIELDS:
				out.append("%s %d: campo %s" % [where, i + 1, key])
		var anim: String = str(one.get("animacao", ""))
		if anim != "" and not anim.begins_with("@") and not p.animator.has_animation(anim) and not anim in NEW_ANIMS:
			out.append("%s %d: animação %s" % [where, i + 1, anim])
		for key in Techniques.STEP_MULTS:
			if one.has(key) and (float(one[key]) <= 0.0 or float(one[key]) > 6.0):
				out.append("%s %d: %s = %s" % [where, i + 1, key, one[key]])
		if one.has("janela") and not (one["janela"].size() == 2 and one["janela"][0] < one["janela"][1] and one["janela"][1] <= 1.0):
			out.append("%s %d: janela" % [where, i + 1])
	return out

func combos() -> void:
	var wrong: Array = []
	var first: Array = []
	var base: Array = []
	var signatures: Dictionary = {}
	for id in weapons(true):
		var data: Dictionary = CharacterSheet.base_stats(id)
		var list: Array = data.get("golpes", [])
		if list.size() < 2 or list.size() > 4:
			wrong.append("%s tem %d golpes" % [weapon_name(id), list.size()])
			continue
		wrong.append_array(_step_problems(list, weapon_name(id)))
		if not p.animator.has_animation(str(data["animacao"])):
			base.append(weapon_name(id))
		for key in ["tempo", "depois", "dano"]:
			if list[0].has(key):
				first.append(weapon_name(id))
		if float(list[-1].get("dano", 1.0)) <= 1.0:
			wrong.append("%s: finalizador fraco" % weapon_name(id))
		signatures[JSON.stringify(list.map(func(s): return s["animacao"]))] = true
	none(wrong, "Toda arma corpo a corpo tem um combo de 2 a 4 passos válidos, com finalizador forte")
	none(first, "O primeiro golpe do combo é o da ficha da arma (preparo, recuperação e dano)")
	none(base, "Toda arma tem no modelo a animação para onde os passos caem")
	check(signatures.size() >= 14, "Os combos são diferentes entre as famílias (%d)" % signatures.size())
	none(weapons().filter(func(id): return id != "" and Items.DATA[id]["style"] == "shoot" and Items.DATA[id].has("golpes")), "Arcos, bestas e funda ficam no tiro único")
	var unique: Array = []
	for pair in [["maca_carcereiro", "maca_cravos"], ["malho_capataz", "malho"], ["montante_abade", "montante"], ["foice_prioresa", "foice"], ["martelo_fornalha", "martelo_guerra"]]:
		if Items.DATA[pair[0]]["golpes"].size() <= Items.DATA[pair[1]]["golpes"].size():
			unique.append(pair[0])
	none(unique, "As cinco armas dos guardas têm um passo a mais que as comuns")
	# The missing animations have where to fall.
	var step: Dictionary = Techniques.step(CharacterSheet.base_stats("sword"), 1)
	check(step["animacao"] == "golpe_espada_2" and step["animacao_base"] == "golpe_espada", "O passo leva a animação dele e a de reserva")
	check(is_equal_approx(Techniques.step(CharacterSheet.base_stats("sword"), 1)["weight"], 0.0) and is_equal_approx(Techniques.step(CharacterSheet.base_stats("sword"), 2)["weight"], 2.4), "O peso da arma só segura depois do último golpe")
	check(Techniques.steps(CharacterSheet.base_stats("arco")).size() == 1 and Techniques.step(CharacterSheet.base_stats("arco"), 0)["ultimo"], "Arma sem combo vale um golpe só")

# --- habilidades -----------------------------------------------------------------

func forms() -> void:
	var bad: Array = []
	var orphan: Array = []
	var lame: Array = []
	var sheet := CharacterSheet.new()
	var tried: int = 0
	for form_id in Techniques.FORMS:
		var form: Dictionary = Techniques.FORMS[form_id]
		var fit: Array = weapons().filter(func(id): return Techniques.form_fits(form_id, id))
		if fit.is_empty():
			orphan.append(form_id)
		if not Techniques.basic(form_id):
			bad.append_array(_step_problems(form.get("golpes", []), form_id))
			if form.get("golpes", []).is_empty():
				lame.append(form_id)
		for id in fit:
			tried += 1
			var s: Dictionary = Techniques.stats(sheet, form_id, [], id)
			var where: String = "%s/%s" % [form_id, weapon_name(id)]
			if not s.get("sequencia", false) or float(s["cost"]) < 1.0 or float(s["cost"]) > 60.0 or float(s["recarga"]) < 1.0:
				bad.append("%s: fôlego %s, recarga %s" % [where, s["cost"], s["recarga"]])
			for i in Techniques.steps(s).size():
				var one: Dictionary = Techniques.step(s, i)
				if not is_finite(one["damage"]) or one["damage"] <= 0.0 or one["windup"] < 0.05 or one["cooldown"] <= one["windup"] or one["cooldown"] > 4.0 or str(one["animacao"]).begins_with("@") or str(one["animacao"]) == "":
					bad.append("%s passo %d" % [where, i + 1])
	none(bad, "Toda habilidade dá números válidos com toda arma que serve (%d pares)" % tried)
	none(orphan, "Toda habilidade serve em alguma arma")
	none(lame, "Toda habilidade destravável tem movimentos próprios")
	check(Techniques.FORMS.size() >= 18, "Há habilidades novas (%d no total)" % Techniques.FORMS.size())
	# A technique changes how one plays: something besides damage and time.
	var plain: Array = []
	for form_id in Techniques.FORMS:
		if Techniques.basic(form_id):
			continue
		var form: Dictionary = Techniques.FORMS[form_id]
		var own: bool = form.has("contra") or form.has("troca") or form["golpes"].size() > 1 or form["efeitos"].size() > 1
		for one in form["golpes"]:
			for key in ["passo", "giro", "salto", "puxa", "derruba", "abre", "corre"]:
				own = own or one.has(key)
		if not own:
			plain.append(form_id)
	none(plain, "Nenhuma habilidade é só um multiplicador")
	var spin: Dictionary = Techniques.step(Techniques.stats(sheet, "corte_giratorio", [], "sword"), 0)
	check(spin["animacao"] == "giro" and is_equal_approx(spin["giro"], 360.0), "Corte giratório gira o corpo 360°")
	var rush: Dictionary = Techniques.step(Techniques.stats(sheet, "investida", [], "spear"), 0)
	check(rush["corre"] and is_equal_approx(rush["passo"], 3.2) and rush["janela"][1] - rush["janela"][0] > 0.6, "Investida corre 3,2 m com a ponta viva")
	check(Techniques.steps(Techniques.stats(sheet, "sequencia", [], "")).size() == 3, "Sequência de socos são três socos")
	var whole: Dictionary = Techniques.stats(sheet, "corte", [], "sword")
	var base: Dictionary = sheet.weapon_stats("sword")
	check(Techniques.steps(whole).size() == 3 and is_equal_approx(whole["cost"], base["cost"] * 3 * 0.8), "Habilidade básica toca a sequência da arma e gasta 80% do fôlego dela")
	check(Items.DATA["sword"]["golpes"][0].get("passo") == base["golpes"][0]["passo"] and not is_same(Items.DATA["sword"]["golpes"], whole["golpes"]), "As contas não mexem no catálogo")

func requirements() -> void:
	var weakest := CharacterSheet.new()
	var low: Dictionary = {}
	for id in ProficiencyTree.ATTRIBUTE_ORDER:
		low[id] = 2
	weakest.reset(low)
	var far: Array = []
	var used: Dictionary = {}
	for form_id in Techniques.FORMS:
		for branch in Techniques.FORMS[form_id].get("requer", {}):
			used[branch] = true
			if not ProficiencyTree.DATA.has(branch) or weakest.cap(branch) < int(Techniques.FORMS[form_id]["requer"][branch]):
				far.append(form_id)
			# Some weapon that serves also trains the branch (Bloqueio trains with the guard).
			if branch != "bloqueio" and not weapons().any(func(id): return Techniques.form_fits(form_id, id) and branch in CharacterSheet.path_of(id)):
				far.append("%s: nenhuma arma dela treina %s" % [form_id, branch])
	for id in Techniques.OBJECTS:
		for level in Techniques.OBJECTS[id]["copias"]:
			if weakest.cap(Techniques.object_branch(id)) < int(level):
				far.append("objeto %s" % id)
	none(far, "Todo requisito é alcançável, mesmo com o atributo no mínimo")
	var without: Array = []
	for id in weapons():
		for branch in CharacterSheet.path_of(id):
			if not used.has(branch) and not branch in without:
				without.append(branch)
	none(without, "Todo ramo de arma destrava uma habilidade")

func objects() -> void:
	var sheet := CharacterSheet.new()
	var idle: Array = []
	for id in Techniques.OBJECTS:
		var changed: bool = false
		for form_id in ["corte", "estocada", "pancada", "disparo", "soco"]:
			for weapon in weapons():
				if changed or not Techniques.form_fits(form_id, weapon) or not Techniques.object_fits(id, weapon):
					continue
				var before: Dictionary = Techniques.stats(sheet, form_id, [], weapon)
				var after: Dictionary = Techniques.stats(sheet, form_id, [id], weapon)
				for d in [before, after]:
					d.erase("recarga")
					if id != "leveza":
						d.erase("cost")
				changed = JSON.stringify(before) != JSON.stringify(after)
		if not changed:
			idle.append(id)
	none(idle, "Todo objeto muda alguma coisa de verdade (só a Leveza é de fôlego)")
	var stats := func(objs: Array, weapon: String = "sword", form: String = "corte") -> Dictionary: return Techniques.stats(sheet, form, objs, weapon)
	var last := func(s: Dictionary) -> Dictionary: return Techniques.steps(s)[-1]
	var twice: Dictionary = stats.call(["duplo"])
	check(Techniques.steps(twice).size() == 4 and is_equal_approx(last.call(twice)["dano"], 1.35 * 0.65), "Golpe duplo repete o último golpe com 65% do dano")
	var a: Dictionary = stats.call(["duplo", "gancho"])
	var b: Dictionary = stats.call(["gancho", "duplo"])
	check(not Techniques.steps(a)[2].has("puxa") and Techniques.steps(b)[2].has("puxa") and Techniques.steps(b)[3].has("puxa"), "A ordem conta: o Gancho antes do Golpe duplo vale nos dois")
	var wide: Dictionary = stats.call(["varredura"])
	check(Techniques.steps(wide).all(func(s): return is_equal_approx(s["giro"], 45.0)), "Meia-lua gira o corpo 45° em cada golpe")
	check(is_equal_approx(last.call(stats.call(["varredura"], "alfanje"))["giro"], 360.0), "Meia-lua não passa de uma volta")
	var hammer: Dictionary = stats.call(["tremor"], "martelo", "pancada")
	check(is_equal_approx(hammer["forma"]["largura"], 0.1) and is_equal_approx(last.call(hammer)["derruba"], 1.5), "Estrondo alarga a cabeça e derruba por mais tempo")
	var long: Dictionary = stats.call(["alcance"])
	check(is_equal_approx(long["forma"]["comprimento"], 0.3) and is_equal_approx(long["range"], sheet.weapon_stats("sword")["range"] + 0.3), "Braço longo estica a lâmina 0,3 m")
	var bow: Dictionary = stats.call(["alcance", "perfurante"], "arco", "disparo")
	check(is_equal_approx(bow["range"], 17.0) and not bow.has("forma") and int(bow["pierce"]) == 2 and not bow.has("corte"), "No arco, Braço longo dá 3 m e Perfurante atravessa mais um")
	check(is_equal_approx(stats.call(["perfurante"])["corte"], 0.95) and float(stats.call(["perfurante", "gume_curvo"])["corte"]) <= 1.0, "Perfurante tira a perda ao atravessar, sem passar de 100%")
	var step1: Dictionary = stats.call(["avanco"])
	check(is_equal_approx(Techniques.steps(step1)[0]["passo"], 1.45) and is_equal_approx(Techniques.steps(step1)[1]["passo"], 0.25), "Avanço aumenta só o passo do primeiro golpe")
	check(is_equal_approx(Techniques.steps(Techniques.stats(sheet, "corte_recuo", ["passo"], "sword"))[1]["passo"], -2.1), "Passo à frente num golpe que recua recua mais")

func perks() -> void:
	var veteran := CharacterSheet.new()
	for branch in ProficiencyTree.DATA:
		veteran.xp[branch] = ProficiencyTree.xp_for_level(16)
	var fresh := CharacterSheet.new()
	var last := func(sheet: CharacterSheet, id: String) -> Dictionary: return Techniques.steps(sheet.weapon_stats(id))[-1]
	check(is_equal_approx(veteran.weapon_stats("sword")["corte"], 0.88) and is_equal_approx(fresh.weapon_stats("sword")["corte"], 0.8), "Corte amplo: a espada perde menos força a cada corpo")
	check(is_equal_approx(last.call(veteran, "montante")["dano"], float(last.call(fresh, "montante")["dano"]) + 0.15), "Arremate: finalizador do montante 15% mais forte")
	check(is_equal_approx(last.call(veteran, "martelo")["derruba"], 1.5) and is_equal_approx(last.call(veteran, "foice")["puxa"], 1.2), "Tremor derruba por mais tempo e Ceifar puxa mais")
	check(is_equal_approx(veteran.weapon_stats("spear")["golpes"][0]["passo"], 0.5) and is_equal_approx(veteran.weapon_stats("alabarda")["corte"], 0.87), "Passo largo e Atravessar valem nas hastes")
	var dead: Array = []
	for branch in ProficiencyTree.DATA:
		for perk in ProficiencyTree.DATA[branch].get("perks", []):
			for key in perk["mods"]:
				if str(key).get_slice(".", 0) in ["primeiro", "ultimo", "todos", "corte"] and not weapons(true).any(func(id): return branch in CharacterSheet.path_of(id)):
					dead.append(perk["name"])
	none(dead, "Todo talento de sequência tem arma que o use")

## The combo as it will be played: every step in a row, the weight after the last.
func balance() -> void:
	var regen: float = float(ProficiencyTree.section("folego")["recuperacao"])
	var strange: Array = []
	print("| Arma | Golpes | Dano | Ciclo | s/golpe | DPS | DPS blind. | Fôlego | Fôlego dura |")
	print("| --- | --- | --- | --- | --- | --- | --- | --- | --- |")
	for id in weapons():
		var s: Dictionary = CharacterSheet.base_stats(id)
		var n: int = Techniques.steps(s).size()
		var time: float = Techniques.duration(s) + DungeonPlayer.weight_delay(s)
		var damage: float = 0.0
		var blows: PackedStringArray = []
		for i in n:
			damage += float(Techniques.step(s, i)["damage"])
			blows.append(str(roundi(Techniques.step(s, i)["damage"])))
		var bleed: float = float(s.get("bleed", {}).get("dps", 0.0))
		var dps: float = damage / time + bleed
		var rest: float = DungeonPlayer.weight_delay(s) + 0.1 * float(Techniques.step(s, n - 1)["cooldown"])
		var drain: float = (float(s["cost"]) * n - regen * rest) / time
		var lasts: float = 100.0 / drain if drain > 0.0 else INF
		print("| %s | %d | %s | %.2f | %.2f | %.0f | %.0f | %s | %s |" % [weapon_name(id), n, "+".join(blows), time, time / n, dps, damage / time * float(s.get("crush", 1.0)) + bleed, UiStyle.num(s["cost"]), "%.0f s" % lasts if lasts < 99.0 else "sem fim"])
		if id != "" and (dps < 22.0 or dps > 46.0) or id == "" and (dps < 16.0 or dps > 28.0):
			strange.append("%s dps %.0f" % [weapon_name(id), dps])
		if str(s["style"]) != "shoot" and (lasts < 10.0 or lasts > 60.0):
			strange.append("%s fôlego %.0f s" % [weapon_name(id), lasts])
	none(strange, "Dano por segundo e fôlego de toda arma numa faixa sã")

func texts() -> void:
	var bad: Array = []
	for group in [Techniques.FORMS, Techniques.OBJECTS]:
		for id in group:
			var text: String = str(group[id].get("texto", ""))
			var name: String = str(group[id].get("name", ""))
			if name == "" or text == "" or not text.ends_with(".") or text.length() > 190:
				bad.append(id)
			for old in ["alvo", "em volta", "área", "raio"]:
				if old in text.to_lower():
					bad.append("%s fala em %s" % [id, old])
	none(bad, "Textos das habilidades e objetos curtos e sem a regra velha")
	var names: Dictionary = {}
	for id in Techniques.FORMS:
		names[Techniques.form_name(id)] = true
	check(names.size() == Techniques.FORMS.size(), "Nomes de habilidade não se repetem")
	var raw: Array = weapons().filter(func(id): return id != "" and (str(Items.info(id)["name"]).begins_with("ITEM_") or str(Items.info(id)["description"]).begins_with("ITEM_")))
	none(raw, "Nome e descrição de toda arma traduzidos")
	for branch in ProficiencyTree.DATA:
		for perk in ProficiencyTree.DATA[branch].get("perks", []):
			if "alvo" in str(perk["text"]) or "em volta" in str(perk["text"]):
				bad.append(perk["name"])
	none(bad, "Talentos sem a regra velha")

func old_saves() -> void:
	var book := TechniqueBook.new()
	book.restore({"versao": 2, "configs": {"corte": ["varredura", "objeto_que_sumiu", "duplo"], "forma_que_sumiu": ["forca"], "soco": ["alcance"]}, "bar": ["forma_que_sumiu", "corte", "corte_giratorio", 7]})
	check(book.objects("corte") == ["varredura", "duplo"] and book.at_slot(0) == "" and book.at_slot(1) == "corte" and not book.configs.has("forma_que_sumiu"), "Save com habilidade ou objeto que não existe mais abre sem eles")
	var s: Dictionary = Techniques.stats(CharacterSheet.new(), "corte", ["objeto_que_sumiu", "forca"], "sword")
	check(float(s["damage"]) > 0.0, "Objeto desconhecido é ignorado nas contas")
	check(Techniques.problem(game.sheet, book, "soco", "").contains("não faz sentido"), "Objeto que deixou de servir é avisado, não quebra")
	book.restore({"recipes": [{"form": "corte", "components": ["forca"]}], "bar": [0]})
	check(book.objects("corte") == ["forca"] and book.at_slot(0) == "corte", "O formato mais antigo continua abrindo")
	for junk in [null, [], {"configs": [], "bar": {}}, {"configs": {"corte": null}, "bar": [null]}]:
		book.restore(junk)
	check(book.configs.is_empty(), "Dados estragados viram montagem vazia")

func label_text(node: Control) -> String:
	return " | ".join(node.find_children("*", "Label", true, false).map(func(n): return n.text))

func windows() -> void:
	var tip: Control = UiItemTooltip.build("martelo")
	var text: String = label_text(tip)
	check(text.contains("Sequência") and text.contains("2 golpes") and text.contains("Golpe final") and text.contains("derruba por 1,0 s") and not text.contains("Alvos"), "Dica da marreta mostra a sequência e o que o golpe final faz")
	tip.free()
	for id in weapons().filter(func(w): return Items.info(w).has("unico")):
		tip = UiItemTooltip.build(id)
		var powers: Array = Uniques.lines(Items.info(id)["unico"])
		check(not powers.is_empty() and powers.all(func(line): return label_text(tip).contains(line)), "A ficha conta o efeito próprio: " + str(Items.info(id)["name"]))
		tip.free()
	tip = UiItemTooltip.build("arco")
	check(not label_text(tip).contains("Sequência") and label_text(tip).contains("para no primeiro"), "Dica do arco continua de um tiro")
	tip.free()
	game.inventory.restore({"stacks": {"sword": 1}, "equipped": "sword"})
	game.ui.toggle_techniques()
	var win: UiTechniqueWindow = game.ui.tech_window
	win.select("corte_giratorio")
	text = label_text(win)
	check(text.contains("dá a volta inteira") and text.contains("da arma") and not text.contains("Alvos"), "Janela mostra os movimentos da habilidade")
	win.select("estocada_tripla")
	check(win.steps_box.get_child_count() == 4, "Habilidade de outra arma mostra os movimentos sem números")
	game.ui.toggle_techniques()

# --- the effects -----------------------------------------------------------------

func foe_at(gap: float, kind: String = "corrompido") -> DungeonEnemy:
	p.position = game.layout.to_world(game.layout.spawn + Vector2i(1, 1))
	p.reset_transients()
	p.health = p.max_health
	p.stamina = p.max_stamina
	p.facing = Vector3.RIGHT
	p.attack_facing = Vector3.RIGHT
	for e in game.enemies.duplicate():
		if e.summoned:
			game.enemies.erase(e)
			e.queue_free()
	var e: DungeonEnemy = game.spawn_enemy(kind, p.position + Vector3(gap, 0, 0), 1)
	e.set_physics_process(false)
	e.aggro = true
	return e

func moves() -> void:
	var sheet := CharacterSheet.new()
	TechniqueMoves.reset()
	var answer: Dictionary = Techniques.stats(sheet, "contra_ataque", [], "sword")
	check(TechniqueMoves.refusal(answer).contains("aparar") and TechniqueMoves.refusal(Techniques.stats(sheet, "corte", [], "sword")) == "", "Resposta só sai depois de aparar")
	TechniqueMoves.parried()
	check(TechniqueMoves.refusal(answer) == "", "Logo depois de aparar, a Resposta sai")
	await frames(70)
	check(TechniqueMoves.refusal(answer) != "", "Passou o tempo, a Resposta não sai mais")
	game.inventory.restore({"stacks": {"sword": 1}, "equipped": "sword"})
	p.refresh_weapon()
	var pommel: Dictionary = Techniques.stats(sheet, "golpe_pomo", [], "sword")
	check(TechniqueMoves.striker(Techniques.step(pommel, 0), "sword") == "" and TechniqueMoves.striker(Techniques.step(pommel, 1), "sword") == "sword", "Golpe de pomo bate com a mão e depois com a lâmina")
	# What happens to whoever is touched.
	var e: DungeonEnemy = foe_at(2.4)
	e.stagger = 0.3
	TechniqueMoves.on_land(game, e, {"puxa": 1.0})
	var start: float = e.position.x
	e.set_physics_process(true)
	await frames(40)
	e.set_physics_process(false)
	check(absf(start - e.position.x - 1.0) < 0.2, "Puxão traz o monstro 1 m para perto (%.2f m)" % (start - e.position.x))
	e = foe_at(1.2)
	e.stagger = 0.3
	TechniqueMoves.on_land(game, e, {"puxa": 5.0})
	check(e.impulse.length() < 4.0, "O puxão para antes de encostar no aventureiro")
	e = foe_at(1.5)
	e.stagger = 0.3
	TechniqueMoves.on_land(game, e, {"derruba": 1.2})
	await frames(20)
	check(TechniqueMoves.fallen(e) and e.stagger > 1.0 and e.visual.rotation.x < deg_to_rad(-60.0), "Derrubar deixa o monstro deitado e tonto")
	await frames(80)
	check(not TechniqueMoves.fallen(e) and absf(e.visual.rotation.x) < 0.02, "E ele levanta")
	TechniqueMoves.on_land(game, e, {"derruba": 1.2, "puxa": 1.0})
	check(not TechniqueMoves.fallen(e) and e.impulse == Vector3.ZERO, "Quem acabou de cair não cai de novo em seguida")
	e = foe_at(1.5)
	e.firm = 1.0
	e.windup = 0.4
	TechniqueMoves.on_land(game, e, {"derruba": 1.0})
	check(TechniqueMoves.fallen(e) and e.windup == 0.0, "O finalizador derruba até quem está firme e corta o golpe dele")
	e = foe_at(1.5)
	e.boss = true
	TechniqueMoves.on_land(game, e, {"derruba": 1.0, "puxa": 1.0})
	check(not TechniqueMoves.fallen(e) and e.impulse == Vector3.ZERO, "Guarda do fundo não cai nem é puxado")
	e.boss = false
	e = foe_at(1.5)
	e.stats["escudo"] = 0.7
	TechniqueMoves.on_land(game, e, {"abre": 3.5})
	check(is_equal_approx(e.guard_open, 3.5), "Golpe de pomo abre o escudo")
	# The weapon seen grows with its hitbox and goes back.
	game.inventory.equip("sword")
	p.refresh_weapon()
	p.attack_item = "sword"
	var part: Node3D = p.held_weapon.get_children().filter(func(n): return n is Node3D)[0]
	var rest: Transform3D = part.transform
	TechniqueMoves.begin(p, Techniques.step(Techniques.stats(sheet, "corte", ["alcance"], "sword"), 0), 0.2)
	var grown: float = part.transform.basis.y.length() / rest.basis.y.length()
	check(absf((grown - 1.0) * TechniqueMoves._size(p.held_weapon).end.y - 0.3) < 0.01, "Braço longo estica também a lâmina que se vê")
	await create_timer(0.5).timeout
	check(part.transform.is_equal_approx(rest), "Depois do golpe a lâmina volta ao tamanho")

## Throwing the weapon uses the projectile and its ammunition rules as they are.
func thrown() -> void:
	var sheet := CharacterSheet.new()
	var e: DungeonEnemy = foe_at(4.0)
	game.inventory.restore({"stacks": {"adaga": 1}, "equipped": "adaga"})
	p.refresh_weapon()
	var s: Dictionary = Techniques.step(Techniques.stats(sheet, "arremesso_adaga", [], "adaga"), 0)
	check(p.attack(s), "Arremessar a lâmina sai com a adaga")
	game.resolve_player_attack()
	check(game.inventory.count("adaga") == 0 and game.inventory.equipped == "", "A adaga sai da mão e da mochila")
	await frames(40)
	check(e.health < e.maximum_health and int(e.stuck.get("adaga", 0)) == 1, "Ela acerta de longe e fica presa no monstro")
	e = foe_at(-3.0)
	game.inventory.restore({"stacks": {"adaga": 1}, "equipped": "adaga"})
	p.refresh_weapon()
	var before: int = _on_ground("adaga")
	p.attack(s)
	game.resolve_player_attack()
	await frames(90)
	check(_on_ground("adaga") == before + 1, "Se errar, ela fica no chão para pegar de volta")
	game.inventory.restore({"stacks": {"sword": 1}, "equipped": "sword"})

func _on_ground(id: String) -> int:
	var n: int = 0
	for c in game.containers:
		n += int(c["items"].get(id, 0))
	return n

## Everything through the player (--integrado).
func played() -> void:
	game.sheet.enabled = true
	for branch in ProficiencyTree.DATA:
		game.sheet.xp[branch] = ProficiencyTree.xp_for_level(12)
	p.set_physics_process(true)
	var e: DungeonEnemy = foe_at(-1.2)
	await use("corte_giratorio", "sword")
	check(e.health < e.maximum_health, "Corte giratório acerta quem está atrás")
	e = foe_at(3.6)
	var from: Vector3 = p.position
	await use("investida", "spear")
	check((p.position - from).x > 1.5 and e.health < e.maximum_health, "Investida corre e a ponta fere no caminho (%.1f m)" % (p.position - from).x)
	e = foe_at(8.0)
	from = p.position
	await use("corte_recuo", "sword")
	check((p.position - from).x < -1.2, "Corte de recuo leva o aventureiro para trás (%.1f m)" % (p.position - from).x)
	e = foe_at(1.0)
	e.stats["knockback"] = 0.0
	e.maximum_health = 900.0
	e.health = 900.0
	await use("sequencia", "")
	var three: Dictionary = Techniques.stats(game.sheet, "sequencia", [], "")
	check(900.0 - e.health > float(three["damage"]) * 3.0, "Sequência de socos: os três acertam (%.0f)" % (900.0 - e.health))
	e = foe_at(1.3)
	e.maximum_health = 900.0
	e.health = 900.0
	await use("golpe_esmagador", "maca")
	check(TechniqueMoves.fallen(e), "Golpe esmagador derruba")
	TechniqueMoves.reset()
	e = foe_at(1.2)
	game.techniques.assign(0, "contra_ataque")
	game.inventory.restore({"stacks": {"sword": 1}, "equipped": "sword"})
	check(not p.use_technique(0, false), "Resposta sem aparar é recusada")
	await whole_combos()
	await every_form()
	p.set_physics_process(false)

## A dummy that does not move, fall or die, `gap` metres ahead.
func dummy(gap: float) -> DungeonEnemy:
	var e: DungeonEnemy = foe_at(gap)
	e.maximum_health = 99999.0
	e.health = 99999.0
	e.boss = true
	return e

## The normal combo of every weapon really lands blow after blow.
func whole_combos() -> void:
	var short: Array = []
	for id in weapons(true):
		var e: DungeonEnemy = dummy(1.15)
		var form_id: String = Techniques.forms_for(id)[0]
		var s: Dictionary = Techniques.stats(game.sheet, form_id, [], id)
		var hits: Array = []
		var before: float = e.health
		game.inventory.restore({"stacks": {id: 1} if id != "" else {}, "equipped": id})
		p.refresh_weapon()
		game.techniques.recharge.clear()
		game.techniques.assign(0, form_id)
		p.stamina = p.max_stamina
		p.use_technique(0, false)
		for i in ceili(Techniques.duration(s) * 60.0) + 60:
			await physics_frame
			if e.health < before - 0.01:
				hits.append(roundi(before - e.health))
				before = e.health
		if hits.size() < Techniques.steps(s).size():
			short.append("%s %d de %d" % [weapon_name(id), hits.size(), Techniques.steps(s).size()])
	none(short, "O combo de toda arma acerta em todos os passos, a 1,15 m")

## Every habilidade touches someone standing where it is meant to be used.
func every_form() -> void:
	var missed: Array = []
	for form_id in Techniques.FORMS:
		if Techniques.basic(form_id):
			continue
		var held: String = weapons().filter(func(id): return Techniques.form_fits(form_id, id))[0]
		var e: DungeonEnemy = dummy(1.3 if form_id != "golpe_salto" else 2.6)
		game.inventory.restore({"stacks": {held: 1, "flecha": 10, "virote": 5} if held != "" else {}, "equipped": held})
		p.refresh_weapon()
		game.techniques.recharge.clear()
		game.techniques.assign(0, form_id)
		p.stamina = p.max_stamina
		TechniqueMoves.parried()
		var out: bool = p.use_technique(0, false)
		await frames(ceili(Techniques.duration(Techniques.stats(game.sheet, form_id, [], held)) * 60.0) + 40)
		if not out or e.health >= e.maximum_health:
			missed.append("%s com %s%s" % [form_id, weapon_name(held), "" if out else " (não saiu)"])
	none(missed, "Toda habilidade acerta quem está à frente dela")

func use(form_id: String, weapon: String) -> void:
	game.inventory.restore({"stacks": {weapon: 1} if weapon != "" else {}, "equipped": weapon})
	p.refresh_weapon()
	game.techniques.recharge.clear()
	game.techniques.assign(0, form_id)
	p.facing = Vector3.RIGHT
	p.stamina = p.max_stamina
	check(p.use_technique(0, false), "%s sai" % Techniques.form_name(form_id))
	await frames(ceili(Techniques.duration(Techniques.stats(game.sheet, form_id, [], weapon)) * 60.0) + 20)
