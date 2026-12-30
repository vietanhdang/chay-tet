class_name Facades
extends RefCounted
## Mặt tiền dựng lại theo ảnh chụp phố thật: từng căn có số tầng, màu, cửa, ban công, mái, cây cối đúng như ngoài đời.
## Mô tả ghi lại khi xem ảnh 360 trên Mapillary (bemaps, 9/2023, CC BY-SA 4.0); tên biển hiệu đều đặt lại.
## Hướng nhìn từ lòng đường vào nhà: u chạy từ trái sang phải, y lên trên, z sâu vào trong (mặt tiền ở z = 0).

const STREET := "Phố Hàng Đào"
const WALL := 7.2            # tim đường tới mặt nhà
const DEEP := 10.0
const DARK := Color("#2a2622")
const GLASS := Color("#5f7779")
const CLOTH := ["#9c3a36", "#d9d5ca", "#34455f", "#2a2a2c", "#b8934f", "#8399a3", "#9a5a70", "#55654f", "#8d8f92", "#cfa9a2", "#44484d", "#c9c4b8", "#6e5a4a"]

# [bên (-1 tây, 1 đông), từ mét, tới mét, mô tả]. Dãy tây xếp từ nam lên bắc, dãy đông cũng vậy.
const LOTS := [
	[-1, 70.0, 74.6, {"c": "#d8b65c", "shop": 1, "sign": 47, "bat": "#4f7a66", "treo": 1,
		"f": [{"h": 2.9, "k": "cua", "n": 2, "chop": "#6b5a44", "lan": "sat", "sau": 0.9, "cay": 0.7, "may": [0.75]},
			{"h": 2.7, "k": "cua", "n": 1, "w": 2.2, "bang": "#d9a92f", "cay": 0.5}], "mai": "ton", "mc": "#6d6f70"}],
	[-1, 74.6, 77.3, {"c": "#cfcac0", "shop": 0, "sign": 41, "bat": "#d9d3c4",
		"f": [{"h": 3.1, "k": "cua", "n": 1, "w": 1.3, "lan": "trang", "sau": 1.0, "cay": 0.4}, {"h": 3.0, "k": "cua", "n": 1, "w": 1.3, "lan": "trang", "sau": 1.0},
			{"h": 2.5, "k": "long", "z": 0.8}], "mai": "bang"}],
	[-1, 77.3, 81.5, {"c": "#e6e6e0", "shop": 1, "sign": 47, "treo": 1, "ngoi": "#b5483a",
		"f": [{"h": 3.4, "k": "guong"}, {"h": 3.2, "k": "cua", "n": 2, "w": 1.2, "kieu": 0, "z": 0.5, "vien": "#a8483c"}], "mai": "via", "mc": "#d8d6ce", "leo": 1}],
	[-1, 81.5, 83.7, {"c": "#d9d5c6", "shop": 1, "sign": 44, "sh": 3.2,
		"f": [{"h": 3.0, "k": "manh", "mau": "#b9ad97", "lan": "sat", "sau": 1.0, "cay": 1.6}, {"h": 2.6, "k": "cua", "n": 1, "w": 1.4, "z": 1.8, "lan": "sat", "sau": 0.2, "cay": 1.8, "may": [0.2]}],
		"mai": "bang", "leo": 1}],
	[-1, 83.7, 88.0, {"c": "#d9b047", "shop": 1, "sign": 48, "treo": 1, "tam": "#b9bdba",
		"f": [{"h": 3.3, "k": "hien", "n": 2, "lan": "trang", "sau": 1.0, "cay": 1.7, "may": [0.08], "ru": "#5d6063"}], "mai": "ton", "mc": "#55504a", "dua": 1.5}],
	[-1, 88.0, 95.0, {"c": "#e8c79a", "shop": 0, "sign": 46, "sw": 0.72, "tam": "#8f928f", "tamcay": 2.2, "go": 1,
		"f": [{"h": 3.3, "k": "cua", "n": 3, "w": 1.15, "chop": "#1f6b58", "mo": 1}], "mai": "soc", "mc": "#efd7a8"}],
	[-1, 95.0, 99.2, {"c": "#e5a763", "shop": 2, "sign": -1, "tam": "#8f928f", "buong": "#a9b9b4",
		"f": [{"h": 3.0, "k": "cua", "n": 2, "w": 0.95, "chop": "#1f6b58", "mo": 1, "may": [0.12], "chao": 0.8}], "mai": "ngoi", "mc": "#5b4238"}],
	[-1, 99.2, 101.6, {"c": "#b7ab95", "shop": 3, "sign": -1, "tam": "#6f706d",
		"f": [{"h": 2.9, "k": "cua", "n": 1, "w": 1.3, "lan": "sat", "sau": 1.0, "cay": 1.8, "may": [0.3]}, {"h": 2.7, "k": "long", "z": 1.0, "cay": 1.5}, {"h": 2.4, "k": "long", "z": 2.2, "cay": 1.2}], "mai": "ton", "mc": "#4f8f5c"}],
	[-1, 101.6, 104.1, {"c": "#e9e6dd", "shop": 3, "sign": 42, "tam": "#6f706d", "ngoi": "#8a4a3a",
		"f": [{"h": 3.3, "k": "cua", "n": 1, "w": 1.3, "chop": "#5a3024", "tru": 1, "may": [0.75], "cay": 1.2}, {"h": 3.0, "k": "hien", "n": 1, "z": 0.3, "lan": "tien", "sau": 0.9, "cay": 0.8}, {"h": 2.6, "k": "long", "z": 2.0}], "mai": "via", "mc": "#e4e1d6"}],
	[-1, 104.1, 106.6, {"c": "#eeeeea", "shop": 1, "sign": -1, "tam": "#8f928f", "buong": "#a3b0ac",
		"f": [{"h": 3.4, "k": "cua", "n": 1, "w": 1.9, "kieu": 3, "lan": "sat", "sau": 0.6}], "mai": "ton", "mc": "#3d4347", "dua": 1.3}],
	[-1, 106.6, 109.4, {"c": "#e3d3ae", "shop": 1, "sign": 44, "sc": 1, "bat": "#b4b7b0",
		"f": [{"h": 3.8, "k": "tam", "mau": "#a9bdb6"}], "mai": "go", "mc": "#d9c79c"}],
	[-1, 109.4, 116.3, {"c": "#dcb551", "shop": 0, "sign": 45, "big": 1, "treo": 0,
		"f": [{"h": 3.5, "k": "vom", "n": 3, "w": 1.35, "phao": 1, "cay": 0.25}], "mai": "phap", "mc": "#dcb551"}],
	[-1, 116.3, 119.8, {"c": "#e2c88a", "shop": 1, "sign": 43, "tam": "#9a9b96",
		"f": [{"h": 3.0, "k": "hien", "n": 2, "bang": "#3f9fc4", "cay": 0.8}], "mai": "ton", "mc": "#b5483f"}],
	[-1, 119.8, 121.6, {"c": "#d9c9a2", "shop": 4, "sign": -1, "tam": "#9a9b96",
		"f": [{"h": 2.7, "k": "cua", "n": 1, "w": 1.45, "kieu": 3}], "mai": "ton", "mc": "#a8463c", "dua": 0.8}],
	[-1, 121.6, 123.9, {"c": "#e0c077", "shop": 0, "sign": -1, "tam": "#9a9b96",
		"f": [{"h": 3.3, "k": "cua", "n": 1, "w": 1.0, "chop": "#2e8a7c", "may": [0.85]}], "mai": "ngoi", "mc": "#8a4a38"}],

	[1, 70.4, 77.3, {"c": "#e3c98c", "shop": 5, "sign": 49, "kinh": 1,
		"f": [{"h": 3.4, "k": "cua", "n": 3, "w": 1.1, "vien": "#d99a3f", "lan": "hoa", "sau": 1.0, "co": 1}, {"h": 3.3, "k": "cua", "n": 3, "w": 1.1, "vien": "#d99a3f", "lan": "hoa", "sau": 1.0},
			{"h": 3.3, "k": "cua", "n": 3, "w": 1.1, "vien": "#d99a3f", "lan": "hoa", "sau": 1.0}, {"h": 3.0, "k": "cua", "n": 3, "w": 1.1, "z": 0.6, "lan": "hoa", "sau": 0.3}], "mai": "via", "mc": "#2f8fd0"}],
	[1, 77.3, 82.0, {"c": "#dcbf78", "shop": 1, "sign": -1, "tam": "#aaa69c", "treo": 2,
		"f": [{"h": 3.0, "k": "cua", "n": 3, "w": 0.85, "chop": "#2f7a5e", "lan": "sat", "sau": 1.1, "cay": 2.4}], "mai": "ton", "mc": "#4f4338", "dua": 1.3}],
	[1, 82.0, 85.6, {"c": "#e8c765", "shop": 1, "sign": 40, "bat": "#9fb0ae", "treo": 2, "tru": "#b3261e",
		"f": [{"h": 3.7, "k": "vom", "n": 3, "w": 0.82, "phao": 1}], "mai": "lancan", "mc": "#ecd28a"}],
	[1, 85.6, 89.6, {"c": "#e6dcc0", "shop": 0, "sign": 41, "tam": "#b3a78c", "ngoi": "#8c3f3a", "lung": "#c9a43a",
		"f": [{"h": 3.6, "k": "hien", "n": 3, "vom": 1, "lan": "hoa", "sau": 0.9, "cay": 0.9, "van": "#2f9c8a"}], "mai": "ton", "mc": "#6a6d6c", "dua": 1.6}],
	[1, 89.6, 93.4, {"c": "#dfb65f", "shop": 1, "sign": 50, "tam": "#b4b9b6", "treo": 1, "ru": "#b8b4a4",
		"f": [{"h": 3.5, "k": "manh", "mau": "#5a3526", "den": "#a8604a", "tron": "#4b7bd0"}], "mai": "ton", "mc": "#7d8a90", "dua": 1.4}],
	[1, 93.4, 97.2, {"c": "#d9b3a6", "shop": 1, "sign": 42, "tam": "#8f8b88", "tru": "#c9bf6a",
		"f": [{"h": 3.6, "k": "cua", "n": 3, "w": 0.72, "chop": "#6a6f5c", "phao": 1}], "mai": "go", "mc": "#d6aea2"}],
	[1, 97.2, 101.0, {"c": "#e6dc9a", "shop": 1, "sign": 43,
		"f": [{"h": 3.2, "k": "cua", "n": 2, "w": 0.95, "lan": "ngang", "sau": 1.2, "den": "#b5463a"}, {"h": 3.1, "k": "cua", "n": 2, "w": 0.95, "lan": "ngang", "sau": 1.2, "den": "#b5463a"},
			{"h": 3.0, "k": "cua", "n": 2, "w": 0.95, "lan": "ngang", "sau": 1.2, "cay": 1.0, "giay": 1}, {"h": 2.4, "k": "long", "z": 2.0}], "mai": "bang"}],
	[1, 101.0, 105.3, {"c": "#a98a68", "shop": 1, "sign": 44, "bat": "#7f9a8c", "treo": 1,
		"f": [{"h": 3.1, "k": "manh", "mau": "#c9a877", "lan": "go", "sau": 1.0, "cay": 0.5}, {"h": 2.8, "k": "cua", "n": 2, "z": 1.4, "cay": 0.6}], "mai": "ton", "mc": "#7a5a4a"}],
	[1, 105.3, 108.8, {"c": "#dfe6e8", "shop": 1, "sign": 50, "treo": 1, "tam": "#8f8b80",
		"f": [{"h": 3.2, "k": "cua", "n": 2, "w": 1.1, "kieu": 3}, {"h": 3.1, "k": "cua", "n": 2, "w": 1.1, "kieu": 3}, {"h": 3.1, "k": "cua", "n": 2, "w": 1.1, "kieu": 3}], "mai": "bang"}],
	[1, 108.8, 115.6, {"c": "#e8dcc0", "shop": 1, "sign": 48, "sign2": 43, "tam": "#a5a196", "treo": 1,
		"f": [{"h": 3.4, "k": "cua", "n": 3, "w": 1.1, "chop": "#4a2f25", "lan": "sat", "sau": 1.0, "cay": 2.2, "thong": 1, "may": [0.2]}], "mai": "ngoi", "mc": "#7a4636", "dua": 0.9}],
	[1, 115.6, 120.4, {"c": "#d9d5ca", "shop": 5, "sign": 51, "kinh": 0,
		"f": [{"h": 3.4, "k": "kinh", "bang": "#6fb3cf"}, {"h": 3.2, "k": "kinh"}, {"h": 3.0, "k": "cua", "n": 2, "w": 1.3, "z": 1.0, "lan": "sat", "sau": 0.2, "cay": 1.5}], "mai": "via", "mc": "#cfcabd"}],
]
# cây vỉa hè thấy trong ảnh: [bên, mét, cao, tán]
const TREES := [[1, 69.0, 10.5, 7.5], [1, 119.0, 9.5, 8.0], [-1, 122.6, 7.0, 6.5]]

