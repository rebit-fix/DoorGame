class_name Main
extends Node2D

const SAVE_PATH := "user://save.json"
const SAVE_VERSION := 5
const LEVEL_ORDER := ["chapter_0", "chapter_1", "chapter_2", "chapter_3", "chapter_4", "chapter_5", "chapter_6"]

enum State { TITLE, PLAY, MAP, PAUSE, WIN }

var state: State = State.TITLE
var model: LevelModel
var board: BoardView
var map: MapOverlay
var hud: Hud
var sfx: Sfx

var current_id: String = ""
var visited: Dictionary = {}
var map_cells: Array = []
var marks: Dictionary = {}
var busy: bool = false
var completing: bool = false
var run_seconds: float = 0.0
var level_started: bool = false
var has_save: bool = false
var _tutorial_map: bool = false
var _tutorial_step: int = 0
var _loaded_won: bool = false

var _pending_save: Dictionary = {}
var _next_is_final: bool = false
var _debug_shot: String = ""
var _debug_shot_delay: float = 1.0
var _debug_skip_title: bool = false
var _debug_open_map: bool = false
var _debug_level: String = ""
var _debug_fresh: bool = false
var _debug_cell: String = ""
var _debug_visit: Array[String] = []
var _debug_win: bool = false
var _debug_move: int = -1
var _debug_hover: int = -1
var _debug_pause: bool = false
var _debug_route: bool = false
var _debug_map_demo: bool = false
var _debug_draw_test: bool = false


func _ready() -> void:
	GameData.setup_fonts()
	_build_background()
	board = BoardView.new()
	board.name = "Board"
	add_child(board)
	var map_layer := CanvasLayer.new()
	map_layer.name = "MapLayer"
	map_layer.layer = 10
	add_child(map_layer)
	map = MapOverlay.new()
	map.name = "MapOverlay"
	map_layer.add_child(map)
	hud = Hud.new()
	hud.name = "Hud"
	add_child(hud)
	sfx = Sfx.new()
	sfx.name = "Sfx"
	add_child(sfx)
	_connect_ui()
	_parse_debug_args()
	if _debug_fresh:
		_delete_save()
	_pending_save = _read_save()
	has_save = not _pending_save.is_empty()
	if has_save:
		var lvl := str(_pending_save.get("level", LEVEL_ORDER[0]))
		if not FileAccess.file_exists("res://data/levels/%s.json" % lvl):
			has_save = false
			_pending_save = {}
		else:
			model = GameData.load_level(lvl)
			_reset_run_state()
			_apply_save(_pending_save)
			_load_view()
	if model == null:
		model = GameData.load_level(LEVEL_ORDER[0])
		_reset_run_state()
		_load_view()
	state = State.TITLE
	board.has_focus = false
	hud.show_title(has_save)
	_apply_debug_start()


func _build_background() -> void:
	var layer := CanvasLayer.new()
	layer.layer = -10
	layer.name = "VoidLayer"
	add_child(layer)
	var rect := ColorRect.new()
	rect.size = Vector2(1600, 900)
	rect.position = Vector2.ZERO
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	var sh: Shader = load("res://shaders/void.gdshader")
	if sh != null:
		mat.shader = sh
	rect.material = mat
	layer.add_child(rect)


func _connect_ui() -> void:
	hud.continue_pressed.connect(_on_continue)
	hud.new_game_pressed.connect(_on_new_game)
	hud.resume_pressed.connect(_resume)
	hud.restart_pressed.connect(_restart)
	hud.title_pressed.connect(_to_title)
	hud.next_level_pressed.connect(_next_level)
	hud.finish_pressed.connect(_finish)
	hud.switch_level_pressed.connect(_switch_level)
	map.marks_changed.connect(_on_marks_changed)
	map.mark_placed.connect(_on_mark_placed)
	map.brush_changed.connect(_on_brush_changed)


func _process(delta: float) -> void:
	if state == State.PLAY or state == State.MAP:
		run_seconds += delta


# ---------------------------------------------------------------------------
# Level / run lifecycle
# ---------------------------------------------------------------------------

func _reset_run_state() -> void:
	current_id = model.start_id
	visited = {current_id: true}
	map_cells = []
	marks = {}
	busy = false
	completing = false
	run_seconds = 0.0
	_loaded_won = false
	_tutorial_step = 1 if model.id == "chapter_0" else 0
	_next_is_final = _is_final_level()
	if model != null:
		model.reset_state()


