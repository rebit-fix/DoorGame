class_name MapOverlay
extends Control

signal marks_changed
signal mark_placed(kind: String)
signal brush_changed(brush: String)

const PAPER := Color("#e9dfc9")
const INK := Color("#25313a")
const LINK := Color("#3b5b63")
const AMBER := Color("#a8742d")
const GOLD := Color("#9a712f")
const TRAIL := Color("#1f9d8f")

var model: LevelModel
var current_id: String = ""
var visited: Dictionary = {}
## Rotation of the current game cell in the scene. The hand-drawn map rotates
## as a whole around the current drawn cell so its edges match the scene.
var scene_rotation: float = 0.0
var map_rotation: float = 0.0
var _map_pivot: Vector2 = Vector2(800, 450)
## Screen-space pan/zoom of the whole drawing. Pan resets when the player moves
## to another game cell; zoom is kept during a run.
var view_pan: Vector2 = Vector2.ZERO
var view_zoom: float = 1.0
var panning: bool = false
var pan_button: int = 0
var pan_last: Vector2 = Vector2.ZERO
## Move/rotate tool state.
var selected_cell_id: String = ""
var cell_drag_mode: String = ""
var cell_drag_id: String = ""
var cell_drag_start: Vector2 = Vector2.ZERO
var cell_drag_center: Vector2 = Vector2.ZERO
var cell_drag_rot: float = 0.0
var cell_drag_angle: float = 0.0
var cell_drag_origins: Dictionary = {}
## Manual curve editing for connection routes.
var hover_bend_key: String = ""
var bend_drag_active: bool = false
var bend_drag_moved: bool = false
var bend_mark_key: String = ""
var bend_mid: Vector2 = Vector2.ZERO
var bend_normal: Vector2 = Vector2.ZERO
var bend_dist: float = 1.0
## Player-drawn map cells. Plain dictionaries so they round-trip through JSON:
## { "id": "m1", "center": [x, y], "radius": 52.0, "rotation": 0.0,
##   "sides": 6, "game_cell": "w1" }
## game_cell is optional: it links a drawn cell to the real game cell it means.
## Several drawn cells may link to the same game cell; all of them share the
## map's edge frame and are highlighted. The whole drawing rotates rigidly.
var map_cells: Array = []
var marks: Dictionary = {}
## Cached curved routes (raw paper coordinates) for map connections.
var _routes: Dictionary = {}
var _routes_dirty: bool = true
var _routes_built_ms: int = 0
var _route_obstacles: Array = []
var _route_grid: Dictionary = {}
## The edge used by the most recent move. Drawn only if the previous game cell
## has at least one hand-drawn representation in the map.
var last_from_cell: String = ""
var last_from_edge: int = -1
var last_to_cell: String = ""
var last_to_edge: int = -1

var brush: String = "cell"
var cell_sides: int = 6
var hover_key: String = ""
var hover_link_key: String = ""
var hover_cell_id: String = ""
var hover_screen: Vector2 = Vector2.ZERO
var pending_link_key: String = ""
var target_hover_cell: String = ""
var target_hover_edge: int = -1
var time: float = 0.0

var drag_active: bool = false
var drag_start: Vector2 = Vector2.ZERO
var drag_now: Vector2 = Vector2.ZERO

var panel_rect := Rect2(92, 58, 1416, 784)
var paper_rect := Rect2(132, 156, 1336, 556)
var _brush_rects: Dictionary = {}
var _noise: Array = []
var _stains: Array = []
var _next_id: int = 1
var _status_text: String = ""
var _status_timer: float = 0.0
## Persistent tutorial banner shown inside the map.
var tutorial_hint: String = ""


func _ready() -> void:
	visible = false
	position = Vector2.ZERO
	size = Vector2(1600, 900)
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_process(true)
	var rng := RandomNumberGenerator.new()
	rng.seed = 44021
	for i in range(150):
		_noise.append({
			"p": Vector2(rng.randf_range(panel_rect.position.x, panel_rect.end.x), rng.randf_range(panel_rect.position.y, panel_rect.end.y)),
			"r": rng.randf_range(0.4, 1.5),
			"a": rng.randf_range(0.012, 0.04),
		})
	for i in range(4):
		_stains.append({
			"p": Vector2(rng.randf_range(200, 1400), rng.randf_range(180, 720)),
			"r": rng.randf_range(30, 90),
			"a": rng.randf_range(0.012, 0.026),
		})
	_brush_rects = {
		"cell": Rect2(150, 760, 100, 40),
		"link": Rect2(262, 760, 100, 40),
		"unsure": Rect2(374, 760, 100, 40),
		"erase": Rect2(486, 760, 100, 40),
		"move": Rect2(598, 760, 100, 40),
	}


func setup(level: LevelModel) -> void:
	model = level
	view_pan = Vector2.ZERO
	view_zoom = 1.0
	panning = false
	pan_button = 0
	cell_drag_mode = ""
	selected_cell_id = ""
	cell_drag_origins.clear()
	_reset_bend_state()
	clear_last_edge()
	_invalidate_routes()
	queue_redraw()


func _reset_bend_state() -> void:
	hover_bend_key = ""
	bend_drag_active = false
	bend_drag_moved = false
	bend_mark_key = ""
	bend_mid = Vector2.ZERO
	bend_normal = Vector2.ZERO
	bend_dist = 1.0


func _invalidate_routes() -> void:
	_routes_dirty = true


func set_last_edge(from_cell: String, from_edge: int, to_cell: String, to_edge: int) -> void:
	last_from_cell = from_cell
	last_from_edge = from_edge
	last_to_cell = to_cell
	last_to_edge = to_edge
	queue_redraw()


func clear_last_edge() -> void:
	last_from_cell = ""
	last_from_edge = -1
	last_to_cell = ""
	last_to_edge = -1


func set_state(cid: String, visited_cells: Dictionary, cells: Array, mark_map: Dictionary, scene_rot: float = 0.0, align: bool = true) -> void:
	current_id = cid
	visited = visited_cells
	map_cells = cells
	marks = mark_map
	scene_rotation = scene_rot
	cell_sides = 6
	if model != null and model.cells.has(cid):
		cell_sides = model.cells[cid].sides
	_clean_cells()
	_next_id = 1
	for c in map_cells:
		var n := int(str(c.get("id", "m0")).trim_prefix("m"))
		_next_id = maxi(_next_id, n + 1)
	if map_cells.is_empty():
		map_rotation = 0.0
		_map_pivot = paper_rect.get_center()
		view_pan = Vector2.ZERO
	if align:
		view_pan = Vector2.ZERO
		_refresh_view_rotation()
	_sync_all_representations()
	_invalidate_routes()
	queue_redraw()


## All drawn cells that represent the current game cell share one edge frame:
## they are given the same stored rotation, so their edge numbers point the same
## way. The whole drawing is then rotated rigidly so that frame matches the
## scene's current cell edge directions.
func _refresh_view_rotation() -> void:
	if model == null or current_id == "" or not model.cells.has(current_id):
		return
	var ref := _cell_for_game(current_id)
	if ref.is_empty():
		return
	var ref_rot := float(ref.get("rotation", 0.0))
	for c in map_cells:
		if str(c.get("game_cell", "")) == current_id:
			c["rotation"] = ref_rot
	_refresh_global_alignment()
	_invalidate_routes()


func _refresh_global_alignment() -> void:
	if model == null or current_id == "" or not model.cells.has(current_id):
		return
	var ref := _cell_for_game(current_id)
	if ref.is_empty():
		return
	var pts := _cell_verts(ref)
	if pts.size() < 2:
		return
	var drawn_edge := (pts[1] - pts[0]).angle()
	var game: CellData = model.cells[current_id]
	var target_edge := game.edge_angle(0) + scene_rotation
	_map_pivot = _cell_center(ref)
	map_rotation = wrapf(target_edge - drawn_edge, -PI, PI)


func _sync_all_representations() -> void:
	var seen: Dictionary = {}
	for c in map_cells:
		var gid := str(c.get("game_cell", ""))
		if gid == "" or seen.has(gid):
			continue
		seen[gid] = true
		_sync_group_clusters(gid)


func _rotate_cluster(ids: Array[String], pivot: Vector2, delta: float) -> void:
	if absf(delta) < 0.000001:
		return
	for id in ids:
		var c := _cell_by_id(id)
		if c.is_empty():
			continue
		var cen := _cell_center(c)
		var nc := pivot + (cen - pivot).rotated(delta)
		c["center"] = [nc.x, nc.y]
		c["rotation"] = wrapf(float(c.get("rotation", 0.0)) + delta, -PI, PI)


## Rotate the reference cell and every glued structure that contains another
## drawn representation of the same game cell. All representations therefore
## keep the same rotation, and their attached blocks rotate as a whole.
func _rotate_same_game_clusters(ref_id: String, game_cell_id: String, delta: float) -> void:
	if game_cell_id == "" or absf(delta) < 0.000001:
		return
	var ref := _cell_by_id(ref_id)
	if ref.is_empty():
		return
	var processed: Dictionary = {}
	var ref_cluster := _cell_cluster(ref_id)
	_rotate_cluster(ref_cluster, _cell_center(ref), delta)
	for id in ref_cluster:
		processed[id] = true
	for c in map_cells:
		if str(c.get("game_cell", "")) != game_cell_id:
			continue
		var cid := str(c.get("id", ""))
		if cid == ref_id or processed.has(cid):
			continue
		var cl := _cell_cluster(cid)
		_rotate_cluster(cl, _cell_center(c), delta)
		for id in cl:
			processed[id] = true
	_invalidate_routes()
	queue_redraw()


## Make other representations match ref in rotation and radius. If a
## representation is part of a glued block, the whole block is rotated and
## scaled around that representation's centre.
func _sync_group_clusters(game_cell_id: String, ref_id: String = "") -> void:
	if game_cell_id == "":
		return
	var reps: Array = []
	for c in map_cells:
		if str(c.get("game_cell", "")) == game_cell_id:
			reps.append(c)
	if reps.size() < 2:
		return
	var ref: Dictionary = {}
	if ref_id != "":
		ref = _cell_by_id(ref_id)
	if ref.is_empty() or str(ref.get("game_cell", "")) != game_cell_id:
		ref = reps[0]
	var ref_cluster := _cell_cluster(str(ref.get("id", "")))
	var processed: Dictionary = {}
	for id in ref_cluster:
		processed[id] = true
	var r_rot := float(ref.get("rotation", 0.0))
	var r_radius := float(ref.get("radius", 52.0))
	for c in reps:
		var cid := str(c.get("id", ""))
		if cid == str(ref.get("id", "")):
			continue
		if ref_cluster.has(cid):
			# Same rigid cluster: force the shared rotation/size. If this makes
			# an edge no longer coincide, the link remains as a dashed line.
			c["rotation"] = r_rot
			c["radius"] = r_radius
			continue
		if processed.has(cid):
			continue
		var delta := wrapf(r_rot - float(c.get("rotation", 0.0)), -PI, PI)
		var old_radius := maxf(float(c.get("radius", 52.0)), 0.001)
		var scale := r_radius / old_radius
		if absf(delta) < 0.000001 and absf(scale - 1.0) < 0.000001:
			continue
		var cl := _cell_cluster(cid)
		var pivot := _cell_center(c)
		for id in cl:
			var cc := _cell_by_id(id)
			if cc.is_empty():
				continue
			var cen := _cell_center(cc)
			var nc := pivot + (cen - pivot).rotated(delta) * scale
			cc["center"] = [nc.x, nc.y]
			cc["rotation"] = wrapf(float(cc.get("rotation", 0.0)) + delta, -PI, PI)
			cc["radius"] = float(cc.get("radius", 52.0)) * scale
		for id in cl:
			processed[id] = true
	_invalidate_routes()
	queue_redraw()


