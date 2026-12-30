class_name Houses
extends RefCounted
## Nhà ống Hà Nội dựng bằng khối: tầng trệt mở cửa hàng, biển hiệu, ban công,
## cục nóng điều hòa, bồn nước inox trên mái, mái ngói ở phố cổ.
## Hệ trục cục bộ: x dọc phố, y lên trên, z đi sâu vào trong (mặt tiền ở z = 0).

const FLOOR_H := 3.2
const GLASS := Color("#34414b")
const LIT := Color("#ffd49a")
const SHOP_IN := Color("#7a5434")
const SHUTTER := Color("#8e9296")
const RAIL_COLS := [Color("#2f4f3f"), Color("#f2f0ea"), Color("#3b3b3b"), Color("#7a2f2a")]
const SIGN_POOL := 28 # các ô đầu của bảng chữ là biển hiệu cửa hàng thường

static func build(kit: MeshKit, signs: MeshKit, xf: Transform3D, w: float, depth: float, dist: String,
		rng: RandomNumberGenerator, road_kind: int, pal: Array, fine: MeshKit, real := {}) -> void:
	## real: {floors, col, tiled} khi thân và mái đã dựng theo hình nền thật, ở đây chỉ còn mặt tiền.
	if dist == "donganh" and w > 13.0:
		_factory(kit, xf, w, depth, rng)
		return
	if dist == "caugiay" and w > 9.5:
		_tower(kit, signs, xf, w, depth, rng)
		return
	var sol := kit.low("solid")
	var near := fine.low("near")
	var floors := rng.randi_range(4, 6)
	match dist:
		"phoco": floors = rng.randi_range(2, 4)
		"thanhxuan": floors = rng.randi_range(4, 7)
		"caugiay": floors = rng.randi_range(4, 8)
		"tayho", "longbien": floors = rng.randi_range(3, 5)
		"donganh": floors = rng.randi_range(1, 3)
	if road_kind == CityMap.Kind.ALLEY:
		floors = max(2, floors - 1)
	floors = real.get("floors", floors)
	var H := floors * FLOOR_H + 0.4
	var col: Color = pal[rng.randi() % pal.size()]
	col = col.lerp(Color("#d9cdb4"), rng.randf_range(0.1, 0.45)).lightened(rng.randf_range(-0.08, 0.04))
	col = real.get("col", col)
	var ww := w - 0.04
	# thân nhà
	kit.tag = 0.2
	if real.is_empty():
		kit.box(xf * Transform3D(Basis(), Vector3(0, H * 0.5, depth * 0.5)), Vector3(ww, H, depth), col, 0.0, true, false, col.darkened(0.25))
	else:
		_face(kit, xf, Vector2(0, H * 0.5), Vector2(w, H), 0.0, col)
	var front := -0.03
	var trim := col.lerp(Color("#f4efe2"), 0.55)
	# hai mép nhà nổi gờ, gờ ngang phân tầng
	for sx in [-1.0, 1.0]:
		fine.box(xf * Transform3D(Basis(), Vector3(sx * (ww * 0.5 - 0.09), H * 0.5, -0.05)), Vector3(0.18, H, 0.1), col.darkened(0.06), 0.0, false)
		_fade(kit, xf, Vector3(sx * (ww * 0.5 - 0.18), 0.2, -0.014), Vector3(sx * (ww * 0.5 - 0.18), H, -0.014), Vector3(-sx * 0.55, 0, 0), 0.5)
	# bóng: chân tường, vỉa hè sát nhà, dưới biển hiệu và cửa cuốn
	_fade(kit, xf, Vector3(-ww * 0.5, 0.17, -0.04), Vector3(ww * 0.5, 0.17, -0.04), Vector3(0, 0.75, 0), 0.6)
	_fade(kit, xf, Vector3(-ww * 0.5, 0.178, -0.02), Vector3(ww * 0.5, 0.178, -0.02), Vector3(0, 0, -1.6), 0.72)
	_fade(kit, xf, Vector3(-ww * 0.5, 3.2, -0.06), Vector3(ww * 0.5, 3.2, -0.06), Vector3(0, -1.0, 0), 0.7)
	_fade(kit, xf, Vector3(-ww * 0.5, 4.12, -0.02), Vector3(ww * 0.5, 4.12, -0.02), Vector3(0, 0.4, 0), 0.35)
	# tầng trệt: cửa hàng mở, cửa cuốn kéo lên một nửa
	var shop_w := ww * 0.86
	var lit_shop := rng.randf() < 0.75
	if rng.randf() < 0.2:
		# nghỉ Tết sớm, kéo cửa cuốn
		kit.tag = 0.6
		_face(kit, xf, Vector2(0, 1.55), Vector2(shop_w, 3.0), front, [SHUTTER, Color("#5f7f8c"), Color("#7d8f6a")][rng.randi() % 3])
	else:
		kit.tag = 0.5
		_shop(kit, xf, shop_w, front, (rng.randi() % 4) * 0.25 + 0.12, 0.7 if lit_shop else 0.12)
		kit.tag = 0.6
		_face(kit, xf, Vector2(0, 2.95), Vector2(shop_w, 0.35), front - 0.01, SHUTTER)
	kit.tag = 0.0
	# bậc cửa, mái hiên bạt
	sol.box(xf * Transform3D(Basis(), Vector3(0, 0.1, -0.22)), Vector3(shop_w, 0.2, 0.44), Color("#a39c90"))
	if rng.randf() < 0.45:
		var bat: Color = [Color("#3f6b55"), Color("#46658c"), Color("#a34a3b"), Color("#b98a4a")][rng.randi() % 4]
		var y1 := 3.18
		sol.tag = 0.1
		var o1 := xf * Vector3(ww * 0.47, y1, -0.05)
		var o2 := xf * Vector3(-ww * 0.47, y1, -0.05)
		var o3 := xf * Vector3(-ww * 0.47, y1 - 0.42, -1.35)
		var o4 := xf * Vector3(ww * 0.47, y1 - 0.42, -1.35)
		sol.quad_to(o1, o2, o3, o4, Vector3.UP, bat)
		sol.quad_to(o1, o2, o3, o4, Vector3.DOWN, bat.darkened(0.35))
		sol.quad_to(o4, o3, o3 + Vector3.DOWN * 0.2, o4 + Vector3.DOWN * 0.2, -xf.basis.z, bat.lightened(0.15))
		sol.tag = 0.0
	# biển hiệu
	if road_kind != CityMap.Kind.ALLEY or rng.randf() < 0.3:
		if rng.randf() < 0.78:
			var idx := rng.randi() % SIGN_POOL
			if dist == "phoco" and rng.randf() < 0.4:
				idx = SignAtlas.index_of("ĐÈN LỒNG - HÀNG MÃ") if rng.randf() < 0.5 else SignAtlas.index_of("MỨT TẾT - BÁNH KẸO")
			_sign(signs, xf, Vector2(0, 3.65), Vector2(ww * 0.94, 0.85), -0.14, idx)
			# viền biển hiệu (khung sắt) trong lưới chính
			_face(kit, xf, Vector2(0, 3.65), Vector2(ww * 0.98, 0.95), -0.1, Color("#2c2c2c"))
		if rng.randf() < 0.18 and floors >= 3:
			# biển dọc treo bên mép nhà
			var idx2 := rng.randi() % SIGN_POOL
			var x := ww * 0.5 - 0.25
			var a := xf * Vector3(x, 4.6, -0.9)
			var b := xf * Vector3(x, 4.6, -0.1)
			var c := xf * Vector3(x, 7.6, -0.1)
			var d := xf * Vector3(x, 7.6, -0.9)
			signs.quad_uv(a, b, c, d, SignAtlas.uv_for(idx2), Color(1, 1, 1, 1))
			signs.quad_uv(b, a, d, c, SignAtlas.uv_for(idx2), Color(1, 1, 1, 1))
	# các tầng trên
	var nwin := 1 if ww < 4.6 else 2
	var shut := rng.randf() < (0.7 if dist == "phoco" else 0.22) and ww * (0.55 if nwin == 1 else 0.32) < ww * 0.5 - 0.7
	var win_kind := rng.randi() % 4 if not shut else 1      # khung nhôm, gỗ sơn, chớp gỗ đóng, sắt sơn trắng
	var shut_col: Color = [Color("#4f7a66"), Color("#6b8a7a"), Color("#8a5a3c"), Color("#587a92")][rng.randi() % 4]
	for f in range(1, floors):
		var y0 := f * FLOOR_H + 0.4
		var balcony := rng.randf() < (0.55 if dist != "phoco" else 0.35)
		var rail: Color = RAIL_COLS[rng.randi() % RAIL_COLS.size()]
		for k in nwin:
			var cx := 0.0 if nwin == 1 else (-ww * 0.22 if k == 0 else ww * 0.22)
			var wwid := ww * (0.55 if nwin == 1 else 0.32)
			var lit := rng.randf() < 0.55
			kit.tag = 1.3
			_window(kit, xf, Vector2(cx, y0 + 1.5), Vector2(wwid, 1.9), front, win_kind, rng.randf(), 0.8 if lit else 0.0)
			kit.tag = 0.0
			# ô văng che mưa và bệ cửa
			fine.box(xf * Transform3D(Basis(), Vector3(cx, y0 + 2.66, -0.2)), Vector3(wwid + 0.4, 0.08, 0.42), col.darkened(0.18))
			if not balcony:
				fine.box(xf * Transform3D(Basis(), Vector3(cx, y0 + 0.44, -0.08)), Vector3(wwid + 0.3, 0.08, 0.2), col.darkened(0.12))
				if rng.randf() < 0.4:      # chuồng cọp
					for b in 5:
						near.box(xf * Transform3D(Basis(), Vector3(cx + (b - 2) * wwid * 0.24, y0 + 1.5, -0.34)), Vector3(0.03, 1.9, 0.03), Color("#8b8f92"))
					for yy in [0.55, 1.5, 2.45]:
						near.box(xf * Transform3D(Basis(), Vector3(cx, y0 + yy, -0.34)), Vector3(wwid, 0.03, 0.03), Color("#8b8f92"))
			# khung cửa
			_face(kit, xf, Vector2(cx, y0 + 1.5), Vector2(wwid + 0.3, 2.2), front + 0.01, trim)
			_fade(kit, xf, Vector3(cx - wwid * 0.5 - 0.2, y0 + 2.62, -0.036), Vector3(cx + wwid * 0.5 + 0.2, y0 + 2.62, -0.036), Vector3(0, -0.85, 0), 0.75)
			for sx in [-1.0, 1.0]:        # má cửa dày, cánh cửa chớp mở
				fine.box(xf * Transform3D(Basis(), Vector3(cx + sx * (wwid * 0.5 + 0.06), y0 + 1.5, -0.08)), Vector3(0.1, 2.1, 0.12), trim)
				if shut:
					fine.tag = 0.6
					fine.box(xf * Transform3D(Basis(), Vector3(cx + sx * (wwid * 0.5 + 0.38), y0 + 1.5, -0.06)), Vector3(0.52, 1.9, 0.05), shut_col)
					fine.tag = 0.0
		if f > 1:
			fine.box(xf * Transform3D(Basis(), Vector3(0, y0 - 0.1, -0.07)), Vector3(ww, 0.14, 0.16), trim, 0.0, true, true)
		if balcony:
			_fade(kit, xf, Vector3(-ww * 0.46, y0 - 0.04, -0.045), Vector3(ww * 0.46, y0 - 0.04, -0.045), Vector3(0, -1.3, 0), 0.8)
			_fade(kit, xf, Vector3(-ww * 0.46, y0 + 0.14, -0.045), Vector3(ww * 0.46, y0 + 0.14, -0.045), Vector3(0, 0.9, 0), 0.6)
			sol.box(xf * Transform3D(Basis(), Vector3(0, y0 + 0.05, -0.55)), Vector3(ww * 0.92, 0.16, 1.1), trim, 0.0, true, true)
			if rng.randf() < 0.55:         # lan can song sắt
				var nb := int(ww / 0.3)
				for b in nb:
					near.box(xf * Transform3D(Basis(), Vector3((float(b) / (nb - 1) - 0.5) * ww * 0.9, y0 + 0.52, -1.08)), Vector3(0.035, 0.84, 0.035), rail, 0.0, false)
				if fine.mid:      # xa thì cả hàng song là một dải mờ
					_face(fine.mid, xf, Vector2(0, y0 + 0.55), Vector2(ww * 0.92, 0.78), -1.08, rail.lerp(col.darkened(0.45), 0.55))
				fine.box(xf * Transform3D(Basis(), Vector3(0, y0 + 0.97, -1.08)), Vector3(ww * 0.92, 0.07, 0.07), rail)
			else:
				sol.box(xf * Transform3D(Basis(), Vector3(0, y0 + 0.55, -1.08)), Vector3(ww * 0.92, 0.9, 0.05), rail, 0.0, true)
			if rng.randf() < 0.45:
				near.tag = 0.9
				near.blob(xf * Vector3(rng.randf_range(-ww * 0.35, ww * 0.35), y0 + 1.2, -0.9), 0.35, Color("#4f8a3a"))
				near.tag = 0.0
			if rng.randf() < 0.18:
				# cờ đỏ sao vàng treo ngày Tết
				var pole_a := xf * Vector3(-ww * 0.4, y0 + 1.0, -1.1)
				sol.boxp(pole_a + Vector3.UP * 0.7, Vector3(0.05, 1.6, 0.05), Color("#b8b8b8"))
				var flag_c := xf * Vector3(-ww * 0.4 + 0.55, y0 + 2.0, -1.15)
				sol.box(Transform3D(xf.basis, flag_c), Vector3(1.0, 0.66, 0.04), Color("#da251d"))
				sol.blob(flag_c + xf.basis.z * -0.04, 0.13, Color("#ffde00"))
		if rng.randf() < 0.3:
			sol.box(xf * Transform3D(Basis(), Vector3(ww * 0.32, y0 + 2.6, -0.3)), Vector3(0.8, 0.55, 0.3), Color("#e6e6e2"))
	# mái
	if real.get("tiled", false):
		return
	if not real.is_empty():
		depth = 0.0
	elif dist == "phoco" and rng.randf() < 0.7:
		kit.tag = 0.8
		_fade(kit, xf, Vector3(-ww * 0.5, H, -0.03), Vector3(ww * 0.5, H, -0.03), Vector3(0, -1.0, 0), 0.7)
		kit.prism_roof(xf * Transform3D(Basis(), Vector3(0, H, depth * 0.5)), Vector3(ww + 0.3, 2.2, depth + 0.4), Color("#a8553a"))
		kit.tag = 0.0
		return
	# tường mái thấp
	kit.box(xf * Transform3D(Basis(), Vector3(0, H + 0.45, 0.1)), Vector3(ww, 0.9, 0.2), col.darkened(0.05))
	kit.box(xf * Transform3D(Basis(), Vector3(0, H + 0.02, -0.12)), Vector3(ww + 0.04, 0.16, 0.34), trim, 0.0, true, true)
	kit.box(xf * Transform3D(Basis(), Vector3(0, H + 0.94, 0.08)), Vector3(ww + 0.04, 0.08, 0.32), trim, 0.0, true, true)
	_fade(kit, xf, Vector3(-ww * 0.5, H - 0.06, -0.03), Vector3(ww * 0.5, H - 0.06, -0.03), Vector3(0, -0.7, 0), 0.6)
	if depth > 0.0 and rng.randf() < 0.65:
		kit.cylinder(xf * Vector3(rng.randf_range(-ww * 0.25, ww * 0.25), H, depth * 0.6), 0.6, 1.3, Color("#d0d3d6"), 7)
	if depth > 0.0 and rng.randf() < 0.3:
		kit.box(xf * Transform3D(Basis(), Vector3(-ww * 0.2, H + 1.4, depth * 0.3)), Vector3(ww * 0.5, 2.8, depth * 0.3), col.darkened(0.08))
	if rng.randf() < 0.25:
		kit.boxp(xf * Vector3(ww * 0.3, H + 1.5, depth * 0.4), Vector3(0.05, 3.0, 0.05), Color("#777777"))

