class_name LevelModel
extends RefCounted

var id: String = ""
var title: String = "门"
var subtitle: String = ""
var start_id: String = ""
var a_id: String = ""
var b_id: String = ""
var cells: Dictionary = {}
var order: Array[String] = []
var regions: Dictionary = {}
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
	m.start_id = str(data.get("start", ""))
	m.a_id = str(data.get("a", m.start_id))
	m.b_id = str(data.get("b", ""))
	m.regions = shared.get("regions", {})

	var first := true
	for raw in data.get("cells", []):
		var c := CellData.new()
		c.id = str(raw.get("id", ""))
		c.shape = str(raw.get("shape", "hex"))
		c.sides = int(raw.get("sides", 6))
		c.region = str(raw.get("region", ""))
		var cen: Array = raw.get("center", [0, 0])
		c.center = Vector2(float(cen[0]), float(cen[1]))
		for v in raw.get("vertices", []):
			c.vertices.append(Vector2(float(v[0]), float(v[1])))
		c.neighbors = raw.get("neighbors", [])
		while c.neighbors.size() < c.sides:
			c.neighbors.append("")
		for i in range(c.neighbors.size()):
			if c.neighbors[i] == null:
				c.neighbors[i] = ""
		c.landmarks = raw.get("landmarks", [])
		m.cells[c.id] = c
		m.order.append(c.id)
		var r := c.aabb()
		if first:
			m.board_rect = r
			first = false
		else:
			m.board_rect = m.board_rect.merge(r)

	m._build_geo_neighbors()
	m._build_islands()
	m._validate_links()
	return m


func _build_geo_neighbors() -> void:
	geo_by_edge.clear()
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
	# The physical archipelago is defined by shared geometry, so its glow and
	# grouping do not change when a logical edge changes target.
	var seen: Dictionary = {}
	islands.clear()
	for cid in order:
		if seen.has(cid):
			continue
		var stack: Array[String] = [cid]
		var group: Array[String] = []
		seen[cid] = true
		while not stack.is_empty():
			var cur: String = stack.pop_back()
			group.append(cur)
			var cell: CellData = cells[cur]
			for i in range(cell.sides):
				var nid := str(geo_by_edge.get(edge_key(cur, i), ""))
				if nid == "" or seen.has(nid):
					continue
				if cells.has(nid):
					seen[nid] = true
					stack.append(nid)
		islands.append(group)


func _validate_links() -> void:
	for cid in order:
		var c: CellData = cells[cid]
		for i in range(c.sides):
			var n := str(c.neighbors[i])
			if n == "":
				push_warning("Cell %s edge %d has no logical neighbour." % [cid, i])
			elif n == cid or not cells.has(n):
				push_warning("Cell %s edge %d has an invalid neighbour: %s" % [cid, i, n])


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
	return str(c.neighbors[edge])


func edge_to_neighbor(cell_id: String, target_id: String) -> int:
	var c: CellData = cells.get(cell_id)
	if c == null:
		return -1
	for i in range(c.sides):
		if str(c.neighbors[i]) == target_id:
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
	# Colouring follows the fixed geometry, so both levels keep the exact same
	# colour partition even when one logical edge is rewired.
	var n := geo_neighbor(c.id, edge)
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