func open() -> void:
	visible = true
	hover_key = ""
	hover_link_key = ""
	hover_cell_id = ""
	hover_screen = Vector2.ZERO
	pending_link_key = ""
	target_hover_cell = ""
	target_hover_edge = -1
	drag_active = false
	panning = false
	pan_button = 0
	cell_drag_mode = ""
	selected_cell_id = ""
	cell_drag_origins.clear()
	_reset_bend_state()
	tutorial_hint = ""
	_status_text = ""
	_status_timer = 0.0
	queue_redraw()


func close() -> void:
	visible = false
	hover_key = ""
	hover_link_key = ""
	hover_cell_id = ""
	pending_link_key = ""
	target_hover_cell = ""
	target_hover_edge = -1
	drag_active = false
	panning = false
	pan_button = 0
	cell_drag_mode = ""
	selected_cell_id = ""
	cell_drag_origins.clear()
	_reset_bend_state()
	tutorial_hint = ""


func set_tutorial_hint(text: String) -> void:
	tutorial_hint = text
	queue_redraw()


func clear_tutorial_hint() -> void:
	if tutorial_hint != "":
		tutorial_hint = ""
		queue_redraw()


## Programmatic link used by the guided first chapter. When glue is true the
## target cell is moved/rotated so the two selected edges coincide.
func set_tutorial_link(src_id: String, src_edge: int, target_id: String, target_edge: int, glue: bool = false) -> bool:
	if not _has_cell(src_id) or not _has_cell(target_id):
		return false
	var src := _cell_by_id(src_id)
	var tc := _cell_by_id(target_id)
	if src.is_empty() or tc.is_empty():
		return false
	if src_edge < 0 or src_edge >= int(src.get("sides", 0)) or target_edge < 0 or target_edge >= int(tc.get("sides", 0)):
		return false
	var key := LevelModel.edge_key(src_id, src_edge)
	var mark := _mark(key)
	mark["target"] = target_id
	mark["target_edge"] = target_edge
	mark.erase("curve")
	if glue:
		if not _glue_link(key):
			_changed("glue", false)
	else:
		_changed("link", false)
	return true


func is_choosing_target() -> bool:
	return pending_link_key != ""


func is_dragging_cell() -> bool:
	return drag_active


func cycle_brush() -> void:
	match brush:
		"cell":
			brush = "link"
		"link":
			brush = "unsure"
		"unsure":
			brush = "erase"
		"erase":
			brush = "move"
		_:
			brush = "cell"
	drag_active = false
	cell_drag_mode = ""
	cell_drag_origins.clear()
	if brush != "move":
		selected_cell_id = ""
	pending_link_key = ""
	hover_key = ""
	hover_link_key = ""
	hover_cell_id = ""
	target_hover_cell = ""
	target_hover_edge = -1
	_reset_bend_state()
	brush_changed.emit(brush)
	queue_redraw()


func select_brush(b: String) -> void:
	if b not in ["cell", "link", "unsure", "erase", "move"]:
		return
	brush = b
	drag_active = false
	pending_link_key = ""
	hover_key = ""
	hover_link_key = ""
	hover_cell_id = ""
	target_hover_cell = ""
	target_hover_edge = -1
	cell_drag_mode = ""
	cell_drag_origins.clear()
	if b != "move":
		selected_cell_id = ""
	_reset_bend_state()
	brush_changed.emit(brush)
	queue_redraw()


func cycle_cell_shape() -> void:
	cell_sides = 4 if cell_sides == 6 else 6
	_set_status("画格形状：%s" % ("正方形" if cell_sides == 4 else "六边形"))
	queue_redraw()


func cancel_target() -> void:
	pending_link_key = ""
	target_hover_cell = ""
	target_hover_edge = -1
	hover_link_key = ""
	queue_redraw()


func cancel_drag() -> void:
	drag_active = false
	queue_redraw()


func confirm_place() -> void:
	if pending_link_key != "":
		if target_hover_cell != "":
			_set_target(target_hover_cell, target_hover_edge)
		return
	if brush in ["link", "unsure", "erase"] and hover_key != "":
		_activate_edge(hover_key)


func _activate_edge(key: String) -> void:
	match brush:
		"link":
			pending_link_key = key
			target_hover_cell = ""
			target_hover_edge = -1
			hover_link_key = ""
			queue_redraw()
		"unsure":
			var mark := _mark(key)
			mark["unsure"] = not bool(mark.get("unsure", false))
			_changed("unsure")
		"erase":
			_erase(key)


func _set_target(cell_id: String, edge: int = -1) -> void:
	if pending_link_key == "" or not _has_cell(cell_id):
		return
	var src := str(LevelModel.split_edge_key(pending_link_key)[0])
	if cell_id == src:
		_set_status("不能把一条边连到同一格")
		return
	var tc := _cell_by_id(cell_id)
	var sides := int(tc.get("sides", 0))
	if edge < 0 or edge >= sides:
		edge = -1
	var source_key := pending_link_key
	var mark := _mark(source_key)
	mark["target"] = cell_id
	mark["target_edge"] = edge
	mark.erase("curve")
	if edge >= 0:
		_set_status("同一条边：边 %d ↔ 另一格的边 %d" % [int(LevelModel.split_edge_key(source_key)[1]) + 1, edge + 1])
	else:
		_set_status("已连接到另一个手绘格")
	pending_link_key = ""
	target_hover_cell = ""
	target_hover_edge = -1
	if edge >= 0:
		if not _glue_link(source_key):
			_changed("link")
	else:
		_changed("link")
	queue_redraw()


func _link_component(start_id: String, exclude_id: String, ignore_key: String = "", ignore_key2: String = "") -> Array[String]:
	var out: Array[String] = []
	var seen: Dictionary = {start_id: true}
	var stack: Array[String] = [start_id]
	while not stack.is_empty():
		var cid: String = stack.pop_back()
		out.append(cid)
		for key in marks.keys():
			if str(key) == ignore_key or str(key) == ignore_key2:
				continue
			var parts := LevelModel.split_edge_key(str(key))
			var v = marks[key]
			if not (v is Dictionary):
				continue
			var target := str(v.get("target", ""))
			var target_edge := int(v.get("target_edge", -1))
			if str(parts[0]) == cid:
				if target != "" and target_edge >= 0 and target != exclude_id and not seen.has(target) and _has_cell(target):
					seen[target] = true
					stack.append(target)
			if target == cid and target_edge >= 0:
				var sid := str(parts[0])
				if sid != exclude_id and not seen.has(sid) and _has_cell(sid):
					seen[sid] = true
					stack.append(sid)
	return out


func _cells_share_edge(a: Dictionary, b: Dictionary) -> bool:
	var pa := _cell_verts(a)
	var pb := _cell_verts(b)
	for i in range(pa.size()):
		var a0 := pa[i]
		var a1 := pa[(i + 1) % pa.size()]
		for j in range(pb.size()):
			var b0 := pb[j]
			var b1 := pb[(j + 1) % pb.size()]
			if (a0.distance_to(b0) < 1.5 and a1.distance_to(b1) < 1.5) or (a0.distance_to(b1) < 1.5 and a1.distance_to(b0) < 1.5):
				return true
	return false


func _cell_cluster(start_id: String, ignore_key: String = "", ignore_key2: String = "") -> Array[String]:
	var group: Dictionary = {}
	var queue: Array[String] = []
	for id in _link_component(start_id, "", ignore_key, ignore_key2):
		if not group.has(id):
			group[id] = true
			queue.append(id)
	while not queue.is_empty():
		var cid: String = queue.pop_back()
		var c := _cell_by_id(cid)
		if c.is_empty():
			continue
		for o in map_cells:
			var oid := str(o.get("id", ""))
			if oid == cid or group.has(oid):
				continue
			if _cells_share_edge(c, o):
				group[oid] = true
				queue.append(oid)
	var out: Array[String] = []
	for id in group.keys():
		out.append(str(id))
	return out


func _same_structure(a_id: String, b_id: String, ignore_key: String = "", ignore_key2: String = "") -> bool:
	if a_id == "" or b_id == "":
		return false
	return _cell_cluster(a_id, ignore_key, ignore_key2).has(b_id)


func _link_is_glued(key: String) -> bool:
	var parts := LevelModel.split_edge_key(key)
	var src := _cell_by_id(str(parts[0]))
	var mark = marks.get(key, null)
	if src.is_empty() or not (mark is Dictionary):
		return false
	var target := str(mark.get("target", ""))
	var target_edge := int(mark.get("target_edge", -1))
	if target == "" or target_edge < 0:
		return false
	var tc := _cell_by_id(target)
	if tc.is_empty():
		return false
	var spts := _cell_verts(src)
	var tpts := _cell_verts(tc)
	var se := int(parts[1])
	if se < 0 or se >= spts.size() or target_edge >= tpts.size():
		return false
	var p0 := spts[se]
	var p1 := spts[(se + 1) % spts.size()]
	var a0 := tpts[target_edge]
	var a1 := tpts[(target_edge + 1) % tpts.size()]
	return a0.distance_to(p1) < 0.5 and a1.distance_to(p0) < 0.5


func _glue_link(key: String) -> bool:
	var parts := LevelModel.split_edge_key(key)
	var src := _cell_by_id(str(parts[0]))
	var mark = marks.get(key, null)
	if src.is_empty() or not (mark is Dictionary):
		return false
	var target := str(mark.get("target", ""))
	var target_edge := int(mark.get("target_edge", -1))
	if target == "" or target_edge < 0:
		return false
	var tc := _cell_by_id(target)
	if tc.is_empty():
		return false
	var src_edge := int(parts[1])
	var spts := _cell_verts(src)
	var tpts := _cell_verts(tc)
	if src_edge < 0 or src_edge >= spts.size() or target_edge >= tpts.size():
		return false
	if _link_is_glued(key):
		_set_status("这两条边已经粘合")
		return false
	var back_key := LevelModel.edge_key(target, target_edge)
	if _same_structure(str(parts[0]), target, key, back_key):
		_set_status("这两格已经在同一粘连块里，不再自动粘合")
		return false
	var p0 := spts[src_edge]
	var p1 := spts[(src_edge + 1) % spts.size()]
	var a0 := tpts[target_edge]
	var a1 := tpts[(target_edge + 1) % tpts.size()]
	var len_a := p0.distance_to(p1)
	var len_b := a0.distance_to(a1)
	if len_b < 0.001:
		return false
	var s := len_a / len_b
	var rot := (p0 - p1).angle() - (a1 - a0).angle()
	var trans := p1 - (a0 * s).rotated(rot)
	var ids := _link_component(target, str(parts[0]))
	for id in ids:
		var c := _cell_by_id(id)
		if c.is_empty():
			continue
		var cen := _cell_center(c)
		var nc := (cen * s).rotated(rot) + trans
		c["center"] = [nc.x, nc.y]
		c["radius"] = float(c.get("radius", 52.0)) * s
		c["rotation"] = wrapf(float(c.get("rotation", 0.0)) + rot, -PI, PI)
	var affected: Dictionary = {}
	for id in ids:
		var ac := _cell_by_id(id)
		if ac.is_empty():
			continue
		var gid := str(ac.get("game_cell", ""))
		if gid != "":
			affected[gid] = true
	for gid in affected.keys():
		var ref_id := ""
		for id in ids:
			var rc := _cell_by_id(id)
			if not rc.is_empty() and str(rc.get("game_cell", "")) == str(gid):
				ref_id = str(rc.get("id", ""))
				break
		_sync_group_clusters(str(gid), ref_id)
	if _link_is_glued(key):
		_set_status("已粘合两条边")
	else:
		_set_status("已连接；同格代表格同步后未完全重合")
	hover_link_key = ""
	_changed("glue")
	return true