static func _fade(kit: MeshKit, xf: Transform3D, a: Vector3, b: Vector3, off: Vector3, k: float) -> void:
	## Dải bóng mềm: đậm ở cạnh a-b, tan dần theo hướng off.
	kit.fade(xf * a, xf * b, xf * (b + off), xf * (a + off), k * 0.8)

static func _window(kit: MeshKit, xf: Transform3D, c: Vector2, s: Vector2, z: float, kind: int, rnd: float, glow: float) -> void:
	## Cửa sổ: R là kiểu khung, G và B là chỗ trên cửa (0..1), A là bề rộng (chục mét); UV.y là đèn.
	var u := Vector2(1.3 + (2.0 if glow > 0.0 else 0.0), glow)
	var nn := -xf.basis.z.normalized()
	for i in [0, 2, 1, 0, 3, 2]:
		var x := 0.0 if i in [0, 3] else 1.0
		var y := 0.0 if i < 2 else 1.0
		kit.v.append(xf * Vector3(c.x + s.x * (0.5 - x), c.y + s.y * (y - 0.5), z))
		kit.n.append(nn)
		kit.c.append(Color((kind + 0.1 + rnd * 0.8) * 0.25, x, y, s.x * 0.1))
		kit.uv.append(u)

static func _shop(kit: MeshKit, xf: Transform3D, w: float, z: float, kind: float, glow: float) -> void:
	## Cửa hàng có chiều sâu: G là vị trí ngang (0..1), B là bề rộng (chục mét), A là độ cao.
	var u := Vector2(2.5, glow)
	var nn := -xf.basis.z.normalized()
	var p := [Vector3(w * 0.5, 0.1, z), Vector3(-w * 0.5, 0.1, z), Vector3(-w * 0.5, 2.8, z), Vector3(w * 0.5, 2.8, z)]
	for i in [0, 2, 1, 0, 3, 2]:
		kit.v.append(xf * (p[i] as Vector3))
		kit.n.append(nn)
		kit.c.append(Color(kind, 0.0 if i in [0, 3] else 1.0, w * 0.1, 0.0 if i < 2 else 1.0))
		kit.uv.append(u)