static var _bush: Array = []

static func axis() -> Dictionary:
	## Trục phố: đoạn dài nhất mang tên STREET, đi từ nam lên bắc.
	var best := {}
	for e: Array in CityMap.real.edges:
		if CityMap.real.names[int(e[3])] != STREET:
			continue
		var a: Array = CityMap.real.nodes[int(e[0])]
		var b: Array = CityMap.real.nodes[int(e[1])]
		var va := Vector2(a[0], a[1])
		var vb := Vector2(b[0], b[1])
		if best.is_empty() or va.distance_to(vb) > best.len:
			best = {"o": va, "u": (vb - va).normalized(), "len": va.distance_to(vb)}
	return best

static func at(ax: Dictionary, side: float, t: float, off: float) -> Vector2:
	return ax.o + ax.u * t + Vector2(-ax.u.y, ax.u.x) * side * off

static func lots() -> Array:
	## Mỗi căn: khung toạ độ, bề ngang, mô tả.
	var ax := axis()
	if ax.is_empty():
		return []
	var r := []
	for i in LOTS.size():
		var l: Array = LOTS[i]
		var p := at(ax, l[0], (l[1] + l[2]) * 0.5, WALL)
		var out: Vector2 = -Vector2(-ax.u.y, ax.u.x) * l[0]
		r.append({"xf": RealHouses._frame(Vector3(p.x, 0, p.y), Vector3(out.x, 0, out.y)), "w": l[2] - l[1], "d": l[3], "i": i})
	return r