func _clear_mark_target(key: String) -> bool:
	var v = marks.get(key, null)
	if not (v is Dictionary):
		return false
	var had: bool = str(v.get("target", "")) != "" or int(v.get("target_edge", -1)) >= 0
	v["target"] = ""
	v["target_edge"] = -1
	v.erase("curve")
	if not bool(v.get("unsure", false)):
		marks.erase(key)
	return had


func _disconnect_link(key: String) -> bool:
	var parts := LevelModel.split_edge_key(key)
	var v = marks.get(key, null)
	if not (v is Dictionary):
		return false
	var target := str(v.get("target", ""))
	var target_edge := int(v.get("target_edge", -1))
	var had := _clear_mark_target(key)
	if target != "" and target_edge >= 0:
		var back := LevelModel.edge_key(target, target_edge)
		var bv = marks.get(back, null)
		if bv is Dictionary and str(bv.get("target", "")) == str(parts[0]) and int(bv.get("target_edge", -1)) == int(parts[1]):
			had = _clear_mark_target(back) or had
	if not had:
		return false
	hover_link_key = ""
	_set_status("已断开连接")
	_changed("erase", false)
	return true


func _erase(key: String) -> void:
	if marks.erase(key):
		_changed("erase", false)
		queue_redraw()


func _changed(kind: String, play_sound: bool = true) -> void:
	for key in marks.keys():
		var parts := LevelModel.split_edge_key(str(key))
		var cid := str(parts[0])
		if not _has_cell(cid):
			marks.erase(key)
			continue
		var v = marks[key]
		if not (v is Dictionary):
			marks.erase(key)
			continue
		var target := str(v.get("target", ""))
		var unsure := bool(v.get("unsure", false))
		if target != "" and not _has_cell(target):
			target = ""
			v["target"] = ""
		if target == "":
			v.erase("curve")
			if int(v.get("target_edge", -1)) != -1:
				v["target_edge"] = -1
		else:
			var tc := _cell_by_id(target)
			var te := int(v.get("target_edge", -1))
			if te < 0 or te >= int(tc.get("sides", 0)):
				v["target_edge"] = -1
		if target == "" and not unsure:
			marks.erase(key)
	_invalidate_routes()
	marks_changed.emit()
	if play_sound:
		mark_placed.emit(kind)
	queue_redraw()


func _mark(key: String) -> Dictionary:
	if not marks.has(key) or not (marks[key] is Dictionary):
		marks[key] = {"target": "", "target_edge": -1, "unsure": false}
	return marks[key]


func _mark_count(cell_id: String) -> int:
	var n := 0
	for key in marks.keys():
		var parts := LevelModel.split_edge_key(str(key))
		if str(parts[0]) != cell_id:
			continue
		var v = marks[key]
		if v is Dictionary and (str(v.get("target", "")) != "" or bool(v.get("unsure", false))):
			n += 1
	return n


func _set_status(text: String, seconds: float = 2.6) -> void:
	_status_text = text
	_status_timer = seconds


# ---------------------------------------------------------------------------
# Drawn-cell helpers
# ---------------------------------------------------------------------------

func _has_cell(cid: String) -> bool:
	return _cell_by_id(cid) != null


func _cell_by_id(cid: String) -> Dictionary:
	for c in map_cells:
		if str(c.get("id", "")) == cid:
			return c
	return {}


func _cell_center(c: Dictionary) -> Vector2:
	var cen: Array = c.get("center", [0, 0])
	return Vector2(float(cen[0]), float(cen[1]))


func _cell_verts(c: Dictionary) -> PackedVector2Array:
	var cen := _cell_center(c)
	var r := float(c.get("radius", 52.0))
	var rot := float(c.get("rotation", 0.0))
	var sides := int(c.get("sides", 6))
	var off := 0.0
	if sides == 4:
		off = PI * 0.25
	var pts := PackedVector2Array()
	for i in range(sides):
		var a := rot + off + TAU * float(i) / float(sides)
		pts.append(cen + Vector2(cos(a), sin(a)) * r)
	return pts


func _cell_edges(c: Dictionary) -> Array:
	var pts := _cell_verts(c)
	var out: Array = []
	for i in range(pts.size()):
		out.append([pts[i], pts[(i + 1) % pts.size()]])
	return out


## The drawing is rotated as one rigid sheet. The current cell's pivot is placed
## at the paper centre by default (view_pan = 0); dragging the map changes
## view_pan without changing any stored paper coordinate.
func _view_point(p: Vector2) -> Vector2:
	var origin := paper_rect.get_center() + view_pan
	if absf(map_rotation) < 0.000001:
		return origin + (p - _map_pivot) * view_zoom
	return origin + (p - _map_pivot).rotated(map_rotation) * view_zoom


func _view_center(c: Dictionary) -> Vector2:
	return _view_point(_cell_center(c))


func _view_verts(c: Dictionary) -> PackedVector2Array:
	if absf(map_rotation) < 0.000001:
		var out0 := PackedVector2Array()
		for p in _cell_verts(c):
			out0.append(_view_point(p))
		return out0
	var out := PackedVector2Array()
	for p in _cell_verts(c):
		out.append(_view_point(p))
	return out


func _map_point(screen: Vector2) -> Vector2:
	var origin := paper_rect.get_center() + view_pan
	if absf(map_rotation) < 0.000001:
		return _map_pivot + (screen - origin) / view_zoom
	return _map_pivot + ((screen - origin) / view_zoom).rotated(-map_rotation)


func _clean_cells() -> void:
	var seen: Dictionary = {}
	var out: Array = []
	for c in map_cells:
		if not (c is Dictionary):
			continue
		var cid := str(c.get("id", ""))
		if cid == "" or seen.has(cid):
			continue
		if not c.has("center") or not c.has("radius"):
			continue
		seen[cid] = true
		out.append(c)
	map_cells.clear()
	map_cells.append_array(out)


func _add_cell(center: Vector2, radius: float, sides: int, rotation: float, associate_current: bool = false) -> String:
	var cid := "m%d" % _next_id
	_next_id += 1
	var game_cell := ""
	if associate_current and current_id != "" and _cell_for_game(current_id).is_empty():
		game_cell = current_id
	map_cells.append({
		"id": cid,
		"center": [center.x, center.y],
		"radius": radius,
		"rotation": rotation,
		"sides": sides,
		"game_cell": game_cell,
	})
	_changed("cell", false)
	return cid


func _cell_for_game(game_cell_id: String) -> Dictionary:
	if game_cell_id == "":
		return {}
	for c in map_cells:
		if str(c.get("game_cell", "")) == game_cell_id:
			return c
	return {}


func _current_frame_rotation() -> float:
	if current_id == "":
		return 0.0
	var ref := _cell_for_game(current_id)
	if not ref.is_empty():
		return float(ref.get("rotation", 0.0))
	return 0.0


func _set_current_cell(cid: String, toggle: bool) -> void:
	if cid == "" or current_id == "":
		return
	var c := _cell_by_id(cid)
	if c.is_empty():
		return
	var already: bool = str(c.get("game_cell", "")) == current_id
	if toggle and already:
		c["game_cell"] = ""
		_set_status("已取消这个格子的当前标记")
	else:
		c["game_cell"] = current_id
		_set_status("已将这一格标为当前格（同一个游戏格可标多个）")
	_sync_group_clusters(current_id)
	if hover_screen != Vector2.ZERO:
		_update_hover(hover_screen)
	_changed("cell", false)


func set_current_here() -> void:
	if hover_cell_id == "":
		_set_status("把鼠标移到已画格子上，再按 R")
		return
	_set_current_cell(hover_cell_id, true)


func _delete_cell(cid: String) -> void:
	var idx := -1
	for i in range(map_cells.size()):
		if str((map_cells[i] as Dictionary).get("id", "")) == cid:
			idx = i
			break
	if idx < 0:
		return
	map_cells.remove_at(idx)
	for key in marks.keys():
		var parts := LevelModel.split_edge_key(str(key))
		var v = marks[key]
		if str(parts[0]) == cid or (v is Dictionary and str(v.get("target", "")) == cid):
			marks.erase(key)
	_changed("erase", false)
	_set_status("已删除手绘格")


func debug_add_cell(center: Vector2, radius: float, sides: int, rotation: float = 0.0) -> String:
	return _add_cell(center, radius, sides, rotation)


# ---------------------------------------------------------------------------
# Hit testing
# ---------------------------------------------------------------------------

func _edge_at_screen(screen: Vector2) -> String:
	var best := 999999.0
	var best_key := ""
	for c in map_cells:
		var cid := str(c.get("id", ""))
		var pts := _view_verts(c)
		for i in range(pts.size()):
			var q := Geometry2D.get_closest_point_to_segment(screen, pts[i], pts[(i + 1) % pts.size()])
			var d := q.distance_to(screen)
			if d < best and d <= 14.0:
				best = d
				best_key = LevelModel.edge_key(cid, i)
	return best_key


func _edge_at_screen_excluding(screen: Vector2, exclude_id: String) -> String:
	var best := 999999.0
	var best_key := ""
	for c in map_cells:
		var cid := str(c.get("id", ""))
		if cid == exclude_id:
			continue
		var pts := _view_verts(c)
		for i in range(pts.size()):
			var q := Geometry2D.get_closest_point_to_segment(screen, pts[i], pts[(i + 1) % pts.size()])
			var d := q.distance_to(screen)
			if d < best and d <= 14.0:
				best = d
				best_key = LevelModel.edge_key(cid, i)
	return best_key


func _edge_mid_view(c: Dictionary, edge: int) -> Vector2:
	var pts := _view_verts(c)
	if edge < 0 or edge >= pts.size():
		return Vector2.ZERO
	return (pts[edge] + pts[(edge + 1) % pts.size()]) * 0.5


func _link_at_screen(screen: Vector2) -> String:
	_ensure_routes()
	var best := 9.0
	var best_key := ""
	for key in marks.keys():
		var parts := LevelModel.split_edge_key(str(key))
		var v = marks[key]
		if not (v is Dictionary):
			continue
		var target := str(v.get("target", ""))
		var target_edge := int(v.get("target_edge", -1))
		if target == "" or target_edge < 0:
			continue
		var src := _cell_by_id(str(parts[0]))
		var tc := _cell_by_id(target)
		if src.is_empty() or tc.is_empty():
			continue
		var sm := _edge_mid_view(src, int(parts[1]))
		var tm := _edge_mid_view(tc, target_edge)
		var d := minf(screen.distance_to(sm), screen.distance_to(tm))
		if not _link_is_glued(str(key)):
			d = minf(d, _route_screen_distance(str(key), screen))
		if d < best:
			best = d
			best_key = str(key)
	return best_key


