class_name CityMap
extends RefCounted
## Bản đồ Hà Nội thu gọn: lưới nút giao, đường có tên, sông Hồng, hồ, cầu, ngõ tắt.
## Tọa độ tính bằng mét: X hướng đông, Z hướng nam (bắc là -Z).
## Bản đồ không đúng tỷ lệ; chỉ giữ vị trí tương đối của các mốc công cộng.

const SPACING := 140.0
const X0 := -840.0
const Z0 := -1400.0
const COLS := 16
const ROWS := 16

enum Kind { MAIN, STREET, ALLEY, BRIDGE }

const WIDTH := {Kind.MAIN: 14.0, Kind.STREET: 9.0, Kind.ALLEY: 4.6, Kind.BRIDGE: 12.0}
const SIDEWALK := {Kind.MAIN: 3.5, Kind.STREET: 2.6, Kind.ALLEY: 0.6, Kind.BRIDGE: 1.2}

# Sông Hồng: đường gấp khúc và bề rộng.
const RIVER := [Vector2(-420, -1180), Vector2(-50, -1110), Vector2(400, -1010), Vector2(780, -760),
	Vector2(960, -380), Vector2(1040, 120), Vector2(1100, 800)]
const RIVER_W := 160.0

# Hồ: tâm, bán kính x, bán kính z, tên.
const LAKES := [
	{"c": Vector2(-190, -800), "r": Vector2(250, 175), "name": "Hồ Tây"},
	{"c": Vector2(500, -215), "r": Vector2(52, 72), "name": "Hồ Gươm"},
]

# Các khu: dùng để chọn kiểu nhà.
const DISTRICTS := [
	{"id": "phoco", "name": "Phố cổ", "rect": Rect2(330, -560, 330, 300)},
	{"id": "dongda", "name": "Hoàn Kiếm - Đống Đa", "rect": Rect2(160, -280, 520, 520)},
	{"id": "caugiay", "name": "Cầu Giấy", "rect": Rect2(-900, -480, 560, 400)},
	{"id": "thanhxuan", "name": "Thanh Xuân", "rect": Rect2(-900, -80, 760, 800)},
	{"id": "giaiphong", "name": "Giải Phóng", "rect": Rect2(-140, 240, 820, 480)},
	{"id": "tayho", "name": "Tây Hồ", "rect": Rect2(-500, -1060, 900, 520)},
	{"id": "badinh", "name": "Ba Đình", "rect": Rect2(-340, -560, 680, 290)},
	{"id": "donganh", "name": "Đông Anh", "rect": Rect2(-500, -1460, 1100, 330)},
	{"id": "longbien", "name": "Long Biên", "rect": Rect2(900, -900, 500, 800)},
]

