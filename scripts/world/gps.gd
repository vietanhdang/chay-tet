class_name GPS
extends Node3D
## Dẫn đường: tìm tuyến ngắn nhất (tránh chỗ tắc), vẽ vệt sáng trên mặt đường,
## đi lệch thì tính lại, đọc chỉ dẫn rẽ. Ngõ tắt chỉ dùng khi người chơi đã biết.

signal rerouted
signal arrived

var map: CityMap
var traffic: Traffic
var bike: Bike
var active := false
var dest := Vector3.ZERO
var dest_label := ""
var route: PackedVector3Array = []   # các điểm tuyến (tâm đường)
var route_nodes: Array = []
var remaining := 0.0
var _seg := 0
var tail: Array = []                  # đường đua: các điểm đi tiếp sau mốc đang tới
var _off_t := 0.0
var _ribbon: MeshInstance3D
var _ribbon_t := 0.0
var _announced := {}
var last_reroute_ms := 0.0
var hint_alley := -1                  # ngõ khách chỉ, tạm thời cho phép dùng
var next_turn_text := ""
var next_turn_dist := 0.0
var next_turn_dir := 0               # -1 trái, 1 phải, 0 thẳng, 2 quay đầu
var _behind := false

func setup(m: CityMap, t: Traffic, b: Bike) -> void:
	map = m
	traffic = t
	bike = b
	_ribbon = MeshInstance3D.new()
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/gps.gdshader")
	_ribbon.material_override = mat
	_ribbon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ribbon)
	b.assist_target = assist_point

func set_destination(p: Vector3, label: String) -> void:
	dest = p
	dest_label = label
	active = true
	_announced.clear()
	compute()

func clear() -> void:
	active = false
	route = PackedVector3Array()
	_ribbon.mesh = null
	next_turn_text = ""

func _known() -> Dictionary:
	var k := Game.known_alleys_dict()
	if hint_alley >= 0:
		k[hint_alley] = true
	return k

func compute() -> void:
	var t0 := Time.get_ticks_usec()
	var known := _known()
	var cost := func(e: int) -> float: return 1.0 + traffic.congestion(e) * 1.6 if traffic else 1.0
	# điểm xuất phát: hai đầu cạnh hiện tại, phạt quay đầu
	var ne := map.nearest_edge(bike.position)
	var de := map.nearest_edge(dest)
	if ne.edge < 0 or de.edge < 0:
		return
	var ed: Dictionary = map.edges[ne.edge]
	var fwd := bike.forward()
	# đang ở cùng đoạn đường với điểm đến: đi thẳng tới, không vòng qua ngã tư
	var direct: Vector3 = de.point - ne.point
	if ne.edge == de.edge and (direct.length() < 25.0 or not map.is_wrong_way(ne.edge, direct.normalized())):
		_set_route([], ne.point, de.point, t0)
		return
	var best: Array = []
	var best_cost := INF
	for start in [ed.a, ed.b]:
		var to_start: Vector3 = map.nodes[start] - bike.position
		var penalty: float = 0.0 if to_start.dot(fwd) > 0.0 else 150.0
		if not map.can_travel(ne.edge, map.other(ne.edge, start)) and map.edges[ne.edge].oneway != 0:
			penalty += 400.0
		for goal in [map.edges[de.edge].a, map.edges[de.edge].b]:
			var path := map.find_path(start, goal, known, cost)
			if path.is_empty():
				continue
			# bỏ tuyến phải đi tới ngã tư rồi quay ngược lại đúng đoạn vừa đi, ở cả hai đầu
			if path.size() > 1 and (path[1] == map.other(ne.edge, start) or path[path.size() - 2] == map.other(de.edge, goal)):
				continue
			var c := penalty + to_start.length() + _path_len(path) + map.nodes[goal].distance_to(dest)
			if c < best_cost:
				best_cost = c
				best = path
	if best.is_empty():
		best = map.find_path(map.nearest_node(bike.position), map.nearest_node(dest), known, cost)
	if best.is_empty():
		return
	_set_route(best, ne.point, de.point, t0)

func _set_route(best: Array, from: Vector3, to: Vector3, t0: int) -> void:
	route_nodes = best
	route = PackedVector3Array()
	route.append(from)
	for n in best:
		route.append(map.nodes[n])
	route.append(to)
	for p in tail:
		route.append(p)
	_seg = 0
	remaining = 0.0
	for i in route.size() - 1:
		remaining += route[i].distance_to(route[i + 1])
	last_reroute_ms = (Time.get_ticks_usec() - t0) / 1000.0
	_rebuild_ribbon()
	rerouted.emit()