## Return the mark key that actually owns the cached route for this connection.
## Reciprocal edge pairs share one route, stored under the lexicographically
## smaller key (matching _ensure_routes).
func _route_key_for(key: String) -> String:
	var v = marks.get(key, null)
	if not (v is Dictionary):
		return key
	var target := str(v.get("target", ""))
	var te := int(v.get("target_edge", -1))
	if target == "" or te < 0:
		return key
	var parts := LevelModel.split_edge_key(key)
	var back := LevelModel.edge_key(target, te)
	var bv = marks.get(back, null)
	if bv is Dictionary and str(bv.get("target", "")) == str(parts[0]) and int(bv.get("target_edge", -1)) == int(parts[1]):
		return back if str(back) < str(key) else key
	return key


## Raw paper-space chord of a route: endpoints, midpoint, unit normal and length.
func _route_chord(key: String) -> Dictionary:
	var parts := LevelModel.split_edge_key(key)
	var src := _cell_by_id(str(parts[0]))
	var v = marks.get(key, null)
	if src.is_empty() or not (v is Dictionary):
		return {}
	var target := str(v.get("target", ""))
	if target == "":
		return {}
	var tc := _cell_by_id(target)
	if tc.is_empty():
		return {}
	var se := int(parts[1])
	var spts := _cell_verts(src)
	if se < 0 or se >= spts.size():
		return {}
	var p0 := (spts[se] + spts[(se + 1) % spts.size()]) * 0.5
	var te := int(v.get("target_edge", -1))
	var p1 := _cell_center(tc)
	if te >= 0:
		var tpts := _cell_verts(tc)
		if te >= tpts.size():
			return {}
		p1 = (tpts[te] + tpts[(te + 1) % tpts.size()]) * 0.5
	var d := p1 - p0
	var dist := d.length()
	if dist < 0.001:
		return {}
	return {"p0": p0, "p1": p1, "mid": (p0 + p1) * 0.5, "normal": Vector2(-d.y, d.x) / dist, "dist": dist}


func _manual_route(p0: Vector2, p1: Vector2, bend: float) -> PackedVector2Array:
	var d := p1 - p0
	var dist := d.length()
	if dist < 8.0:
		return PackedVector2Array([p0, p1])
	var nrm := Vector2(-d.y, d.x) / dist
	var steps := clampi(int(dist / 12.0) + 10, 12, 40)
	var c := (p0 + p1) * 0.5 + nrm * (bend * dist)
	return _quad_curve(p0, c, p1, steps)


func _set_route_bend(key: String, bend: float) -> void:
	var rk := _route_key_for(key)
	var v = marks.get(rk, null)
	if not (v is Dictionary):
		return
	v["curve"] = clampf(bend, -1.6, 1.6)
	_invalidate_routes()


func _clear_route_bend(key: String) -> void:
	var rk := _route_key_for(key)
	var v = marks.get(rk, null)
	if not (v is Dictionary) or not v.has("curve"):
		_set_status("这条连接没有手动弧度")
		queue_redraw()
		return
	v.erase("curve")
	_invalidate_routes()
	_set_status("已恢复自动弧度")
	_changed("edit", false)


func _begin_bend(key: String, screen: Vector2) -> void:
	var rk := _route_key_for(key)
	var ch := _route_chord(rk)
	if ch.is_empty():
		return
	bend_mark_key = rk
	bend_drag_active = true
	bend_drag_moved = false
	selected_cell_id = ""
	cell_drag_mode = ""
	hover_bend_key = rk
	bend_mid = ch.get("mid", Vector2.ZERO)
	bend_normal = ch.get("normal", Vector2.ZERO)
	bend_dist = float(ch.get("dist", 1.0))
	hover_screen = screen


## Hit-test visible connection curves in the move tool. Returns the canonical
## route key, or "" when the pointer is not close enough to a bendable curve.
func _route_at_screen(screen: Vector2) -> String:
	_ensure_routes()
	var best := 10.0
	var best_key := ""
	var seen: Dictionary = {}
	for key in marks.keys():
		var v = marks[key]
		if not (v is Dictionary) or str(v.get("target", "")) == "":
			continue
		var rk := _route_key_for(str(key))
		if seen.has(rk):
			continue
		seen[rk] = true
		if int(v.get("target_edge", -1)) >= 0 and _link_is_glued(rk):
			continue
		var d := _route_screen_distance(rk, screen)
		if d < best:
			best = d
			best_key = rk
	return best_key


func _cell_handle_pos(c: Dictionary) -> Vector2:
	var r := float(c.get("radius", 52.0)) * view_zoom
	var off := Vector2(0, -r - 26.0).rotated(float(c.get("rotation", 0.0)) + map_rotation)
	return _view_center(c) + off


func _cell_handle_at(screen: Vector2) -> String:
	for c in map_cells:
		if screen.distance_to(_cell_handle_pos(c)) <= 11.0:
			return str(c.get("id", ""))
	return ""


func _cell_at_screen(screen: Vector2) -> String:
	for c in map_cells:
		var pts := _view_verts(c)
		if Geometry2D.is_point_in_polygon(screen, pts):
			return str(c.get("id", ""))
	return ""


func _update_hover(screen: Vector2) -> void:
	hover_screen = screen
	hover_cell_id = _cell_at_screen(screen)
	hover_key = _edge_at_screen(screen)
	if hover_cell_id == "" and hover_key != "":
		hover_cell_id = str(LevelModel.split_edge_key(hover_key)[0])
	queue_redraw()


func _update_link_target(screen: Vector2) -> void:
	target_hover_cell = ""
	target_hover_edge = -1
	if pending_link_key == "":
		return
	var src := str(LevelModel.split_edge_key(pending_link_key)[0])
	var ekey := _edge_at_screen_excluding(screen, src)
	if ekey != "":
		var parts := LevelModel.split_edge_key(ekey)
		target_hover_cell = str(parts[0])
		target_hover_edge = int(parts[1])
		return
	var cid := _cell_at_screen(screen)
	if cid != "" and cid != src:
		target_hover_cell = cid
		target_hover_edge = -1


func _shared_edge(a: Vector2, b: Vector2, exclude_id: String) -> Dictionary:
	for c in map_cells:
		if str(c.get("id", "")) == exclude_id:
			continue
		var pts := _cell_verts(c)
		for i in range(pts.size()):
			var c0 := pts[i]
			var c1 := pts[(i + 1) % pts.size()]
			if (a.distance_to(c0) < 1.5 and b.distance_to(c1) < 1.5) or (a.distance_to(c1) < 1.5 and b.distance_to(c0) < 1.5):
				return c
	return {}


func _add_adjacent_cell(edge_key_text: String) -> bool:
	var parts := LevelModel.split_edge_key(edge_key_text)
	var src := _cell_by_id(str(parts[0]))
	if src.is_empty():
		return false
	var pts := _cell_verts(src)
	var i := int(parts[1])
	if i < 0 or i >= pts.size():
		return false
	var a := pts[i]
	var b := pts[(i + 1) % pts.size()]
	if not _shared_edge(a, b, str(parts[0])).is_empty():
		_set_status("这条边已经有相邻格了")
		return true
	var edge_len := a.distance_to(b)
	if edge_len < 4.0:
		return false
	var mid := (a + b) * 0.5
	var src_center := _cell_center(src)
	var outward := (mid - src_center).normalized()
	if outward.length_squared() < 0.5:
		outward = Vector2.DOWN
	var will_be_current := current_id != "" and _cell_for_game(current_id).is_empty()
	var n := 0
	var r := 0.0
	var rot := 0.0
	if will_be_current:
		# The new cell becomes the map representation of the cell the player is
		# standing in, so use that game cell's shape. Its first edge is laid on
		# the clicked edge (directed outward), so it shares the edge exactly.
		n = cell_sides
		if model != null and model.cells.has(current_id):
			n = model.cells[current_id].sides
		r = edge_len / (2.0 * sin(PI / float(n)))
		var base := {
			"center": [0.0, 0.0],
			"radius": r,
			"rotation": 0.0,
			"sides": n,
		}
		var bpts := _cell_verts(base)
		if bpts.size() >= 2:
			rot = wrapf((a - b).angle() - (bpts[1] - bpts[0]).angle(), -PI, PI)
	else:
		# A normal neighbouring sketch keeps the clicked cell's shape, size and
		# edge frame, so the shared edge and edge numbering stay exact.
		n = int(src.get("sides", cell_sides))
		r = float(src.get("radius", 52.0))
		rot = float(src.get("rotation", _current_frame_rotation()))
	var apothem := r * cos(PI / float(n))
	var new_center := mid + outward * apothem
	_add_cell(new_center, r, n, rot, true)
	_set_status("贴边画下相邻格：%s · %d 条边" % ["正方形" if n == 4 else "六边形", n])
	return true