static func covers(ring: PackedVector2Array, ax: Dictionary) -> bool:
	## Căn nhà này đứng vào chỗ đã dựng theo ảnh?
	for k in ring.size():
		var m := (ring[k] + ring[(k + 1) % ring.size()]) * 0.5 - (ax.o as Vector2)
		var t := m.dot(ax.u)
		var s := m.dot(Vector2(-ax.u.y, ax.u.x))
		if absf(s) < 10.5 and t > (70.0 if s < 0.0 else 70.4) and t < (123.9 if s < 0.0 else 120.4):
			return true
	return false

# ------------------------------------------------------------------ đồ nghề
static func _worn(c: String, k: float) -> Color:
	## Sơn ngoài trời lâu năm: nhạt và ngả xám hơn màu nhìn thấy trong ảnh nén.
	var q := Color(c)
	var l := q.get_luminance()
	return q.lerp(Color(l, l * 0.97, l * 0.9), k)

static func _q(xf: Transform3D, u: float, y: float, z: float) -> Vector3:
	return xf * Vector3(-u, y, z)

static func _box(kit: MeshKit, xf: Transform3D, u: float, y: float, z: float, s: Vector3, col: Color, bottom := true) -> void:
	kit.box(xf * Transform3D(Basis(), Vector3(-u, y, z)), s, col, 0.0, true, bottom)

static func _face(kit: MeshKit, xf: Transform3D, u: float, y: float, w: float, h: float, z: float, col: Color) -> void:
	Houses._face(kit, xf, Vector2(-u, y), Vector2(w, h), z, col)

static func _tarp(kit: MeshKit, xf: Transform3D, u0: float, u1: float, y0: float, z0: float, y1: float, z1: float, col: Color) -> void:
	## Tấm bạt, mái tôn nghiêng: hai mặt.
	var p := [_q(xf, u0, y0, z0), _q(xf, u1, y0, z0), _q(xf, u1, y1, z1), _q(xf, u0, y1, z1)]
	kit.quad_to(p[0], p[1], p[2], p[3], Vector3.UP - xf.basis.z * 0.3, col)
	kit.quad_to(p[0], p[1], p[2], p[3], Vector3.DOWN + xf.basis.z * 0.3, col.darkened(0.3))

static func _arc(kit: MeshKit, xf: Transform3D, u: float, y: float, r: float, rise: float, z: float, col: Color, r2 := 0.0, top := 0.0) -> void:
	## r2 = 0: nửa hình tròn đặc; r2 > 0: vành cung; top > 0: phần tường phía trên vòm tới độ cao top.
	var n := 10
	var fw := -xf.basis.z
	for k in n:
		var a := [PI * k / n, PI * (k + 1) / n]
		var p := []
		for g: float in a:
			var c := -cos(g)
			var s := sin(g)
			if top > 0.0:
				p.append([_q(xf, u + c * r, y + s * rise, z), _q(xf, u + c * r, top, z)])
			elif r2 > 0.0:
				p.append([_q(xf, u + c * r, y + s * rise, z), _q(xf, u + c * r2, y + s * (rise + r2 - r), z)])
			else:
				p.append([_q(xf, u, y, z), _q(xf, u + c * r, y + s * rise, z)])
		if top > 0.0 or r2 > 0.0:
			kit.quad_to(p[0][0], p[1][0], p[1][1], p[0][1], fw, col)
		else:
			kit.quad_to(p[0][0], p[0][1], p[1][1], p[1][0], fw, col)

static func prepare() -> void:
	## Vài bụi cây mẫu, dựng sẵn ở luồng chính.
	if not _bush.is_empty():
		return
	for i in 5:
		var g := RandomNumberGenerator.new()
		g.seed = 71 + i
		var lf := MeshKit.new()
		var tint := Color("#35552c").lerp(Color("#66803c"), g.randf())
		for k in 30:
			var d := Vector3(g.randfn(), g.randfn() * 0.8 + 0.25, g.randfn()).normalized()
			lf.card(d * g.randf_range(0.3, 0.95), d, g.randf_range(0.34, 0.52), 1.0, 1.0, tint.lerp(Color("#8a9a4a"), g.randf() * 0.3), 0.0, g)
		for k in lf.c.size():
			lf.c[k].a = clampf(0.42 + lf.v[k].y * 0.38, 0.16, 0.95)
		_bush.append(lf.to_mesh())

static func _green(job: Dictionary, xf: Transform3D, u: float, y: float, z: float, r: float, rng: RandomNumberGenerator, tall := 1.0) -> void:
	var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(r, r * tall, r))
	job.leaf.add_arrays(_bush[rng.randi() % _bush.size()], Transform3D(b, _q(xf, u, y, z)))

# ------------------------------------------------------------------ cả căn
static func build(cb: CityBuilder, job: Dictionary, lot: Dictionary) -> void:
	var xf: Transform3D = lot.xf
	var w: float = lot.w
	var d: Dictionary = lot.d
	var kit: MeshKit = job.kit
	var sol: MeshKit = job.solid
	var fine: MeshKit = cb._cell_at(job, xf.origin)
	var near: MeshKit = fine.near
	var rng := RandomNumberGenerator.new()
	rng.seed = 900 + int(lot.i)
	var col := _worn(d.c, 0.3)
	var trim := col.lerp(Color("#fbf6e6"), 0.55)
	var side := col.lerp(Color("#a9a49a"), 0.55)
	var g := 3.75
	_body(kit, xf, w, 0.0, g, 0.0, col, side)
	_ground(job, kit, sol, near, xf, w, g, d, col, rng)
	var y := g
	for i in d.f.size():
		var f: Dictionary = d.f[i]
		var z: float = f.get("z", 0.0)
		_body(kit, xf, w, y, y + f.h, z if f.k != "hien" else z + 1.3, col, side)
		_floor(job, kit, sol, fine, near, xf, w, y, z, f, col, trim, rng, i)
		if i > 0 and z == 0.0:
			_box(fine, xf, 0, y, -0.05, Vector3(w, 0.16, 0.14), trim)
		y += f.h
	_roof(job, kit, sol, fine, near, xf, w, y, d, col, trim, side, rng, d.f[-1].get("z", 0.0))
	if d.get("leo", 0):      # cây leo phủ một mép nhà từ mái xuống
		for k in 9:
			_green(job, xf, w * 0.5 - rng.randf_range(0.0, 0.5), lerpf(g - 0.2, y + 0.2, k / 8.0), rng.randf_range(-0.5, 0.0), rng.randf_range(0.3, 0.55), rng, 1.3)
	var c := []
	for q in [Vector3(-w * 0.5, 0, 0), Vector3(w * 0.5, 0, 0), Vector3(w * 0.5, 0, DEEP), Vector3(-w * 0.5, 0, DEEP)]:
		var p: Vector3 = xf * q
		c.append(Vector2(p.x, p.z))
	job.foot.append([PackedVector2Array(c), y])

