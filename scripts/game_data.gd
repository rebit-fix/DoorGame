class_name GameData
extends RefCounted
## Shared definitions and small data helpers.

const SHARED_PATH := "res://data/shared.json"
const LEVEL_DIR := "res://data/levels"

static var _shared: Dictionary = {}
static var _levels: Dictionary = {}
static var body_font: SystemFont
static var display_font: SystemFont
static var mono_font: SystemFont


static func shared() -> Dictionary:
	if _shared.is_empty():
		_shared = _read_json(SHARED_PATH)
	return _shared


static func region_def(region_id: String) -> Dictionary:
	var regs: Dictionary = shared().get("regions", {})
	return regs.get(region_id, {})


static func region_name(region_id: String) -> String:
	return str(region_def(region_id).get("name", region_id))


static func nav_def(ref: String) -> Dictionary:
	return shared().get("nav_landmarks", {}).get(ref, {})


static func struct_def(ref: String) -> Dictionary:
	return shared().get("struct_landmarks", {}).get(ref, {})


static func load_level(level_id: String) -> LevelModel:
	if _levels.has(level_id):
		return _levels[level_id]
	var data := _read_json("%s/%s.json" % [LEVEL_DIR, level_id])
	if data.is_empty():
		push_error("Missing level data: " + level_id)
		return null
	var model := LevelModel.from_dict(data, shared())
	_levels[level_id] = model
	return model


static func level_ids() -> Array[String]:
	return ["chapter_0", "chapter_1", "chapter_2", "chapter_3", "chapter_4", "chapter_5", "chapter_6"]


static func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_error("File not found: " + path)
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("Could not open: " + path)
		return {}
	var text := f.get_as_text()
	var parsed = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("Invalid JSON in " + path)
		return {}
	return parsed


static func col(hex: String, alpha: float = 1.0) -> Color:
	var c := Color(hex)
	if alpha != 1.0:
		c.a = alpha
	return c


static func mix(a: Color, b: Color, t: float) -> Color:
	return a.lerp(b, t)


static func muted(c: Color, amount: float = 0.55) -> Color:
	var h := c.h
	var s := c.s * (1.0 - amount)
	var v := c.v * (1.0 - amount * 0.25)
	return Color.from_hsv(h, s, v, c.a)


static func setup_fonts() -> void:
	if body_font != null:
		return
	body_font = SystemFont.new()
	body_font.font_names = PackedStringArray([
		"Microsoft YaHei UI", "Microsoft YaHei", "Noto Sans CJK SC",
		"Source Han Sans SC", "SimHei", "sans-serif"
	])
	body_font.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	body_font.hinting = TextServer.HINTING_LIGHT

	display_font = SystemFont.new()
	display_font.font_names = PackedStringArray([
		"Cormorant Garamond", "Palatino Linotype", "Georgia",
		"Times New Roman", "Microsoft YaHei UI", "serif"
	])
	display_font.antialiasing = TextServer.FONT_ANTIALIASING_GRAY

	mono_font = SystemFont.new()
	mono_font.font_names = PackedStringArray([
		"Cascadia Mono", "Consolas", "Microsoft YaHei UI", "monospace"
	])
	mono_font.antialiasing = TextServer.FONT_ANTIALIASING_GRAY


static func body() -> Font:
	setup_fonts()
	return body_font


static func display() -> Font:
	setup_fonts()
	return display_font


static func mono() -> Font:
	setup_fonts()
	return mono_font