# Tên phố theo hàng (đông-tây) và cột (bắc-nam): [chỉ số, từ, đến, tên, loại]
# Chỉ số hàng j: z = Z0 + j*SPACING. Cột i: x = X0 + i*SPACING.
const ROW_NAMES := [
	[0, 0, 15, "Đường khu công nghiệp", Kind.MAIN],
	[1, 0, 15, "Đường làng Hải Bối", Kind.STREET],
	[3, 4, 10, "Âu Cơ", Kind.MAIN],
	[4, 0, 5, "Lạc Long Quân", Kind.STREET],
	[4, 5, 10, "Quảng An", Kind.STREET],
	[5, 0, 15, "Thụy Khuê", Kind.STREET],
	[6, 0, 9, "Hoàng Hoa Thám", Kind.MAIN],
	[6, 9, 15, "Hàng Mã", Kind.STREET],
	[7, 0, 8, "Kim Mã", Kind.MAIN],
	[7, 8, 15, "Hàng Bạc", Kind.STREET],
	[8, 0, 8, "Xuân Thủy", Kind.MAIN],
	[8, 8, 15, "Tràng Tiền", Kind.STREET],
	[9, 0, 15, "Trần Hưng Đạo", Kind.MAIN],
	[10, 0, 8, "Láng", Kind.STREET],
	[10, 8, 15, "Nguyễn Du", Kind.STREET],
	[11, 0, 15, "Đường Vành đai", Kind.MAIN],
	[12, 0, 15, "Lê Văn Lương", Kind.STREET],
	[13, 0, 8, "Nguyễn Trãi", Kind.MAIN],
	[13, 8, 15, "Đại La", Kind.STREET],
	[14, 0, 8, "Triều Khúc", Kind.STREET],
	[14, 8, 15, "Trương Định", Kind.STREET],
	[15, 0, 15, "Kim Đồng", Kind.MAIN],
]
const COL_NAMES := [
	[0, 0, 15, "Phạm Hùng", Kind.MAIN],
	[1, 6, 15, "Trần Thái Tông", Kind.STREET],
	[2, 6, 11, "Duy Tân", Kind.STREET],
	[2, 11, 15, "Khuất Duy Tiến", Kind.STREET],
	[3, 0, 15, "Trần Duy Hưng", Kind.MAIN],
	[4, 5, 15, "Nguyễn Chí Thanh", Kind.STREET],
	[5, 0, 15, "Láng Hạ", Kind.STREET],
	[6, 0, 3, "Võ Chí Công", Kind.MAIN],
	[6, 3, 15, "Nguyễn Khánh Toàn", Kind.STREET],
	[7, 0, 15, "Võ Nguyên Giáp", Kind.MAIN],
	[8, 0, 9, "Phan Đình Phùng", Kind.STREET],
	[8, 9, 15, "Lê Duẩn", Kind.MAIN],
	[9, 4, 9, "Hàng Đào", Kind.STREET],
	[9, 9, 15, "Giải Phóng", Kind.MAIN],
	[10, 4, 9, "Đinh Tiên Hoàng", Kind.STREET],
	[10, 9, 15, "Phố Huế", Kind.STREET],
	[11, 0, 15, "Trần Nhật Duật", Kind.STREET],
	[12, 0, 15, "Yên Phụ", Kind.MAIN],
	[13, 0, 15, "Nguyễn Văn Cừ", Kind.MAIN],
	[14, 0, 15, "Ngọc Lâm", Kind.STREET],
	[15, 0, 15, "Ngô Gia Tự", Kind.STREET],
]
# Phố một chiều: [hàng/cột, chỉ số, từ, đến, hướng +1 = tăng chỉ số]
const ONE_WAY := [
	["col", 9, 4, 9, 1],   # Hàng Đào: chỉ đi xuống phía nam
	["row", 7, 8, 12, -1], # Hàng Bạc: chỉ đi về phía tây
	["row", 6, 9, 12, 1],  # Hàng Mã: chỉ đi về phía đông
	["col", 2, 6, 11, -1], # Duy Tân: chỉ đi lên phía bắc
]

# Mốc công cộng thật (vị trí tương đối, đã thu gọn).
const LANDMARKS := {
	"giapbat": {"name": "Bến xe Giáp Bát", "pos": Vector2(440, 640), "kind": "busstation"},
	"mydinh": {"name": "Bến xe Mỹ Đình", "pos": Vector2(-770, -330), "kind": "busstation"},
	"gahanoi": {"name": "Ga Hà Nội", "pos": Vector2(300, -10), "kind": "station"},
	"cholongbien": {"name": "Chợ Long Biên", "pos": Vector2(720, -500), "kind": "market"},
	"chohoa": {"name": "Chợ hoa Quảng An", "pos": Vector2(140, -840), "kind": "flowers"},
	"hangma": {"name": "Phố Hàng Mã", "pos": Vector2(520, -560), "kind": "shops"},
	"trieukhuc": {"name": "Khu trọ Triều Khúc", "pos": Vector2(-560, 560), "kind": "dorm"},
	"phongtro": {"name": "Phòng trọ của bạn", "pos": Vector2(-640, 610), "kind": "home"},
	"donganh": {"name": "Khu công nghiệp Đông Anh", "pos": Vector2(140, -1380), "kind": "factory"},
	"duytan": {"name": "Phố Duy Tân", "pos": Vector2(-560, -300), "kind": "offices"},
	"benhvien": {"name": "Khu bệnh viện Giải Phóng", "pos": Vector2(380, 320), "kind": "hospital"},
	"vanhdai": {"name": "Một đoạn đường vành đai", "pos": Vector2(-120, 140), "kind": "plain"},
	"caulongbien": {"name": "Cầu Long Biên", "pos": Vector2(870, -420), "kind": "bridge"},
	"hoguom": {"name": "Hồ Gươm", "pos": Vector2(500, -215), "kind": "lake"},
	"toanhaDat": {"name": "Tòa nhà Hoàng Kim", "pos": Vector2(-420, -160), "kind": "tower"},
	"vanphongHung": {"name": "Tòa văn phòng Thành Hưng", "pos": Vector2(-580, -200), "kind": "tower"},
	"saybay": {"name": "Điểm đón khách sân bay (cầu Nhật Tân)", "pos": Vector2(140, -1240), "kind": "plain"},
	"nhatamlanh": {"name": "Nhà tạm lánh Bình Minh", "pos": Vector2(-260, 380), "kind": "plain"},
	"chodem": {"name": "Chợ đêm phố cổ", "pos": Vector2(460, -350), "kind": "shops"},
}