static func _body(kit: MeshKit, xf: Transform3D, w: float, y0: float, y1: float, z: float, col: Color, side: Color) -> void:
	kit.tag = 0.2
	var h := y1 - y0
	var m := (y0 + y1) * 0.5
	_face(kit, xf, 0, m, w, h, z, col)
	for s: float in [-1.0, 1.0]:
		kit.quad_to(_q(xf, s * w * 0.5, y0, z), _q(xf, s * w * 0.5, y0, DEEP), _q(xf, s * w * 0.5, y1, DEEP), _q(xf, s * w * 0.5, y1, z), -xf.basis.x * s, side)
	kit.quad_to(_q(xf, -w * 0.5, y0, DEEP), _q(xf, w * 0.5, y0, DEEP), _q(xf, w * 0.5, y1, DEEP), _q(xf, -w * 0.5, y1, DEEP), xf.basis.z, side)
	kit.quad_to(_q(xf, -w * 0.5, y1, z), _q(xf, w * 0.5, y1, z), _q(xf, w * 0.5, y1, DEEP), _q(xf, -w * 0.5, y1, DEEP), Vector3.UP, Color("#a29b8e"))
	kit.tag = 0.0

static func _ground(job: Dictionary, kit: MeshKit, sol: MeshKit, near: MeshKit, xf: Transform3D, w: float, g: float, d: Dictionary, col: Color, rng: RandomNumberGenerator) -> void:
	var sw: float = w * d.get("sw", 0.9 if w > 3.0 else 0.84)
	var su := -(w - sw) * 0.5 + 0.12 if d.has("sw") else 0.0
	var kind: int = d.shop
	if kind == 4:
		kit.tag = 0.6
		_face(kit, xf, su, 1.5, sw, 2.8, -0.03, Color("#8f8d88"))
		kit.tag = 0.0
	elif kind == 5:      # sảnh kính
		var da := Color("#8d8168") if d.get("kinh", 0) else Color("#cfc9ba")
		kit.tag = 0.2
		_face(kit, xf, 0, 1.75, w, 3.5, -0.02, da)
		kit.tag = 0.0
		var cua := [[0.0, 1.9]] if d.get("kinh", 0) else [[-w * 0.24, w * 0.4], [w * 0.24, w * 0.4]]
		for c: Array in cua:
			_box(kit, xf, c[0], 1.4, -0.03, Vector3(c[1] + 0.24, 2.75, 0.1), Color("#5a4228") if d.get("kinh", 0) else Color("#3a3d3f"))
			Houses._shop(kit, xf * Transform3D(Basis(), Vector3(-c[0], 0, 0)), c[1], -0.1, 0.12, 0.8)
	else:
		Houses._shop(kit, xf * Transform3D(Basis(), Vector3(-su, 0, 0)), sw, -0.03, kind * 0.25 + 0.12, 0.7)
	if d.get("go", 0):      # quầy gỗ sáng đèn hai bên cửa
		for s: float in [-1.0, 1.0]:
			kit.tag = 0.0
			_box(kit, xf, su + s * (sw * 0.5 - 0.35), 1.35, -0.12, Vector3(0.7, 2.5, 0.2), Color("#7a5130"))
			for k in 5:
				_box(near, xf, su + s * (sw * 0.5 - 0.35), 0.45 + k * 0.45, -0.25, Vector3(0.66, 0.2, 0.06), Color("#d9a04a").darkened(rng.randf() * 0.3))
	var pier := Color(d.tru) if d.has("tru") else col.darkened(0.08)
	for s: float in [-1.0, 1.0]:
		_box(sol, xf, s * (w * 0.5 - 0.11), 1.6, -0.07, Vector3(0.22, 3.2, 0.16), pier)
	_box(sol, xf, 0, 0.09, -0.2, Vector3(w * 0.96, 0.18, 0.4), Color("#a39c90"))
	Houses._fade(kit, xf, Vector3(-w * 0.5, 0.178, -0.02), Vector3(w * 0.5, 0.178, -0.02), Vector3(0, 0, -1.7), 0.75)
	# biển hiệu
	var sh: float = d.get("sh", 3.3)
	if d.sign >= 0:
		var two: bool = d.has("sign2")
		var tall := 1.9 if d.get("big", 0) else 0.85
		for k in (2 if two else 1):
			var bw := w * 0.96 / (2 if two else 1)
			var bu := (k - 0.5) * bw if two else 0.0
			var ty := sh + tall * 0.5 - 0.42
			var idx: int = d.sign2 if k == 1 else d.sign
			var cc := SignAtlas.back(idx)
			_box(sol, xf, bu, ty, -0.16, Vector3(bw, tall, 0.2), cc)
			var tw := minf(bw * 0.94, tall * 0.92 * 4.0)
			var p := [_q(xf, bu - tw * 0.5, ty - tw * 0.125, -0.27), _q(xf, bu + tw * 0.5, ty - tw * 0.125, -0.27), _q(xf, bu + tw * 0.5, ty + tw * 0.125, -0.27), _q(xf, bu - tw * 0.5, ty + tw * 0.125, -0.27)]
			job.signs.quad_uv(p[0], p[1], p[2], p[3], SignAtlas.uv_for(idx), Color.WHITE)
	if d.has("lung"):
		_face(kit, xf, 0, 2.72, w * 0.9, 0.3, -0.05, Color(d.lung))
	# tấm hiên bê tông, mái ngói lửng, bạt che
	var out := 0.0
	if d.has("tam"):
		out = 1.2
		_box(sol, xf, 0, g - 0.02, -0.6, Vector3(w, 0.2, 1.2), Color(d.tam))
		Houses._fade(kit, xf, Vector3(-w * 0.5, g - 0.12, -0.05), Vector3(w * 0.5, g - 0.12, -0.05), Vector3(0, -1.2, 0), 0.8)
		for k in int(w * d.get("tamcay", 0.0) * 1.7):
			_green(job, xf, rng.randf_range(-0.48, 0.48) * w, g + rng.randf_range(0.1, 0.5), -rng.randf_range(0.5, 1.2), rng.randf_range(0.35, 0.6), rng)
	if d.has("ngoi"):
		sol.tag = 0.8
		_tarp(sol, xf, -w * 0.5, w * 0.5, g + 0.75, -0.02, g + 0.12, -0.95 - out * 0.3, Color(d.ngoi))
		sol.tag = 0.0
	if d.has("bat"):
		_tarp(sol, xf, -w * 0.5, w * 0.5, g + 0.05, -0.05, g - 0.4, -1.5, _worn(d.bat, 0.25).darkened(0.12))
		_tarp(sol, xf, -w * 0.5, w * 0.5, g - 0.4, -1.5, g - 0.65, -1.52, _worn(d.bat, 0.25).darkened(0.12).lightened(0.08))
	if d.has("buong"):      # bạt buông gần kín mặt hàng
		_tarp(sol, xf, -w * 0.46, w * 0.46, g - 0.1, -out - 0.02, g - 1.75, -out - 0.45, _worn(d.buong, 0.25).darkened(0.12))
	if d.has("ru"):
		_tarp(sol, xf, -w * 0.5, w * 0.45, g - 0.1, -out - 0.02, g - 0.75, -out - 0.12, _worn(d.ru, 0.25).darkened(0.12))
	if d.get("kinh", 0):      # mái kính khung sắt cong trước cửa khách sạn
		for k in 5:
			var a0 := PI * 0.5 * k / 5.0
			var a1 := PI * 0.5 * (k + 1) / 5.0
			_tarp(sol, xf, -w * 0.36, w * 0.36, g + 0.7 * cos(a0), -1.9 * sin(a0), g + 0.7 * cos(a1), -1.9 * sin(a1), Color("#2f5f55").lightened(0.06 * (k % 2)))
		for k in 4:
			_box(sol, xf, (k / 3.0 - 0.5) * w * 0.72, g + 0.05, -0.95, Vector3(0.06, 0.1, 1.9), Color("#1d2422"))
		_box(sol, xf, 0, g, -1.9, Vector3(w * 0.72, 0.22, 0.08), Color("#1d2422"))
		kit.tag = 0.2
		_arc(kit, xf, 0, 2.2, 1.25, 1.0, -0.12, Color("#a08f6a"), 1.6)
		kit.tag = 0.0
	# quần áo treo tràn ra cửa như dãy hàng thời trang thật
	for row: int in int(d.get("treo", 0)) * 2:
		var yy := 2.35 - (row % 2) * 1.05
		var zz := -0.35 - (row / 2) * 0.45
		var n := int(w * 0.8 / 0.17)
		for k in n:
			var u := (float(k) / maxi(n - 1, 1) - 0.5) * w * 0.8
			if absf(u) < 0.55 or rng.randf() < 0.12:      # chừa lối vào
				continue
			var cl := Color(CLOTH[rng.randi() % CLOTH.size()])
			var hh := rng.randf_range(0.55, 0.85)
			_box(near, xf, u, yy - hh * 0.5, zz, Vector3(0.19, hh, 0.09), cl)
			if k % 3 == 0 and near != kit:
				_face(job.kit, xf, u, yy - 0.35, 0.5, 0.7, zz * 0.35, cl.darkened(0.15))
		_box(near, xf, 0, yy + 0.03, zz, Vector3(w * 0.82, 0.03, 0.03), Color("#c9ccce"))