func _gui_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventMouseMotion:
		hover_screen = event.position
		hover_link_key = ""
		if panning:
			view_pan += event.position - pan_last
			pan_last = event.position
			queue_redraw()
			accept_event()
			return
		if bend_drag_active:
			var raw := _map_point(event.position)
			var off := (raw - bend_mid).dot(bend_normal)
			var bend := off / maxf(bend_dist * 0.5, 0.001)
			_set_route_bend(bend_mark_key, bend)
			bend_drag_moved = true
			queue_redraw()
			accept_event()
			return
		hover_bend_key = ""
		if cell_drag_mode != "":
			if cell_drag_mode == "group":
				var delta := _map_point(event.position) - _map_point(cell_drag_start)
				for id in cell_drag_origins.keys():
					var oc: Vector2 = cell_drag_origins[id]
					var ac := _cell_by_id(str(id))
					if ac.is_empty():
						continue
					var nc := oc + delta
					ac["center"] = [nc.x, nc.y]
			else:
				var dc := _cell_by_id(cell_drag_id)
				if dc.is_empty():
					cell_drag_mode = ""
				elif cell_drag_mode == "move":
					var delta := _map_point(event.position) - _map_point(cell_drag_start)
					var nc := cell_drag_center + delta
					dc["center"] = [nc.x, nc.y]
				else:
					var ang: float = (event.position - _view_center(dc)).angle()
					var delta_r := wrapf(ang - cell_drag_angle, -PI, PI)
					var target_rot := wrapf(cell_drag_rot + delta_r, -PI, PI)
					var game_cell := str(dc.get("game_cell", ""))
					if game_cell != "":
						var step := wrapf(target_rot - float(dc.get("rotation", 0.0)), -PI, PI)
						_rotate_same_game_clusters(cell_drag_id, game_cell, step)
					else:
						dc["rotation"] = target_rot
			_invalidate_routes()
			queue_redraw()
			accept_event()
			return
		if drag_active:
			drag_now = event.position
			queue_redraw()
		elif brush == "cell":
			drag_now = event.position
			queue_redraw()
		elif pending_link_key != "":
			_update_link_target(event.position)
			queue_redraw()
		else:
			_update_hover(event.position)
			if brush == "move":
				if hover_cell_id == "":
					hover_cell_id = _cell_handle_at(event.position)
				if hover_cell_id == "":
					hover_bend_key = _route_at_screen(event.position)
			if brush == "link" or brush == "erase":
				hover_link_key = _link_at_screen(event.position)
				if hover_link_key != "":
					hover_key = ""
		accept_event()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if panning:
			if not mb.pressed and mb.button_index == pan_button:
				panning = false
				pan_button = 0
			accept_event()
			return
		if mb.pressed and mb.button_index == MOUSE_BUTTON_MIDDLE:
			if panel_rect.has_point(mb.position):
				panning = true
				pan_button = MOUSE_BUTTON_MIDDLE
				pan_last = mb.position
				accept_event()
			return
		if mb.pressed and paper_rect.has_point(mb.position) and (mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			var before := _map_point(mb.position)
			var factor := 1.12 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.12
			view_zoom = clampf(view_zoom * factor, 0.4, 2.5)
			var origin := paper_rect.get_center()
			view_pan = mb.position - origin - ((before - _map_pivot).rotated(map_rotation) * view_zoom)
			queue_redraw()
			accept_event()
			return
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			# tool pills are always active
			for b in _brush_rects.keys():
				if (_brush_rects[b] as Rect2).has_point(mb.position):
					select_brush(str(b))
					accept_event()
					return
			if brush == "move":
				var hid := _cell_handle_at(mb.position)
				if hid != "":
					var hc := _cell_by_id(hid)
					selected_cell_id = hid
					cell_drag_mode = "rotate"
					cell_drag_id = hid
					cell_drag_rot = float(hc.get("rotation", 0.0))
					cell_drag_angle = (mb.position - _view_center(hc)).angle()
				else:
					var cid := _cell_at_screen(mb.position)
					if cid == "":
						var bkey := _route_at_screen(mb.position)
						if bkey != "":
							_begin_bend(bkey, mb.position)
							queue_redraw()
							accept_event()
							return
					if Input.is_key_pressed(KEY_SHIFT) and cid != "":
						selected_cell_id = cid
						cell_drag_mode = "group"
						cell_drag_id = ""
						cell_drag_start = mb.position
						cell_drag_origins.clear()
						for gid in _cell_cluster(cid):
							var gc := _cell_by_id(gid)
							if not gc.is_empty():
								cell_drag_origins[gid] = _cell_center(gc)
					elif cid == "":
						selected_cell_id = ""
						cell_drag_mode = ""
						panning = true
						pan_button = MOUSE_BUTTON_LEFT
						pan_last = mb.position
					else:
						selected_cell_id = cid
						cell_drag_mode = "move"
						cell_drag_id = cid
						cell_drag_start = mb.position
						cell_drag_center = _cell_center(_cell_by_id(cid))
				queue_redraw()
				accept_event()
				return
			if brush == "link" and pending_link_key == "":
				var lk := _link_at_screen(mb.position)
				if lk != "":
					_glue_link(lk)
					accept_event()
					return
			if brush == "cell":
				if paper_rect.has_point(mb.position):
					var hit_edge := _edge_at_screen(mb.position)
					if hit_edge != "" and _add_adjacent_cell(hit_edge):
						hover_key = ""
						hover_cell_id = ""
						accept_event()
						return
					var inside := _cell_at_screen(mb.position)
					if inside != "":
						hover_screen = mb.position
						hover_cell_id = inside
						_set_current_cell(inside, false)
						accept_event()
						return
					drag_active = true
					drag_start = mb.position
					drag_now = mb.position
					accept_event()
				return
			if pending_link_key != "":
				var src := str(LevelModel.split_edge_key(pending_link_key)[0])
				var ekey := _edge_at_screen_excluding(mb.position, src)
				if ekey != "":
					var ep := LevelModel.split_edge_key(ekey)
					_set_target(str(ep[0]), int(ep[1]))
					accept_event()
					return
				var picked := _cell_at_screen(mb.position)
				if picked != "" and picked != src:
					_set_target(picked, -1)
				accept_event()
				return
			_update_hover(mb.position)
			if brush == "erase":
				var lk := _link_at_screen(mb.position)
				if lk != "":
					_disconnect_link(lk)
				elif hover_key != "" and marks.has(hover_key):
					_erase(hover_key)
				elif hover_cell_id != "":
					_delete_cell(hover_cell_id)
				accept_event()
			elif hover_key != "":
				_activate_edge(hover_key)
				accept_event()
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT:
			if brush == "move":
				var bkey := ""
				if _cell_at_screen(mb.position) == "":
					bkey = _route_at_screen(mb.position)
				if bkey != "":
					_clear_route_bend(bkey)
					accept_event()
					return
				selected_cell_id = ""
				cell_drag_mode = ""
				queue_redraw()
				accept_event()
				return
			if brush == "cell" and drag_active:
				cancel_drag()
				accept_event()
				return
			if pending_link_key != "":
				cancel_target()
				accept_event()
				return
			if brush == "link":
				var lk := _link_at_screen(mb.position)
				if lk != "":
					_disconnect_link(lk)
					accept_event()
					return
			if paper_rect.has_point(mb.position):
				var pan_link := _link_at_screen(mb.position)
				var pan_edge := _edge_at_screen(mb.position)
				var pan_cell := _cell_at_screen(mb.position)
				if pan_link == "" and pan_edge == "" and pan_cell == "":
					panning = true
					pan_button = MOUSE_BUTTON_RIGHT
					pan_last = mb.position
					accept_event()
					return
			hover_screen = mb.position
			_update_hover(mb.position)
			if brush == "erase":
				var lk := _link_at_screen(mb.position)
				if lk != "":
					_disconnect_link(lk)
				elif hover_key != "" and marks.has(hover_key):
					_erase(hover_key)
				elif hover_cell_id != "":
					_delete_cell(hover_cell_id)
				accept_event()
			elif hover_key != "":
				_erase(hover_key)
				accept_event()
		elif not mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			if bend_drag_active:
				var moved := bend_drag_moved
				bend_drag_active = false
				bend_drag_moved = false
				bend_mark_key = ""
				if moved:
					_set_status("已调整连接弧度 · 右键恢复自动")
					_changed("edit", false)
				else:
					queue_redraw()
				accept_event()
				return
			if cell_drag_mode != "":
				cell_drag_mode = ""
				cell_drag_id = ""
				cell_drag_origins.clear()
				_changed("edit", false)
				accept_event()
				return
			if drag_active:
				var dist := drag_start.distance_to(mb.position)
				var radius := 52.0
				if dist >= 6.0:
					radius = clampf(dist, 22.0, 120.0)
				var radius_raw := radius / maxf(view_zoom, 0.01)
				var will_be_current := current_id != "" and _cell_for_game(current_id).is_empty()
				var center := _map_point(drag_start)
				var rot := _current_frame_rotation()
				if will_be_current and model != null and current_id != "" and model.cells.has(current_id):
					var base := {
						"center": [0.0, 0.0],
						"radius": radius_raw,
						"rotation": 0.0,
						"sides": cell_sides,
					}
					var bpts := _cell_verts(base)
					if bpts.size() >= 2:
						var game: CellData = model.cells[current_id]
						rot = wrapf(game.edge_angle(0) + scene_rotation - (bpts[1] - bpts[0]).angle() - map_rotation, -PI, PI)
				_add_cell(center, radius_raw, cell_sides, rot, true)
				drag_active = false
				_set_status("画下一格：%s · %d 条边" % ["正方形" if cell_sides == 4 else "六边形", cell_sides])
				accept_event()


func _process(delta: float) -> void:
	time += delta
	if _status_timer > 0.0:
		_status_timer = maxf(0.0, _status_timer - delta)
	if visible:
		queue_redraw()


# ---------------------------------------------------------------------------
# Drawing
# ---------------------------------------------------------------------------

func _draw() -> void:
	if model == null or not visible:
		return
	draw_rect(Rect2(0, 0, 1600, 900), Color(0.02, 0.03, 0.04, 0.74))
	for i in range(6):
		var r := panel_rect.grow(2.0 + i * 2.0)
		draw_rect(r, Color(0, 0, 0, 0.035 + i * 0.008), true)
	Art.round_rect(self, panel_rect, PAPER, Color(0.12, 0.14, 0.13, 0.9), 16, 2)
	Art.round_rect(self, panel_rect.grow(-7), Color(0, 0, 0, 0), Color(INK, 0.25), 11, 1)
	_draw_paper_texture()
	_draw_header()
	_draw_paper_grid()
	_draw_cells()
	_draw_last_edge()
	_draw_marks()
	_draw_cell_edit_overlay()
	_draw_curve_edit_overlay()
	_draw_target_picker()
	_draw_drag_preview()
	_draw_hover()
	_draw_link_tooltip()
	_draw_footer()
	_draw_legend()
	_draw_tutorial_hint()
	_draw_status()


func _draw_paper_texture() -> void:
	for s in _stains:
		draw_circle(s["p"], s["r"], Color(0.45, 0.33, 0.18, s["a"]), true)
	for n in _noise:
		draw_circle(n["p"], n["r"], Color(0.20, 0.18, 0.14, n["a"]), true)
	var rng := RandomNumberGenerator.new()
	rng.seed = 8383
	for i in range(35):
		var y := rng.randf_range(panel_rect.position.y + 20, panel_rect.end.y - 20)
		var x := rng.randf_range(panel_rect.position.x + 20, panel_rect.end.x - 220)
		draw_line(Vector2(x, y), Vector2(x + rng.randf_range(20, 110), y + rng.randf_range(-1.5, 1.5)), Color(0.25, 0.21, 0.15, 0.02), 0.8, true)


func _draw_header() -> void:
	var title := "手绘地图"
	draw_string(GameData.display(), Vector2(150, 116), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 38, INK)
	var tw: float = GameData.display().get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 38).x
	draw_line(Vector2(150, 130), Vector2(150 + tw + 36, 130), Color(GOLD, 0.45), 1.4, true)
	var sub := "格子、连接与待确认，全部由你亲手画。"
	draw_string(GameData.body(), Vector2(152, 150), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(INK, 0.65))
	Art.compass(self, Vector2(1462, 109), 23, Color(INK, 0.55))
	if model != null and model.cells.has(current_id):
		var c: CellData = model.cells[current_id]
		var shape := "六边形" if c.sides == 6 else "正方形"
		var info := "现在 · %s · %s · %d 条边" % [GameData.region_name(c.region), shape, c.sides]
		draw_string(GameData.body(), Vector2(980, 84), info, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(INK, 0.55))
		draw_string(GameData.body(), Vector2(980, 102), "已走过 %d / %d 格 · 已画 %d 格" % [visited.size(), model.order.size(), map_cells.size()], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(INK, 0.45))
		draw_string(GameData.body(), Vector2(980, 120), "目标：找到 %s · 画格形状：%s [Q]" % [model.b_id if model.b_id != "" else "?", "正方形" if cell_sides == 4 else "六边形"], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(INK, 0.45))


