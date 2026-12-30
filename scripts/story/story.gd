extends Node
## Lớp nội dung: tạo cuốc xe (khách chính theo lịch, khách vãng lai), thay chỗ trống trong câu,
## điều kiện cốt truyện, tin nhắn, lời mời, cảnh phòng trọ và phần kết.
## Dữ liệu truyện nằm ở các tệp content_*.gd.

signal crisis_support
signal story_event(name: String, data: Dictionary)

var map: CityMap
var rng := RandomNumberGenerator.new()
var _guest_n := 0

const GUEST_NAMES_M := ["anh Tuấn", "anh Hải", "chú Bình", "anh Dũng", "cậu Phong", "bác Tư", "anh Quang", "chú Lâm", "anh Việt", "cậu Nam"]
const GUEST_NAMES_F := ["chị Thu", "cô Hoa", "chị Lan", "em Trang", "chị Ngọc", "bà Sáu", "chị Hằng", "em Vy", "cô Liên", "chị Thảo"]
const SHIRTS := [Color("#c0392b"), Color("#2c6fbb"), Color("#f1c40f"), Color("#e67e22"), Color("#7f8c8d"), Color("#16a085"), Color("#8e44ad"), Color("#ecf0f1"), Color("#34495e"), Color("#d35400")]

var _chars := {}
var _encounters: Array = []
var _guests: Array = []

func _ready() -> void:
	rng.randomize()
	_chars = Content.CHARS.duplicate()
	_chars.merge(ContentWeek.CHARS)
	_chars.merge(ContentDeep.CHARS)
	_chars.merge(ContentMore.CHARS)
	_encounters = Content.ENCOUNTERS + ContentWeek.ENCOUNTERS + ContentDeep.ENCOUNTERS + ContentMore.ENCOUNTERS + ContentLink.ENCOUNTERS
	_guests = Content.GUESTS + ContentWeek.GUESTS + ContentWild.GUESTS

func chars() -> Dictionary:
	return _chars

func encounters() -> Array:
	return _encounters

func guests() -> Array:
	return _guests

func encounter(id: String) -> Dictionary:
	for e in _encounters:
		if e.id == id:
			return e
	return {}

func fill(t: String) -> String:
	if not t.contains("{"):
		return t
	return t.replace("{ten}", Game.s.get("name", "Tùng")).replace("{me}", Game.s.get("mom", "mẹ")).replace("{bo}", Game.s.get("dad", "bố")).replace("{Me}", Game.s.get("mom", "mẹ").capitalize()).replace("{Bo}", Game.s.get("dad", "bố").capitalize()).replace("{xaque}", "Anh cũng người Cao Bằng đây." if home_name() == "Cao Bằng" else "Anh ở {que}, cũng xa nhà như em.") \
		.replace("{noitet}", "nồi bánh tét" if Hometowns.region(home_name()) == 2 else "nồi nước lá mùi già").replace("{que}", home_name())

func fill_list(a: Array) -> Array:
	return a.map(func(x): return fill(x))

func home_name() -> String:
	return Hometowns.resolve(Game.s.get("home", ""))

func cond(expr: String) -> bool:
	## Dùng chung với RideDirector cho điều kiện không gắn với cuốc xe.
	var rd := RideDirector.new()
	rd.ride = {}
	var r := rd.cond(expr)
	rd.free()
	return r

# ------------------------------------------------------------------ cuốc xe
func _curb(p: Vector3) -> Vector3:
	return map.curb_point(p).road

func _pos_of(where) -> Vector3:
	if where is String and CityMap.LANDMARKS.has(where):
		return map.curb_of(where).road
	if where is Vector2:
		return _curb(Vector3(where.x, 0, where.y))
	return Vector3.ZERO

func _label_of(where, fallback: String = "") -> String:
	if where is String and CityMap.LANDMARKS.has(where):
		return CityMap.LANDMARKS[where].name
	if fallback != "":
		return fallback
	if where is Vector2:
		var ne := map.nearest_edge(Vector3(where.x, 0, where.y), false)
		if ne.edge >= 0:
			return map.edges[ne.edge].name
	return "điểm hẹn"