static func _floor(job: Dictionary, kit: MeshKit, sol: MeshKit, fine: MeshKit, near: MeshKit, xf0: Transform3D, w: float, y: float, z: float, f: Dictionary, col: Color, trim: Color, rng: RandomNumberGenerator, no: int) -> void:
	var xf := xf0 * Transform3D(Basis(), Vector3(0, 0, z))
	var h: float = f.h
	var n: int = f.get("n", 1)
	var ww: float = f.get("w", minf(1.2, w / n * 0.6))
	var vien := Color(f.vien) if f.has("vien") else trim
	var step := w * 0.94 / n
	var bal: bool = f.has("lan")
	match f.k:
		"cua":
			for k in n:
				var u := (k - (n - 1) * 0.5) * step
				var hh := minf(1.9, h - 0.85)
				var cy := y + h * 0.5 - 0.05
				if f.has("chop") and not f.get("mo", 0):
					fine.tag = 0.0
					kit.tag = 0.6
					for s: float in [-0.25, 0.25]:
						_face(kit, xf, u + s * ww, cy, ww * 0.48, hh, -0.04, Color(f.chop))
					kit.tag = 0.0
				else:
					Houses._window(kit, xf, Vector2(-u, cy), Vector2(ww, hh), -0.04, f.get("kieu", 1 if f.has("chop") else 2), rng.randf(), 0.7 if rng.randf() < 0.4 else 0.0)
				_face(kit, xf, u, cy, ww + 0.22, hh + 0.22, -0.02, vien)
				_box(fine, xf, u, cy - hh * 0.5 - 0.1, -0.09, Vector3(ww + 0.34, 0.09, 0.2), vien)
				_box(fine, xf, u, cy + hh * 0.5 + 0.13, -0.09, Vector3(ww + 0.34, 0.09, 0.2), vien)
				Houses._fade(kit, xf, Vector3(-u - ww * 0.5, cy + hh * 0.5, -0.05), Vector3(-u + ww * 0.5, cy + hh * 0.5, -0.05), Vector3(0, -0.8, 0), 0.6)
				if f.get("mo", 0):      # cánh chớp mở sang hai bên
					fine.tag = 0.6
					for s: float in [-1.0, 1.0]:
						fine.box(xf * Transform3D(Basis(Vector3.UP, s * 0.35), Vector3(-u - s * (ww * 0.72), cy, -0.13)), Vector3(ww * 0.46, hh, 0.05), Color(f.chop))
					fine.tag = 0.0
				if f.get("phao", 0):      # chân cửa, trán cửa đắp nổi
					_box(fine, xf, u, cy + hh * 0.5 + 0.32, -0.08, Vector3(ww * 0.8, 0.18, 0.12), trim)
					_box(fine, xf, u, cy + hh * 0.5 + 0.45, -0.1, Vector3(ww * 0.45, 0.14, 0.16), trim)
			if f.get("phao", 0):
				_pilasters(fine, xf, w, y, h, n, step, trim)
			if f.get("tru", 0):
				for s: float in [-1.0, 1.0]:
					_column(sol, xf, s * (w * 0.5 - 0.2), y, h, -0.18, trim)
		"vom":
			for k in n:
				var u := (k - (n - 1) * 0.5) * step
				var r := ww * 0.5
				var hh := h - 1.35 - r
				Houses._window(kit, xf, Vector2(-u, y + 0.45 + hh * 0.5), Vector2(ww, hh), -0.04, 0, rng.randf(), 0.6 if rng.randf() < 0.4 else 0.0)
				_arc(kit, xf, u, y + 0.45 + hh, r, r * 0.8, -0.04, GLASS)
				_arc(fine, xf, u, y + 0.45 + hh, r, r * 0.8, -0.07, Color("#6a4632"), r + 0.07)
				_arc(fine, xf, u, y + 0.45 + hh, r + 0.1, r * 0.8 + 0.1, -0.11, trim, r + 0.26)
				_box(fine, xf, u, y + 0.45 + hh + r * 0.4, -0.06, Vector3(0.05, r * 0.8, 0.03), Color("#6a4632"))
				for s: float in [-1.0, 1.0]:
					_box(fine, xf, u + s * (r + 0.05), y + 0.45 + hh * 0.5, -0.06, Vector3(0.1, hh, 0.08), Color("#6a4632"))
				_box(fine, xf, u, y + 0.4, -0.1, Vector3(ww + 0.3, 0.1, 0.22), trim)
			if f.get("phao", 0):
				_pilasters(fine, xf, w, y, h, n, step, trim)
				for k in int(w / 0.28):      # hàng con tiện dưới gờ mái
					_box(near, xf, (k + 0.5) * 0.28 - w * 0.5, y + h - 0.22, -0.1, Vector3(0.13, 0.2, 0.14), trim)
		"hien":      # hiên lùi vào sau hàng cột
			var dep := 1.3
			for s: float in [-1.0, 1.0]:
				kit.tag = 0.2
				_box(kit, xf, s * (w * 0.5 - 0.1), y + h * 0.5, dep * 0.5, Vector3(0.2, h, dep), col)
				kit.tag = 0.0
			_face(kit, xf, 0, y + 1.25, w * 0.6, 2.3, dep - 0.03, DARK.lerp(col, 0.25))
			Houses._fade(kit, xf, Vector3(-w * 0.5, y + h, dep - 0.05), Vector3(w * 0.5, y + h, dep - 0.05), Vector3(0, -h, 0), 1.0)
			_box(kit, xf, 0, y + 0.03, dep * 0.5, Vector3(w, 0.06, dep), Color("#8a8378"))
			var top := h - 0.35
			kit.tag = 0.2
			_box(kit, xf, 0, y + h - 0.17, 0.12, Vector3(w, 0.36, 0.26), col)
			kit.tag = 0.0
			var st := (w - 0.4) / n
			for k in n + 1:
				if k > 0 and k < n or f.get("vom", 0):
					_column(sol, xf, -w * 0.5 + 0.2 + k * st, y, top - (st * 0.32 if f.get("vom", 0) else 0.0), 0.12, trim)
			if f.get("vom", 0):
				kit.tag = 0.2
				for k in n:
					_arc(kit, xf, -w * 0.5 + 0.2 + (k + 0.5) * st, y + top - st * 0.42, st * 0.42, st * 0.38, 0.0, col, 0.0, y + top)
					_arc(kit, xf * Transform3D(Basis(), Vector3(0, 0, -0.03)), -w * 0.5 + 0.2 + (k + 0.5) * st, y + top - st * 0.42, st * 0.42, st * 0.38, 0.0, trim, st * 0.42 + 0.08)
				for k in n + 1:
					_face(kit, xf, -w * 0.5 + 0.2 + k * st, y + top - st * 0.21, st * 0.16, st * 0.42, 0.0, col)
				kit.tag = 0.0
			if f.has("ru"):
				_tarp(sol, xf, -w * 0.48, w * 0.48, y + h - 0.2, -0.5, y + h - 1.0, -0.75, _worn(f.ru, 0.25).darkened(0.12))
		"guong":      # ô kính soi gương đua ra trên giá sắt
			_box(sol, xf, 0.2, y + 1.75, -0.35, Vector3(w * 0.72, 1.75, 0.7), Color("#d9dcda"))
			kit.tag = 0.4
			_face(kit, xf, 0.2, y + 1.75, w * 0.7, 1.65, -0.72, Color("#8fb3b0"))
			kit.tag = 0.0
			for k in 4:
				_box(fine, xf, 0.2 + (k / 3.0 - 0.5) * w * 0.6, y + 0.72, -0.4, Vector3(0.05, 0.28, 0.6), Color("#2b2b2b"))
			_face(kit, xf, -w * 0.43, y + 1.6, w * 0.1, 2.1, -0.02, Color("#9fb7ba"))
		"kinh":
			for k in 2:
				kit.tag = 0.4
				_face(kit, xf, (k - 0.5) * w * 0.48, y + 1.75, w * 0.42, 1.7, -0.04, Color("#7f9296"))
				kit.tag = 0.0
				_box(fine, xf, (k - 0.5) * w * 0.48, y + 0.86, -0.08, Vector3(w * 0.45, 0.1, 0.16), trim)
			_box(sol, xf, 0, y + h - 0.12, -0.3, Vector3(w, 0.24, 0.6), trim)
		"tam":      # ô cửa lớn che mành trắng
			_box(fine, xf, 0, y + h * 0.5 - 0.1, -0.04, Vector3(w * 0.78, h * 0.76, 0.1), trim)
			kit.tag = 0.4
			_face(kit, xf, 0, y + h * 0.5 - 0.1, w * 0.7, h * 0.7, -0.11, Color(f.mau))
			kit.tag = 0.0
			_face(fine, xf, 0, y + h * 0.5 + 0.15, w * 0.66, h * 0.5, -0.13, Color(f.mau).lightened(0.12))
		"manh":      # mành tre, mành gỗ buông kín
			for k in 3:
				kit.tag = 0.6
				_face(kit, xf, (k - 1) * w * 0.31, y + h * 0.55 + 0.1, w * 0.3, h * 0.68, -0.05 - 0.02 * k, Color(f.mau).darkened(0.05 * (k % 2)))
				kit.tag = 0.0
			_box(fine, xf, 0, y + h * 0.9, -0.1, Vector3(w * 0.96, 0.12, 0.16), Color(f.mau).darkened(0.35))
		"long":      # tầng thượng quây lưới sắt, cây cảnh
			for k in int(w / 0.35) + 1:
				_box(near, xf, -w * 0.5 + k * 0.35, y + h * 0.5, -0.02, Vector3(0.03, h, 0.03), Color("#8b8f92"))
			for yy in [0.5, 1.2, 1.9]:
				_box(near, xf, 0, y + yy, -0.02, Vector3(w, 0.03, 0.03), Color("#8b8f92"))
			Houses._window(kit, xf, Vector2(0, y + 1.25), Vector2(minf(1.4, w * 0.6), 1.9), -0.03, 0, rng.randf(), 0.0)
	if f.has("tron"):      # lan can hoa sắt chữ thọ xanh
		_box(sol, xf, 0, y + 0.95, -0.35, Vector3(w * 0.96, 0.14, 0.75), Color("#c3c8c6"))
		_face(kit, xf, 0, y + 0.45, w * 0.94, 0.8, -0.1, Color("#22262b"))
		var m := 5
		for k in m:
			var uu := (k - (m - 1) * 0.5) * w * 0.185
			_disc(fine, xf, uu, y + 0.45, 0.27, -0.13, Color(f.tron))
			_disc(fine, xf, uu, y + 0.45, 0.19, -0.14, Color("#22262b"))
			_box(fine, xf, uu, y + 0.45, -0.15, Vector3(0.3, 0.05, 0.02), Color(f.tron))
			_box(fine, xf, uu, y + 0.45, -0.15, Vector3(0.05, 0.36, 0.02), Color(f.tron))
	if bal:
		_balcony(kit, sol, fine, near, xf, w, y, f, col, trim)
	var sau: float = f.get("sau", 0.25)
	if f.has("bang"):      # băng chữ ngang dưới cửa sổ
		_box(sol, xf, 0, y + 0.42, -sau * 0.5 - 0.15, Vector3(w * 0.92, 0.62, 0.06), Color(f.bang))
	for a: float in f.get("may", []):      # cục nóng điều hoà
		var u := (a - 0.5) * w
		_box(sol, xf, u, y + 0.62, -sau - 0.12 if bal else -0.24, Vector3(0.78, 0.55, 0.32), Color("#e3e2dc"))
		_disc(near, xf, u - 0.12, y + 0.62, 0.21, (-sau - 0.12 if bal else -0.24) - 0.17, Color("#8d9092"))
	if f.has("chao"):
		_disc(sol, xf, (f.chao - 0.5) * w, y + 0.6, 0.36, -0.45, Color("#d5d6d4"))
	for k in roundi(w * f.get("cay", 0.0) * 1.7):
		var u := rng.randf_range(-0.47, 0.47) * w
		var r := rng.randf_range(0.26, 0.5)
		_green(job, xf, u, y + (rng.randf_range(0.2, 0.95) if f.get("thong", 0) else 0.35 + r * 0.9), -sau * rng.randf_range(0.6, 1.15), r, rng, 1.7 if f.get("thong", 0) else 1.0)
		if rng.randf() < 0.5:
			near.cylinder(_q(xf, u, y + 0.1, -sau * 0.7), 0.16, 0.26, Color("#a65a3c"), 7)
	if f.get("giay", 0):      # giàn hoa giấy
		for k in 9:
			near.blob(_q(xf, rng.randf_range(-0.45, 0.45) * w, y + rng.randf_range(0.8, 1.3), -sau * rng.randf_range(0.8, 1.2)), rng.randf_range(0.1, 0.18), Color("#c23d78"))
	if f.has("den"):
		for s: float in [-0.32, 0.32]:
			sol.lantern(_q(xf, s * w, y + h - 0.75, -maxf(sau, 0.7) - 0.05), 0.24, Color(f.den))
	if f.has("van"):
		for k in 3:
			_box(near, xf, (k - 1) * w * 0.3, y + 0.55, -sau - 0.03, Vector3(0.4, 0.5, 0.02), Color(f.van))
	if f.get("co", 0):      # cờ đỏ sao vàng
		var c := _q(xf, -w * 0.3, y + 1.5, -1.6)
		sol.box(Transform3D(xf.basis * Basis(Vector3.BACK, 0.5), c), Vector3(1.0, 0.66, 0.04), Color("#da251d"))
		sol.blob(c - xf.basis.z * 0.03, 0.12, Color("#ffde00"))