var nodes: Array[Vector3] = []          # vị trí nút (y = 0)
var node_land: PackedByteArray = []
var edges: Array[Dictionary] = []        # {a, b, kind, name, oneway(0/1/-1 theo a->b), hidden, lit}
var adj: Array = []                      # danh sách cạnh kề theo nút
var _grid := {}                          # băm không gian cho đoạn đường
const CELL := 60.0

# ---------------------------------------------------------------- bản đồ thật
# Khu thử lấy từ OpenStreetMap, do tools/map_real.py tạo. Muốn chơi bản đồ thu gọn cũ: -- --old-map
const REAL_FILE := "res://assets/map/ho_guom.json"
static var old := false                  # bộ xuất cho bản Rust vẫn dùng bản đồ thu gọn cũ
static var real := {}                    # rỗng = đang dùng bản đồ thu gọn cũ
static var water: Array[Dictionary] = [] # {ring, box, river, name}: mặt nước thật, đã chừa chỗ cho đường ven bờ

func _init() -> void:
	real = {}
	water.clear()
	if not old and not "--old-map" in OS.get_cmdline_user_args():
		_load_real()
	else:
		_build()

static func road_w(ed: Dictionary) -> float:
	## Bề ngang lòng đường của một đoạn phố.
	return ed.get("w", WIDTH[ed.kind])

static func walk_w(ed: Dictionary) -> float:
	return ed.get("sw", SIDEWALK[ed.kind])

func _load_real() -> void:
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(REAL_FILE))
	if not d is Dictionary:
		push_error("không đọc được %s, dùng bản đồ cũ" % REAL_FILE)
		_build()
		return
	real = d
	for p in d.nodes:
		nodes.append(Vector3(p[0], 0, p[1]))
		node_land.append(1)
		adj.append([])
	for e in d.edges:
		var id := _add_edge(int(e[0]), int(e[1]), int(e[2]), d.names[int(e[3])], int(e[4]), false)
		if e.size() > 5:      # bề ngang đo từ nhà hai bên phố
			edges[id].w = float(e[5])
			edges[id].sw = float(e[6])
	for a in d.districts:
		a.poly = _ring(a.ring)
	_cut_water()
	for e in edges.size():
		_index_edge(e)