func _load_view() -> void:
	board.current_id = current_id
	board.visited = visited
	board.setup(model)
	board.set_current(current_id, true)
	board.has_focus = state == State.PLAY
	map.setup(model)
	map.set_state(current_id, visited, map_cells, marks, board.layout_rotation)
	hud.set_level(model)
	var c := model.cell(current_id)
	_update_cell_hud(c)
	hud.set_map_open(false)


func _load_level_fresh(level_id: String, keep_stats: bool = false) -> bool:
	var m := GameData.load_level(level_id)
	if m == null:
		return false
	var old_seconds := run_seconds
	model = m
	_reset_run_state()
	if keep_stats:
		run_seconds = old_seconds
	level_started = true
	_load_view()
	return true


func _apply_save(data: Dictionary) -> void:
	var lvl := str(data.get("level", LEVEL_ORDER[0]))
	if model == null or model.id != lvl:
		model = GameData.load_level(lvl)
		if model == null:
			return
	var cid := str(data.get("cell", model.start_id))
	if not model.cells.has(cid):
		cid = model.start_id
	current_id = cid
	visited = {}
	for v in data.get("visited", []):
		if model.cells.has(str(v)):
			visited[str(v)] = true
	visited[model.start_id] = true
	visited[current_id] = true
	if model != null:
		model.reset_state()
		var raw_world = data.get("world_state", null)
		if raw_world is Dictionary:
			for key in raw_world.keys():
				model.state[str(key)] = raw_world[key]
	map_cells = []
	for raw_cell in data.get("map_cells", []):
		if not (raw_cell is Dictionary):
			continue
		var cid2 := str(raw_cell.get("id", ""))
		var cen: Array = raw_cell.get("center", [])
		var radius := float(raw_cell.get("radius", 0.0))
		var sides := int(raw_cell.get("sides", 0))
		if cid2 == "" or cen.size() < 2 or radius <= 0.0 or sides not in [4, 6]:
			continue
		var gcell := str(raw_cell.get("game_cell", ""))
		if gcell != "" and not model.cells.has(gcell):
			gcell = ""
		map_cells.append({
			"id": cid2,
			"center": [float(cen[0]), float(cen[1])],
			"radius": radius,
			"rotation": float(raw_cell.get("rotation", 0.0)),
			"sides": sides,
			"game_cell": gcell,
		})
	marks = {}
	var raw_marks = data.get("marks", {})
	if raw_marks is Dictionary:
		for key in raw_marks.keys():
			var parts := LevelModel.split_edge_key(str(key))
			var src := str(parts[0])
			var src_cell := _find_map_cell(src)
			if src_cell.is_empty():
				continue
			var e := int(parts[1])
			if e < 0 or e >= int(src_cell.get("sides", 0)):
				continue
			var raw = raw_marks[key]
			if raw is Dictionary:
				var target := str(raw.get("target", ""))
				var target_edge := int(raw.get("target_edge", -1))
				var unsure := bool(raw.get("unsure", false))
				var has_curve: bool = raw.has("curve")
				var curve := clampf(float(raw.get("curve", 0.0)), -1.6, 1.6)
				var target_cell := _find_map_cell(target)
				if target != "" and target_cell.is_empty():
					target = ""
				if target == "":
					target_edge = -1
				elif target_edge < 0 or target_edge >= int(target_cell.get("sides", 0)):
					target_edge = -1
				if target != "" or unsure:
					var parsed_mark := {"target": target, "target_edge": target_edge, "unsure": unsure}
					if target != "" and has_curve:
						parsed_mark["curve"] = curve
					marks[str(key)] = parsed_mark
	run_seconds = float(data.get("elapsed", 0.0))
	busy = false
	completing = false
	_loaded_won = bool(data.get("won", false))
	if data.has("tutorial_step"):
		_tutorial_step = clampi(int(data.get("tutorial_step", 0)), 0, 8)
	elif model.id == "chapter_0":
		_tutorial_step = 1
		if visited.has("C"):
			_tutorial_step = 7
		elif visited.has("B"):
			_tutorial_step = 3
	else:
		_tutorial_step = 0
	level_started = true
	_next_is_final = _is_final_level()


func _on_continue() -> void:
	if has_save:
		_start_from_save()
	else:
		start_new()


func _start_from_save() -> void:
	if not level_started or model == null:
		if _pending_save.is_empty():
			start_new()
			return
		_apply_save(_pending_save)
		_load_view()
	_enter_play_state()
	if not _tutorial_active():
		hud.toast("继续上次的路。地图会记得你标过的地方。", 3.2)
	sfx.play("paper", -4)
	if _loaded_won and current_id == model.b_id:
		_win_level()