func fare_for(a: Vector3, b: Vector3) -> int:
	var d := a.distance_to(b) * 1.3
	if not CityMap.real.is_empty():      # phố thật nhiều đường một chiều, phải vòng: tính theo quãng đường đi thật
		d = maxf(d, map.route_len(a, b))
	var vkm := d * 2.2 / 1000.0
	return int(round((12000.0 + vkm * 10500.0) * Game.surge() / 1000.0)) * 1000

func available_encounters() -> Array:
	var out: Array = []
	if Game.s.get("free", false):
		return out
	for e in _encounters:
		if Game.flag("done_" + e.id):
			continue
		var w: Dictionary = e.get("when", {})
		if w.has("days") and not (Game.s.day in w.days):
			continue
		if w.has("phases") and not (Game.s.phase in w.phases):
			continue
		var ok := true
		for c in w.get("req", []):
			if not cond(c):
				ok = false
				break
		if ok:
			out.append(e)
	# cuốc sắp hết hạn (ngày cuối của khung) lên trước
	out.sort_custom(func(a, b): return _last_day(a) < _last_day(b))
	return out

func _last_day(e: Dictionary) -> int:
	var d: Array = e.get("when", {}).get("days", [7])
	return int(d.max())

func make_offers(from: Vector3, n: int = 3) -> Array:
	var offers: Array = []
	while offers.size() < n:
		var o := next_offer(from, offers)
		if o.is_empty():
			break
		offers.append(o)
	return offers

func next_offer(from: Vector3, have: Array) -> Dictionary:
	## Cuốc kế tiếp, khi trên bảng đã có những cuốc `have`: khách cốt truyện trước, rồi việc chở hàng, rồi khách vãng lai.
	var lock := WildDirector.locked()
	if have.filter(func(o): return o.get("story", false)).size() < 2:
		for e in available_encounters():
			if lock and not Game.s.regulars.has(e.char):      # bị khóa: chỉ khách quen gọi thẳng
				continue
			if not have.any(func(o): return o.char == e.char):
				return _offer_from_encounter(e)
	var kinds := have.map(func(o): return o.get("archetype", ""))
	if lock or (Game.s.money < 60000 and not have.any(func(o): return o.get("cargo", false))):
		var jobs: Array = ContentWild.JOBS.filter(func(a): return not a.id in kinds)
		return {} if jobs.is_empty() else make_from(jobs[rng.randi() % jobs.size()], from)
	var g := make_guest(from)
	for i in 4:
		if not (g.archetype in kinds or have.any(func(o): return o.name == g.name)):
			break
		g = make_guest(from)
	return g

