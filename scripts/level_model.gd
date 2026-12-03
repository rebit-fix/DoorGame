class_name LevelModel
extends RefCounted

const AUTO_SIDE_LENGTH := 76.0

var id: String = ""
var title: String = "门"
var subtitle: String = ""
var start_id: String = ""
var a_id: String = ""
var b_id: String = ""
var cells: Dictionary = {}
var order: Array[String] = []
var regions: Dictionary = {}
## True when the level only supplied cell names and channel links. The loader
## then builds regular polygons and a display layout; movement still uses the
## explicit logical neighbours.
var topology_only: bool = false
## Runtime state for conditional channels (water level, flow, locks, ...).
var initial_state: Dictionary = {}
var state: Dictionary = {}
var has_conditional: bool = false
## Geometric adjacency derived from the fixed vertices. It is used only for
## drawing region borders and island atmosphere, never for movement: the
## logical neighbour ids in CellData.neighbors define where a walk goes.
var geo_by_edge: Dictionary = {}
var board_rect: Rect2 = Rect2()
var islands: Array = []


static func from_dict(data: Dictionary, shared: Dictionary) -> LevelModel:
	var m := LevelModel.new()
	m.id = str(data.get("id", ""))
	m.title = str(data.get("title", "门"))
	m.subtitle = str(data.get("subtitle", ""))
	m.start_id = str(data.get("start", data.get("start_cell", "")))
	m.a_id = str(data.get("a", m.start_id))
	m.b_id = str(data.get("b", data.get("goal", data.get("target", ""))))
	m.regions = shared.get("regions", {})
	var raw_state = data.get("state", {})
	m.initial_state = (raw_state as Dictionary).duplicate(true) if raw_state is Dictionary else {}
	m.state = m.initial_state.duplicate(true)

	var region_ids := m.regions.keys()
	var default_region := str(region_ids[0]) if not region_ids.is_empty() else ""
	var channel_base := int(data.get("channel_base", 0))
	var raws := _normalize_cells(data.get("cells", []))
	var pending: Array = []
	for raw in raws:
		var c := CellData.new()
		c.id = str(raw.get("id", ""))
		if c.id == "" or m.cells.has(c.id):
			continue
		var raw_shape := str(raw.get("shape", ""))
		var default_sides := 6
		if raw_shape == "square":
			default_sides = 4
		c.sides = clampi(int(raw.get("sides", default_sides)), 3, 12)
		c.shape = raw_shape if raw_shape != "" else _shape_for_sides(c.sides)
		c.region = str(raw.get("region", raw.get("area", default_region)))
		var rdef: Dictionary = m.regions.get(c.region, {})
		var surface := str(raw.get("surface", raw.get("terrain", "")))
		if surface == "":
			surface = str(rdef.get("texture", ""))
		c.surface = surface
		c.landmarks = raw.get("landmarks", []) if raw.get("landmarks") is Array else []
		c.actions = raw.get("actions", []) if raw.get("actions") is Array else []
		c.neighbors = _parse_channels(raw, c.sides, channel_base)
		_merge_conditional(c, raw, channel_base)
		for n in c.neighbors:
			if n is Dictionary:
				m.has_conditional = true
		var art_raw = raw.get("art", raw.get("art_path", null))
		if art_raw is String:
			if str(art_raw) != "":
				c.art = {"path": str(art_raw)}
		elif art_raw is Dictionary:
			c.art = art_raw.duplicate(true)
		var verts = raw.get("vertices", [])
		if verts is Array and verts.size() >= 3:
			for v in verts:
				if v is Array and v.size() >= 2:
					c.vertices.append(Vector2(float(v[0]), float(v[1])))
		if c.vertices.size() >= 3:
			var cen = raw.get("center", null)
			if cen is Array and cen.size() >= 2:
				c.center = Vector2(float(cen[0]), float(cen[1]))
			else:
				c.center = _average_point(c.vertices)
		else:
			var cen2 = raw.get("center", null)
			if cen2 is Array and cen2.size() >= 2:
				c.center = Vector2(float(cen2[0]), float(cen2[1]))
				c.vertices = _regular_vertices(c.center, c.sides, AUTO_SIDE_LENGTH)
			else:
				pending.append(c)
		m.cells[c.id] = c
		m.order.append(c.id)

	if not pending.is_empty():
		m.topology_only = true
		_layout_all(m)

	var first := true
	for cid in m.order:
		var c: CellData = m.cells[cid]
		if c.vertices.size() < 3:
			c.vertices = _regular_vertices(c.center, c.sides, AUTO_SIDE_LENGTH)
		var r := c.aabb()
		if first:
			m.board_rect = r
			first = false
		else:
			m.board_rect = m.board_rect.merge(r)

	if not m.topology_only:
		m._build_geo_neighbors()
	m._build_islands()
	m._validate_links()
	if not m.cells.has(m.start_id):
		push_warning("Level %s has an invalid start cell: %s" % [m.id, m.start_id])
	if m.b_id != "" and not m.cells.has(m.b_id):
		push_warning("Level %s has an invalid goal cell: %s" % [m.id, m.b_id])
	elif not m.has_conditional and m.b_id != "" and m.cells.has(m.start_id) and not m._reachable(m.start_id, m.b_id):
		push_warning("Level %s goal %s is not reachable from start %s" % [m.id, m.b_id, m.start_id])
	return m