func _draw_paper_grid() -> void:
	var r := paper_rect
	draw_rect(r, Color(0.16, 0.22, 0.23, 0.035), true)
	for x in range(int(r.position.x), int(r.end.x) + 1, 44):
		draw_line(Vector2(x, r.position.y), Vector2(x, r.end.y), Color(0.15, 0.22, 0.25, 0.055), 0.8, true)
	for y in range(int(r.position.y), int(r.end.y) + 1, 44):
		draw_line(Vector2(r.position.x, y), Vector2(r.end.x, y), Color(0.15, 0.22, 0.25, 0.055), 0.8, true)
	draw_rect(r, Color(INK, 0.16), false, 1.0)
	if map_cells.is_empty() and not drag_active:
		var hint := "地图是空白的。选「画格」，在纸上点一下就是一个格子；拖动只定大小，朝向自动跟随地图。"
		var w: float = GameData.body().get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		draw_string(GameData.body(), Vector2(r.get_center().x - w * 0.5, r.get_center().y), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(INK, 0.28))


func _draw_cells() -> void:
	for c in map_cells:
		var pts := _view_verts(c)
		if pts.size() < 3:
			continue
		var center := _view_center(c)
		# soft wash
		draw_colored_polygon(pts, Color(0.28, 0.23, 0.16, 0.055))
		# two slightly wobbly strokes, so the cell reads as hand-drawn
		_draw_sketch_outline(pts, 0.0, Color(INK, 0.72), 1.5)
		_draw_sketch_outline(pts, 1.1, Color(INK, 0.30), 0.9)
		for p in pts:
			draw_circle(p, 1.7, Color(INK, 0.55), true)
		var cid := str(c.get("id", ""))
		var count := _mark_count(cid)
		if count == 0:
			draw_circle(center + Vector2(0, 0), 7.0, Color(PAPER, 0.6), true)
			draw_arc(center + Vector2(0, 0), 7.0, 0, TAU, 18, Color(INK, 0.35), 1.0, true)
			Art.text_center(self, GameData.body(), "?", center, 11, Color(INK, 0.45))
		else:
			draw_circle(center, 3.0, Color(INK, 0.55), true)
		if current_id != "" and str(c.get("game_cell", "")) == current_id:
			Art.closed_poly(self, pts, Color(GOLD, 0.13), 9.0)
			Art.closed_poly(self, pts, Color(GOLD, 0.98), 2.4)
			var lp := center + Vector2(0, 24)
			Art.round_rect(self, Rect2(lp - Vector2(22, 9), Vector2(44, 18)), Color(PAPER, 0.92), Color(GOLD, 0.7), 5, 1)
			Art.text_center(self, GameData.body(), "现在", lp, 10, Color(GOLD, 0.95))


func _draw_sketch_outline(pts: PackedVector2Array, wobble: float, col: Color, width: float) -> void:
	for i in range(pts.size()):
		var a := pts[i]
		var b := pts[(i + 1) % pts.size()]
		var dir := (b - a).normalized()
		var nrm := Vector2(-dir.y, dir.x)
		var seed := int(a.x * 7 + a.y * 13 + i * 19)
		var o1 := sin(float(seed) * 0.37) * wobble
		var o2 := sin(float(seed + 7) * 0.61) * wobble
		var aa := a + nrm * o1
		var bb := b + nrm * o2
		draw_line(aa, bb, col, width, true)


func _draw_link_dot(p: Vector2, highlight: bool = false) -> void:
	var col: Color = GOLD if highlight else LINK
	draw_circle(p, 5.2, Color(PAPER, 0.94), true)
	draw_arc(p, 5.2, 0, TAU, 20, Color(col, 0.95), 1.8, true)
	draw_circle(p, 1.8, Color(col, 0.95), true)


func _has_last_previous_drawn() -> bool:
	if last_from_cell == "" or last_from_edge < 0:
		return false
	for c in map_cells:
		if str(c.get("game_cell", "")) != last_from_cell:
			continue
		if last_from_edge < int(c.get("sides", 0)):
			return true
	return false


func _draw_last_edge() -> void:
	if not _has_last_previous_drawn():
		return
	var pulse := 0.62 + 0.38 * (0.5 + 0.5 * sin(time * 3.0))
	var col := TRAIL
	for c in map_cells:
		if str(c.get("game_cell", "")) != last_from_cell:
			continue
		var pts := _view_verts(c)
		if last_from_edge >= pts.size():
			continue
		var a := pts[last_from_edge]
		var b := pts[(last_from_edge + 1) % pts.size()]
		var mid := (a + b) * 0.5
		draw_line(a, b, Color(col, 0.12 + 0.10 * pulse), 14.0 + 5.0 * pulse, true)
		draw_line(a, b, Color(col, 0.92), 3.0, true)
		var center := _view_center(c)
		var outward := (mid - center).normalized()
		if outward.length_squared() < 0.01:
			outward = Vector2.DOWN
		var tip := mid + outward * 10.0
		var side := Vector2(-outward.y, outward.x) * 5.5
		draw_colored_polygon(PackedVector2Array([tip + outward * 6.0, tip + side, tip - side]), Color(col, 0.95))
		var lp := mid + outward * 22.0
		Art.round_rect(self, Rect2(lp - Vector2(22, 9), Vector2(44, 18)), Color(PAPER, 0.94), Color(col, 0.7), 5, 1)
		Art.text_center(self, GameData.body(), "刚刚", lp, 10, Color(col, 0.98))
	if last_to_cell != "" and last_to_edge >= 0:
		for c in map_cells:
			if str(c.get("game_cell", "")) != last_to_cell:
				continue
			var pts2 := _view_verts(c)
			if last_to_edge >= pts2.size():
				continue
			var a2 := pts2[last_to_edge]
			var b2 := pts2[(last_to_edge + 1) % pts2.size()]
			var mid2 := (a2 + b2) * 0.5
			draw_line(a2, b2, Color(col, 0.12 + 0.10 * pulse), 14.0 + 5.0 * pulse, true)
			draw_line(a2, b2, Color(col, 0.92), 3.0, true)
			var center2 := _view_center(c)
			var outward2 := (mid2 - center2).normalized()
			if outward2.length_squared() < 0.01:
				outward2 = Vector2.DOWN
			var tip2 := mid2 - outward2 * 10.0
			var side2 := Vector2(-outward2.y, outward2.x) * 5.5
			draw_colored_polygon(PackedVector2Array([tip2 - outward2 * 6.0, tip2 + side2, tip2 - side2]), Color(col, 0.95))
			var lp2 := mid2 - outward2 * 22.0
			Art.round_rect(self, Rect2(lp2 - Vector2(22, 9), Vector2(44, 18)), Color(PAPER, 0.94), Color(col, 0.7), 5, 1)
			Art.text_center(self, GameData.body(), "入口", lp2, 10, Color(col, 0.98))


func _draw_cell_edit_overlay() -> void:
	if brush != "move":
		return
	var cid := selected_cell_id
	if cid == "":
		cid = hover_cell_id
	if cid == "":
		return
	var c := _cell_by_id(cid)
	if c.is_empty():
		return
	var pts := _view_verts(c)
	if pts.size() < 3:
		return
	for i in range(pts.size()):
		Art.dashed_line(self, pts[i], pts[(i + 1) % pts.size()], Color(TRAIL, 0.55), 1.4, 5.0, 4.0, time * 7.0)
	var center := _view_center(c)
	var r := float(c.get("radius", 52.0)) * view_zoom
	var dir := Vector2(0, -1).rotated(float(c.get("rotation", 0.0)) + map_rotation)
	var hp := center + dir * (r + 26.0)
	draw_line(center + dir * (r + 2.0), hp - dir * 9.0, Color(TRAIL, 0.55), 1.2, true)
	draw_circle(hp, 8.5, Color(PAPER, 0.96), true)
	draw_arc(hp, 8.5, 0, TAU, 24, Color(TRAIL, 0.92), 1.8, true)
	Art.text_center(self, GameData.body(), "↻", hp + Vector2(0, 1), 11, Color(TRAIL, 0.95))


func _draw_curve_edit_overlay() -> void:
	if brush != "move" or pending_link_key != "":
		return
	var key := bend_mark_key if bend_drag_active else hover_bend_key
	if key == "" or not marks.has(key):
		return
	var rp := _route_points_view(key)
	if rp.size() < 2:
		return
	draw_polyline(rp, Color(TRAIL, 0.14), 10.0, true)
	draw_polyline(rp, Color(TRAIL, 0.92), 2.2, true)
	var ch := _route_chord(key)
	if ch.is_empty():
		return
	var p0v: Vector2 = _view_point(ch.get("p0", Vector2.ZERO))
	var p1v: Vector2 = _view_point(ch.get("p1", Vector2.ZERO))
	var apex: Vector2 = rp[int(rp.size() / 2)]
	Art.dashed_line(self, p0v, apex, Color(TRAIL, 0.34), 1.2, 5.0, 4.0, time * 6.0)
	Art.dashed_line(self, apex, p1v, Color(TRAIL, 0.34), 1.2, 5.0, 4.0, time * 6.0)
	for ep in [p0v, p1v]:
		draw_circle(ep, 4.0, Color(PAPER, 0.92), true)
		draw_arc(ep, 4.0, 0, TAU, 18, Color(TRAIL, 0.72), 1.4, true)
	draw_circle(apex, 11.0, Color(TRAIL, 0.12), true)
	draw_circle(apex, 7.5, Color(PAPER, 0.97), true)
	draw_arc(apex, 7.5, 0, TAU, 24, Color(TRAIL, 0.95), 2.0, true)
	Art.text_center(self, GameData.body(), "↔", apex + Vector2(0, 1), 10, Color(TRAIL, 0.95))
	var text := "松开完成弧度调整" if bend_drag_active else "拖动调整连接弧度 · 右键恢复自动"
	_draw_bend_tooltip(text, apex)


func _draw_bend_tooltip(text: String, anchor: Vector2) -> void:
	var tw: float = GameData.body().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	var size := Vector2(tw + 24, 28)
	var p := anchor + Vector2(18, -42)
	if p.x + size.x > 1510:
		p.x = anchor.x - size.x - 12
	if p.y < 62:
		p.y = anchor.y + 20
	if p.y + size.y > 720:
		p.y = anchor.y - size.y - 16
	Art.round_rect(self, Rect2(p, size), Color(0.10, 0.20, 0.19, 0.96), Color(TRAIL, 0.85), 7, 1)
	draw_string(GameData.body(), p + Vector2(12, 19), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.84, 0.98, 0.94, 0.98))


