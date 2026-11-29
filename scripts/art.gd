class_name Art
extends RefCounted
## Small procedural drawing helpers. Everything is drawn in local/pixel space.

const INK := Color("#1b2228")
const PAPER := Color("#d8cfbd")
const PAPER_LIGHT := Color("#eee6d4")
const GOLD := Color("#d8b46a")
const GOLD_LIGHT := Color("#f0d69a")
const ROSE := Color("#c05a76")
const TEAL := Color("#8fc7c3")
const VOID := Color("#0a0f14")


static func ellipse_points(center: Vector2, rx: float, ry: float, segments: int = 24) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in range(segments):
		var a := TAU * float(i) / float(segments)
		pts.append(center + Vector2(cos(a) * rx, sin(a) * ry))
	return pts


static func draw_ellipse(ci: CanvasItem, center: Vector2, rx: float, ry: float, color: Color, segments: int = 24) -> void:
	ci.draw_colored_polygon(ellipse_points(center, rx, ry, segments), color)


static func soft_shadow(ci: CanvasItem, center: Vector2, rx: float, ry: float, color: Color = Color(0, 0, 0, 0.35)) -> void:
	for i in range(4):
		var k := 1.0 + i * 0.22
		var a := color
		a.a *= (1.0 - i * 0.22)
		draw_ellipse(ci, center + Vector2(0, i * 2.0), rx * k, ry * k, a)


static func round_rect(ci: CanvasItem, rect: Rect2, fill: Color, border: Color, radius: int = 10, border_width: int = 1) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.border_color = border
	sb.set_border_width_all(border_width)
	sb.set_corner_radius_all(radius)
	sb.anti_aliasing = true
	ci.draw_style_box(sb, rect)


static func dashed_line(ci: CanvasItem, a: Vector2, b: Vector2, color: Color, width: float = 2.0, dash: float = 7.0, gap: float = 6.0, phase: float = 0.0) -> void:
	var total := a.distance_to(b)
	if total < 0.01:
		return
	var dir := (b - a) / total
	var t := fmod(phase, dash + gap)
	var pos := -t
	while pos < total:
		var s := maxf(pos, 0.0)
		var e := minf(pos + dash, total)
		if e > s:
			ci.draw_line(a + dir * s, a + dir * e, color, width, true)
		pos += dash + gap


static func polyline(ci: CanvasItem, pts: PackedVector2Array, color: Color, width: float = 2.0) -> void:
	if pts.size() >= 2:
		ci.draw_polyline(pts, color, width, true)


static func closed_poly(ci: CanvasItem, pts: PackedVector2Array, color: Color, width: float = 2.0) -> void:
	if pts.size() >= 3:
		var closed := PackedVector2Array(pts)
		closed.append(pts[0])
		ci.draw_polyline(closed, color, width, true)