func start_new() -> void:
	_delete_save()
	has_save = false
	_pending_save = {}
	_load_level_fresh(LEVEL_ORDER[0])
	_enter_play_state()
	if not _tutorial_active():
		hud.toast("数字键对应脚下的边。每一条边都会通向某一格。", 4.0)
	sfx.play("paper", -3)
	save_game()


func _enter_play_state() -> void:
	state = State.PLAY
	busy = false
	completing = false
	level_started = true
	hud.hide_all_overlays()
	hud.set_ingame_visible(true)
	hud.set_map_open(false)
	map.close()
	board.has_focus = true
	board.clear_hover()
	board.set_goal(false)
	_next_is_final = _is_final_level()
	_tutorial_apply(true)
	if _tutorial_step == 4 and current_id == "C":
		call_deferred("_tutorial_open_c_map")


func _on_new_game() -> void:
	sfx.play("ui")
	start_new()


func _restart() -> void:
	sfx.play("ui")
	var lid := model.id
	_load_level_fresh(lid)
	_enter_play_state()
	if not _tutorial_active():
		hud.toast("本关重新开始。地图也一并清空了。", 2.8)
	save_game()


func _switch_level(level_id: String) -> void:
	if not LEVEL_ORDER.has(level_id):
		return
	sfx.play("paper")
	_load_level_fresh(level_id)
	_enter_play_state()
	if not _tutorial_active():
		hud.toast("已切换：%s" % model.title, 3.0)
	save_game()


func _next_level() -> void:
	if _next_is_final:
		_finish()
		return
	var idx := LEVEL_ORDER.find(model.id)
	if idx < 0 or idx >= LEVEL_ORDER.size() - 1:
		_finish()
		return
	var next_id: String = LEVEL_ORDER[idx + 1]
	sfx.play("paper")
	hud.hide_win()
	hud.fade_to(1.0, 0.42)
	await get_tree().create_timer(0.46).timeout
	_load_level_fresh(next_id)
	_enter_play_state()
	hud.set_ingame_visible(true)
	hud.fade_to(0.0, 0.55)
	hud.toast("%s · 地图与到访记录清空。" % model.title, 5.0)
	save_game()


func _is_final_level() -> bool:
	return model != null and LEVEL_ORDER.find(model.id) == LEVEL_ORDER.size() - 1


func _finish() -> void:
	sfx.play("paper")
	hud.hide_win()
	hud.fade_to(1.0, 0.5)
	await get_tree().create_timer(0.55).timeout
	_delete_save()
	has_save = false
	_pending_save = {}
	level_started = false
	_load_level_fresh(LEVEL_ORDER[0])
	level_started = false
	state = State.TITLE
	board.has_focus = false
	hud.show_title(false)
	hud.fade_to(0.0, 0.7)


func _to_title() -> void:
	if level_started:
		save_game()
	state = State.TITLE
	busy = false
	completing = false
	board.has_focus = false
	board.clear_hover()
	map.close()
	hud.set_map_open(false)
	hud.hide_all_overlays()
	hud.show_title(has_save)
	sfx.play("paper", -4)


# ---------------------------------------------------------------------------
# Input
# ---------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var k := event as InputEventKey
		if not k.pressed or k.echo:
			return
		match state:
			State.TITLE:
				if k.keycode == KEY_ENTER or k.keycode == KEY_KP_ENTER or k.keycode == KEY_SPACE:
					_on_continue()
				elif k.keycode == KEY_N:
					start_new()
				elif k.keycode == KEY_ESCAPE:
					get_tree().quit()
			State.PLAY:
				if k.keycode == KEY_TAB or k.keycode == KEY_M:
					open_map()
				elif k.keycode == KEY_ESCAPE:
					_pause()
				elif k.keycode == KEY_E:
					_interact()
				else:
					var edge := _edge_for_key(k.keycode)
					if edge >= 0:
						_try_move(edge)
			State.MAP:
				if map.is_dragging_cell():
					if k.keycode == KEY_ESCAPE:
						map.cancel_drag()
					elif k.keycode == KEY_TAB or k.keycode == KEY_M:
						close_map()
				elif map.is_choosing_target():
					if k.keycode == KEY_ESCAPE:
						map.cancel_target()
					elif k.keycode == KEY_ENTER or k.keycode == KEY_KP_ENTER:
						map.confirm_place()
					elif k.keycode == KEY_TAB or k.keycode == KEY_M:
						close_map()
				else:
					if k.keycode == KEY_TAB or k.keycode == KEY_M or k.keycode == KEY_ESCAPE:
						close_map()
					elif k.keycode == KEY_SPACE:
						map.cycle_brush()
					elif k.keycode == KEY_ENTER or k.keycode == KEY_KP_ENTER:
						map.confirm_place()
					elif k.keycode == KEY_Q:
						map.cycle_cell_shape()
					elif k.keycode == KEY_R:
						map.set_current_here()
					elif k.keycode == KEY_1 or k.keycode == KEY_KP_1:
						map.select_brush("cell")
					elif k.keycode == KEY_2 or k.keycode == KEY_KP_2:
						map.select_brush("link")
					elif k.keycode == KEY_3 or k.keycode == KEY_KP_3:
						map.select_brush("unsure")
					elif k.keycode == KEY_4 or k.keycode == KEY_KP_4:
						map.select_brush("erase")
					elif k.keycode == KEY_5 or k.keycode == KEY_KP_5:
						map.select_brush("move")
			State.PAUSE:
				if k.keycode == KEY_ESCAPE or k.keycode == KEY_ENTER or k.keycode == KEY_SPACE:
					_resume()
			State.WIN:
				if k.keycode == KEY_ENTER or k.keycode == KEY_KP_ENTER:
					if _next_is_final:
						_finish()
					else:
						_next_level()
		return

	if event is InputEventMouseMotion and state == State.PLAY:
		_update_hover()
		return

	if event is InputEventMouseButton and state == State.PLAY:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			_update_hover()
			if board.hover_edge >= 0:
				_try_move(board.hover_edge)