func _ensure_routes() -> void:
	if not _routes_dirty:
		return
	var now := Time.get_ticks_msec()
	if not _routes.is_empty() and not bend_drag_active and now - _routes_built_ms < 70:
		return
	_routes_built_ms = now
	_routes_dirty = false
	_routes.clear()
	_route_grid.clear()
	_route_obstacles.clear()
	for c in map_cells:
		var pts := _cell_verts(c)
		if pts.size() < 3:
			continue
		var r := Rect2(pts[0], Vector2.ZERO)
		for p in pts:
			r = r.expand(p)
		_route_obstacles.append({"id": str(c.get("id", "")), "pts": pts, "aabb": r})
	var keys := marks.keys()
	keys.sort()
	for key in keys:
		var parts := LevelModel.split_edge_key(str(key))
		var src := _cell_by_id(str(parts[0]))
		var v = marks[key]
		if src.is_empty() or not (v is Dictionary):
			continue
		var target := str(v.get("target", ""))
		if target == "":
			continue
		var tc := _cell_by_id(target)
		if tc.is_empty():
			continue
		var se := int(parts[1])
		var spts := _cell_verts(src)
		if se < 0 or se >= spts.size():
			continue
		var p0 := (spts[se] + spts[(se + 1) % spts.size()]) * 0.5
		var target_edge := int(v.get("target_edge", -1))
		var p1 := _cell_center(tc)
		if target_edge >= 0:
			var tpts := _cell_verts(tc)
			if target_edge >= tpts.size():
				continue
			if _link_is_glued(str(key)):
				continue
			var back := LevelModel.edge_key(target, target_edge)
			var bv = marks.get(back, null)
			if bv is Dictionary and str(bv.get("target", "")) == str(parts[0]) and int(bv.get("target_edge", -1)) == se:
				if str(back) < str(key):
					continue
			p1 = (tpts[target_edge] + tpts[(target_edge + 1) % tpts.size()]) * 0.5
		var curve := float(v.get("curve", 0.0))
		var route: PackedVector2Array
		if v.has("curve"):
			route = _manual_route(p0, p1, clampf(curve, -1.6, 1.6))
		else:
			route = _compute_route(p0, p1, str(parts[0]), target)
		_routes[str(key)] = route
		for p in route:
			_route_grid_add(p)


func _route_grid_key(p: Vector2) -> Vector2i:
	return Vector2i(int(floor(p.x / 16.0)), int(floor(p.y / 16.0)))


func _route_grid_add(p: Vector2) -> void:
	var k := _route_grid_key(p)
	if not _route_grid.has(k):
		_route_grid[k] = []
	(_route_grid[k] as Array).append(p)


func _route_blocked(p: Vector2, src_id: String, tgt_id: String) -> bool:
	for o in _route_obstacles:
		var oid := str(o.get("id", ""))
		if oid == src_id or oid == tgt_id:
			continue
		var aabb: Rect2 = (o.get("aabb", Rect2()) as Rect2).grow(6.0)
		if not aabb.has_point(p):
			continue
		var pts: PackedVector2Array = o.get("pts", PackedVector2Array())
		if Geometry2D.is_point_in_polygon(p, pts):
			return true
		for i in range(pts.size()):
			var q := Geometry2D.get_closest_point_to_segment(p, pts[i], pts[(i + 1) % pts.size()])
			if p.distance_to(q) < 5.0:
				return true
	return false


func _route_overlap_near(p: Vector2) -> int:
	var n := 0
	var k := _route_grid_key(p)
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			var key := Vector2i(k.x + dx, k.y + dy)
			if not _route_grid.has(key):
				continue
			for q in _route_grid[key]:
				if p.distance_squared_to(q) < 100.0:
					n += 1
	return n


func _quad_curve(p0: Vector2, c: Vector2, p1: Vector2, steps: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(steps + 1):
		var t := float(i) / float(steps)
		var u := 1.0 - t
		out.append(p0 * (u * u) + c * (2.0 * u * t) + p1 * (t * t))
	return out


func _cubic_curve(p0: Vector2, c0: Vector2, c1: Vector2, p1: Vector2, steps: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(steps + 1):
		var t := float(i) / float(steps)
		var u := 1.0 - t
		out.append(p0 * (u * u * u) + c0 * (3.0 * u * u * t) + c1 * (3.0 * u * t * t) + p1 * (t * t * t))
	return out


func _compute_route(p0: Vector2, p1: Vector2, src_id: String, tgt_id: String) -> PackedVector2Array:
	var d := p1 - p0
	var dist := d.length()
	if dist < 8.0:
		return PackedVector2Array([p0, p1])
	var nrm := Vector2(-d.y, d.x) / dist
	var steps := clampi(int(dist / 12.0) + 10, 12, 40)
	var candidates: Array = []
	for k in [0.0, 0.12, -0.12, 0.24, -0.24, 0.38, -0.38, 0.55, -0.55, 0.78, -0.78, 1.0, -1.0]:
		var kf := float(k)
		var c: Vector2 = (p0 + p1) * 0.5 + nrm * (kf * dist)
		candidates.append({"pts": _quad_curve(p0, c, p1, steps), "bend": absf(kf)})
	for k in [0.28, 0.5, 0.72]:
		for sgn in [1.0, -1.0]:
			var kf2 := float(k) * float(sgn)
			var c0: Vector2 = p0.lerp(p1, 0.34) + nrm * (kf2 * dist)
			var c1: Vector2 = p0.lerp(p1, 0.66) + nrm * (kf2 * dist)
			candidates.append({"pts": _cubic_curve(p0, c0, c1, p1, steps), "bend": float(k) * 1.1})
	var best_cost := INF
	var best := PackedVector2Array([p0, p1])
	for cand in candidates:
		var pts: PackedVector2Array = cand.get("pts", PackedVector2Array())
		var hits := 0
		var overlap := 0
		for i in range(2, pts.size() - 2):
			var p := pts[i]
			if _route_blocked(p, src_id, tgt_id):
				hits += 1
			overlap += _route_overlap_near(p)
		var cost := float(hits) * 1000.0 + float(overlap) * 22.0 + float(cand.get("bend", 0.0)) * 10.0 + dist * 0.02
		if float(cand.get("bend", 0.0)) < 0.05:
			cost += 12.0
		if cost < best_cost:
			best_cost = cost
			best = pts
	return best


func _route_points_view(key: String) -> PackedVector2Array:
	var raw: PackedVector2Array = _routes.get(key, PackedVector2Array())
	if raw.size() < 2:
		return PackedVector2Array()
	var out := PackedVector2Array()
	for p in raw:
		out.append(_view_point(p))
	return out


func _draw_route_curve(pts: PackedVector2Array, color: Color, width: float, dashed: bool, phase: float = 0.0) -> void:
	if pts.size() < 2:
		return
	if not dashed:
		draw_polyline(pts, color, width, true)
		return
	var acc := 0.0
	for i in range(pts.size() - 1):
		Art.dashed_line(self, pts[i], pts[i + 1], color, width, 5.0, 4.0, phase + acc)
		acc += pts[i].distance_to(pts[i + 1])


func _route_screen_distance(key: String, screen: Vector2) -> float:
	var raw: PackedVector2Array = _routes.get(key, PackedVector2Array())
	if raw.size() < 2:
		return 999999.0
	var best := 999999.0
	for i in range(raw.size() - 1):
		var a := _view_point(raw[i])
		var b := _view_point(raw[i + 1])
		var q := Geometry2D.get_closest_point_to_segment(screen, a, b)
		best = minf(best, screen.distance_to(q))
	return best


func _draw_marks() -> void:
	_ensure_routes()
	var link_targets: Dictionary = {}
	for key in marks.keys():
		var mv = marks[key]
		if mv is Dictionary:
			var t := str(mv.get("target", ""))
			var te := int(mv.get("target_edge", -1))
			if t != "" and te >= 0:
				link_targets[LevelModel.edge_key(t, te)] = true
	for c in map_cells:
		var cid := str(c.get("id", ""))
		var pts := _view_verts(c)
		for i in range(pts.size()):
			var key := LevelModel.edge_key(cid, i)
			var mark = marks.get(key, null)
			var target := str(mark.get("target", "")) if mark is Dictionary else ""
			var target_edge := int(mark.get("target_edge", -1)) if mark is Dictionary else -1
			var unsure := bool(mark.get("unsure", false)) if mark is Dictionary else false
			var a := pts[i]
			var b := pts[(i + 1) % pts.size()]
			var mid := (a + b) * 0.5
			if target == "" and not unsure:
				if not link_targets.has(key):
					draw_circle(mid, 2.8, Color(INK, 0.24), false, 1.0)
				continue
			if target != "":
				var tc := _cell_by_id(target)
				if not tc.is_empty():
					var tpts := _view_verts(tc)
					if target_edge >= 0 and target_edge < tpts.size():
						# Both edges are the same edge: highlight both edges and
						# put a matching dot on each. If they are not currently
						# glued together, keep them connected by a dashed line.
						var ta := tpts[target_edge]
						var tb := tpts[(target_edge + 1) % tpts.size()]
						var tm := (ta + tb) * 0.5
						var hl := hover_link_key == key
						var link_col: Color = GOLD if hl else LINK
						draw_line(a, b, Color(link_col, 0.62 if hl else 0.52), 4.2 if hl else 3.6, true)
						draw_line(ta, tb, Color(link_col, 0.62 if hl else 0.52), 4.2 if hl else 3.6, true)
						if not _link_is_glued(key):
							var rp := _route_points_view(key)
							if rp.size() >= 2:
								_draw_route_curve(rp, Color(link_col, 0.9 if hl else 0.62), 2.2 if hl else 1.5, true, 0.0)
						_draw_link_dot(mid, hl)
						_draw_link_dot(tm, hl)
					else:
						var tp := _view_center(tc)
						var rp2 := _route_points_view(key)
						if rp2.size() >= 2:
							_draw_route_curve(rp2, Color(LINK, 0.72), 1.6, false, 0.0)
						else:
							draw_line(mid, tp, Color(LINK, 0.72), 1.6, true)
						draw_circle(mid, 4.0, Color(LINK, 0.9), true)
						draw_circle(mid, 1.8, Color(PAPER, 0.95), true)
						draw_circle(tp, 5.5, Color(PAPER, 0.9), true)
						draw_arc(tp, 5.5, 0, TAU, 20, Color(LINK, 0.9), 1.6, true)
			if unsure:
				var inward := (_view_center(c) - mid).normalized()
				var aa2 := a + inward * 4.0
				var bb2 := b + inward * 4.0
				Art.dashed_line(self, aa2, bb2, Color(AMBER, 0.88), 2.2, 6.0, 4.0, time * 9.0)
				var p := mid + Vector2(0, -11)
				draw_circle(p, 10.0, Color(AMBER, 0.10), true)
				draw_circle(p, 6.5, Color(PAPER, 0.95), true)
				draw_arc(p, 6.5, 0, TAU, 20, Color(AMBER, 0.95), 1.4, true)
				Art.text_center(self, GameData.body(), "?", p, 10, Color(AMBER, 0.98))


func _draw_target_picker() -> void:
	if pending_link_key == "":
		return
	var parts := LevelModel.split_edge_key(pending_link_key)
	var src_cell := _cell_by_id(str(parts[0]))
	if not src_cell.is_empty():
		var pts := _view_verts(src_cell)
		var i := int(parts[1])
		if i >= 0 and i < pts.size():
			var a := pts[i]
			var b := pts[(i + 1) % pts.size()]
			draw_line(a, b, Color(GOLD, 0.22), 12.0, true)
			draw_line(a, b, Color(GOLD, 0.95), 2.6, true)
			if target_hover_cell != "":
				var tc := _cell_by_id(target_hover_cell)
				if not tc.is_empty():
					_ensure_routes()
					var sraw := _cell_verts(src_cell)
					var p0 := (sraw[i] + sraw[(i + 1) % sraw.size()]) * 0.5
					var p1 := _cell_center(tc)
					var tpts := _view_verts(tc)
					if target_hover_edge >= 0 and target_hover_edge < tpts.size():
						var ta := tpts[target_hover_edge]
						var tb := tpts[(target_hover_edge + 1) % tpts.size()]
						draw_line(ta, tb, Color(GOLD, 0.22), 12.0, true)
						draw_line(ta, tb, Color(GOLD, 0.95), 2.6, true)
						var traw := _cell_verts(tc)
						p1 = (traw[target_hover_edge] + traw[(target_hover_edge + 1) % traw.size()]) * 0.5
					var preview := _compute_route(p0, p1, str(parts[0]), target_hover_cell)
					var vp := PackedVector2Array()
					for pp in preview:
						vp.append(_view_point(pp))
					_draw_route_curve(vp, Color(GOLD, 0.52), 1.6, true, time * 8.0)
	for c in map_cells:
		var cid := str(c.get("id", ""))
		var p := _view_center(c)
		var strong: bool = cid == target_hover_cell
		draw_arc(p, 12.0 if strong else 8.0, 0, TAU, 24, Color(GOLD, 0.95 if strong else 0.35), 2.0 if strong else 1.0, true)
		if strong:
			draw_circle(p, 3.5, Color(GOLD, 0.9), true)
	var text := "点边＝同一条边 · 点格内＝连到该格 · 右键 / Esc 取消"
	var tw: float = GameData.body().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	var box := Rect2(Vector2(800 - tw * 0.5 - 20, 690), Vector2(tw + 40, 34))
	Art.round_rect(self, box, Color(0.95, 0.89, 0.76, 0.96), Color(AMBER, 0.75), 8, 1)
	draw_string(GameData.body(), box.position + Vector2(20, 23), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(INK, 0.9))


func _draw_drag_preview() -> void:
	if not drag_active:
		return
	var dist := drag_start.distance_to(drag_now)
	var radius := 52.0
	if dist >= 6.0:
		radius = clampf(dist, 22.0, 120.0)
	var rot := _current_frame_rotation() + map_rotation
	var will_be_current := current_id != "" and _cell_for_game(current_id).is_empty()
	if will_be_current and model != null and current_id != "" and model.cells.has(current_id):
		var base := {
			"id": "preview-base",
			"center": [drag_start.x, drag_start.y],
			"radius": radius,
			"rotation": 0.0,
			"sides": cell_sides,
		}
		var bpts := _cell_verts(base)
		if bpts.size() >= 2:
			var base_edge := (bpts[1] - bpts[0]).angle()
			var game: CellData = model.cells[current_id]
			rot = wrapf(game.edge_angle(0) + scene_rotation - base_edge, -PI, PI)
	var temp := {
		"id": "preview",
		"center": [drag_start.x, drag_start.y],
		"radius": radius,
		"rotation": rot,
		"sides": cell_sides,
	}
	var pts := _cell_verts(temp)
	draw_colored_polygon(pts, Color(GOLD, 0.06))
	Art.closed_poly(self, pts, Color(GOLD, 0.75), 1.6)
	for p in pts:
		draw_circle(p, 2.0, Color(GOLD, 0.7), true)
	var label := "%s · %d 点" % ["正方形" if cell_sides == 4 else "六边形", cell_sides]
	Art.text_center(self, GameData.body(), label, drag_start + Vector2(0, -radius - 16), 11, Color(GOLD, 0.85))
	Art.text_center(self, GameData.body(), "松手放置", drag_start + Vector2(0, radius + 18), 10, Color(INK, 0.45))


func _draw_hover() -> void:
	if brush == "cell" or pending_link_key != "" or hover_key == "":
		return
	if brush == "move" and hover_bend_key != "":
		return
	var parts := LevelModel.split_edge_key(hover_key)
	var c := _cell_by_id(str(parts[0]))
	if c.is_empty():
		return
	var pts := _view_verts(c)
	var i := int(parts[1])
	if i < 0 or i >= pts.size():
		return
	var a := pts[i]
	var b := pts[(i + 1) % pts.size()]
	draw_line(a, b, Color(GOLD, 0.18), 11.0, true)
	draw_line(a, b, Color(GOLD, 0.95), 2.4, true)
	var mark = marks.get(hover_key, null)
	var target := str(mark.get("target", "")) if mark is Dictionary else ""
	var target_edge := int(mark.get("target_edge", -1)) if mark is Dictionary else -1
	var unsure := bool(mark.get("unsure", false)) if mark is Dictionary else false
	var title := ""
	if target != "":
		var tc := _cell_by_id(target)
		if not tc.is_empty():
			if target_edge >= 0:
				var tpts := _view_verts(tc)
				if target_edge < tpts.size():
					draw_line(tpts[target_edge], tpts[(target_edge + 1) % tpts.size()], Color(LINK, 0.55), 4.0, true)
				title = "边 %d ↔ 另一格的边 %d · 同一条边" % [i + 1, target_edge + 1]
			else:
				title = "边 %d · 已连接 → 已画格" % (i + 1)
		else:
			title = "边 %d · 已连接" % (i + 1)
		if unsure:
			title += " · 待确认"
	elif unsure:
		title = "边 %d · 待确认：与预期不符" % (i + 1)
	else:
		title = "边 %d · 尚未标注" % (i + 1)
	var tw: float = GameData.body().get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	var size := Vector2(tw + 22, 28)
	var p := hover_screen + Vector2(18, 18)
	if p.x + size.x > 1510:
		p.x = hover_screen.x - size.x - 12
	if p.y + size.y > 720:
		p.y = hover_screen.y - size.y - 12
	Art.round_rect(self, Rect2(p, size), Color(0.14, 0.15, 0.13, 0.94), Color(GOLD, 0.45), 6, 1)
	draw_string(GameData.body(), p + Vector2(11, 19), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.95, 0.91, 0.80, 0.95))


func _draw_link_tooltip() -> void:
	if hover_link_key == "" or pending_link_key != "":
		return
	var glued := _link_is_glued(hover_link_key)
	var text := "点击断开连接" if brush == "erase" else ("已粘合 · 右键断开" if glued else "点击粘合 · 右键断开")
	var tw: float = GameData.body().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	var size := Vector2(tw + 24, 30)
	var p := hover_screen + Vector2(18, 18)
	if p.x + size.x > 1510:
		p.x = hover_screen.x - size.x - 12
	if p.y + size.y > 720:
		p.y = hover_screen.y - size.y - 12
	Art.round_rect(self, Rect2(p, size), Color(0.18, 0.14, 0.07, 0.96), Color(GOLD, 0.85), 7, 1)
	draw_string(GameData.body(), p + Vector2(12, 20), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1.0, 0.92, 0.70, 0.98))


