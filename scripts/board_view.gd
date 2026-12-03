class_name BoardView
extends Node2D

const SCREEN_CENTER := Vector2(800, 450)
const VIEW_SCALE := 1.20
const SCENE_RADIUS := 300.0

var model: LevelModel
var current_id: String = ""
var visited: Dictionary = {}

var hover_edge: int = -1
var hover_cell: String = ""
var hover_world: Vector2 = Vector2.ZERO
## Tutorial edge that stays highlighted until the step changes.
var guide_edge: int = -1

var time: float = 0.0
var goal_open: float = 0.0
var has_focus: bool = true

var camera_pos: Vector2 = Vector2.ZERO
var player_pos: Vector2 = Vector2.ZERO
var player_alpha: float = 1.0
var player_scale: float = 1.0
## The current cell's layout is rotated by this, so the cell keeps the
## orientation it had when it was observed as the next neighbour.
var layout_rotation: float = 0.0
var _pending_orientation: float = 0.0
var _has_pending_orientation: bool = false
## Edge index on the destination cell that was shared with the cell we left.
var arrival_edge: int = -1

var _walking: bool = false
var _walk_pts: PackedVector2Array = PackedVector2Array()
var _walk_cum: PackedFloat32Array = PackedFloat32Array()
var _walk_total: float = 0.0
var _walk_t: float = 0.0
var _walk_dur: float = 0.3

var _tiles: Array = []
var _edge_slots: Array = []
var _decor: Dictionary = {}
var _motes: Array = []
var _art_cache: Dictionary = {}


func _ready() -> void:
	set_process(true)
	_build_motes()


func setup(level: LevelModel) -> void:
	model = level
	_decor.clear()
	_art_cache.clear()
	for cid in model.order:
		_decor[cid] = _build_decor(model.cells[cid])
	camera_pos = Vector2.ZERO
	player_pos = Vector2.ZERO
	player_alpha = 1.0
	player_scale = 1.0
	layout_rotation = 0.0
	_pending_orientation = 0.0
	_has_pending_orientation = false
	arrival_edge = -1
	_walking = false
	hover_edge = -1
	hover_cell = ""
	goal_open = 0.0
	guide_edge = -1
	_build_layout()
	queue_redraw()


func set_current(cid: String, instant: bool = true) -> void:
	current_id = cid
	camera_pos = Vector2.ZERO
	player_pos = Vector2.ZERO
	if _has_pending_orientation:
		layout_rotation = _pending_orientation
		_has_pending_orientation = false
	else:
		layout_rotation = 0.0
	if instant:
		_walking = false
	hover_edge = -1
	hover_cell = ""
	_build_layout()
	queue_redraw()


func refresh_layout() -> void:
	_build_layout()
	queue_redraw()


func set_hover(edge: int, cell: String, world: Vector2) -> void:
	if hover_edge != edge or hover_cell != cell:
		hover_edge = edge
		hover_cell = cell
		queue_redraw()
	hover_world = world


func set_guide_edge(edge: int) -> void:
	if guide_edge != edge:
		guide_edge = edge
		queue_redraw()


func clear_guide_edge() -> void:
	set_guide_edge(-1)


func clear_hover() -> void:
	if hover_edge != -1 or hover_cell != "":
		hover_edge = -1
		hover_cell = ""
		queue_redraw()


func set_goal(open: bool) -> void:
	goal_open = maxf(goal_open, 0.25) if open else 0.0


# ---------------------------------------------------------------------------
# Local scene layout
# ---------------------------------------------------------------------------