func _reachable(from_id: String, to_id: String) -> bool:
	if from_id == to_id:
		return true
	var seen: Dictionary = {from_id: true}
	var stack: Array[String] = [from_id]
	while not stack.is_empty():
		var cur: String = stack.pop_back()
		var c: CellData = cells.get(cur)
		if c == null:
			continue
		for i in range(c.sides):
			var nid := neighbor(cur, i)
			if nid == "" or not cells.has(nid) or seen.has(nid):
				continue
			if nid == to_id:
				return true
			seen[nid] = true
			stack.append(nid)
	return false


static func _normalize_cells(raw_cells) -> Array:
	var out: Array = []
	if raw_cells is Array:
		for raw in raw_cells:
			if raw is Dictionary:
				out.append(raw)
			elif raw is String:
				out.append({"id": str(raw)})
	elif raw_cells is Dictionary:
		for key in raw_cells.keys():
			var val = raw_cells[key]
			var raw: Dictionary = {"id": str(key)}
			if val is Dictionary:
				raw = (val as Dictionary).duplicate(true)
				if not raw.has("id"):
					raw["id"] = str(key)
			elif val is Array:
				raw["channels"] = val
			out.append(raw)
	return out


static func _shape_for_sides(sides: int) -> String:
	if sides == 4:
		return "square"
	if sides == 6:
		return "hex"
	return "poly"


static func _parse_channels(raw: Dictionary, sides: int, base: int) -> Array:
	var out: Array = []
	out.resize(sides)
	for i in range(sides):
		out[i] = ""
	var source = raw.get("neighbors", raw.get("channels", raw.get("links", null)))
	if source == null:
		return out
	if source is Array:
		for i in range(mini(source.size(), sides)):
			var v = source[i]
			if v is Dictionary:
				if v.has("edge") or v.has("index") or v.has("slot") or v.has("to") or v.has("target"):
					var idx := int(v.get("edge", v.get("index", v.get("slot", i))))
					if base == 1:
						idx -= 1
					if idx >= 0 and idx < sides:
						var t = v.get("to", v.get("target", v.get("id", "")))
						out[idx] = "" if t == null else str(t)
				else:
					out[i] = (v as Dictionary).duplicate(true)
			elif v != null:
				out[i] = str(v)
	elif source is Dictionary:
		for key in source.keys():
			var idx2 := int(str(key)) - base
			if idx2 < 0 or idx2 >= sides:
				continue
			var v2 = source[key]
			if v2 is Dictionary:
				if v2.has("to") or v2.has("target") or v2.has("id"):
					v2 = v2.get("to", v2.get("target", v2.get("id", "")))
					out[idx2] = "" if v2 == null else str(v2)
				else:
					out[idx2] = (v2 as Dictionary).duplicate(true)
			else:
				out[idx2] = "" if v2 == null else str(v2)
	return out


static func _merge_conditional(c: CellData, raw: Dictionary, base: int) -> void:
	var cond = raw.get("conditional", raw.get("conditions", null))
	if not (cond is Dictionary):
		return
	for key in cond.keys():
		var idx := int(str(key)) - base
		if idx < 0 or idx >= c.sides:
			continue
		var rule = cond[key]
		if rule is Dictionary:
			c.neighbors[idx] = (rule as Dictionary).duplicate(true)