func _draw_footer() -> void:
	draw_line(Vector2(150, 744), Vector2(1450, 744), Color(INK, 0.18), 1.0, true)
	var labels := {"cell": "画格", "link": "连接", "unsure": "待确认", "erase": "擦除", "move": "移动"}
	var icons := {"cell": "✎", "link": "↔", "unsure": "?", "erase": "✕", "move": "✥"}
	var keys := ["1", "2", "3", "4", "5"]
	var idx := 0
	for b in ["cell", "link", "unsure", "erase", "move"]:
		var r: Rect2 = _brush_rects[b]
		var active: bool = brush == str(b)
		var bg: Color = Color(INK, 0.08) if not active else Color(GOLD, 0.14)
		var bd: Color = Color(INK, 0.22) if not active else Color(GOLD, 0.85)
		Art.round_rect(self, r, bg, bd, 8, 2 if active else 1)
		var col: Color = LINK if str(b) == "link" else (AMBER if str(b) == "unsure" else (TRAIL if str(b) == "move" else INK))
		draw_string(GameData.body(), r.position + Vector2(10, 25), icons[b], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(col, 0.9))
		draw_string(GameData.body(), r.position + Vector2(36, 25), labels[b], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(col, 0.88))
		draw_string(GameData.mono(), r.position + Vector2(r.size.x - 16, 25), keys[idx], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(INK, 0.45))
		idx += 1
	var hint := "画格：点边贴邻 / 空白拖出　·　连接：点两边，跨块自动粘合 / 同块虚线　·　移动：拖格子，拖圆点旋转"
	draw_string(GameData.body(), Vector2(716, 782), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(INK, 0.6))
	draw_string(GameData.body(), Vector2(716, 810), "点格内＝本格；R 标记；中键/右键拖空白＝平移；移动工具拖连接线＝调弧度，右键恢复自动；Shift 拖粘连块，滚轮缩放。", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(INK, 0.48))
	Art.compass(self, Vector2(1484, 794), 20, Color(INK, 0.35))


func _draw_legend() -> void:
	var base := Vector2(980, 140)
	var hex_icon := PackedVector2Array()
	for i in range(6):
		var a := TAU * float(i) / 6.0
		hex_icon.append(base + Vector2(cos(a), sin(a)) * 6.5)
	Art.closed_poly(self, hex_icon, Color(INK, 0.7), 1.0)
	draw_string(GameData.body(), base + Vector2(14, 5), "手绘格", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(INK, 0.55))
	draw_circle(base + Vector2(94, 0), 3.2, Color(PAPER, 0.6), true)
	draw_arc(base + Vector2(94, 0), 3.2, 0, TAU, 14, Color(INK, 0.45), 1.0, true)
	draw_string(GameData.body(), base + Vector2(105, 5), "未标注", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(INK, 0.55))
	draw_line(base + Vector2(174, -3), base + Vector2(197, -3), Color(LINK, 0.8), 1.8, true)
	draw_circle(base + Vector2(174, -3), 2.6, Color(LINK, 0.9), true)
	draw_circle(base + Vector2(197, -3), 2.6, Color(LINK, 0.9), true)
	draw_string(GameData.body(), base + Vector2(207, 5), "同一条边", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(LINK, 0.85))
	draw_line(base + Vector2(268, -3), base + Vector2(294, -3), Color(AMBER, 0.8), 2.4, true)
	draw_circle(base + Vector2(281, -8), 5.5, Color(PAPER, 0.9), true)
	Art.text_center(self, GameData.body(), "?", base + Vector2(281, -8), 9, Color(AMBER, 0.95))
	draw_string(GameData.body(), base + Vector2(302, 5), "待确认", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(AMBER, 0.85))
	draw_line(base + Vector2(352, -3), base + Vector2(374, -3), Color(TRAIL, 0.85), 2.6, true)
	draw_circle(base + Vector2(363, -3), 3.0, Color(TRAIL, 0.95), true)
	draw_string(GameData.body(), base + Vector2(382, 5), "刚刚通过", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(TRAIL, 0.85))


func _draw_tutorial_hint() -> void:
	if tutorial_hint == "":
		return
	var font := GameData.body()
	var tw: float = font.get_string_size(tutorial_hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
	var size := Vector2(tw + 40, 38)
	var p := Vector2(paper_rect.get_center().x - size.x * 0.5, paper_rect.position.y + 20)
	Art.round_rect(self, Rect2(p, size), Color(0.10, 0.18, 0.15, 0.95), Color(GOLD, 0.85), 9, 1)
	draw_string(font, p + Vector2(20, 25), tutorial_hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(1.0, 0.94, 0.78, 0.98))


func _draw_status() -> void:
	if _status_timer <= 0.0 or _status_text == "":
		return
	var tw: float = GameData.body().get_string_size(_status_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	var p := Vector2(800 - tw * 0.5 - 14, 156 + 556 - 32)
	Art.round_rect(self, Rect2(p, Vector2(tw + 28, 24)), Color(PAPER, 0.92), Color(INK, 0.2), 6, 1)
	draw_string(GameData.body(), p + Vector2(14, 17), _status_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(INK, 0.7))