static func text_center(ci: CanvasItem, font: Font, text: String, center: Vector2, size: int, color: Color) -> void:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	ci.draw_string(font, Vector2(center.x - w * 0.5, center.y + size * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


static func text_right(ci: CanvasItem, font: Font, text: String, right: Vector2, size: int, color: Color) -> void:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	ci.draw_string(font, Vector2(right.x - w, right.y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


static func star(ci: CanvasItem, center: Vector2, radius: float, color: Color, points: int = 4, inner: float = 0.36, rotation: float = 0.0) -> void:
	var pts := PackedVector2Array()
	for i in range(points * 2):
		var r := radius if i % 2 == 0 else radius * inner
		var a := rotation + TAU * float(i) / float(points * 2)
		pts.append(center + Vector2(cos(a), sin(a)) * r)
	ci.draw_colored_polygon(pts, color)


static func glow(ci: CanvasItem, center: Vector2, radius: float, color: Color, rings: int = 5) -> void:
	for i in range(rings, 0, -1):
		var k := float(i) / float(rings)
		var c := color
		c.a *= (1.0 - k) * 0.5 + 0.03
		ci.draw_circle(center, radius * k, c, true)


static func draw_nav(ci: CanvasItem, style: String, center: Vector2, t: float, accent: Color) -> void:
	match style:
		"arbor":
			_nav_arbor(ci, center, t, accent)
		"bell":
			_nav_bell(ci, center, t, accent)
		"forge":
			_nav_forge(ci, center, t, accent)
		_:
			ci.draw_circle(center, 30, accent, true)


static func _nav_arbor(ci: CanvasItem, c: Vector2, t: float, accent: Color) -> void:
	var pulse := 0.5 + 0.5 * sin(t * 1.3)
	soft_shadow(ci, c + Vector2(0, 16), 42, 14, Color(0, 0, 0, 0.36))
	glow(ci, c, 54 + pulse * 4.0, Color(0.55, 0.75, 0.42, 0.15), 6)

	# etched standing ring
	ci.draw_arc(c, 40, 0, TAU, 40, Color(accent, 0.18), 1.5, true)
	for i in range(12):
		var a := TAU * float(i) / 12.0
		var p1 := c + Vector2(cos(a), sin(a)) * 42.0
		var p2 := c + Vector2(cos(a), sin(a)) * 46.0
		ci.draw_line(p1, p2, Color(accent, 0.22), 1.0, true)

	# roots
	for i in range(5):
		var a := -PI * 0.12 - i * 0.34
		var start := c + Vector2(0, 8)
		var end := c + Vector2(cos(a) * (34 + i * 2), sin(a) * (20 + i * 1.5) + 14)
		polyline(ci, PackedVector2Array([start, start + Vector2(-4, 8), end]), Color("#4a3528"), 4.0)
	# trunk
	ci.draw_colored_polygon(PackedVector2Array([
		c + Vector2(-8, 18), c + Vector2(8, 18),
		c + Vector2(5, -10), c + Vector2(-5, -10)
	]), Color("#634735"))
	ci.draw_line(c + Vector2(-3, 16), c + Vector2(-2, -8), Color("#8a664d"), 2.0, true)

	# arch branches
	var arch_color := Color("#6d513c")
	ci.draw_arc(c + Vector2(0, -4), 27, PI * 1.08, PI * 1.92, 24, arch_color, 5.0, true)
	ci.draw_arc(c + Vector2(0, -4), 21, PI * 1.12, PI * 1.88, 24, Color(arch_color, 0.65), 2.0, true)

	# canopy
	var leaves := [
		Vector2(-22, -18), Vector2(-10, -30), Vector2(8, -31), Vector2(22, -20),
		Vector2(26, -6), Vector2(14, -12), Vector2(-2, -20), Vector2(-18, -7)
	]
	for i in range(leaves.size()):
		var off: Vector2 = leaves[i]
		var r := 12.0 + float(i % 3) * 2.0
		ci.draw_circle(c + off, r, Color("#355034"), true)
		ci.draw_circle(c + off + Vector2(-3, -4), r * 0.62, Color("#4c6a42"), true)
		ci.draw_circle(c + off + Vector2(-5, -7), r * 0.28, Color(accent, 0.5), true)
	# fireflies
	for i in range(6):
		var a := t * 0.6 + i * 1.7
		var p := c + Vector2(cos(a) * (26 + i * 3), sin(a * 1.3) * (18 + i * 2) - 12)
		var tw: float = 0.45 + 0.55 * sin(t * 2.2 + i)
		ci.draw_circle(p, 1.6, Color(accent, 0.35 + 0.55 * tw), true)
	# center seed
	ci.draw_circle(c + Vector2(0, 2), 3.0, Color(accent, 0.9), true)


static func _nav_bell(ci: CanvasItem, c: Vector2, t: float, accent: Color) -> void:
	var pulse := 0.5 + 0.5 * sin(t * 1.1 + 0.4)
	soft_shadow(ci, c + Vector2(0, 15), 38, 13, Color(0, 0, 0, 0.34))
	glow(ci, c, 48 + pulse * 5.0, Color(0.45, 0.74, 0.78, 0.14), 6)
	# water rings
	for i in range(3):
		var rr := 30.0 + i * 8.0 + fmod(t * 8.0, 8.0)
		ci.draw_arc(c + Vector2(0, 8), rr, 0.15 * PI, 0.85 * PI, 26, Color(accent, 0.20 - i * 0.05), 1.3, true)
	# stone platform
	ci.draw_circle(c, 33, Color("#2c4046"), true)
	ci.draw_arc(c, 33, 0, TAU, 48, Color(accent, 0.45), 2.0, true)
	ci.draw_arc(c, 27, 0, TAU, 40, Color(accent, 0.18), 1.0, true)
	for i in range(8):
		var a := TAU * float(i) / 8.0 + 0.2
		var p1 := c + Vector2(cos(a), sin(a)) * 30.0
		var p2 := c + Vector2(cos(a), sin(a)) * 35.0
		ci.draw_line(p1, p2, Color(accent, 0.25), 1.0, true)
	# frame posts
	ci.draw_line(c + Vector2(-23, 12), c + Vector2(-16, -28), Color("#6b5847"), 5.0, true)
	ci.draw_line(c + Vector2(23, 12), c + Vector2(16, -28), Color("#6b5847"), 5.0, true)
	ci.draw_line(c + Vector2(-17, -30), c + Vector2(17, -30), Color("#7d6852"), 4.0, true)
	# bell
	var sway := sin(t * 0.9) * 0.06
	var bc := c + Vector2(sway * 20.0, -2)
	ci.draw_line(c + Vector2(0, -30), bc + Vector2(0, -12), Color("#9b835d"), 1.5, true)
	ci.draw_circle(bc + Vector2(0, -10), 3.0, Color("#c7ad78"), true)
	var bell := PackedVector2Array([
		bc + Vector2(-13, -8), bc + Vector2(-9, 4), bc + Vector2(-17, 13),
		bc + Vector2(17, 13), bc + Vector2(9, 4), bc + Vector2(13, -8),
		bc + Vector2(0, -14)
	])
	ci.draw_colored_polygon(bell, Color("#8c6a43"))
	ci.draw_polyline(PackedVector2Array([bell[0], bell[1], bell[2], bell[3], bell[4], bell[5], bell[6], bell[0]]), Color("#c49a5e"), 1.6, true)
	ci.draw_line(bc + Vector2(-12, 10), bc + Vector2(12, 10), Color("#d9b777"), 1.2, true)
	ci.draw_circle(bc + Vector2(0, 13), 2.2, Color("#e8cb8a"), true)
	# glints
	for i in range(3):
		var a := t * 0.5 + i * 2.1
		var p := c + Vector2(cos(a) * 28, sin(a) * 22 - 6)
		ci.draw_circle(p, 1.3, Color(accent, 0.55), true)


static func _nav_forge(ci: CanvasItem, c: Vector2, t: float, accent: Color) -> void:
	var pulse := 0.5 + 0.5 * sin(t * 2.0)
	soft_shadow(ci, c + Vector2(0, 16), 40, 14, Color(0, 0, 0, 0.4))
	glow(ci, c, 50 + pulse * 6.0, Color(0.95, 0.45, 0.24, 0.15), 7)
	# outer ring
	ci.draw_circle(c, 36, Color("#332a29"), true)
	ci.draw_arc(c, 36, 0, TAU, 48, Color("#7e5a48"), 2.5, true)
	for i in range(10):
		var a := TAU * float(i) / 10.0
		var p1 := c + Vector2(cos(a), sin(a)) * 31.0
		var p2 := c + Vector2(cos(a), sin(a)) * 37.0
		ci.draw_line(p1, p2, Color(accent, 0.28), 1.4, true)
	ci.draw_arc(c, 28, 0, TAU, 40, Color(accent, 0.20), 1.0, true)
	# three standing stones
	for i in range(3):
		var a := -PI * 0.5 + TAU * float(i) / 3.0
		var p := c + Vector2(cos(a), sin(a)) * 28.0
		var pts := PackedVector2Array([
			p + Vector2(-5, 4), p + Vector2(-3, -7), p + Vector2(2, -11),
			p + Vector2(6, -2), p + Vector2(4, 5)
		])
		ci.draw_colored_polygon(pts, Color("#4a3c37"))
		ci.draw_polyline(pts, Color("#8d6b56"), 1.0, true)
	# fire bowl
	ci.draw_circle(c, 22, Color("#231d1c"), true)
	ci.draw_arc(c, 22, 0, TAU, 32, Color("#7b5645"), 2.0, true)
	for i in range(3):
		var ff := 0.5 + 0.5 * sin(t * 3.0 + i * 1.8)
		var h := 18.0 + ff * 8.0
		var w := 9.0 - i * 2.0
		var pts := PackedVector2Array([
			c + Vector2(-w, 8), c + Vector2(-w * 0.6, -h * 0.3),
			c + Vector2(0, -h), c + Vector2(w * 0.6, -h * 0.3), c + Vector2(w, 8)
		])
		var col := Color(0.98, 0.47, 0.20, 0.55 - i * 0.12) if i == 0 else Color(1.0, 0.73, 0.32, 0.65 - i * 0.12)
		ci.draw_colored_polygon(pts, col)
	ci.draw_circle(c + Vector2(0, 0), 5.0, Color(1.0, 0.90, 0.62, 0.9), true)
	ci.draw_circle(c + Vector2(0, 0), 9.0 + pulse * 2.0, Color(1.0, 0.55, 0.25, 0.18), true)
	# embers
	for i in range(8):
		var a := t * 0.7 + i * 0.9
		var rr := 16.0 + fmod(t * 8.0 + i * 5.0, 20.0)
		var p := c + Vector2(cos(a) * rr, -fmod(t * 12.0 + i * 3.0, 30.0) - 4.0)
		var tw: float = 0.35 + 0.65 * absf(sin(t * 2.4 + i))
		ci.draw_circle(p, 1.4, Color(1.0, 0.65, 0.3, 0.25 + 0.5 * tw), true)


static func draw_struct(ci: CanvasItem, style: String, pos: Vector2, angle: float, t: float, accent: Color, sc: float = 1.0) -> void:
	soft_shadow(ci, pos + Vector2(0, 4) * sc, 12 * sc, 5 * sc, Color(0, 0, 0, 0.3))
	match style:
		"shards":
			_struct_shards(ci, pos, angle, t, sc)
		"eye":
			_struct_eye(ci, pos, angle, t, accent, sc)
		"lantern":
			_struct_lantern(ci, pos, angle, t, accent, sc)
		"root":
			_struct_root(ci, pos, angle, t, accent, sc)
		"tally":
			_struct_tally(ci, pos, angle, t, sc)
		_:
			ci.draw_circle(pos, 5 * sc, Color(accent, 0.7), true)
	var tw: float = 0.5 + 0.5 * sin(t * 2.0 + pos.x * 0.03)
	ci.draw_circle(pos + Vector2(7, -8) * sc, 1.2 * sc, Color(accent, 0.25 + 0.45 * tw), true)


static func _struct_shards(ci: CanvasItem, p: Vector2, a: float, t: float, sc: float) -> void:
	for i in range(3):
		var off := Vector2(-5 + i * 5, 2 - i * 1.5) * sc
		var rot := a + (-0.35 + i * 0.4)
		var pts := PackedVector2Array([
			p + off + Vector2(-3, 5).rotated(rot) * sc,
			p + off + Vector2(0, -10).rotated(rot) * sc,
			p + off + Vector2(3, 5).rotated(rot) * sc
		])
		ci.draw_colored_polygon(pts, Color("#3d4144"))
		ci.draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2]]), Color("#757672"), 1.0, true)
		ci.draw_line(pts[1], pts[1] + Vector2(0, 5).rotated(rot) * sc, Color("#c79a5d"), 1.0, true)