static func _regular_vertices(center: Vector2, sides: int, side_len: float) -> PackedVector2Array:
	var n := clampi(sides, 3, 12)
	var radius := side_len / (2.0 * sin(PI / float(n)))
	var off := PI * 0.25 if n == 4 else 0.0
	var pts := PackedVector2Array()
	for i in range(n):
		var a := off + TAU * float(i) / float(n)
		pts.append(center + Vector2(cos(a), sin(a)) * radius)
	return pts


static func _average_point(pts: PackedVector2Array) -> Vector2:
	var sum := Vector2.ZERO
	for p in pts:
		sum += p
	return sum / maxf(float(pts.size()), 1.0)


static func _layout_all(m: LevelModel) -> void:
	var n := maxi(1, m.order.size())
	var cols := maxi(1, int(ceil(sqrt(float(n)))))
	var max_diameter := 0.0
	for cid in m.order:
		var c: CellData = m.cells[cid]
		var radius := AUTO_SIDE_LENGTH / (2.0 * sin(PI / float(clampi(c.sides, 3, 12))))
		max_diameter = maxf(max_diameter, radius * 2.0)
	var spacing := max_diameter + 28.0
	var rows := int(ceil(float(n) / float(cols)))
	var origin := Vector2(-(cols - 1) * spacing * 0.5, -(rows - 1) * spacing * 0.5)
	for idx in range(m.order.size()):
		var c: CellData = m.cells[m.order[idx]]
		var col := idx % cols
		var row := int(idx / cols)
		c.center = origin + Vector2(col * spacing, row * spacing)
		c.vertices = _regular_vertices(c.center, c.sides, AUTO_SIDE_LENGTH)


func _build_geo_neighbors() -> void:
	geo_by_edge.clear()
	if topology_only:
		return
	for a_id in order:
		var a: CellData = cells[a_id]
		for i in range(a.sides):
			var va := a.edge_start(i)
			var vb := a.edge_end(i)
			for b_id in order:
				if b_id == a_id:
					continue
				var b: CellData = cells[b_id]
				for j in range(b.sides):
					var vc := b.edge_start(j)
					var vd := b.edge_end(j)
					if va.distance_to(vd) < 0.5 and vb.distance_to(vc) < 0.5:
						geo_by_edge[edge_key(a_id, i)] = b_id
						break
				if geo_by_edge.has(edge_key(a_id, i)):
					break


func _build_islands() -> void:
	# Solid levels group by shared geometry. Topology-only levels group by their
	# logical links instead, treating one-way channels as connections for the
	# purpose of ambient island grouping.
	var seen: Dictionary = {}
	islands.clear()
	var link_map: Dictionary = {}
	if topology_only:
		for cid in order:
			var cell: CellData = cells[cid]
			for i in range(cell.sides):
				var nid := neighbor(cid, i)
				if nid == "" or not cells.has(nid) or nid == cid:
					continue
				if not link_map.has(cid):
					link_map[cid] = []
				(link_map[cid] as Array).append(nid)
				if not link_map.has(nid):
					link_map[nid] = []
				(link_map[nid] as Array).append(cid)
	for cid in order:
		if seen.has(cid):
			continue
		var stack: Array[String] = [cid]
		var group: Array[String] = []
		seen[cid] = true
		while not stack.is_empty():
			var cur: String = stack.pop_back()
			group.append(cur)
			var next_ids: Array = []
			if topology_only:
				next_ids = link_map.get(cur, [])
			else:
				var cell: CellData = cells[cur]
				for i in range(cell.sides):
					var nid := str(geo_by_edge.get(edge_key(cur, i), ""))
					if nid != "":
						next_ids.append(nid)
			for nid in next_ids:
				if seen.has(nid) or not cells.has(nid):
					continue
				seen[nid] = true
				stack.append(nid)
		islands.append(group)