func _edge_for_key(keycode: Key) -> int:
	match keycode:
		KEY_1, KEY_KP_1:
			return 0
		KEY_2, KEY_KP_2:
			return 1
		KEY_3, KEY_KP_3:
			return 2
		KEY_4, KEY_KP_4:
			return 3
		KEY_5, KEY_KP_5:
			return 4
		KEY_6, KEY_KP_6:
			return 5
	return -1


func _update_hover() -> void:
	if model == null:
		return
	var local := board.to_local(get_global_mouse_position())
	var edge := board.pick_edge(local)
	board.set_hover(edge, "", local)


# ---------------------------------------------------------------------------
# Movement
# ---------------------------------------------------------------------------

func _try_move(edge: int) -> void:
	if state != State.PLAY or busy or completing or model == null:
		return
	var c := model.cell(current_id)
	if c == null or edge < 0 or edge >= c.sides:
		return
	var dest := model.neighbor(current_id, edge)
	if dest == "" or not model.cells.has(dest):
		return
	busy = true
	board.clear_hover()
	var dest_cell: CellData = model.cells[dest]
	var from_id := current_id
	var dur := 0.30
	board.start_walk_edge(edge, dur)
	var entry_edge := board.arrival_edge
	sfx.play("step", -5)
	await get_tree().create_timer(dur + 0.03).timeout
	current_id = dest
	visited[dest] = true
	board.visited = visited
	board.set_current(dest, true)
	map.set_state(current_id, visited, map_cells, marks, board.layout_rotation)
	map.set_last_edge(from_id, edge, dest, entry_edge)
	_update_cell_hud(dest_cell)
	save_game()
	busy = false
	_tutorial_after_move(from_id, edge, dest)
	_after_arrival(dest_cell)


func _after_arrival(c: CellData) -> void:
	if state == State.PAUSE or state == State.TITLE:
		return
	if c.id == model.b_id:
		_win_level()
		return
	for lm in c.landmarks:
		var ref := str(lm.get("ref", ""))
		if ref.begins_with("nav_"):
			var def := GameData.nav_def(ref)
			hud.toast("区域之心 · %s" % str(def.get("name", "地标")), 2.4)
			break


func _win_level() -> void:
	if completing:
		return
	completing = true
	busy = true
	board.has_focus = false
	board.set_goal(true)
	save_game()
	sfx.play("win", -2)
	await get_tree().create_timer(0.85).timeout
	state = State.WIN
	_next_is_final = _is_final_level()
	var stats := {
		"visited": visited.size(),
		"total": model.order.size(),
		"time": _fmt_time(run_seconds),
		"links": _count_links(),
		"unsure": _count_unsure(),
	}
	hud.show_win(stats, _next_is_final)
	save_game()


func _fmt_time(sec: float) -> String:
	var s := int(sec)
	return "%02d:%02d" % [s / 60, s % 60]


func _count_links() -> int:
	var n := 0
	for v in marks.values():
		if v is Dictionary and str(v.get("target", "")) != "":
			n += 1
	return n


func _count_unsure() -> int:
	var n := 0
	for v in marks.values():
		if v is Dictionary and bool(v.get("unsure", false)):
			n += 1
	return n


func _update_cell_hud(c: CellData) -> void:
	hud.set_cell(c, visited.size(), model.order.size(), _count_links(), _count_unsure())
	_update_interaction_hud()


