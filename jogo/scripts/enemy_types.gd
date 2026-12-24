extends RefCounted
class_name EnemyTypes
## Monster types loaded from data/inimigos.json, and the blows each one knows:
## "golpes" of a type names entries of the shared catalogue at the top of the
## file ("golpes"), or changes them ({"base": "curto", ...}).

const PATH := "res://data/inimigos.json"
static var DATA: Dictionary = _load()
static var BLOWS: Dictionary = DataFile.read(PATH, "golpes").get("golpes", {})
static var _known: Dictionary = {}

static func _load() -> Dictionary:
	return DataFile.read(PATH, "inimigos").get("inimigos", {})

static func info(kind: String) -> Dictionary:
	return DATA.get(kind, {})

static func display_name(kind: String) -> String:
	return str(TranslationServer.translate(str(info(kind).get("name", kind))))

## Blows of a type: id -> {"id", "passos", "tipo", "peso", "de", "ate"...}.
static func blows(kind: String) -> Dictionary:
	if _known.has(kind):
		return _known[kind]
	var out: Dictionary = {}
	for entry in info(kind).get("golpes", ["curto"]):
		var blow: Dictionary = {}
		if entry is Dictionary:
			blow = BLOWS.get(str(entry.get("base", "")), {}).duplicate(true)
			blow.merge(entry, true)
			blow["id"] = str(entry.get("id", entry.get("base", "golpe")))
		else:
			blow = BLOWS.get(str(entry), {}).duplicate(true)
			blow["id"] = str(entry)
		if blow.get("passos", []).is_empty():
			push_error("Golpe sem passos em inimigos.json: %s de %s" % [blow["id"], kind])
			continue
		out[blow["id"]] = blow
	_known[kind] = out
	return out
