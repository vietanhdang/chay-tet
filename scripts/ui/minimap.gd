class_name Minimap
extends Control
## Bản đồ nhỏ tròn, xoay theo hướng xe; tô đỏ chỗ tắc; tuyến dẫn đường màu xanh ngọc.
## Bản đồ lớn (big = true) hiện cả thành phố, tên mốc, ngõ tắt đã biết.

var map: CityMap
var bike: Bike
var gps: GPS
var traffic: Traffic
var big := false
var radius_m := 230.0
var native := false          # bản Rust tự vẽ bản đồ nhỏ, kịch bản chỉ vẽ bản đồ lớn
var pumps: Array = []        # cây xăng (bản Rust)
var markers: Array = []      # [{pos, color, label}]
var _t := 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _process(delta: float) -> void:
	_t += delta
	if _t > (0.1 if not big else 0.25):
		_t = 0.0
		queue_redraw()

func _to_screen(p: Vector3) -> Vector2:
	var c := size * 0.5
	if big:
		var bounds := Rect2(-920, -1480, 2280, 2240) if CityMap.real.is_empty() else map.area_rect()
		var sc: float = min(size.x / bounds.size.x, size.y / bounds.size.y) * 0.96
		var off := c - (bounds.position + bounds.size * 0.5) * sc
		return Vector2(p.x, p.z) * sc + off
	var d := Vector2(p.x - bike.position.x, p.z - bike.position.z)
	# hướng xe luôn chỉ lên trên: trục ngang = bên phải xe, trục dọc = phía trước
	var f := Vector2(sin(bike.yaw), cos(bike.yaw))
	var rt := Vector2(-cos(bike.yaw), sin(bike.yaw))
	var scale_px := (size.x * 0.5) / radius_m
	return c + Vector2(d.dot(rt), -d.dot(f)) * scale_px

func _draw() -> void:
	if map == null or bike == null or (native and not big):
		return
	var c := size * 0.5
	var r := size.x * 0.5
	if not big:
		draw_circle(c, r, Color(0.08, 0.07, 0.08, 0.88))
	else:
		draw_rect(Rect2(Vector2.ZERO, size), Color("#141012"))
	var known := Game.known_alleys_dict()
	var water_col := Color("#4b3c30") if not big else Color("#5a4636")
	if not CityMap.real.is_empty():
		_draw_real_water(water_col, c, r)
	# sông (vẽ đường gấp khúc dày)
	var rv := PackedVector2Array()
	for p in (CityMap.RIVER if CityMap.real.is_empty() else []):
		rv.append(_to_screen(Vector3(p.x, 0, p.y)))
	var px_per_m: float = (size.x * 0.5 / radius_m) if not big else (_to_screen(Vector3(100, 0, 0)).x - _to_screen(Vector3.ZERO).x) / 100.0
	var rw: float = CityMap.RIVER_W * px_per_m
	_polyline_clip(rv, water_col, rw, c, r)
	for l in (CityMap.LAKES if CityMap.real.is_empty() else []):
		var lc := _to_screen(Vector3(l.c.x, 0, l.c.y))
		var lr: float = (_to_screen(Vector3(l.c.x + l.r.x, 0, l.c.y)) - lc).length()
		if big or lc.distance_to(c) < r + lr:
			if big or lc.distance_to(c) + lr < r:
				draw_circle(lc, lr, Color("#3c5a50"))
			else:                  # cắt phần hồ tràn ra ngoài vòng bản đồ
				for poly in Geometry2D.intersect_polygons(_disc(lc, lr), _disc(c, r - 1.0)):
					draw_colored_polygon(poly, Color("#3c5a50"))
	# đường
	for e in map.edges.size():
		var ed: Dictionary = map.edges[e]
		if ed.hidden and not known.has(e):
			continue
		var a := _to_screen(map.nodes[ed.a])
		var b := _to_screen(map.nodes[ed.b])
		if not big and a.distance_to(c) > r + 60 and b.distance_to(c) > r + 60:
			continue
		var w := 6.0 if ed.kind == CityMap.Kind.MAIN else (4.0 if ed.kind == CityMap.Kind.STREET else 2.5)
		if big:
			w *= 0.45
		var col := Color("#cfc6b8") if ed.kind != CityMap.Kind.ALLEY else Color("#b48f5a")
		if ed.kind == CityMap.Kind.BRIDGE:
			col = Color("#e0b070")
		var cg := traffic.congestion(e) if traffic else 0.0
		if cg > 0.45:
			col = col.lerp(Color("#e04040"), clamp((cg - 0.45) * 2.0, 0.0, 1.0))
		_line_clip(a, b, col, w, c, r)
		if ed.oneway != 0 and not big:
			var mid := (a + b) * 0.5
			if mid.distance_to(c) < r - 8:
				var fwd := (b - a).normalized() if map.can_travel(e, ed.a) else (a - b).normalized()
				draw_line(mid - fwd * 6 + fwd.orthogonal() * 4, mid, Color("#202020"), 2)
				draw_line(mid - fwd * 6 - fwd.orthogonal() * 4, mid, Color("#202020"), 2)
	# tuyến dẫn đường
	if gps and gps.active and gps.route.size() > 1:
		for i in range(gps._seg, gps.route.size() - 1):
			_line_clip(_to_screen(gps.route[i]), _to_screen(gps.route[i + 1]), UIKit.TEAL, 6.0 if not big else 4.0, c, r)
	# điểm đánh dấu
	for m in markers:
		var p := _to_screen(m.pos)
		if not big and p.distance_to(c) > r - 10:
			p = c + (p - c).normalized() * (r - 10)
		draw_circle(p, 9.0 if not big else 7.0, Color.BLACK)
		draw_circle(p, 7.0 if not big else 5.0, m.color)
	for q in pumps:
		var p := _to_screen(q)
		if big or p.distance_to(c) < r - 8:
			draw_circle(p, 6.0, Color.BLACK)
			draw_circle(p, 4.5, Color("#ff4030"))
	# tên mốc trên bản đồ lớn
	if big:
		var f := UIKit.font_bold
		for id in CityMap.LANDMARKS:
			var lm: Dictionary = CityMap.LANDMARKS[id]
			if lm.kind in ["plain"] or not map.landmark_here(id):
				continue
			var p := _to_screen(map.curb_of(id).road)
			draw_circle(p, 4.0, UIKit.GOLD)
			draw_string_outline(f, p + Vector2(7, 5), lm.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 4, Color.BLACK)
			draw_string(f, p + Vector2(7, 5), lm.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, UIKit.INK)
		if not CityMap.real.is_empty():
			draw_string(UIKit.font_regular, Vector2(12, size.y - 12), "Dữ liệu bản đồ © OpenStreetMap contributors" + ("" if PhotoFront.data.is_empty() else " · Ảnh phố: " + String(PhotoFront.data.source)), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 1, 1, 0.7))
		for d in (CityMap.DISTRICTS if CityMap.real.is_empty() else []):
			var p2 := _to_screen(Vector3(d.rect.get_center().x, 0, d.rect.get_center().y))
			draw_string(UIKit.font_regular, p2, d.name.to_upper(), HORIZONTAL_ALIGNMENT_CENTER, -1, 13, Color(1, 1, 1, 0.25))
	# xe người chơi
	var pp := _to_screen(bike.position)
	var fs := Vector2(0, -1) if not big else Vector2(sin(bike.yaw), cos(bike.yaw))
	var ps := fs.orthogonal()
	draw_colored_polygon(PackedVector2Array([pp + fs * 13, pp - fs * 9 + ps * 8, pp - fs * 4, pp - fs * 9 - ps * 8]), UIKit.GOLD)
	if not big:
		draw_arc(c, r - 1, 0, TAU, 64, Color(1, 1, 1, 0.5), 2.0, true)