static func _disc(kit: MeshKit, xf: Transform3D, u: float, y: float, r: float, z: float, col: Color) -> void:
	for k in 12:
		var a := TAU * k / 12.0
		var b := TAU * (k + 1) / 12.0
		var p := [_q(xf, u, y, z), _q(xf, u + cos(a) * r, y + sin(a) * r, z), _q(xf, u + cos(b) * r, y + sin(b) * r, z)]
		if (p[1] - p[0]).cross(p[2] - p[0]).dot(-xf.basis.z) > 0.0:
			kit.tri(p[0], p[1], p[2], col)
		else:
			kit.tri(p[0], p[2], p[1], col)

static func _column(kit: MeshKit, xf: Transform3D, u: float, y: float, h: float, z: float, col: Color) -> void:
	kit.cylinder(_q(xf, u, y, z), 0.12, h, col, 10)
	_box(kit, xf, u, y + 0.12, z, Vector3(0.34, 0.24, 0.34), col)
	_box(kit, xf, u, y + h - 0.08, z, Vector3(0.36, 0.16, 0.36), col)
	_box(kit, xf, u, y + h - 0.24, z, Vector3(0.29, 0.1, 0.29), col)

static func _pilasters(kit: MeshKit, xf: Transform3D, w: float, y: float, h: float, n: int, step: float, col: Color) -> void:
	for k in n + 1:
		var u := clampf((k - n * 0.5) * step, -w * 0.5 + 0.12, w * 0.5 - 0.12)
		_box(kit, xf, u, y + h * 0.46, -0.05, Vector3(0.2, h * 0.88, 0.12), col.lerp(Color.WHITE, 0.08))
		_box(kit, xf, u, y + h * 0.86, -0.08, Vector3(0.28, 0.12, 0.18), col)
	_box(kit, xf, 0, y + h - 0.35, -0.08, Vector3(w, 0.1, 0.18), col)