static func _struct_eye(ci: CanvasItem, p: Vector2, a: float, t: float, accent: Color, sc: float) -> void:
	ci.draw_circle(p, 9 * sc, Color("#3a352d"), true)
	ci.draw_arc(p, 8 * sc, 0, TAU, 20, Color(accent, 0.8), 1.6 * sc, true)
	var pupil := p + Vector2(cos(a + 0.4), sin(a + 0.4)) * 1.8 * sc
	ci.draw_circle(p, 4.2 * sc, Color("#1b1d1e"), true)
	ci.draw_circle(pupil, 1.4 * sc, Color(accent, 0.9), true)
	for i in range(3):
		var aa := a + PI * 0.25 + i * 0.35
		ci.draw_line(p + Vector2(cos(aa), sin(aa)) * 8.5 * sc, p + Vector2(cos(aa), sin(aa)) * 11.5 * sc, Color(accent, 0.5), 1.2 * sc, true)


static func _struct_lantern(ci: CanvasItem, p: Vector2, a: float, t: float, accent: Color, sc: float) -> void:
	var glow_c := Color(accent, 0.10 + 0.05 * sin(t * 2.2))
	ci.draw_circle(p, 14 * sc, glow_c, true)
	ci.draw_line(p + Vector2(-5, -8) * sc, p + Vector2(5, -8) * sc, Color("#584a39"), 2.0 * sc, true)
	ci.draw_rect(Rect2(p + Vector2(-5, -8) * sc, Vector2(10, 13) * sc), Color("#3c3329"), true)
	ci.draw_rect(Rect2(p + Vector2(-3, -6) * sc, Vector2(6, 9) * sc), Color(accent, 0.85), true)
	ci.draw_rect(Rect2(p + Vector2(-2, -5) * sc, Vector2(4, 7) * sc), Color(1.0, 0.91, 0.66, 0.95), true)
	ci.draw_line(p + Vector2(-5, 5) * sc, p + Vector2(5, 5) * sc, Color("#584a39"), 2.0 * sc, true)
	ci.draw_line(p + Vector2(0, -8) * sc, p + Vector2(0, -11) * sc, Color("#7d6852"), 1.2 * sc, true)
	var moth_a := t * 1.4
	var mp := p + Vector2(cos(moth_a) * 8, sin(moth_a * 1.2) * 5 - 2) * sc
	ci.draw_circle(mp, 1.2 * sc, Color(1.0, 0.95, 0.8, 0.9), true)