func _offer_from_encounter(e: Dictionary) -> Dictionary:
	var ch: Dictionary = _chars.get(e.char, {})
	var o := {
		"id": e.id, "char": e.char, "name": ch.get("name", "Khách"), "shirt": ch.get("shirt", Color("#c0392b")),
		"hat": ch.get("hat", "helmet"), "older": ch.get("older", false),
		"weights": e.get("weights", ch.get("weights", {})), "talk_pref": e.get("talk_pref", ch.get("talk_pref", 0.0)),
		"suggest": e.get("suggest", ch.get("suggest", [])), "free_ride": e.get("free_ride", false),
		"beats": e.beats, "comments": e.get("comments", ch.get("comments", {})), "clues": e.get("clues", []),
		"after": e.get("after", {}), "big_tip": e.get("big_tip", 0), "message": fill(e.get("message", "")),
		"deflect": ch.get("deflect", []), "slack": e.get("slack", 1.45),
		"line_bump": ch.get("line_bump", "Ối! Đi chậm thôi em, xóc quá."), "line_lock": ch.get("line_lock", "Để qua đoạn này đã em."),
		"line_harass": ch.get("line_harass", "Thôi, cho tôi xuống đây."),
		"line_red": ch.get("line_red", "Ơ, đèn đỏ mà…"), "line_crash": ch.get("line_crash", "Trời ơi! Cẩn thận chứ!"), "outcomes": e.get("outcomes", ["none", "tip_small", "talk_more", "go_quiet"]),
	}
	var fr: Array = ch.get("free", []).duplicate()
	fr.append_array(e.get("free", []))
	o["free_rules"] = fr
	o.pickup_pos = _pos_of(e.pickup)
	o.pickup_label = _label_of(e.pickup, e.get("pickup_label", ""))
	o.drop_pos = _pos_of(e.drop)
	o.drop_label = _label_of(e.drop, e.get("drop_label", ""))
	o.fare = 0 if e.get("free_ride", false) else int(fare_for(o.pickup_pos, o.drop_pos) * e.get("fare_mult", 1.0))
	o.story = true
	o.direct = Game.s.regulars.has(e.char) and e.get("direct_if_regular", true)
	o.after = e.get("after", {}).duplicate()
	if not o.after.has("flag"):
		o.after.flag = []
	var fl = o.after.flag
	if fl is String:
		fl = [fl]
	fl = fl.duplicate()
	fl.append("done_" + e.id)
	o.after.flag = fl
	return o

func make_guest(from: Vector3) -> Dictionary:
	var lv := WildDirector.level()
	var hot := lv > 0 and rng.randf() < 0.35      # đang nổi tiếng thì có người tìm đến vì clip
	var pool: Array = _guests.filter(func(a): return (a.has("wild") and int(a.wild) <= lv) if hot else not a.has("wild"))
	var arch: Dictionary = pool[rng.randi() % pool.size()]
	for i in 6:
		var a: Dictionary = pool[rng.randi() % pool.size()]
		var h: float = fmod(Game.s.clock / 60.0, 24.0)
		if a.get("hours", [0, 24])[0] <= h and h <= a.get("hours", [0, 24])[1]:
			arch = a
			break
	return make_from(arch, from)

func make_from(arch: Dictionary, from: Vector3, at = null) -> Dictionary:
	## Dựng một cuốc từ một kiểu khách (hoặc một chuyến hàng). at: đón ngay tại chỗ.
	_guest_n += 1
	var female: bool = arch.get("female", rng.randf() < 0.5)
	var names: Array = (GUEST_NAMES_F if female else GUEST_NAMES_M).duplicate()
	var age: String = arch.get("age", "")
	var pre: Array = {"young": ["em", "cậu"], "adult": ["anh", "chị"], "old": ["bác", "bà", "cô", "chú"]}.get(age, [])
	if not pre.is_empty():
		names = names.filter(func(n): return n.split(" ")[0] in pre)
		if names.is_empty():
			names = ["em Hà"] if female else ["cậu Minh"]
	var name: String = arch.get("name", names[rng.randi() % names.size()])
	# điểm đón gần, điểm trả theo kiểu khách
	var pk: Vector3 = at if at != null else _random_curb_near(from, 120.0, 520.0 * CityMap.reach())
	var drop: Vector3
	var drop_label := ""
	if arch.has("drops"):
		var id: String = arch.drops[rng.randi() % arch.drops.size()]
		drop = _pos_of(id)
		drop_label = CityMap.LANDMARKS[id].name
	else:
		drop = _random_curb_near(pk, 500.0 * CityMap.reach(), 1300.0 * CityMap.reach())
		var ne := map.nearest_edge(drop, false)
		drop_label = map.edges[ne.edge].name if ne.edge >= 0 else "điểm trả"
	var pne := map.nearest_edge(pk, false)
	var beats: Array = arch.beats.duplicate(true)
	return {
		"id": "guest_%d" % _guest_n, "char": "guest", "cargo": arch.get("cargo", false), "direct": arch.get("cargo", false), "wild": arch.get("wild", 0), "female": female, "archetype": arch.id, "name": name,
		"shirt": SHIRTS[rng.randi() % SHIRTS.size()], "hat": arch.get("hat", "helmet"), "older": arch.get("older", false),
		"weights": arch.get("weights", {}), "talk_pref": arch.get("talk_pref", 0.0), "suggest": arch.get("suggest", []),
		"beats": beats, "comments": arch.get("comments", {}), "clues": [], "after": arch.get("after", {}),
		"free_rules": arch.get("free", []), "deflect": arch.get("deflect", []), "big_tip": arch.get("big_tip", 0),
		"message": "“%s”" % fill(arch.messages[rng.randi() % arch.messages.size()]),
		"pickup_pos": pk, "pickup_label": map.edges[pne.edge].name if pne.edge >= 0 else "điểm đón",
		"drop_pos": drop, "drop_label": drop_label,
		"fare": int(fare_for(pk, drop) * arch.get("fare_mult", 1.0)),
		"line_bump": arch.get("line_bump", "Ối, xóc quá!"), "line_red": arch.get("line_red", "Ơ, đèn đỏ mà…"), "line_crash": arch.get("line_crash", "Trời ơi! Cẩn thận chứ!"), "slack": arch.get("slack", 1.5),
		"outcomes": ["none", "tip_small", "talk_more", "go_quiet"],
	}