static func _face(kit: MeshKit, xf: Transform3D, c: Vector2, s: Vector2, z: float, col: Color, glow: float = 0.0) -> void:
	## Mặt phẳng trên mặt tiền, nhìn ra phía đường (-z cục bộ).
	var a := xf * Vector3(c.x + s.x * 0.5, c.y - s.y * 0.5, z)
	var b := xf * Vector3(c.x - s.x * 0.5, c.y - s.y * 0.5, z)
	var cc := xf * Vector3(c.x - s.x * 0.5, c.y + s.y * 0.5, z)
	var d := xf * Vector3(c.x + s.x * 0.5, c.y + s.y * 0.5, z)
	kit.quad_to(a, b, cc, d, -xf.basis.z, col, glow)

static func _sign(signs: MeshKit, xf: Transform3D, c: Vector2, s: Vector2, z: float, idx: int) -> void:
	var a := xf * Vector3(c.x + s.x * 0.5, c.y - s.y * 0.5, z)
	var b := xf * Vector3(c.x - s.x * 0.5, c.y - s.y * 0.5, z)
	var cc := xf * Vector3(c.x - s.x * 0.5, c.y + s.y * 0.5, z)
	var d := xf * Vector3(c.x + s.x * 0.5, c.y + s.y * 0.5, z)
	signs.quad_uv(a, b, cc, d, SignAtlas.uv_for(idx), Color(1, 1, 1, 1))