static func _struct_root(ci: CanvasItem, p: Vector2, a: float, t: float, accent: Color, sc: float) -> void:
	polyline(ci, PackedVector2Array([
		p + Vector2(-10, 4) * sc, p + Vector2(-5, 0) * sc, p + Vector2(-1, 3) * sc,
		p + Vector2(2, -1) * sc, p + Vector2(6, 3) * sc, p + Vector2(10, 0) * sc
	]), Color("#4c3a2b"), 2.2 * sc)
	polyline(ci, PackedVector2Array([
		p + Vector2(-6, 5) * sc, p + Vector2(-3, 7) * sc, p + Vector2(0, 5) * sc,
		p + Vector2(3, 7) * sc, p + Vector2(6, 5) * sc
	]), Color("#5e4935"), 1.4 * sc)
	for i in range(2):
		var mp := p + Vector2(-4 + i * 8, 2 - i * 3) * sc
		ci.draw_line(mp, mp + Vector2(0, -4) * sc, Color("#cbbda0"), 1.4 * sc, true)
		ci.draw_circle(mp + Vector2(0, -5) * sc, 3.2 * sc, Color("#b5c98e"), true)
		ci.draw_circle(mp + Vector2(-1, -6) * sc, 1.2 * sc, Color(0.95, 0.89, 0.72, 0.8), true)
	ci.draw_circle(p + Vector2(8, -6) * sc, 1.2 * sc, Color(accent, 0.5 + 0.3 * sin(t * 2.0)), true)