func _update_interaction_hud() -> void:
	if model == null:
		return
	hud.set_world_state(model.state_summary())
	hud.set_interact_hint(model.interaction_prompt(current_id))


func _interact() -> void:
	if state != State.PLAY or busy or completing or model == null:
		return
	var action := model.action_for(current_id)
	if action.is_empty():
		return
	var result := model.apply_action(current_id)
	if not bool(result.get("ok", false)):
		var denied := str(result.get("message", ""))
		if denied != "":
			hud.toast(denied, 3.0)
		return
	var message := str(result.get("message", ""))
	if message != "":
		hud.toast(message, 3.0)
	board.refresh_layout()
	board.clear_hover()
	_update_interaction_hud()
	_update_cell_hud(model.cell(current_id))
	sfx.play("ui", -2)
	save_game()


# ---------------------------------------------------------------------------
# Guided first chapter
# ---------------------------------------------------------------------------

func _tutorial_active() -> bool:
	return model != null and model.id == "chapter_0" and _tutorial_step > 0


func _tutorial_apply(show_prompt: bool = false) -> void:
	if not _tutorial_active():
		board.clear_guide_edge()
		return
	var guide := -1
	match _tutorial_step:
		1:
			if current_id == "A":
				guide = 1
		3, 6:
			if current_id == "B":
				guide = 2
		5:
			if current_id == "C":
				guide = 3
		7:
			if current_id == "C":
				guide = 0
	board.set_guide_edge(guide)
	if not show_prompt:
		return
	match _tutorial_step:
		1:
			if current_id == "A":
				hud.toast("按 2 穿过门", 4.0)
		2:
			if current_id == "B":
				hud.toast("按 Tab 打开地图，点空白处画下这个房间", 5.0)
		3:
			if current_id == "B":
				hud.toast("画好了。按 3 走向下一格。", 4.0)
		5:
			if current_id == "C":
				hud.toast("按 4 返回 B，记录反向通路。", 4.5)
		6:
			if current_id == "B":
				hud.toast("反向通路已记录。按 3 再前往 C。", 4.5)
		7:
			if current_id == "C":
				hud.toast("按 1 到达 D。", 4.0)


func _tutorial_after_move(from_id: String, edge: int, dest_id: String) -> void:
	if not _tutorial_active():
		return
	match _tutorial_step:
		1:
			if dest_id == "B":
				_tutorial_step = 2
				board.clear_guide_edge()
				hud.toast("按 Tab 打开地图，点空白处画下这个房间", 5.0)
				save_game()
		2:
			if dest_id == "B":
				_tutorial_apply(true)
		3:
			if dest_id == "C":
				_tutorial_step = 4
				board.clear_guide_edge()
				save_game()
				call_deferred("_tutorial_open_c_map")
		5:
			if dest_id == "B":
				_tutorial_step = 6
				_tutorial_record_reverse()
				board.set_guide_edge(2)
				hud.toast("反向通路已记录。按 3 再前往 C。", 4.5)
				save_game()
		6:
			if dest_id == "C":
				_tutorial_step = 7
				board.set_guide_edge(0)
				hud.toast("按 1 到达 D。", 4.0)
				save_game()
		7:
			if dest_id == "D":
				_tutorial_step = 8
				board.clear_guide_edge()
				save_game()
	_tutorial_apply(false)


func _tutorial_map_opened() -> void:
	if not _tutorial_active():
		return
	match _tutorial_step:
		2:
			if not _tutorial_has_game_cell("B"):
				map.select_brush("cell")
				map.set_tutorial_hint("点空白处画下这个房间")
		3:
			map.set_tutorial_hint("画好了。按 Tab 关地图，然后按 3。")
		4:
			map.select_brush("cell")
			map.set_tutorial_hint("点上一格的 3 号边")
		5:
			map.set_tutorial_hint("按 Tab 关地图，然后按 4 返回 B。")


func _tutorial_open_c_map() -> void:
	if not _tutorial_active() or _tutorial_step != 4 or state != State.PLAY or current_id != "C":
		return
	open_map()
	map.select_brush("cell")
	map.set_tutorial_hint("点上一格的 3 号边")
	_tutorial_check_map()


func _tutorial_check_map() -> void:
	if not _tutorial_active():
		return
	if _tutorial_step == 2 and _tutorial_has_game_cell("B"):
		_tutorial_step = 3
		board.set_guide_edge(2)
		if state == State.MAP:
			map.set_tutorial_hint("画好了。按 Tab 关地图，然后按 3。")
		save_game()
	elif _tutorial_step == 4 and _tutorial_has_game_cell("C"):
		_tutorial_step = 5
		map.clear_tutorial_hint()
		save_game()
		call_deferred("_tutorial_finish_c_drawing")