static func big_sign(signs: MeshKit, kit: MeshKit, xf: Transform3D, text: String, y: float, width: float, z: float = -0.3) -> void:
	_face(kit, xf, Vector2(0, y), Vector2(width + 0.3, width * 0.25 + 0.3), z + 0.05, Color("#2c2c2c"))
	_sign(signs, xf, Vector2(0, y), Vector2(width, width * 0.25), z, SignAtlas.index_of(text))

static func _factory(kit: MeshKit, xf: Transform3D, w: float, depth: float, rng: RandomNumberGenerator) -> void:
	var H := rng.randf_range(6.0, 9.0)
	var wall := Color("#d8d4cb")
	kit.tag = 0.2
	kit.box(xf * Transform3D(Basis(), Vector3(0, H * 0.5, depth * 0.5 + 4.0)), Vector3(w - 1.0, H, depth + 6.0), wall)
	kit.tag = 0.6
	var roof_xf := xf * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0, H, depth * 0.5 + 4.0))
	kit.prism_roof(roof_xf, Vector3(depth + 6.5, 1.8, w - 0.6), Color("#5c8fb5"))
	_face(kit, xf, Vector2(0, 2.0), Vector2(w * 0.4, 4.0), 3.95, Color("#6d7278"))
	kit.tag = 0.2
	# tường rào và cổng
	kit.box(xf * Transform3D(Basis(), Vector3(-w * 0.3, 1.0, 0.3)), Vector3(w * 0.38, 2.0, 0.2), Color("#c9c3b5"))
	kit.box(xf * Transform3D(Basis(), Vector3(w * 0.3, 1.0, 0.3)), Vector3(w * 0.38, 2.0, 0.2), Color("#c9c3b5"))
	kit.tag = 0.0