static func _balcony(kit: MeshKit, sol: MeshKit, fine: MeshKit, near: MeshKit, xf: Transform3D, w: float, y: float, f: Dictionary, col: Color, trim: Color) -> void:
	var dp: float = f.get("sau", 0.9)
	var bw := w * 0.96
	if dp > 0.3:
		_box(sol, xf, 0, y + 0.02, -dp * 0.5, Vector3(bw, 0.16, dp), trim.darkened(0.1))
		Houses._fade(kit, xf, Vector3(-bw * 0.5, y - 0.07, -0.05), Vector3(bw * 0.5, y - 0.07, -0.05), Vector3(0, -1.1, 0), 0.7)
	var kind: String = f.lan
	var rc: Color = {"sat": Color("#26302c"), "hoa": Color("#232629"), "trang": Color("#e6e3da"), "ngang": Color("#dfe0dc"), "go": Color("#3c3a36"), "tien": trim}[kind]
	var top := y + 0.98
	for run in [[0.0, bw, 0], [-bw * 0.5, dp, 1], [bw * 0.5, dp, 1]]:      # mặt trước, hai bên
		var ln: float = run[1]
		if run[2] == 1 and dp < 0.4:
			continue
		var bx := func(k: MeshKit, t: float, yy: float, s: Vector3) -> void:
			if run[2] == 0: _box(k, xf, t, yy, -dp, s, rc)
			else: _box(k, xf, run[0], yy, -dp * 0.5 + t, Vector3(s.z, s.y, s.x), rc)
		bx.call(sol, 0.0, top, Vector3(ln, 0.07, 0.07))
		if kind == "ngang":
			for k in 4:
				bx.call(fine, 0.0, y + 0.22 + k * 0.19, Vector3(ln, 0.045, 0.045))
			for k in 3:
				bx.call(fine, (k * 0.5 - 0.5) * ln, y + 0.5, Vector3(0.07, 0.95, 0.07))
			continue
		var gap: float = {"sat": 0.14, "hoa": 0.2, "trang": 0.17, "go": 0.5, "tien": 0.24}[kind]
		var n := maxi(2, int(ln / gap))
		for k in n + 1:
			var t := (float(k) / n - 0.5) * ln
			bx.call(near, t, y + 0.54, Vector3(0.12, 0.8, 0.12) if kind == "tien" else Vector3(0.03, 0.88, 0.03))
			if kind == "hoa" and k < n and k % 2 == 0:      # hoa sắt: ô vuông và thanh chéo
				bx.call(near, t + ln / n, y + 0.54, Vector3(ln / n, 0.03, 0.03))
				bx.call(near, t + ln / n, y + 0.75, Vector3(ln / n * 2.0, 0.03, 0.03))
				bx.call(near, t + ln / n, y + 0.33, Vector3(ln / n * 2.0, 0.03, 0.03))
			if kind == "go" and k < n and run[2] == 0:
				var m := t + ln / n * 0.5
				for s: float in [-1.0, 1.0]:
					near.box(xf * Transform3D(Basis(Vector3.BACK, s * 0.95), Vector3(-m, y + 0.54, -dp)), Vector3(ln / n * 1.35, 0.04, 0.04), rc)
		bx.call(fine, 0.0, y + 0.16, Vector3(ln, 0.05, 0.05))
		if fine.mid and run[2] == 0:
			_face(fine.mid, xf, 0, y + 0.55, ln, 0.75, -dp, rc.lerp(col.darkened(0.3), 0.5))