func _build_layout() -> void:
	_tiles.clear()
	_edge_slots.clear()
	if model == null or current_id == "" or not model.cells.has(current_id):
		return
	var cur: CellData = model.cells[current_id]
	var cur_tile := {
		"cid": current_id,
		"role": "current",
		"source_edge": -1,
		"verts": PackedVector2Array(),
		"center": Vector2.ZERO,
		"cell": cur,
		"hidden": false,
	}
	for v in cur.vertices:
		cur_tile.verts.append((v - cur.center).rotated(layout_rotation))
	_tiles.append(cur_tile)

	# Every logical neighbour is shown on its own edge. The scene never hides a
	# neighbour behind the cell we came from, so edge chips always point at the
	# cell that is actually drawn across them.
	for i in range(cur.sides):
		var nid := model.neighbor(current_id, i)
		if nid == "" or not model.cells.has(nid):
			continue
		var n: CellData = model.cells[nid]
		var p0 := (cur.edge_start(i) - cur.center).rotated(layout_rotation)
		var p1 := (cur.edge_end(i) - cur.center).rotated(layout_rotation)
		var best_j := 0
		var best_rot := 0.0
		var best_trans := Vector2.ZERO
		var best_score := INF
		for j in range(n.sides):
			var a0 := n.edge_start(j) - n.center
			var a1 := n.edge_end(j) - n.center
			var rot := (p0 - p1).angle() - (a1 - a0).angle()
			var trans := p1 - a0.rotated(rot)
			var score := (a0.rotated(rot) + trans).distance_to(p1) + (a1.rotated(rot) + trans).distance_to(p0)
			if score < best_score:
				best_score = score
				best_j = j
				best_rot = rot
				best_trans = trans
		var verts := PackedVector2Array()
		for v in n.vertices:
			verts.append((v - n.center).rotated(best_rot) + best_trans)
		_tiles.append({
			"cid": nid,
			"role": "neighbor",
			"source_edge": i,
			"attach_edge": best_j,
			"attach_rot": best_rot,
			"verts": verts,
			"center": best_trans,
			"cell": n,
			"hidden": false,
		})
		var idx := _tiles.size() - 1
		_edge_slots.append({
			"i": i,
			"key": LevelModel.edge_key(current_id, i),
			"a": p0,
			"b": p1,
			"mid": (p0 + p1) * 0.5,
			"view_index": idx,
			"walk_index": idx,
		})


func _to_screen(p: Vector2) -> Vector2:
	return SCREEN_CENTER + (p - camera_pos) * VIEW_SCALE