static func _tower(kit: MeshKit, signs: MeshKit, xf: Transform3D, w: float, depth: float, rng: RandomNumberGenerator) -> void:
	var floors := rng.randi_range(12, 24)
	var H := floors * 3.4 + 0.6
	var body: Color = [Color("#cfd2cf"), Color("#d9cfbd"), Color("#b9c2c6"), Color("#c9b8a4")][rng.randi() % 4]
	var d := max(depth, 18.0)
	kit.tag = 0.3
	kit.box(xf * Transform3D(Basis(), Vector3(0, H * 0.5, d * 0.5 + 2.0)), Vector3(w, H, d), body)
	# dải kính từng tầng, ba tầng dưới là khối đế có cửa hàng
	for f in range(2, floors):
		var y := f * 3.4 + 1.9
		var n := maxi(2, int(w / 4.0))
		kit.tag = 1.3
		for k in n:
			_window(kit, xf, Vector2((k + 0.5) / n * w - w * 0.5, y), Vector2(w / n - 0.5, 1.9), 1.96, 0, rng.randf(), 0.7 if rng.randf() < 0.4 else 0.0)
	kit.tag = 0.0
	var sol := kit.low("solid")
	var m := maxi(2, int(w / 4.2))
	var sw := w / m
	for k in m:
		var x := (k + 0.5) * sw - w * 0.5
		var at := xf * Transform3D(Basis(), Vector3(x, 0, 0))
		_shop(kit, at, sw - 0.6, 1.95, (rng.randi() % 4) * 0.25 + 0.12, 0.7 if rng.randf() < 0.8 else 0.12)
		_fade(kit, at, Vector3(-sw * 0.5, 3.3, 1.94), Vector3(sw * 0.5, 3.3, 1.94), Vector3(0, -1.2, 0), 0.7)
		_sign(signs, at, Vector2(0, 3.75), Vector2(sw - 0.7, 0.8), 1.86, rng.randi() % SIGN_POOL)
	_fade(kit, xf, Vector3(-w * 0.5, 0.178, 1.98), Vector3(w * 0.5, 0.178, 1.98), Vector3(0, 0, -1.8), 0.72)
	kit.box(xf * Transform3D(Basis(), Vector3(0, 0.09, 0.95)), Vector3(w, 0.18, 2.0), Color("#a7a196"))
	sol.box(xf * Transform3D(Basis(), Vector3(0, 4.55, 1.1)), Vector3(w * 0.98, 0.28, 2.2), body.lightened(0.15), 0.0, true, true)
	kit.box(xf * Transform3D(Basis(), Vector3(0, 6.75, 1.9)), Vector3(w, 0.3, 0.3), body.lightened(0.15), 0.0, true, true)