func _path_len(path: Array) -> float:
	var l := 0.0
	for i in path.size() - 1:
		l += map.nodes[path[i]].distance_to(map.nodes[path[i + 1]])
	return l

func _closest_on_route(p: Vector3) -> Dictionary:
	var best := {"i": 0, "d": INF, "q": p, "t": 0.0}
	var from: int = max(0, _seg - 1)
	var to: int = min(route.size() - 1, _seg + 12)
	for i in range(from, to):
		var a := route[i]
		var b := route[i + 1]
		var ab := b - a
		var t: float = clamp((p - a).dot(ab) / max(0.001, ab.length_squared()), 0.0, 1.0)
		var q := a + ab * t
		var d := Vector2(p.x - q.x, p.z - q.z).length()
		if d < best.d:
			best = {"i": i, "d": d, "q": q, "t": t}
	return best

func route_heading() -> Vector3:
	## Hướng cần đi ngay lúc này theo tuyến.
	if not active or route.size() < 2:
		return Vector3.ZERO
	var c := _closest_on_route(bike.position)
	for i in range(c.i + 1, route.size()):
		var d: Vector3 = route[i] - c.q
		d.y = 0.0
		if d.length() > 1.0:
			return d.normalized()
	return Vector3.ZERO

func assist_point(p: Vector3, ahead: float) -> Vector3:
	if not active or route.size() < 2:
		return Vector3.INF
	var c := _closest_on_route(p)
	var i: int = c.i
	var q: Vector3 = c.q
	var left := ahead
	while i < route.size() - 1:
		var seg_end := route[i + 1]
		var d := q.distance_to(seg_end)
		if d >= left:
			var dir := (seg_end - q).normalized()
			var pt := q + dir * left
			# đi bên phải đường hai chiều
			var right := dir.cross(Vector3.UP)
			var ne := map.nearest_edge(pt)
			var off := 0.0
			if ne.edge >= 0 and map.edges[ne.edge].oneway == 0 and map.edges[ne.edge].kind != CityMap.Kind.ALLEY:
				off = CityMap.road_w(map.edges[ne.edge]) * 0.25
			return pt + right * off
		left -= d
		q = seg_end
		i += 1
	return route[route.size() - 1]

func _process(delta: float) -> void:
	if not active or route.size() < 2:
		return
	var c := _closest_on_route(bike.position)
	_seg = c.i
	# đi lệch tuyến
	if c.d > 16.0:
		_off_t += delta
		if _off_t > 0.9:
			_off_t = 0.0
			compute()
			Voice.speak("Đang tìm đường mới", "nav", "", "Đang tìm đường mới.")
			return
	else:
		_off_t = 0.0
	# quãng đường còn lại
	remaining = c.q.distance_to(route[_seg + 1])
	for i in range(_seg + 1, route.size() - 1):
		remaining += route[i].distance_to(route[i + 1])
	_update_turns(c)
	_ribbon_t -= delta
	if _ribbon_t <= 0.0:
		_ribbon_t = 0.2
		_rebuild_ribbon()
	if remaining < 12.0:
		arrived.emit()

func _update_turns(c: Dictionary) -> void:
	next_turn_text = ""
	next_turn_dir = 0
	# tuyến nằm sau lưng xe: nhắc quay đầu trước, đừng đọc chỗ rẽ
	var head := route_heading()
	if remaining > 12.0 and head.dot(bike.forward()) < (-0.1 if _behind else -0.4):
		next_turn_dir = 2
		next_turn_text = "Quay đầu xe (dừng lại, nhấn R)"
		next_turn_dist = 0.0
		if not _behind:
			_behind = true
			Voice.speak("Quay đầu xe", "nav", "", "Quay đầu xe.")
		return
	_behind = false
	var dist: float = c.q.distance_to(route[_seg + 1])
	for i in range(_seg + 1, route.size() - 1):
		var a := route[i - 1]
		var b := route[i]
		var n := route[i + 1]
		var d0 := (b - a).normalized()
		var d1 := (n - b).normalized()
		var cr := d0.cross(d1).y
		var ang := acos(clamp(d0.dot(d1), -1.0, 1.0))
		if ang > 0.6:
			var dirw := "phải" if cr < 0.0 else "trái"
			next_turn_dir = 1 if cr < 0.0 else -1
			var street := ""
			var ni := i - 1
			if ni >= 0 and ni + 1 < route_nodes.size():
				street = map.edge_name_between(route_nodes[ni], route_nodes[ni + 1])
			next_turn_text = "Rẽ %s%s" % [dirw, (" vào " + street) if street != "" else ""]
			next_turn_dist = dist
			var key := "%d_%s" % [i, "far" if dist > 60.0 else "near"]
			if dist < 130.0 and dist > 60.0 and not _announced.has(key):
				_announced[key] = true
				Voice.speak("%d mét nữa %s" % [int(round(dist / 10.0) * 10), next_turn_text.to_lower()], "nav", "", "Sắp tới, rẽ %s." % dirw)
			elif dist <= 35.0 and not _announced.has(key):
				_announced[key] = true
				Voice.speak(next_turn_text, "nav", "", "Rẽ %s." % dirw)
			return
		dist += b.distance_to(n)
	next_turn_text = "Đi thẳng tới " + dest_label
	next_turn_dist = remaining
	if remaining < 60.0 and not _announced.has("arrive"):
		_announced["arrive"] = true
		Voice.speak("Sắp đến nơi", "nav", "", "Sắp đến nơi.")