static func _struct_tally(ci: CanvasItem, p: Vector2, a: float, t: float, sc: float) -> void:
	for i in range(4):
		var x := -6.0 + i * 4.0
		var tilt := -0.25 + i * 0.12
		var a1 := p + Vector2(x, -6).rotated(tilt) * sc
		var b1 := p + Vector2(x + 1.5, 7).rotated(tilt) * sc
		ci.draw_line(a1, b1, Color(0.92, 0.87, 0.76, 0.85), 1.8 * sc, true)
	ci.draw_circle(p + Vector2(0, 8) * sc, 2.0 * sc, Color(0.92, 0.87, 0.76, 0.4), true)


static func draw_player(ci: CanvasItem, pos: Vector2, t: float, alpha: float = 1.0, sc: float = 1.0, ghost: bool = false) -> void:
	if alpha <= 0.001:
		return
	var bob := sin(t * 2.4) * 1.2 * sc
	var c := pos + Vector2(0, bob)
	var col_aura := Color(0.55, 0.85, 0.78, 0.14 * alpha)
	glow(ci, c, 36 * sc, col_aura, 6)
	draw_ellipse(ci, pos + Vector2(0, 11) * sc, 12 * sc, 5 * sc, Color(0, 0, 0, 0.4 * alpha))
	var cloak := Color("#16282b") if not ghost else Color(0.35, 0.65, 0.62)
	cloak.a = alpha * (0.94 if not ghost else 0.5)
	ci.draw_circle(c, 11.5 * sc, cloak, true)
	ci.draw_arc(c, 11.5 * sc, 0, TAU, 28, Color(0.86, 0.72, 0.44, 0.9 * alpha), 1.5 * sc, true)
	# hood / scarf
	var hood := Color("#e3d4af") if not ghost else Color(0.8, 0.9, 0.85)
	hood.a = alpha * (0.95 if not ghost else 0.4)
	ci.draw_arc(c + Vector2(0, -1) * sc, 7.0 * sc, PI * 0.15, PI * 0.85, 18, hood, 3.4 * sc, true)
	ci.draw_circle(c + Vector2(0, -4) * sc, 3.0 * sc, hood, true)
	# tiny lantern
	var lc := c + Vector2(8, 4) * sc
	ci.draw_circle(lc, 8.0 * sc, Color(0.95, 0.72, 0.34, 0.18 * alpha), true)
	ci.draw_circle(lc, 2.4 * sc, Color(1.0, 0.82, 0.46, 0.98 * alpha), true)
	ci.draw_circle(lc, 1.1 * sc, Color(1.0, 0.97, 0.85, alpha), true)
	# gold pin
	ci.draw_circle(c + Vector2(-4, 4) * sc, 1.2 * sc, Color(0.84, 0.69, 0.42, alpha), true)


