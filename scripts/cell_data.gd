class_name CellData
extends RefCounted

var id: String = ""
var shape: String = "hex"
var sides: int = 6
var center: Vector2 = Vector2.ZERO
var vertices: PackedVector2Array = PackedVector2Array()
var region: String = ""
var surface: String = ""
var neighbors: Array = []
var landmarks: Array = []
var actions: Array = []
## Optional per-cell artwork. Either {"path": "res://..."} or a plain path
## parsed into this dictionary. Missing art falls back to the region surface.
var art: Dictionary = {}


func edge_start(i: int) -> Vector2:
	return vertices[posmod(i, sides)]


func edge_end(i: int) -> Vector2:
	return vertices[posmod(i + 1, sides)]


func edge_mid(i: int) -> Vector2:
	return (edge_start(i) + edge_end(i)) * 0.5


func edge_line(i: int) -> PackedVector2Array:
	return PackedVector2Array([edge_start(i), edge_end(i)])


func edge_angle(i: int) -> float:
	return (edge_end(i) - edge_start(i)).angle()


func inward_normal(i: int) -> Vector2:
	var n := center - edge_mid(i)
	if n.length_squared() < 0.0001:
		return Vector2.UP
	return n.normalized()


func outward_normal(i: int) -> Vector2:
	return -inward_normal(i)


func edge_length(i: int) -> float:
	return edge_start(i).distance_to(edge_end(i))


func aabb() -> Rect2:
	var r := Rect2(vertices[0], Vector2.ZERO)
	for p in vertices:
		r = r.expand(p)
	return r


func is_square() -> bool:
	return sides == 4


func contains_point(p: Vector2) -> bool:
	return Geometry2D.is_point_in_polygon(p, vertices)