func _tutorial_finish_c_drawing() -> void:
	if not _tutorial_active() or _tutorial_step != 5:
		return
	var b := _tutorial_map_cell("B")
	var c := _tutorial_map_cell("C")
	if not b.is_empty() and not c.is_empty():
		map.set_tutorial_link(str(b.get("id", "")), 2, str(c.get("id", "")), 3, true)
	await get_tree().create_timer(0.55).timeout
	if not _tutorial_active() or _tutorial_step != 5:
		return
	if state == State.MAP:
		close_map()
	else:
		board.set_guide_edge(3)
		hud.toast("按 4 返回 B，记录反向通路。", 4.5)
	save_game()


func _tutorial_record_reverse() -> void:
	var b := _tutorial_map_cell("B")
	var c := _tutorial_map_cell("C")
	if b.is_empty() or c.is_empty():
		return
	map.set_tutorial_link(str(b.get("id", "")), 2, str(c.get("id", "")), 3, false)
	map.set_tutorial_link(str(c.get("id", "")), 3, str(b.get("id", "")), 2, false)


func _tutorial_has_game_cell(gid: String) -> bool:
	return not _tutorial_map_cell(gid).is_empty()


func _tutorial_map_cell(gid: String) -> Dictionary:
	for c in map_cells:
		if c is Dictionary and str(c.get("game_cell", "")) == gid:
			return c
	return {}


# ---------------------------------------------------------------------------
# Map & pause
# ---------------------------------------------------------------------------

func open_map() -> void:
	if state != State.PLAY or busy or completing:
		return
	state = State.MAP
	board.clear_hover()
	board.has_focus = false
	map.set_state(current_id, visited, map_cells, marks, board.layout_rotation, false)
	map.open()
	hud.set_map_open(true)
	hud.set_ingame_visible(false)
	_tutorial_map_opened()
	sfx.play("paper", -2)
	if not _tutorial_map:
		_tutorial_map = true


func close_map() -> void:
	if state != State.MAP:
		return
	map.close()
	state = State.PLAY
	board.has_focus = true
	hud.set_map_open(false)
	hud.set_ingame_visible(true)
	sfx.play("paper", -5)
	_update_hover()
	_tutorial_apply(true)


func _pause() -> void:
	if state != State.PLAY or busy:
		return
	state = State.PAUSE
	board.has_focus = false
	board.clear_hover()
	hud.show_pause()
	hud.set_ingame_visible(false)
	sfx.play("ui")


func _resume() -> void:
	if state != State.PAUSE:
		return
	state = State.PLAY
	hud.hide_pause()
	hud.set_ingame_visible(true)
	board.has_focus = true
	sfx.play("ui")


func _on_marks_changed() -> void:
	map_cells = map.map_cells
	marks = map.marks
	var c := model.cell(current_id)
	_update_cell_hud(c)
	_tutorial_check_map()
	save_game()


func _on_mark_placed(kind: String) -> void:
	if kind != "erase":
		sfx.play("mark", -4)


func _on_brush_changed(_brush: String) -> void:
	sfx.play("ui", -8)


# ---------------------------------------------------------------------------
# Save
# ---------------------------------------------------------------------------

func save_game() -> void:
	if not level_started or model == null:
		return
	var data := {
		"version": SAVE_VERSION,
		"level": model.id,
		"cell": current_id,
		"visited": visited.keys(),
		"map_cells": map_cells.duplicate(true),
		"marks": marks.duplicate(true),
		"elapsed": run_seconds,
		"won": state == State.WIN or completing,
		"tutorial_step": _tutorial_step,
		"world_state": model.state.duplicate(true),
	}
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(data, "\t"))
	f.close()
	has_save = true
	_pending_save = data


func _find_map_cell(cid: String) -> Dictionary:
	for c in map_cells:
		if c is Dictionary and str(c.get("id", "")) == cid:
			return c
	return {}


func _read_save() -> Dictionary:
	if not FileAccess.file_exists(SAVE_PATH):
		return {}
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return {}
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	if int(parsed.get("version", 0)) != SAVE_VERSION:
		return {}
	return parsed


func _delete_save() -> void:
	has_save = false
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))


# ---------------------------------------------------------------------------
# Debug helpers (harmless in normal play)
# ---------------------------------------------------------------------------