static func _roof(job: Dictionary, kit: MeshKit, sol: MeshKit, fine: MeshKit, near: MeshKit, xf0: Transform3D, w: float, y: float, d: Dictionary, col: Color, trim: Color, side: Color, rng: RandomNumberGenerator, z: float) -> void:
	var xf := xf0 * Transform3D(Basis(), Vector3(0, 0, z))
	var mc := Color(d.mc) if d.has("mc") else trim
	var dua: float = d.get("dua", 0.5)
	match d.mai:
		"ton":      # mái tôn dốc ra phố, đua qua mặt nhà
			sol.tag = 0.6
			_tarp(sol, xf, -w * 0.52, w * 0.52, y + 1.0, 3.2, y - 0.08, -dua, mc)
			sol.tag = 0.0
			_box(sol, xf, 0, y - 0.1, -dua, Vector3(w * 1.04, 0.1, 0.06), mc.darkened(0.25))
			for s: float in [-1.0, 1.0]:
				kit.tag = 0.2
				var p := [_q(xf, s * w * 0.5, y, 0), _q(xf, s * w * 0.5, y, 3.2), _q(xf, s * w * 0.5, y + 1.0, 3.2)]
				kit.tri(p[0], p[1], p[2], side)
				kit.tri(p[0], p[2], p[1], side)
				kit.tag = 0.0
			Houses._fade(kit, xf, Vector3(-w * 0.5, y, -0.03), Vector3(w * 0.5, y, -0.03), Vector3(0, -1.0, 0), 0.7)
		"ngoi":
			sol.tag = 0.8
			_tarp(sol, xf, -w * 0.51, w * 0.51, y + 2.0, 4.5, y - 0.1, -dua, mc)
			_tarp(sol, xf, -w * 0.51, w * 0.51, y + 2.0, 4.5, y - 0.1, 9.5, mc.darkened(0.08))
			sol.tag = 0.0
			for s: float in [-1.0, 1.0]:
				kit.tag = 0.2
				var p := [_q(xf, s * w * 0.5, y, 0), _q(xf, s * w * 0.5, y, 9.2), _q(xf, s * w * 0.5, y + 1.95, 4.5)]
				kit.tri(p[0], p[1], p[2], side)
				kit.tri(p[0], p[2], p[1], side)
				kit.tag = 0.0
			for k in int(w / 0.5):      # đầu rui đỡ mái đua
				_box(near, xf, (k + 0.5) * 0.5 - w * 0.5, y - 0.12, -dua * 0.5, Vector3(0.07, 0.1, dua), Color("#4a3226"))
			Houses._fade(kit, xf, Vector3(-w * 0.5, y, -0.03), Vector3(w * 0.5, y, -0.03), Vector3(0, -0.9, 0), 0.7)
		"via":
			_box(sol, xf, 0, y + 0.1, 0.6, Vector3(w + 0.3, 0.22, 2.6), mc)
		"soc":      # tường mái kiểu những năm ba mươi: sọc ngang, hai đầu bo tròn
			_box(sol, xf, 0, y + 0.05, -0.3, Vector3(w, 0.16, 0.7), mc)
			kit.tag = 0.2
			_box(kit, xf, 0, y + 0.85, 0.12, Vector3(w * 0.78, 1.7, 0.24), mc)
			kit.tag = 0.0
			for k in 4:
				_box(fine, xf, 0, y + 0.85 + k * 0.24, -0.05, Vector3(w * 0.78, 0.13, 0.14), mc.lightened(0.18))
			for s: float in [-1.0, 1.0]:
				for k in 3:
					sol.cylinder(_q(xf, s * w * 0.43, y + 0.2 + k * 0.42, -0.02), 0.36, 0.2, mc.lightened(0.1 * (k % 2)), 14)
				_box(kit, xf, s * w * 0.455, y + 0.6, 0.12, Vector3(w * 0.09, 1.2, 0.24), mc)
		"phap", "lancan", "go":
			var hh := 0.95 if d.mai != "go" else 0.6
			_box(sol, xf, 0, y + 0.04, -0.14, Vector3(w + 0.1, 0.18, 0.42), trim)
			_box(sol, xf, 0, y - 0.14, -0.07, Vector3(w, 0.12, 0.26), trim)
			if d.mai == "lancan":
				for k in int(w / 0.24):
					_box(fine, xf, (k + 0.5) * 0.24 - w * 0.5, y + 0.42, 0.0, Vector3(0.11, 0.55, 0.14), trim)
				for s: float in [-1.0, 0.0, 1.0]:
					_box(sol, xf, s * (w * 0.5 - 0.16), y + 0.5, 0.0, Vector3(0.32, 0.9, 0.24), mc)
				_box(sol, xf, 0, y + 0.76, 0.0, Vector3(w, 0.14, 0.28), trim)
				sol.tag = 0.6      # giàn tôn cũ trên sân thượng
				_tarp(sol, xf, -w * 0.45, w * 0.45, y + 2.5, 0.4, y + 2.1, 3.5, Color("#c2ab7a"))
				sol.tag = 0.0
				for s: float in [-0.43, 0.43]:
					_box(fine, xf, s * w, y + 1.3, 0.5, Vector3(0.05, 2.4, 0.05), Color("#6b6f70"))
			else:
				kit.tag = 0.2
				_box(kit, xf, 0, y + hh * 0.5, 0.1, Vector3(w, hh, 0.22), mc)
				kit.tag = 0.0
				_box(sol, xf, 0, y + hh, 0.06, Vector3(w + 0.06, 0.12, 0.36), trim)
				if d.mai == "phap":      # trụ mái, đầu hồi cong
					for k in 4:
						_box(sol, xf, (k / 3.0 - 0.5) * (w - 0.3), y + 0.62, 0.0, Vector3(0.3, 1.25, 0.3), trim)
						sol.blob(_q(xf, (k / 3.0 - 0.5) * (w - 0.3), y + 1.36, 0.0), 0.16, trim)
					_arc(kit, xf, 0, y + hh, 0.8, 0.5, 0.0, mc)
					_arc(fine, xf, 0, y + hh, 0.8, 0.5, -0.05, trim, 0.95)
		_:
			kit.tag = 0.2
			_box(kit, xf, 0, y + 0.45, 0.1, Vector3(w, 0.9, 0.2), col.darkened(0.05))
			kit.tag = 0.0
			_box(sol, xf, 0, y + 0.92, 0.08, Vector3(w + 0.04, 0.08, 0.32), trim)
			kit.cylinder(_q(xf, w * 0.15, y, 4.5), 0.6, 1.3, Color("#d0d3d6"), 9)