func _to_right_lane(pts: Array[Vector3]) -> Array[Vector3]:
	## Dời vạch dẫn từ tim đường sang làn bên phải (đường hai chiều); ở góc rẽ lấy giao điểm hai đoạn đã dời.
	var clean: Array[Vector3] = []
	for p in pts:
		if clean.is_empty() or clean[-1].distance_to(p) > 0.5:
			clean.append(p)
	if clean.size() < 2:
		return pts
	var dirs: Array[Vector3] = []
	var offs: Array[Vector3] = []
	for i in clean.size() - 1:
		var d := (clean[i + 1] - clean[i]).normalized()
		var ne := map.nearest_edge((clean[i] + clean[i + 1]) * 0.5)
		var off := 0.0
		if ne.edge >= 0 and map.edges[ne.edge].oneway == 0 and map.edges[ne.edge].kind != CityMap.Kind.ALLEY:
			off = CityMap.road_w(map.edges[ne.edge]) * 0.25
		dirs.append(d)
		offs.append(d.cross(Vector3.UP) * off)
	var out: Array[Vector3] = [clean[0] + offs[0]]
	for i in range(1, clean.size() - 1):
		var a := clean[i] + offs[i - 1]
		var b := clean[i] + offs[i]
		var den := dirs[i - 1].x * dirs[i].z - dirs[i - 1].z * dirs[i].x
		if absf(den) > 0.35:
			var k := ((b.x - a.x) * dirs[i].z - (b.z - a.z) * dirs[i].x) / den
			out.append(a + dirs[i - 1] * k)
		else:
			out.append(clean[i] + (offs[i - 1] + offs[i]) * 0.5)
	out.append(clean[-1] + offs[-1])
	return out

func _rebuild_ribbon() -> void:
	if route.size() < 2:
		_ribbon.mesh = null
		return
	var kit := MeshKit.new()
	var c := _closest_on_route(bike.position)
	var pts: Array[Vector3] = [c.q]
	var total := 0.0
	for i in range(c.i + 1, route.size()):
		var p := route[i]
		total += pts[pts.size() - 1].distance_to(p)
		pts.append(p)
		if total > 380.0:
			break
	pts = _to_right_lane(pts)
	var vacc := 0.0
	var w := 1.1
	for i in pts.size() - 1:
		var a: Vector3 = pts[i] + Vector3.UP * 0.07
		var b: Vector3 = pts[i + 1] + Vector3.UP * 0.07
		var dir := (b - a).normalized()
		var r := dir.cross(Vector3.UP) * w
		var l := a.distance_to(b)
		var uv0 := vacc
		var uv1 := vacc + l
		vacc += l
		# hai tam giác hướng lên
		for t in [[a - r, Vector2(-1, uv0)], [b + r, Vector2(1, uv1)], [b - r, Vector2(-1, uv1)], [a - r, Vector2(-1, uv0)], [a + r, Vector2(1, uv0)], [b + r, Vector2(1, uv1)]]:
			kit.v.append(t[0]); kit.n.append(Vector3.UP); kit.c.append(Color.WHITE); kit.uv.append(t[1])
		# nắp tròn ở góc rẽ
		var cap := r.length()
		kit.v.append(b + Vector3(-cap, 0, -cap)); kit.v.append(b + Vector3(cap, 0, cap)); kit.v.append(b + Vector3(cap, 0, -cap))
		for k in 3:
			kit.n.append(Vector3.UP); kit.c.append(Color.WHITE); kit.uv.append(Vector2(0, uv1))
	_ribbon.mesh = kit.to_mesh()