func _parse_debug_args() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg == "--skip-title":
			_debug_skip_title = true
		elif arg == "--map":
			_debug_open_map = true
		elif arg == "--fresh":
			_debug_fresh = true
		elif arg.begins_with("--level="):
			_debug_level = arg.substr(8)
		elif arg.begins_with("--shot="):
			_debug_shot = arg.substr(7)
		elif arg.begins_with("--shot-delay="):
			_debug_shot_delay = float(arg.substr(13))
		elif arg.begins_with("--cell="):
			_debug_cell = arg.substr(7)
		elif arg.begins_with("--visit="):
			for v in arg.substr(8).split(","):
				if v != "":
					_debug_visit.append(v)
		elif arg == "--map-demo":
			_debug_map_demo = true
		elif arg == "--draw-test":
			_debug_draw_test = true
		elif arg == "--win":
			_debug_win = true
		elif arg.begins_with("--move="):
			_debug_move = int(arg.substr(7)) - 1
		elif arg.begins_with("--hover="):
			_debug_hover = int(arg.substr(8)) - 1
		elif arg == "--pause":
			_debug_pause = true
		elif arg == "--route":
			_debug_route = true
	if _debug_shot != "":
		call_deferred("_debug_take_shot")


func _apply_debug_start() -> void:
	if _debug_fresh:
		has_save = false
		_pending_save = {}
	if _debug_level != "":
		_load_level_fresh(_debug_level)
		_enter_play_state()
	elif _debug_skip_title:
		if has_save:
			_start_from_save()
		else:
			start_new()
	elif _debug_fresh:
		_load_level_fresh(LEVEL_ORDER[0])
		_reset_run_state()
		_load_view()
		state = State.TITLE
		hud.show_title(false)
	_apply_debug_state()
	if _debug_skip_title and _debug_open_map and _debug_move < 0 and not _debug_route:
		await get_tree().process_frame
		open_map()


func _apply_debug_state() -> void:
	if model == null:
		return
	for v in _debug_visit:
		if model.cells.has(v):
			visited[v] = true
	if _debug_cell != "" and model.cells.has(_debug_cell):
		current_id = _debug_cell
		visited[current_id] = true
	if _debug_visit.size() > 0 or _debug_cell != "":
		board.visited = visited
		board.set_current(current_id, true)
		map.set_state(current_id, visited, map_cells, marks, board.layout_rotation)
		_update_cell_hud(model.cell(current_id))
	if _debug_map_demo and _debug_move < 0:
		_setup_map_demo()
	if _debug_win:
		state = State.WIN
		board.has_focus = false
		var stats := {
			"visited": maxi(visited.size(), 18),
			"total": model.order.size(),
			"time": "06:42",
			"links": maxi(_count_links(), 7),
			"unsure": maxi(_count_unsure(), 2),
		}
		hud.show_win(stats, _is_final_level())
	if _debug_hover >= 0 and board.model != null:
		var hp := board.chip_position(_debug_hover) + Vector2(14, 16)
		board.set_hover(_debug_hover, "", hp)
	if _debug_pause:
		state = State.PLAY
		_pause()
	if _debug_move >= 0:
		call_deferred("_debug_move_later")
	if _debug_route:
		call_deferred("_debug_route_later")
	if _debug_draw_test:
		_debug_open_map = true
		call_deferred("_debug_draw_later")


func _setup_map_demo() -> void:
	map_cells = []
	marks = {}
	map.set_state(current_id, visited, map_cells, marks, board.layout_rotation)
	var c1: String = map.debug_add_cell(Vector2(610, 390), 58.0, 6, 0.0)
	var c2: String = map.debug_add_cell(Vector2(890, 440), 48.0, 4, 0.35)
	map_cells = map.map_cells
	var dc1 := map._cell_by_id(c1)
	if not dc1.is_empty():
		dc1["game_cell"] = current_id
	marks[LevelModel.edge_key(c1, 0)] = {"target": c2, "target_edge": 1, "unsure": false}
	marks[LevelModel.edge_key(c2, 1)] = {"target": c1, "target_edge": 0, "unsure": true}
	map.set_state(current_id, visited, map_cells, marks, board.layout_rotation)
	print("DEBUG MAP ALIGN scene=", board.layout_rotation, " drawn_rot=", dc1.get("rotation", 0.0))
	_debug_open_map = true


func _debug_move_later() -> void:
	await get_tree().create_timer(0.5).timeout
	_try_move(_debug_move)
	if _debug_map_demo:
		while busy:
			await get_tree().create_timer(0.05).timeout
		_setup_map_demo()