static func _ring(pts: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in pts:
		out.append(Vector2(p[0], p[1]))
	return out

func _cut_water() -> void:
	## Thu nhỏ thành phố mà đường vẫn rộng như cũ thì đường ven hồ sẽ đè lên nước: lùi bờ nước ra khỏi vỉa hè.
	for w in real.water:
		var parts: Array = [_ring(w.ring)]
		for ed in edges:
			if ed.kind == Kind.BRIDGE:
				continue
			var a := Vector2(nodes[ed.a].x, nodes[ed.a].z)
			var b := Vector2(nodes[ed.b].x, nodes[ed.b].z)
			var strip: Array = Geometry2D.offset_polyline(PackedVector2Array([a, b]), road_w(ed) * 0.5 + walk_w(ed) + (2.5 if real.scale > 1.5 else 0.4), Geometry2D.JOIN_ROUND, Geometry2D.END_ROUND)
			var box := _bounds(strip[0])
			var next: Array = []
			for part in parts:
				if box.intersects(_bounds(part)):
					next.append_array(_clip_no_hole(part, strip[0]))
				else:
					next.append(part)
			parts = next
		for part in parts:
			# mảnh vụn sót lại giữa các con đường thì lấp luôn
			if _area(part) > 250.0:
				water.append({"ring": part, "box": _bounds(part), "river": w.river, "name": w.name})

static func _clip_no_hole(part: PackedVector2Array, strip: PackedVector2Array) -> Array:
	## Đường nằm lọt giữa hồ (đảo Ngũ Xã) sẽ khoét một lỗ: chẻ đôi mặt nước qua chỗ đó để không mảnh nào có lỗ.
	var res: Array = Geometry2D.clip_polygons(part, strip)
	if not res.any(func(p): return Geometry2D.is_polygon_clockwise(p)):
		return res
	var box := _bounds(part).grow(1.0)
	var x := _bounds(strip).get_center().x
	res = []
	for half in [Rect2(box.position, Vector2(x - box.position.x, box.size.y)), Rect2(Vector2(x, box.position.y), Vector2(box.end.x - x, box.size.y))]:
		var frame := PackedVector2Array([half.position, Vector2(half.end.x, half.position.y), half.end, Vector2(half.position.x, half.end.y)])
		for piece in Geometry2D.intersect_polygons(part, frame):
			res.append_array(Geometry2D.clip_polygons(piece, strip))
	return res

static func _bounds(ring: PackedVector2Array) -> Rect2:
	var r := Rect2(ring[0], Vector2.ZERO)
	for p in ring:
		r = r.expand(p)
	return r

static func _area(ring: PackedVector2Array) -> float:
	var s := 0.0
	for i in ring.size():
		s += ring[i - 1].cross(ring[i])
	return absf(s) * 0.5

static func _in_water(p: Vector2, margin: float, river_only: bool = false) -> bool:
	## margin > 0: tính cả dải bờ rộng chừng ấy; margin < 0: chỉ tính phần đã cách bờ chừng ấy.
	for w in water:
		if river_only and not w.river or not w.box.grow(maxf(margin, 0.0)).has_point(p):
			continue
		var inside := Geometry2D.is_point_in_polygon(p, w.ring)
		if margin == 0.0 or inside == (margin > 0.0):
			if inside:
				return true
			continue
		var shore := INF
		for i in w.ring.size():
			shore = minf(shore, _seg_dist(p, w.ring[i - 1], w.ring[i]))
		if inside and shore >= -margin or not inside and shore <= margin:
			return true
	return false

func is_bend(n: int) -> bool:
	## Chỗ phố chỉ uốn cong chứ không giao với phố nào (bản đồ cũ không có nút kiểu này).
	return not real.is_empty() and adj[n].size() == 2

func area_rect() -> Rect2:
	## Khung của khu thật, tâm ở gốc tọa độ.
	var s := Vector2(real.size[0], real.size[1])
	return Rect2(-s * 0.5, s)

static func reach() -> float:
	## Khách vãng lai ở xa cỡ nào so với bản đồ cũ: đường thật phải vòng nhiều hơn nên lấy khách gần hơn cho cuốc vừa sức.
	return 1.0 if real.is_empty() else 0.6

func route_len(a: Vector3, b: Vector3) -> float:
	var path := find_path(nearest_node(a), nearest_node(b), {})
	var l := 0.0
	for i in path.size() - 1:
		l += nodes[path[i]].distance_to(nodes[path[i + 1]])
	return l

static func tag() -> String:
	## Bản đồ nào: tọa độ trong bản lưu chỉ dùng lại được trên đúng bản đồ đó.
	return "cu" if real.is_empty() else "ho_guom"

func landmark_here(id: String) -> bool:
	## Bản đồ thật mới có một khu: mốc ở ngoài khu chỉ còn điểm đón ở mép, không dựng công trình.
	return real.is_empty() or int(real.landmarks[id][2]) == 1

static func idx(i: int, j: int) -> int:
	return j * COLS + i

func ij(n: int) -> Vector2i:
	return Vector2i(n % COLS, n / COLS)

static func hash01(a: int, b: int, salt: int = 0) -> float:
	var h := (a * 73856093) ^ (b * 19349663) ^ (salt * 83492791)
	h = (h ^ (h >> 13)) * 1274126177
	return float(abs(h) % 10000) / 10000.0

# ---------------------------------------------------------------- nước
static func dist_to_river(p: Vector2) -> float:
	var best := 1e9
	if not real.is_empty():
		for w in water:
			if w.river:
				if Geometry2D.is_point_in_polygon(p, w.ring):
					return 0.0
				for i in w.ring.size():
					best = minf(best, _seg_dist(p, w.ring[i - 1], w.ring[i]))
		return best
	for k in RIVER.size() - 1:
		best = min(best, _seg_dist(p, RIVER[k], RIVER[k + 1]))
	return best

static func in_lake(p: Vector2, margin: float = 0.0) -> bool:
	for l in LAKES:
		var d: Vector2 = (p - l.c) / (l.r + Vector2(margin, margin))
		if d.length() < 1.0:
			return true
	return false

static func is_water(p: Vector2, margin: float = 0.0) -> bool:
	if not real.is_empty():
		return _in_water(p, margin)
	return dist_to_river(p) < RIVER_W * 0.5 + margin or in_lake(p, margin)

static func _seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t: float = clamp((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	return p.distance_to(a + ab * t)

static func river_side(p: Vector2) -> int:
	## 1 = bờ đông/bắc (Long Biên, Đông Anh), 0 = bờ nội thành.
	var best := 1e9
	var side := 0
	for k in RIVER.size() - 1:
		var a: Vector2 = RIVER[k]
		var b: Vector2 = RIVER[k + 1]
		var d := _seg_dist(p, a, b)
		if d < best:
			best = d
			side = 1 if (b - a).cross(p - a) < 0.0 else 0
	return side

func district_at(p: Vector2) -> String:
	if not real.is_empty():
		for a in real.districts:
			if Geometry2D.is_point_in_polygon(p, a.poly):
				return a.id
		return "dongda"
	for d in DISTRICTS:
		if d.rect.has_point(p):
			return d.id
	return "thanhxuan"

func district_name(p: Vector2) -> String:
	if not real.is_empty():
		for a in real.districts:
			if Geometry2D.is_point_in_polygon(p, a.poly):
				return a.name
		return "Hà Nội"
	for d in DISTRICTS:
		if d.rect.has_point(p):
			return d.name
	return "Hà Nội"

# ---------------------------------------------------------------- dựng đồ thị
func _build() -> void:
	for j in ROWS:
		for i in COLS:
			var base := Vector2(X0 + i * SPACING, Z0 + j * SPACING)
			var jit := Vector2(hash01(i, j, 1) - 0.5, hash01(i, j, 2) - 0.5) * 26.0
			var p := base + jit
			var land := not is_water(p, 18.0)
			var side := river_side(p)
			if side == 1:
				# bờ bên kia sông: chỉ giữ Đông Anh (phía bắc) và Long Biên (phía đông)
				var keep := (p.y < -1150.0 and p.x > -560.0 and p.x < 560.0) or (p.x > 900.0 and p.y > -860.0 and p.y < -120.0)
				land = land and keep
			nodes.append(Vector3(p.x, 0, p.y))
			node_land.append(1 if land else 0)
			adj.append([])
	# cạnh theo lưới
	for j in ROWS:
		for i in COLS:
			if i + 1 < COLS:
				_try_edge(idx(i, j), idx(i + 1, j), "row", j, i)
			if j + 1 < ROWS:
				_try_edge(idx(i, j), idx(i, j + 1), "col", i, j)
	# cầu
	_bridge_col(7, "Cầu Nhật Tân")
	_bridge_row_at(-430.0, "Cầu Long Biên")
	_bridge_row_at(-170.0, "Cầu Chương Dương")
	# ngõ tắt: nối giữa hai cạnh song song qua lòng khối nhà
	_add_alleys()
	_remove_isolated()
	for e in edges.size():
		_index_edge(e)

func _name_for(axis: String, line: int, pos: int) -> Array:
	var table: Array = ROW_NAMES if axis == "row" else COL_NAMES
	for r in table:
		if r[0] == line and pos >= r[1] and pos < r[2]:
			return [r[3], r[4]]
	return ["", Kind.STREET]

func _try_edge(a: int, b: int, axis: String, line: int, pos: int) -> void:
	if node_land[a] == 0 or node_land[b] == 0:
		return
	var pa := Vector2(nodes[a].x, nodes[a].z)
	var pb := Vector2(nodes[b].x, nodes[b].z)
	# không băng qua nước
	for k in 9:
		var q := pa.lerp(pb, (k + 1) / 10.0)
		if is_water(q, 8.0):
			return
	if river_side(pa) != river_side(pb):
		return
	var nk: Array = _name_for(axis, line, pos)
	var name: String = nk[0]
	var kind: int = nk[1]
	if name == "":
		name = _generic_name(a, b)
	var ow := 0
	for o in ONE_WAY:
		if o[0] == axis and o[1] == line and pos >= o[2] and pos < o[3]:
			ow = o[4]
	_add_edge(a, b, kind, name, ow, false)

func _generic_name(a: int, b: int) -> String:
	var names := ["Phố Văn Cao", "Phố Đội Cấn", "Phố Linh Lang", "Phố Liễu Giai", "Phố Vạn Phúc",
		"Phố Ngọc Khánh", "Phố Giảng Võ", "Phố Cát Linh", "Phố Hào Nam", "Phố Thái Hà",
		"Phố Chùa Bộc", "Phố Tây Sơn", "Phố Thái Thịnh", "Phố Yên Lãng", "Phố Trung Liệt"]
	return names[int(hash01(a, b, 7) * names.size())]

func _add_edge(a: int, b: int, kind: int, name: String, oneway: int, hidden: bool) -> int:
	var e := {"a": a, "b": b, "kind": kind, "name": name, "oneway": oneway, "hidden": hidden,
		"len": nodes[a].distance_to(nodes[b])}
	edges.append(e)
	var id := edges.size() - 1
	adj[a].append(id)
	adj[b].append(id)
	return id

func _bridge_col(i: int, name: String) -> void:
	# đi từ nam lên bắc trên cột i, nối nút đất cuối cùng bờ nam với nút đất đầu tiên bờ bắc
	var south := -1
	for j in range(ROWS - 1, -1, -1):
		var n := idx(i, j)
		if node_land[n] == 1 and river_side(Vector2(nodes[n].x, nodes[n].z)) == 0:
			south = n
		elif south >= 0 and node_land[n] == 0:
			# đã gặp nước: tìm tiếp nút đất bờ kia
			for j2 in range(j - 1, -1, -1):
				var m := idx(i, j2)
				if node_land[m] == 1:
					_add_edge(south, m, Kind.BRIDGE, name, 0, false)
					return
			return

func _bridge_row_at(z: float, name: String) -> void:
	var j := int(round((z - Z0) / SPACING))
	var west := -1
	for i in COLS:
		var n := idx(i, j)
		if node_land[n] == 1 and river_side(Vector2(nodes[n].x, nodes[n].z)) == 0:
			west = n
		elif west >= 0 and node_land[n] == 0:
			for i2 in range(i + 1, COLS):
				var m := idx(i2, j)
				if node_land[m] == 1:
					_add_edge(west, m, Kind.BRIDGE, name, 0, false)
					return
			return

func _add_alleys() -> void:
	# Mỗi khối nhà có thể có một ngõ xuyên giữa, nối trung điểm hai cạnh đối diện.
	var count := 0
	for j in ROWS - 1:
		for i in COLS - 1:
			if hash01(i, j, 11) > 0.42:
				continue
			var a := idx(i, j)
			var b := idx(i + 1, j)
			var c := idx(i, j + 1)
			var d := idx(i + 1, j + 1)
			if node_land[a] + node_land[b] + node_land[c] + node_land[d] < 4:
				continue
			var e_top := _find_edge(a, b)
			var e_bot := _find_edge(c, d)
			if e_top < 0 or e_bot < 0:
				continue
			if edges[e_top].kind == Kind.BRIDGE or edges[e_bot].kind == Kind.BRIDGE:
				continue
			var t := 0.35 + hash01(i, j, 12) * 0.3
			var n1 := _split_edge(e_top, t)
			var e_bot2 := _find_edge(c, d)
			var n2 := _split_edge(e_bot2, t)
			var nm := "Ngõ %d %s" % [10 + int(hash01(i, j, 13) * 280) * 2, edges[_find_any(n1)].name.replace("Phố ", "")]
			_add_edge(n1, n2, Kind.ALLEY, nm, 0, true)
			count += 1

func _find_any(n: int) -> int:
	for e in adj[n]:
		if edges[e].kind != Kind.ALLEY:
			return e
	return adj[n][0]

func _find_edge(a: int, b: int) -> int:
	for e in adj[a]:
		var ed: Dictionary = edges[e]
		if (ed.a == a and ed.b == b) or (ed.a == b and ed.b == a):
			return e
	return -1

func _split_edge(e: int, t: float) -> int:
	## Chia cạnh e tại tỉ lệ t, trả về nút mới. Cạnh cũ giữ đoạn a->mới, thêm cạnh mới->b.
	var ed: Dictionary = edges[e]
	var p: Vector3 = nodes[ed.a].lerp(nodes[ed.b], t)
	nodes.append(p)
	node_land.append(1)
	adj.append([])
	var n := nodes.size() - 1
	var old_b: int = ed.b
	adj[old_b].erase(e)
	ed.b = n
	ed.len = nodes[ed.a].distance_to(p)
	adj[n].append(e)
	_add_edge(n, old_b, ed.kind, ed.name, ed.oneway, ed.hidden)
	return n

func _remove_isolated() -> void:
	for n in nodes.size():
		if adj[n].is_empty():
			node_land[n] = 0

# ---------------------------------------------------------------- truy vấn
func _index_edge(e: int) -> void:
	var a := nodes[edges[e].a]
	var b := nodes[edges[e].b]
	var steps := int(ceil(a.distance_to(b) / (CELL * 0.5))) + 1
	for k in steps + 1:
		var p := a.lerp(b, float(k) / steps)
		var key := Vector2i(floor(p.x / CELL), floor(p.z / CELL))
		for dx in [-1, 0, 1]:
			for dz in [-1, 0, 1]:
				var kk := key + Vector2i(dx, dz)
				if not _grid.has(kk):
					_grid[kk] = []
				if not _grid[kk].has(e):
					_grid[kk].append(e)

func edges_near(p: Vector3) -> Array:
	return _grid.get(Vector2i(floor(p.x / CELL), floor(p.z / CELL)), [])

func edge_dir(e: int) -> Vector3:
	var ed: Dictionary = edges[e]
	return (nodes[ed.b] - nodes[ed.a]).normalized()

func project(p: Vector3, e: int) -> Dictionary:
	## Chiếu điểm lên tâm đường của cạnh e: {t, point, dist, lateral}
	var ed: Dictionary = edges[e]
	var a: Vector3 = nodes[ed.a]
	var b: Vector3 = nodes[ed.b]
	var ab := b - a
	ab.y = 0
	var ap := p - a
	ap.y = 0
	var t: float = clamp(ap.dot(ab) / ab.length_squared(), 0.0, 1.0)
	var q := a + ab * t
	var off := p - q
	off.y = 0
	var dir := ab.normalized()
	var lateral := dir.cross(Vector3.UP).dot(off) * -1.0
	return {"t": t, "point": q, "dist": off.length(), "lateral": lateral}

func nearest_edge(p: Vector3, include_hidden: bool = true) -> Dictionary:
	var best := {"edge": -1, "dist": 1e9}
	for e in edges_near(p):
		if not include_hidden and edges[e].hidden:
			continue
		var pr := project(p, e)
		if pr.dist < best.dist:
			best = pr
			best["edge"] = e
	return best

func half_corridor(e: int) -> float:
	return road_w(edges[e]) * 0.5 + walk_w(edges[e])

func is_drivable(p: Vector3, radius: float = 0.5) -> bool:
	for e in edges_near(p):
		var pr := project(p, e)
		if pr.dist < half_corridor(e) - radius:
			return true
	return false

func nearest_node(p: Vector3) -> int:
	var best := -1
	var bd := 1e9
	for e in edges_near(p):
		for n in [edges[e].a, edges[e].b]:
			var d := nodes[n].distance_squared_to(p)
			if d < bd:
				bd = d
				best = n
	if best == -1:
		for n in nodes.size():
			if node_land[n] == 0:
				continue
			var d := nodes[n].distance_squared_to(p)
			if d < bd:
				bd = d
				best = n
	return best

func other(e: int, n: int) -> int:
	return edges[e].b if edges[e].a == n else edges[e].a

func can_travel(e: int, from: int) -> bool:
	var ow: int = edges[e].oneway
	if ow == 0:
		return true
	var ed: Dictionary = edges[e]
	if not real.is_empty():      # bản đồ thật ghi thẳng chiều đi từ a sang b
		return from == ed.a
	# hướng cho phép: tăng chỉ số lưới => từ nút có chỉ số i/j nhỏ hơn sang lớn hơn
	var dd: Vector3 = nodes[ed.b] - nodes[ed.a]
	var forward_ab := (dd.x + dd.z) > 0.0
	var going_ab = from == ed.a
	return (going_ab == forward_ab) == (ow > 0)

func is_wrong_way(e: int, heading: Vector3) -> bool:
	var ed: Dictionary = edges[e]
	if ed.oneway == 0:
		return false
	var d := edge_dir(e)
	var allowed_ab := can_travel(e, ed.a)
	var allowed := d if allowed_ab else -d
	return heading.dot(allowed) < -0.4

func degree(n: int) -> int:
	return adj[n].size()

func node_has_main(n: int) -> bool:
	for e in adj[n]:
		if edges[e].kind == Kind.MAIN:
			return true
	return false

# ---------------------------------------------------------------- tìm đường A*
func find_path(from_n: int, to_n: int, known_alleys: Dictionary, avoid_traffic: Callable = Callable()) -> Array:
	## Trả về danh sách nút. Ngõ ẩn chỉ dùng khi đã biết. Tôn trọng phố một chiều.
	if from_n < 0 or to_n < 0:
		return []
	var open := {from_n: true}
	var came := {}
	var g := {from_n: 0.0}
	var f := {from_n: nodes[from_n].distance_to(nodes[to_n])}
	var guard := 0
	while not open.is_empty() and guard < 20000:
		guard += 1
		var cur := -1
		var cf := 1e18
		for n in open:
			if f[n] < cf:
				cf = f[n]
				cur = n
		if cur == to_n:
			var path := [cur]
			while came.has(cur):
				cur = came[cur]
				path.push_front(cur)
			return path
		open.erase(cur)
		for e in adj[cur]:
			var ed: Dictionary = edges[e]
			if ed.hidden and not known_alleys.has(e):
				continue
			if not can_travel(e, cur):
				continue
			var nb := other(e, cur)
			var cost: float = ed.len
			if ed.kind == Kind.ALLEY:
				cost *= 1.15
			if avoid_traffic.is_valid():
				cost *= avoid_traffic.call(e)
			var ng: float = g[cur] + cost
			if ng < g.get(nb, 1e18):
				came[nb] = cur
				g[nb] = ng
				f[nb] = ng + nodes[nb].distance_to(nodes[to_n])
				open[nb] = true
	return []

func edge_between(a: int, b: int) -> int:
	return _find_edge(a, b)

func edge_name_between(a: int, b: int) -> String:
	var e := _find_edge(a, b)
	return edges[e].name if e >= 0 else ""

var landmark_curb := {}      # id -> chỗ tấp xe trước cửa, do CityBuilder tính khi đặt công trình

func curb_of(id: String) -> Dictionary:
	return landmark_curb.get(id, curb_point(landmark_pos(id)))

func landmark_pos(id: String) -> Vector3:
	if not real.is_empty():
		return Vector3(real.landmarks[id][0], 0, real.landmarks[id][1])
	var p: Vector2 = LANDMARKS[id].pos
	return Vector3(p.x, 0, p.y)

func curb_point(p: Vector3) -> Dictionary:
	## Điểm sát lề gần p nhất (bên phải theo hướng a->b), để đón trả khách.
	var ne := nearest_edge(p, false)
	if ne.edge < 0:
		return {"pos": p, "edge": -1}
	var e: int = ne.edge
	var d := edge_dir(e)
	var right := d.cross(Vector3.UP)
	var side := 1.0 if (p - ne.point).dot(right) >= 0.0 else -1.0
	var w: float = road_w(edges[e]) * 0.5
	var t: float = clamp(ne.t, 0.15, 0.85)
	var q: Vector3 = nodes[edges[e].a].lerp(nodes[edges[e].b], t)
	return {"pos": q + right * side * (w + 1.0), "road": q + right * side * (w - 1.6), "edge": e, "side": side}