func _to_screen_pts(pts: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in pts:
		out.append(_to_screen(p))
	return out


func chip_position(edge: int) -> Vector2:
	for slot in _edge_slots:
		if int(slot.i) == edge:
			var mid: Vector2 = slot.mid
			var inward := -mid.normalized() if mid.length() > 0.001 else Vector2.DOWN
			return _to_screen(mid + inward * 10.0)
	return SCREEN_CENTER


func _edge_screen_points(edge: int) -> Array:
	for slot in _edge_slots:
		if int(slot.i) == edge:
			return [_to_screen(slot.a), _to_screen(slot.b), _to_screen(slot.mid)]
	return [SCREEN_CENTER, SCREEN_CENTER, SCREEN_CENTER]


func pick_edge(p: Vector2) -> int:
	# chip hit first
	for slot in _edge_slots:
		var i := int(slot.i)
		if p.distance_to(chip_position(i)) <= 14.0:
			return i
	var best := 20.0
	var best_i := -1
	for slot in _edge_slots:
		var a := _to_screen(slot.a)
		var b := _to_screen(slot.b)
		var q := Geometry2D.get_closest_point_to_segment(p, a, b)
		var d := p.distance_to(q)
		if d < best:
			best = d
			best_i = int(slot.i)
	return best_i


func start_walk_edge(edge: int, dur: float = 0.3) -> void:
	_walking = false
	arrival_edge = -1
	_has_pending_orientation = false
	var slot_found = null
	for slot in _edge_slots:
		if int(slot.i) == edge:
			slot_found = slot
			break
	if slot_found == null:
		return
	var target_idx := int(slot_found.walk_index)
	if target_idx < 0 or target_idx >= _tiles.size():
		return
	var target: Dictionary = _tiles[target_idx]
	_pending_orientation = float(target.get("attach_rot", 0.0))
	_has_pending_orientation = true
	arrival_edge = int(target.get("attach_edge", -1))
	_walk_pts = PackedVector2Array([Vector2.ZERO, slot_found.mid, target.center])
	_walk_cum = PackedFloat32Array([0.0])
	_walk_total = 0.0
	for k in range(1, _walk_pts.size()):
		_walk_total += _walk_pts[k - 1].distance_to(_walk_pts[k])
		_walk_cum.append(_walk_total)
	_walk_t = 0.0
	_walk_dur = maxf(dur, 0.05)
	_walking = _walk_total > 0.01
	player_pos = Vector2.ZERO
	camera_pos = Vector2.ZERO
	queue_redraw()


func _process(delta: float) -> void:
	if model == null:
		return
	time += delta
	if _walking:
		_walk_t += delta
		var k := clampf(_walk_t / _walk_dur, 0.0, 1.0)
		var e := k * k * (3.0 - 2.0 * k)
		var d := e * _walk_total
		for i in range(1, _walk_pts.size()):
			if d <= _walk_cum[i] or i == _walk_pts.size() - 1:
				var seg := maxf(_walk_cum[i] - _walk_cum[i - 1], 0.001)
				var t := clampf((d - _walk_cum[i - 1]) / seg, 0.0, 1.0)
				player_pos = _walk_pts[i - 1].lerp(_walk_pts[i], t)
				break
		camera_pos = player_pos
		if k >= 1.0:
			_walking = false
			camera_pos = _walk_pts[_walk_pts.size() - 1]
	player_alpha = move_toward(player_alpha, 1.0, delta * 5.5)
	player_scale = move_toward(player_scale, 1.0, delta * 3.5)
	if current_id == model.b_id:
		goal_open = move_toward(goal_open, 1.0, delta * 1.6)
	else:
		goal_open = move_toward(goal_open, 0.0, delta * 3.0)
	queue_redraw()


func _build_motes() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9173
	_motes.clear()
	for i in range(34):
		_motes.append({
			"base": Vector2(rng.randf_range(80, 1520), rng.randf_range(100, 800)),
			"phase": rng.randf_range(0, TAU),
			"speed": rng.randf_range(0.05, 0.16),
			"size": rng.randf_range(0.6, 1.7),
			"warm": rng.randf() < 0.62,
			"drift": rng.randf_range(6, 22),
		})


func _build_decor(c: CellData) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = absi(hash(c.id)) % 2147483647
	var rect := c.aabb().grow(-8)
	var speckles: Array[Vector2] = []
	var tries := 0
	while speckles.size() < (26 if c.is_square() else 34) and tries < 500:
		tries += 1
		var p := Vector2(rng.randf_range(rect.position.x, rect.end.x), rng.randf_range(rect.position.y, rect.end.y))
		if not c.contains_point(p):
			continue
		var ok := true
		for i in range(c.sides):
			if p.distance_to(Geometry2D.get_closest_point_to_segment(p, c.edge_start(i), c.edge_end(i))) < 9.0:
				ok = false
				break
		if ok:
			speckles.append(p - c.center)
	var cracks: Array = []
	for k in range(2):
		if speckles.size() < 4:
			break
		var a := speckles[rng.randi_range(0, speckles.size() - 1)]
		var b := speckles[rng.randi_range(0, speckles.size() - 1)]
		if a.distance_to(b) < 20.0:
			continue
		var m := (a + b) * 0.5 + Vector2(rng.randf_range(-8, 8), rng.randf_range(-8, 8))
		cracks.append(PackedVector2Array([a, m, b]))
	return {"speckles": speckles, "cracks": cracks}


# ---------------------------------------------------------------------------
# Drawing
# ---------------------------------------------------------------------------

func _draw() -> void:
	if model == null:
		return
	_draw_scene_glow()
	_draw_tile_shadows()
	var ordered: Array = []
	for i in range(1, _tiles.size()):
		var tile: Dictionary = _tiles[i]
		if bool(tile.get("hidden", false)):
			continue
		ordered.append(tile)
	if not _tiles.is_empty():
		ordered.append(_tiles[0])
	for tile in ordered:
		_draw_tile(tile, str(tile.role) == "current")
	_draw_contents()
	_draw_guide_edge()
	_draw_motes()
	_draw_player()
	if has_focus:
		_draw_edge_chips()
		_draw_hover()
		_draw_tooltip()


func _draw_scene_glow() -> void:
	if model == null or not model.cells.has(current_id):
		return
	var c: CellData = model.cells[current_id]
	var rc := model.region_color(c.region)
	for i in range(5):
		var k := 1.0 - i * 0.14
		draw_circle(SCREEN_CENTER, (150.0 + i * 44.0) * k, Color(rc, 0.012 + i * 0.004), true)
	draw_circle(SCREEN_CENTER, 330.0, Color(0.0, 0.0, 0.0, 0.10), true)


func _draw_tile_shadows() -> void:
	for i in range(1, _tiles.size()):
		var tile: Dictionary = _tiles[i]
		if bool(tile.get("hidden", false)):
			continue
		var pts := _to_screen_pts(tile.verts)
		var sh := PackedVector2Array()
		for p in pts:
			sh.append(p + Vector2(4, 9))
		draw_colored_polygon(sh, Color(0.0, 0.0, 0.0, 0.20))
	if not _tiles.is_empty():
		var cur: Dictionary = _tiles[0]
		var pts := _to_screen_pts(cur.verts)
		var sh := PackedVector2Array()
		for p in pts:
			sh.append(p + Vector2(5, 11))
		draw_colored_polygon(sh, Color(0.0, 0.0, 0.0, 0.30))


func _draw_tile(tile: Dictionary, is_current: bool) -> void:
	var cell: CellData = tile.cell
	var pts := _to_screen_pts(tile.verts)
	var rc := model.region_color(cell.region)
	var center_screen := _to_screen(tile.center)
	if is_current:
		var ymin := INF
		var ymax := -INF
		for p in pts:
			ymin = minf(ymin, p.y)
			ymax = maxf(ymax, p.y)
		var cols := PackedColorArray()
		for p in pts:
			var k := inverse_lerp(ymin, ymax, p.y)
			cols.append(Color("#e6ddcb").lerp(Color("#c9bfab"), k))
		draw_polygon(pts, cols)
		draw_circle(_to_screen(Vector2.ZERO), 68.0, Color(1.0, 0.92, 0.75, 0.045), true)
		if not _draw_cell_art(tile, cell, true):
			_draw_cell_surface(cell, tile, 0.16, 34, false)
		_draw_region_bands(cell, pts, center_screen, 0.90, 12.0, false)
		Art.closed_poly(self, pts, Color(0.06, 0.08, 0.09, 0.92), 2.8)
		Art.closed_poly(self, pts, Color(1.0, 0.95, 0.82, 0.24), 0.9)
		for p in pts:
			draw_circle(p, 2.2, Color(0.85, 0.70, 0.42, 0.45), true)
	else:
		var fill := GameData.muted(rc, 0.40)
		fill = fill.lerp(Color("#9aa096"), 0.30)
		fill.a = 0.92
		draw_colored_polygon(pts, fill)
		draw_colored_polygon(pts, Color(0.03, 0.05, 0.05, 0.16))
		if not _draw_cell_art(tile, cell, false):
			_draw_cell_surface(cell, tile, 0.08, 22, true)
		_draw_region_bands(cell, pts, center_screen, 0.34, 5.5, true)
		Art.closed_poly(self, pts, Color(0.02, 0.03, 0.04, 0.66), 2.0)
		Art.closed_poly(self, pts, Color(0.95, 0.88, 0.70, 0.10), 0.8)


func _draw_cell_art(tile: Dictionary, cell: CellData, is_current: bool) -> bool:
	var tex := _cell_art_texture(cell)
	if tex == null:
		return false
	var pts := _to_screen_pts(tile.verts)
	if pts.size() < 3:
		return false
	var rect := cell.aabb()
	var size := Vector2(maxf(rect.size.x, 0.001), maxf(rect.size.y, 0.001))
	var uv_scale := maxf(float(cell.art.get("scale", 1.0)), 0.001)
	var uv_offset := Vector2(float(cell.art.get("offset_x", 0.0)), float(cell.art.get("offset_y", 0.0)))
	var uvs := PackedVector2Array()
	for v in cell.vertices:
		var uv := (v - rect.position) / size
		uv = (uv - Vector2(0.5, 0.5)) / uv_scale + Vector2(0.5, 0.5) + uv_offset
		uvs.append(uv)
	var opacity := clampf(float(cell.art.get("opacity", 1.0)), 0.0, 1.0)
	var tint := Color(1.0, 1.0, 1.0, opacity)
	if not is_current:
		tint = Color(0.68, 0.74, 0.69, opacity * 0.82)
	var cols := PackedColorArray()
	for i in range(pts.size()):
		cols.append(tint)
	draw_polygon(pts, cols, uvs, tex)
	return true


func _cell_art_texture(cell: CellData) -> Texture2D:
	var path := str(cell.art.get("path", ""))
	if path == "":
		return null
	if not path.begins_with("res://") and not path.begins_with("user://"):
		var candidate := "res://assets/cells/%s" % path
		if ResourceLoader.exists(candidate):
			path = candidate
	if _art_cache.has(path):
		return _art_cache[path]
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	_art_cache[path] = tex
	return tex


func _draw_cell_surface(cell: CellData, tile: Dictionary, alpha: float, count: int, muted: bool) -> void:
	var dec: Dictionary = _decor.get(cell.id, {})
	var speckles: Array = dec.get("speckles", [])
	var rot := layout_rotation
	var trans := Vector2.ZERO
	if str(tile.get("role", "")) != "current":
		rot = float(tile.get("attach_rot", 0.0))
		trans = tile.get("center", Vector2.ZERO)
	var style := cell.surface
	if style == "":
		style = str(GameData.region_def(cell.region).get("texture", ""))
	var dot_col := Color(0.07, 0.09, 0.09, alpha)
	var line_col := Color(0.10, 0.13, 0.12, alpha * 0.9)
	if style == "moss":
		dot_col = Color(0.16, 0.30, 0.13, alpha)
		line_col = Color(0.12, 0.22, 0.10, alpha)
	elif style == "tide":
		dot_col = Color(0.10, 0.25, 0.30, alpha)
		line_col = Color(0.09, 0.30, 0.35, alpha)
	elif style == "ash":
		dot_col = Color(0.32, 0.16, 0.11, alpha)
		line_col = Color(0.40, 0.22, 0.14, alpha)
	if muted:
		dot_col = GameData.muted(dot_col, 0.45)
		line_col = GameData.muted(line_col, 0.45)
	var n := mini(count, speckles.size())
	for i in range(n):
		var p: Vector2 = speckles[i]
		var sp := _to_screen(p.rotated(rot) + trans)
		var s := 0.55 + float(i % 3) * 0.55
		if style == "tide":
			draw_line(sp + Vector2(-4.0 - s, 0), sp + Vector2(4.0 + s, 0), line_col, 0.9, true)
		elif style == "ash":
			draw_line(sp + Vector2(-3.0, -2.0), sp + Vector2(3.0, 2.0), line_col, 1.0, true)
		else:
			draw_circle(sp, s, dot_col, true)
	if alpha > 0.08 and style != "tide" and style != "ash":
		var cracks: Array = dec.get("cracks", [])
		for crack in cracks:
			var pts := PackedVector2Array()
			for p in crack:
				pts.append(_to_screen(p.rotated(rot) + trans))
			Art.polyline(self, pts, Color(line_col, line_col.a * 0.75), 0.9)


func _draw_region_bands(cell: CellData, pts: PackedVector2Array, center_screen: Vector2, alpha: float, width: float, muted: bool) -> void:
	var rc := model.region_color(cell.region)
	var ac := model.region_accent(cell.region)
	if muted:
		rc = GameData.muted(rc, 0.35)
		ac = GameData.muted(ac, 0.25)
	for i in range(cell.sides):
		if not model.is_region_border(cell, i):
			continue
		var a := pts[i]
		var b := pts[(i + 1) % pts.size()]
		var mid := (a + b) * 0.5
		var inward := (center_screen - mid).normalized()
		var w := width * VIEW_SCALE
		var band := PackedVector2Array([a, b, b + inward * w, a + inward * w])
		var col := rc
		col.a = alpha * 0.85
		draw_colored_polygon(band, col)
		draw_line(a + inward * w, b + inward * w, Color(ac, alpha * 0.72), 1.25, true)


func _draw_contents() -> void:
	if model == null or not model.cells.has(current_id):
		return
	var c: CellData = model.cells[current_id]
	var origin := _to_screen(Vector2.ZERO)
	draw_set_transform(origin, layout_rotation, Vector2(VIEW_SCALE, VIEW_SCALE))
	if c.id == model.a_id:
		Art.draw_start_mark(self, Vector2.ZERO, time)
	for lm in c.landmarks:
		var ref := str(lm.get("ref", ""))
		if ref.begins_with("nav_"):
			var def := GameData.nav_def(ref)
			Art.draw_nav(self, str(def.get("style", "arbor")), Vector2(0, -4), time, Color(str(def.get("accent", "#d8b46a"))))
		elif ref.begins_with("str_"):
			var def2 := GameData.struct_def(ref)
			var edge := int(lm.get("edge", 0))
			if edge < 0 or edge >= c.sides:
				edge = 0
			var mid := c.edge_mid(edge) - c.center
			var inward := c.inward_normal(edge)
			var tangent := (c.edge_end(edge) - c.edge_start(edge)).normalized()
			var side := 1.0 if edge % 2 == 0 else -1.0
			var along := c.edge_length(edge) * 0.20 * side
			var pos := mid + inward * 14.0 + tangent * along
			Art.draw_struct(self, str(def2.get("style", "shards")), pos, c.edge_angle(edge) + 0.3, time, Color(str(def2.get("accent", "#d8b46a"))), 1.0)
	if c.id == model.b_id:
		Art.draw_goal_door(self, Vector2(0, -2), time, Color("#e6c079"), goal_open)
	if not c.actions.is_empty():
		var badge := Vector2(0, 26)
		draw_circle(badge, 9.5, Color(0.04, 0.06, 0.06, 0.82), true)
		draw_arc(badge, 9.5, 0, TAU, 24, Color(0.94, 0.78, 0.44, 0.9), 1.5, true)
		Art.text_center(self, GameData.mono(), "E", badge + Vector2(0, 1), 10, Color(1.0, 0.92, 0.70, 0.98))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_motes() -> void:
	for m in _motes:
		var base: Vector2 = m["base"]
		var phase: float = m["phase"]
		var drift: float = m["drift"]
		var speed: float = m["speed"]
		var y := fmod(base.y - time * drift + 900.0, 800.0) + 80.0
		var x := base.x + sin(time * speed + phase) * 12.0
		var tw: float = 0.3 + 0.7 * abs(sin(time * 0.9 + phase))
		var col: Color = Color(0.95, 0.80, 0.48, 0.08 + 0.13 * tw) if bool(m["warm"]) else Color(0.55, 0.85, 0.82, 0.06 + 0.11 * tw)
		draw_circle(Vector2(x, y), float(m["size"]), col, true)


func _draw_player() -> void:
	if player_alpha <= 0.01:
		return
	var p := _to_screen(player_pos) + Vector2(0, 14)
	var pulse := 0.5 + 0.5 * sin(time * 2.0)
	draw_arc(p, (17.0 + pulse * 2.0) * VIEW_SCALE, 0, TAU, 28, Color(0.86, 0.74, 0.48, 0.22), 1.1, true)
	Art.draw_player(self, p, time, player_alpha, VIEW_SCALE * 0.95)
	var cy := p.y - 26.0 * VIEW_SCALE + sin(time * 2.2) * 1.6
	draw_colored_polygon(PackedVector2Array([
		Vector2(p.x - 4.5 * VIEW_SCALE, cy),
		Vector2(p.x + 4.5 * VIEW_SCALE, cy),
		Vector2(p.x, cy + 6.5 * VIEW_SCALE)
	]), Color(0.96, 0.80, 0.46, 0.85 * player_alpha))
	draw_circle(Vector2(p.x, cy - 1.0), 1.0, Color(1.0, 0.94, 0.76, 0.8 * player_alpha), true)


func _draw_guide_edge() -> void:
	if guide_edge < 0 or model == null or not model.cells.has(current_id):
		return
	var c: CellData = model.cells[current_id]
	if guide_edge >= c.sides:
		return
	var pts := _edge_screen_points(guide_edge)
	var a: Vector2 = pts[0]
	var b: Vector2 = pts[1]
	var mid: Vector2 = pts[2]
	var pulse := 0.5 + 0.5 * sin(time * 3.4)
	var col := Color(1.0, 0.82, 0.42, 0.95)
	draw_line(a, b, Color(col, 0.12 + 0.10 * pulse), 18.0 + 4.0 * pulse, true)
	draw_line(a, b, col, 3.0, true)
	for slot in _edge_slots:
		if int(slot.i) != guide_edge:
			continue
		var idx := int(slot.view_index)
		if idx >= 0 and idx < _tiles.size():
			var npts := _to_screen_pts((_tiles[idx] as Dictionary).verts)
			Art.closed_poly(self, npts, Color(col, 0.46 + 0.14 * pulse), 2.0)
		break
	var anchor := _to_screen(player_pos) + Vector2(0, 14)
	Art.dashed_line(self, anchor, mid, Color(col, 0.45), 1.6, 5.0, 5.0, time * 12.0)
	var dir := (mid - anchor).normalized()
	if dir.length_squared() > 0.1:
		var tip := mid - dir * 14.0
		var side := Vector2(-dir.y, dir.x) * 5.0
		draw_colored_polygon(PackedVector2Array([tip + dir * 7.0, tip + side, tip - side]), Color(col, 0.88))


func _draw_edge_chips() -> void:
	if model == null or not model.cells.has(current_id):
		return
	var c: CellData = model.cells[current_id]
	for i in range(c.sides):
		var p := chip_position(i)
		var hovered := hover_edge == i
		var guided := guide_edge == i
		var r := 8.8 if hovered else (8.4 if guided else 7.3)
		var fill := Color(0.05, 0.07, 0.08, 0.86)
		var border := Color(0.90, 0.84, 0.70, 0.55)
		if hovered:
			fill = Color(0.16, 0.14, 0.10, 0.96)
			border = Color(1.0, 0.85, 0.52, 0.95)
		elif guided:
			fill = Color(0.20, 0.15, 0.07, 0.94)
			border = Color(1.0, 0.82, 0.42, 0.95)
		draw_circle(p + Vector2(0, 2), r + 1.5, Color(0, 0, 0, 0.35), true)
		draw_circle(p, r, fill, true)
		draw_arc(p, r, 0, TAU, 20, border, 1.3 if not hovered else 1.8, true)
		var txt_col := Color(0.92, 0.87, 0.75, 0.75)
		if hovered or guided:
			txt_col = Color(1.0, 0.91, 0.68, 0.98)
		Art.text_center(self, GameData.mono(), str(i + 1), p + Vector2(0, 0.5), 10, txt_col)


func _draw_hover() -> void:
	if hover_edge < 0:
		return
	var pts := _edge_screen_points(hover_edge)
	var a: Vector2 = pts[0]
	var b: Vector2 = pts[1]
	var mid: Vector2 = pts[2]
	var col := Color(1.0, 0.83, 0.47, 0.78)
	draw_line(a, b, Color(col, 0.12), 14.0, true)
	draw_line(a, b, col, 2.6, true)
	# highlight the neighbour across the chosen edge
	for slot in _edge_slots:
		if int(slot.i) != hover_edge:
			continue
		var idx := int(slot.view_index)
		if idx >= 0 and idx < _tiles.size():
			var npts := _to_screen_pts((_tiles[idx] as Dictionary).verts)
			Art.closed_poly(self, npts, Color(1.0, 0.83, 0.47, 0.42), 1.8)
		break
	var player_anchor := _to_screen(player_pos) + Vector2(0, 14)
	Art.dashed_line(self, player_anchor, mid, Color(col, 0.35), 1.4, 5.0, 6.0, time * 18.0)
	var dir := (mid - player_anchor).normalized()
	if dir.length_squared() > 0.1:
		var tip := mid - dir * 12.0
		var side := Vector2(-dir.y, dir.x) * 4.0
		draw_colored_polygon(PackedVector2Array([tip + dir * 6.0, tip + side, tip - side]), Color(col, 0.55))


func _draw_tooltip() -> void:
	if hover_edge < 0:
		return
	var text := "边 %d · 走进邻格" % (hover_edge + 1)
	var font := GameData.body()
	var tw: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	var size := Vector2(tw + 24, 30)
	var p := hover_world + Vector2(18, 18)
	if p.x + size.x > 1588.0:
		p.x = hover_world.x - size.x - 12.0
	if p.y + size.y > 888.0:
		p.y = hover_world.y - size.y - 12.0
	p.x = clampf(p.x, 12.0, 1588.0 - size.x)
	p.y = clampf(p.y, 12.0, 888.0 - size.y)
	Art.round_rect(self, Rect2(p, size), Color(0.04, 0.06, 0.07, 0.92), Color(0.85, 0.70, 0.44, 0.45), 8, 1)
	draw_string(font, p + Vector2(12, 20), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.94, 0.88, 0.75, 0.95))