func _validate_links() -> void:
	for cid in order:
		var c: CellData = cells[cid]
		for i in range(c.sides):
			var raw = c.neighbors[i]
			var targets: Array[String] = []
			if raw is Dictionary:
				targets = _route_targets(raw)
			else:
				targets = [str(raw)]
			for n in targets:
				if n == "":
					continue
				elif n == cid or not cells.has(n):
					push_warning("Cell %s edge %d has an invalid neighbour: %s" % [cid, i, n])


func _route_targets(rule: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var routes = rule.get("routes", null)
	if not (routes is Dictionary):
		routes = rule
	for key in routes.keys():
		if str(key) in ["var", "default", "routes"]:
			continue
		var target = routes[key]
		if target is String and str(target) != "":
			out.append(str(target))
	return out


static func edge_key(cell_id: String, edge: int) -> String:
	return "%s:%d" % [cell_id, edge]


static func split_edge_key(key: String) -> Array:
	var p := key.rfind(":")
	if p < 0:
		return ["", -1]
	return [key.substr(0, p), int(key.substr(p + 1))]


func cell(id: String) -> CellData:
	return cells.get(id)


func start_cell() -> CellData:
	return cells.get(start_id)


func goal_cell() -> CellData:
	return cells.get(b_id)


func neighbor(cell_id: String, edge: int) -> String:
	var c: CellData = cells.get(cell_id)
	if c == null or edge < 0 or edge >= c.sides:
		return ""
	var raw = c.neighbors[edge]
	if raw is Dictionary:
		return _resolve_route(raw)
	return str(raw)


func _resolve_route(rule: Dictionary) -> String:
	var var_name := str(rule.get("var", ""))
	var routes: Dictionary = rule.get("routes", {}) if rule.get("routes") is Dictionary else {}
	if routes.is_empty():
		routes = rule
		if rule.has("low") or rule.has("high"):
			var_name = "water"
		elif rule.has("wash") or rule.has("return"):
			var_name = "flow"
		elif rule.has("pending") or rule.has("release"):
			var_name = "lock"
	if var_name == "":
		return ""
	var key := str(state.get(var_name, ""))
	if routes.has(key):
		return str(routes[key])
	return str(rule.get("default", ""))


func reset_state() -> void:
	state = initial_state.duplicate(true)


func action_for(cell_id: String) -> Dictionary:
	var c: CellData = cells.get(cell_id)
	if c == null or c.actions.is_empty():
		return {}
	var a = c.actions[0]
	return a if a is Dictionary else {}


func interaction_prompt(cell_id: String) -> String:
	var action := action_for(cell_id)
	if action.is_empty():
		return ""
	var prompt := str(action.get("prompt", ""))
	if prompt == "":
		return ""
	return "按 E %s" % prompt


func apply_action(cell_id: String) -> Dictionary:
	var action := action_for(cell_id)
	if action.is_empty():
		return {"ok": false, "message": ""}
	var typ := str(action.get("type", ""))
	if typ == "toggle":
		var var_name := str(action.get("var", ""))
		var values: Array = action.get("values", [])
		if var_name == "" or values.is_empty():
			return {"ok": false, "message": ""}
		var cur := str(state.get(var_name, ""))
		var idx := values.find(cur)
		var next = values[(idx + 1) % values.size()] if idx >= 0 else values[0]
		state[var_name] = next
		return {"ok": true, "message": str(action.get("message", "已切换"))}
	if typ == "set":
		var requirements: Dictionary = action.get("requires", {}) if action.get("requires") is Dictionary else {}
		for key in requirements.keys():
			if str(state.get(str(key), "")) != str(requirements[key]):
				return {"ok": false, "message": str(action.get("denied", "条件不满足"))}
		var var_name2 := str(action.get("var", ""))
		if var_name2 != "":
			state[var_name2] = str(action.get("value", ""))
		return {"ok": true, "message": str(action.get("message", "已执行"))}
	if typ == "flag":
		var var_name3 := str(action.get("var", ""))
		if var_name3 != "":
			state[var_name3] = str(action.get("value", ""))
		return {"ok": true, "message": str(action.get("message", ""))}
	return {"ok": false, "message": ""}


func state_summary() -> String:
	var parts: Array[String] = []
	for key in ["water", "flow", "lock"]:
		if state.has(key):
			parts.append(_state_label(str(key), str(state[key])))
	return " · ".join(parts)


func _state_label(key: String, value: String) -> String:
	if key == "water":
		return "水位：" + ("低位" if value == "low" else ("高位" if value == "high" else value))
	if key == "flow":
		return "分流：" + ("清洗" if value == "wash" else ("回水" if value == "return" else value))
	if key == "lock":
		return "联锁：" + ("待机" if value == "pending" else ("放行" if value == "release" else value))
	return "%s：%s" % [key, value]


func edge_to_neighbor(cell_id: String, target_id: String) -> int:
	var c: CellData = cells.get(cell_id)
	if c == null:
		return -1
	for i in range(c.sides):
		if neighbor(cell_id, i) == target_id:
			return i
	return -1


func geo_neighbor(cell_id: String, edge: int) -> String:
	return str(geo_by_edge.get(edge_key(cell_id, edge), ""))


func neighbors_of(cell_id: String) -> Array[String]:
	var out: Array[String] = []
	var c: CellData = cells.get(cell_id)
	if c == null:
		return out
	for n in c.neighbors:
		var nid := str(n)
		if nid != "" and nid != cell_id and cells.has(nid) and not out.has(nid):
			out.append(nid)
	return out


func visible_ids(cell_id: String) -> Array[String]:
	var out: Array[String] = [cell_id]
	for n in neighbors_of(cell_id):
		if not out.has(n):
			out.append(n)
	return out


func cell_at_point(p: Vector2) -> CellData:
	for cid in order:
		var c: CellData = cells[cid]
		if c.contains_point(p):
			return c
	return null


func edge_at_point(p: Vector2, threshold: float = 22.0) -> Array:
	var best := 999999.0
	var best_cell := ""
	var best_edge := -1
	for cid in order:
		var c: CellData = cells[cid]
		for i in range(c.sides):
			var q := Geometry2D.get_closest_point_to_segment(p, c.edge_start(i), c.edge_end(i))
			var d := p.distance_to(q)
			if d < best and d <= threshold:
				best = d
				best_cell = cid
				best_edge = i
	return [best_cell, best_edge]


func current_edge_at_point(current_id: String, p: Vector2, threshold: float = 26.0) -> int:
	var c: CellData = cells.get(current_id)
	if c == null:
		return -1
	var best := threshold
	var best_i := -1
	for i in range(c.sides):
		var q := Geometry2D.get_closest_point_to_segment(p, c.edge_start(i), c.edge_end(i))
		var d := p.distance_to(q)
		if d < best:
			best = d
			best_i = i
	return best_i


func edge_mid(key: String) -> Vector2:
	var parts := split_edge_key(key)
	var c: CellData = cells.get(str(parts[0]))
	if c == null:
		return Vector2.ZERO
	return c.edge_mid(int(parts[1]))


func edge_points(key: String) -> PackedVector2Array:
	var parts := split_edge_key(key)
	var c: CellData = cells.get(str(parts[0]))
	if c == null:
		return PackedVector2Array()
	return c.edge_line(int(parts[1]))


func edge_owner(key: String) -> String:
	return str(split_edge_key(key)[0])


func region_color(region_id: String) -> Color:
	var d: Dictionary = regions.get(region_id, {})
	return Color(str(d.get("base", "#808080")))


func region_accent(region_id: String) -> Color:
	var d: Dictionary = regions.get(region_id, {})
	return Color(str(d.get("accent", "#e0e0e0")))


func is_region_border(c: CellData, edge: int) -> bool:
	# Solid levels follow the fixed geometry, so both versions keep the same
	# colour partition even when one logical edge is rewired. Topology-only
	# levels have no shared geometry, so use the logical channel instead.
	var n := ""
	if topology_only:
		n = neighbor(c.id, edge)
	else:
		n = geo_neighbor(c.id, edge)
	if n == "":
		return true
	var other: CellData = cells.get(n)
	if other == null:
		return true
	return other.region != c.region


func region_cells(region_id: String) -> Array[String]:
	var out: Array[String] = []
	for cid in order:
		if cells[cid].region == region_id:
			out.append(cid)
	return out


func nav_landmark_cell() -> Dictionary:
	var out: Dictionary = {}
	for cid in order:
		var c: CellData = cells[cid]
		for lm in c.landmarks:
			if str(lm.get("ref", "")).begins_with("nav_"):
				out[c.region] = cid
	return out