func _draw_real_water(river_col: Color, c: Vector2, r: float) -> void:
	var frame := _disc(c, r - 1.0) if not big else PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0), size, Vector2(0, size.y)])
	for w in CityMap.water:
		if not big and not w.box.grow(radius_m).has_point(Vector2(bike.position.x, bike.position.z)):
			continue
		var pts := PackedVector2Array()
		for p in w.ring:
			pts.append(_to_screen(Vector3(p.x, 0, p.y)))
		for poly in Geometry2D.intersect_polygons(pts, frame):
			if poly.size() > 2 and not Geometry2D.triangulate_polygon(poly).is_empty():
				draw_colored_polygon(poly, river_col if w.river else Color("#3c5a50"))

func _disc(o: Vector2, rad: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 40:
		out.append(o + Vector2.from_angle(TAU * i / 40.0) * rad)
	return out

func _line_clip(a: Vector2, b: Vector2, col: Color, w: float, c: Vector2, r: float) -> void:
	if big:
		draw_line(a, b, col, w, true)
		return
	# cắt đoạn thẳng theo hình tròn
	var res := _clip_seg(a, b, c, r - 2)
	if res.size() == 2:
		draw_line(res[0], res[1], col, w, true)

func _polyline_clip(pts: PackedVector2Array, col: Color, w: float, c: Vector2, r: float) -> void:
	for i in pts.size() - 1:
		_line_clip(pts[i], pts[i + 1], col, w, c, r)

func _clip_seg(a: Vector2, b: Vector2, c: Vector2, r: float) -> Array:
	var ina := a.distance_to(c) <= r
	var inb := b.distance_to(c) <= r
	if ina and inb:
		return [a, b]
	var d := b - a
	var f := a - c
	var A := d.dot(d)
	var B := 2.0 * f.dot(d)
	var C := f.dot(f) - r * r
	var disc := B * B - 4.0 * A * C
	if disc < 0.0 or A < 0.0001:
		return []
	disc = sqrt(disc)
	var t1 := (-B - disc) / (2.0 * A)
	var t2 := (-B + disc) / (2.0 * A)
	var s: float = max(0.0, t1)
	var e: float = min(1.0, t2)
	if s >= e:
		return []
	return [a + d * s, a + d * e]