static func draw_ghost(ci: CanvasItem, pos: Vector2, t: float, k: float) -> void:
	# k: 0 fresh -> 1 gone
	var a := (1.0 - k) * 0.55
	draw_ellipse(ci, pos + Vector2(0, 10), 12, 5, Color(0, 0, 0, 0.18 * (1.0 - k)))
	draw_player(ci, pos + Vector2(0, -k * 10.0), t, a, 1.0 - k * 0.25, true)
	for i in range(3):
		var rr := 10.0 + k * 22.0 + i * 5.0
		ci.draw_arc(pos, rr, 0, TAU, 32, Color(0.55, 0.85, 0.78, 0.18 * (1.0 - k)), 1.2, true)


static func draw_ripple(ci: CanvasItem, pos: Vector2, k: float, color: Color) -> void:
	if k < 0.0 or k > 1.0:
		return
	var a := (1.0 - k) * 0.5
	ci.draw_arc(pos, 8.0 + k * 42.0, 0, TAU, 40, Color(color, a), 2.0, true)
	ci.draw_arc(pos, 4.0 + k * 28.0, 0, TAU, 32, Color(color, a * 0.5), 1.0, true)


static func draw_goal_door(ci: CanvasItem, c: Vector2, t: float, accent: Color, open_amount: float = 0.0) -> void:
	var pulse := 0.5 + 0.5 * sin(t * 1.7)
	soft_shadow(ci, c + Vector2(0, 30), 36, 11, Color(0, 0, 0, 0.4))
	glow(ci, c + Vector2(0, -2), 58 + pulse * 6.0, Color(accent, 0.13), 7)
	# floor rings
	for i in range(2):
		ci.draw_arc(c + Vector2(0, 26), 26 + i * 8, 0.05 * PI, 0.95 * PI, 32, Color(accent, 0.22 - i * 0.08), 1.3, true)
	# frame
	var rect := Rect2(c + Vector2(-26, -38), Vector2(52, 66))
	ci.draw_rect(Rect2(rect.position - Vector2(4, 4), rect.size + Vector2(8, 8)), Color("#24211d"), true)
	ci.draw_rect(Rect2(rect.position - Vector2(1, 1), rect.size + Vector2(2, 2)), Color(accent, 0.65), false, 1.5)
	# inner void
	ci.draw_rect(rect, Color("#090d0e"), true)
	# light inside
	var inner := rect.grow(-4)
	var open_w := inner.size.x * (0.18 + open_amount * 0.7)
	var glow_c := Color(0.55, 0.92, 0.88, 0.35 + pulse * 0.15)
	ci.draw_rect(Rect2(inner.position + Vector2((inner.size.x - open_w) * 0.5, 0), Vector2(open_w, inner.size.y)), glow_c, true)
	ci.draw_rect(Rect2(inner.position + Vector2((inner.size.x - open_w * 0.4) * 0.5, 2), Vector2(open_w * 0.4, inner.size.y - 4)), Color(1.0, 0.97, 0.82, 0.5), true)
	# door leaves
	var leaf_w := inner.size.x * 0.5
	var slide := open_amount * leaf_w * 1.1
	ci.draw_rect(Rect2(inner.position - Vector2(slide, 0), Vector2(leaf_w, inner.size.y)), Color("#27302f"), true)
	ci.draw_rect(Rect2(inner.position + Vector2(leaf_w + slide, 0), Vector2(leaf_w, inner.size.y)), Color("#27302f"), true)
	for i in range(2):
		var lx := inner.position.x + i * leaf_w
		var dir := -1.0 if i == 0 else 1.0
		lx += dir * slide
		ci.draw_rect(Rect2(Vector2(lx + 4, inner.position.y + 5), Vector2(leaf_w - 8, inner.size.y - 10)), Color("#33403e"), false, 1.0)
		ci.draw_circle(Vector2(lx + leaf_w * 0.5, inner.position.y + inner.size.y * 0.58), 1.6, Color(accent, 0.8), true)
	# small threshold marks
	ci.draw_line(c + Vector2(-34, 34), c + Vector2(34, 34), Color(accent, 0.28), 1.2, true)
	# light shafts
	for i in range(5):
		var a := -PI * 0.5 + (i - 2) * 0.28 + sin(t * 0.5 + i) * 0.04
		var p1 := c + Vector2(0, 4)
		var p2 := c + Vector2(cos(a), sin(a)) * (48 + i * 4)
		ci.draw_line(p1, p2, Color(accent, 0.035 + 0.02 * pulse), 3.0, true)