func _random_curb_near(p: Vector3, rmin: float, rmax: float) -> Vector3:
	for i in 20:
		var a := rng.randf() * TAU
		var d := rng.randf_range(rmin, rmax)
		var q := p + Vector3(cos(a) * d, 0, sin(a) * d)
		var ne := map.nearest_edge(q, false)
		if ne.edge >= 0 and map.edges[ne.edge].kind != CityMap.Kind.BRIDGE and ne.dist < 60.0:
			return _curb(ne.point)
	# ở rìa bản đồ, bốc mãi không trúng: lấy con đường có khoảng cách sát khoảng cần nhất, không lấy ngay chỗ đang đứng
	var best := Vector3.ZERO
	var bd := 1e9
	for e in map.edges:
		if e.hidden or e.kind == CityMap.Kind.BRIDGE:
			continue
		var c: Vector3 = (map.nodes[e.a] + map.nodes[e.b]) * 0.5
		var d := c.distance_to(p)
		var off := absf(d - clampf(d, rmin, rmax)) + rng.randf() * 40.0
		if off < bd:
			bd = off
			best = c
	return _curb(best)

# ------------------------------------------------------------------ chat
const CALL := {"hung": "bác", "linh": "em", "lua": "bà", "viet": "anh", "hanh": "chị", "mai": "cô", "thang": "bác", "bao": "anh", "quan": "anh", "van": "chị",
	"quyet": "anh", "lap": "ông", "nguyet": "cô", "thu_dau": "chị", "medat": "bác", "khoa": "em"}

func greeting(ride: Dictionary) -> String:
	## Câu hỏi han đầu tiên, xưng hô đúng với người ngồi sau. "" là không cần (bạn thân, khách Tây).
	var who: String = CALL.get(ride.get("char", ""), "")
	if ride.get("char", "") == "guest":
		who = str(ride.name).split(" ")[0].to_lower()
	if who in ["em", "cậu"]:
		return "Em ngồi vững chưa?"
	return "%s ngồi vững chưa ạ?" % who.capitalize() if who in ["anh", "chị", "cô", "chú", "bác", "bà", "ông"] else ""

func generic_free() -> Array:
	return Content.GENERIC_FREE

func secrets_allowed(ride: Dictionary) -> Array:
	## Bí mật nhân vật được phép nói trong lượt này (theo cờ đã mở).
	var out: Array = []
	var ch: Dictionary = _chars.get(ride.get("char", ""), {})
	for sct in ch.get("secrets", []):
		if cond(sct.when):
			out.append(sct.id)
	return out

func on_ride_effect(name: String, ride: Dictionary) -> void:
	story_event.emit(name, ride)