func _debug_draw_later() -> void:
	await get_tree().create_timer(0.6).timeout
	var p1 := Vector2(600, 400)
	var p2 := Vector2(660, 400)
	Input.warp_mouse(p1)
	var mm := InputEventMouseMotion.new()
	mm.position = p1
	mm.global_position = p1
	Input.parse_input_event(mm)
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = p1
	down.global_position = p1
	Input.parse_input_event(down)
	var mm2 := InputEventMouseMotion.new()
	mm2.position = p2
	mm2.global_position = p2
	Input.parse_input_event(mm2)
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = p2
	up.global_position = p2
	Input.parse_input_event(up)
	await get_tree().process_frame
	print("DEBUG DRAW CELLS: ", map.map_cells)
	if not map.map_cells.is_empty():
		var c: Dictionary = map.map_cells[0]
		var pts := map._view_verts(c)
		var edge_mid := (pts[0] + pts[1]) * 0.5
		Input.warp_mouse(edge_mid)
		var mm3 := InputEventMouseMotion.new()
		mm3.position = edge_mid
		mm3.global_position = edge_mid
		Input.parse_input_event(mm3)
		var down2 := InputEventMouseButton.new()
		down2.button_index = MOUSE_BUTTON_LEFT
		down2.pressed = true
		down2.position = edge_mid
		down2.global_position = edge_mid
		Input.parse_input_event(down2)
		var up2 := InputEventMouseButton.new()
		up2.button_index = MOUSE_BUTTON_LEFT
		up2.pressed = false
		up2.position = edge_mid
		up2.global_position = edge_mid
		Input.parse_input_event(up2)
		await get_tree().process_frame
	print("DEBUG DRAW CELLS FINAL: ", map.map_cells)
	print("DEBUG DRAW OK" if map.map_cells.size() > 1 else "DEBUG DRAW FAILED")
	# now verify that the erase tool can delete a cell
	map.select_brush("erase")
	var erase_p := Vector2(600, 400)
	Input.warp_mouse(erase_p)
	var em := InputEventMouseMotion.new()
	em.position = erase_p
	em.global_position = erase_p
	Input.parse_input_event(em)
	var ed := InputEventMouseButton.new()
	ed.button_index = MOUSE_BUTTON_LEFT
	ed.pressed = true
	ed.position = erase_p
	ed.global_position = erase_p
	Input.parse_input_event(ed)
	var eu := InputEventMouseButton.new()
	eu.button_index = MOUSE_BUTTON_LEFT
	eu.pressed = false
	eu.position = erase_p
	eu.global_position = erase_p
	Input.parse_input_event(eu)
	await get_tree().process_frame
	print("DEBUG ERASE CELLS: ", map.map_cells)
	print("DEBUG ERASE OK" if map.map_cells.size() == 1 else "DEBUG ERASE FAILED")


func _debug_route_later() -> void:
	await get_tree().create_timer(0.5).timeout
	var path := _bfs_path(current_id, model.b_id)
	print("DEBUG ROUTE path: ", path)
	for i in range(1, path.size()):
		var before := current_id
		var target := str(path[i])
		var edge := model.edge_to_neighbor(before, target)
		if edge < 0:
			print("DEBUG ROUTE no edge from ", before, " to ", target)
			return
		print("DEBUG ROUTE step edge=", edge, " from=", before, " to=", target)
		_try_move(edge)
		var waited := 0.0
		while busy and waited < 2.0:
			await get_tree().create_timer(0.1).timeout
			waited += 0.1
		if current_id == before:
			print("DEBUG ROUTE stuck at ", before)
			return
	print("DEBUG ROUTE done at ", current_id)


func _bfs_path(start: String, goal: String) -> Array[String]:
	var q: Array[String] = [start]
	var prev: Dictionary = {start: ""}
	var head := 0
	while head < q.size():
		var u := q[head]
		head += 1
		if u == goal:
			break
		var c: CellData = model.cell(u)
		if c == null:
			continue
		for i in range(c.sides):
			var v := str(c.neighbors[i])
			if v == "" or not model.cells.has(v) or prev.has(v):
				continue
			prev[v] = u
			q.append(v)
	var out: Array[String] = []
	if not prev.has(goal):
		return out
	var cur := goal
	while cur != "":
		out.push_front(cur)
		cur = str(prev[cur])
	return out


func _debug_take_shot() -> void:
	await get_tree().create_timer(maxf(_debug_shot_delay, 0.1)).timeout
	if _debug_open_map and state == State.PLAY:
		open_map()
		await get_tree().create_timer(0.5).timeout
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var path := _debug_shot
	if path.begins_with("user://") or path.begins_with("res://"):
		path = ProjectSettings.globalize_path(path)
	img.save_png(path)
	print("SHOT: ", path)
	get_tree().quit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and level_started:
		save_game()