static func draw_start_mark(ci: CanvasItem, c: Vector2, t: float) -> void:
	var a := 0.22 + 0.10 * sin(t * 1.4)
	ci.draw_arc(c, 29, 0, TAU, 40, Color(GOLD, a), 1.2, true)
	for i in range(8):
		var ang := TAU * float(i) / 8.0
		var p1 := c + Vector2(cos(ang), sin(ang)) * 25.0
		var p2 := c + Vector2(cos(ang), sin(ang)) * 29.0
		ci.draw_line(p1, p2, Color(GOLD, a), 1.0, true)
	text_center(ci, GameData.body(), "A", c + Vector2(24, -22), 14, Color(GOLD, 0.55))


static func compass(ci: CanvasItem, c: Vector2, r: float, color: Color) -> void:
	ci.draw_arc(c, r, 0, TAU, 40, Color(color, 0.55), 1.2, true)
	ci.draw_arc(c, r * 0.78, 0, TAU, 32, Color(color, 0.22), 1.0, true)
	for i in range(8):
		var a := TAU * float(i) / 8.0
		var p1 := c + Vector2(cos(a), sin(a)) * r * 0.86
		var p2 := c + Vector2(cos(a), sin(a)) * r
		ci.draw_line(p1, p2, Color(color, 0.5), 1.0, true)
	var n := c + Vector2(0, -r * 0.62)
	var s := c + Vector2(0, r * 0.62)
	var w := c + Vector2(-r * 0.28, 0)
	var e := c + Vector2(r * 0.28, 0)
	ci.draw_colored_polygon(PackedVector2Array([n, w, c]), Color(color, 0.75))
	ci.draw_colored_polygon(PackedVector2Array([n, e, c]), Color(color, 0.35))
	ci.draw_line(w, e, Color(color, 0.35), 1.0, true)
