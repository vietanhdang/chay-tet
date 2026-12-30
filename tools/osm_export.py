#!/usr/bin/env python3
"""Xuất nền bản đồ Hà Nội thật từ OpenStreetMap sang tệp JSON của game.

Bước 1, tải dữ liệu thô về build/osm/raw (chạy lại thì chỉ tải phần còn thiếu):
    python -I tools/osm_export.py fetch
Bước 2, đổi sang tọa độ mét của game (X hướng đông, Z hướng nam, đơn vị mét):
    python -I tools/osm_export.py convert
Muốn vẽ thêm ảnh để xem trước thì thêm --preview (cần Pillow):
    python -I tools/osm_export.py convert --preview build/osm/xem.png

Dữ liệu: © OpenStreetMap contributors, giấy phép ODbL 1.0. Tệp xuất ra cũng là
dữ liệu phái sinh của OpenStreetMap nên game phải ghi công OpenStreetMap.
Không cần thư viện ngoài, trừ Pillow khi vẽ ảnh xem trước.
"""
import json, math, os, re, sys, time, urllib.error, urllib.parse, urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, ".."))
RAW = os.path.join(ROOT, "build", "osm", "raw")
OUT = os.path.join(ROOT, "assets", "map", "hanoi.json")
FONT = os.path.join(ROOT, "assets", "fonts", "BeVietnamPro-SemiBold.ttf")
CITY_MAP = os.path.join(ROOT, "scripts", "world", "city_map.gd")

API = "https://overpass-api.de/api/interpreter"
UA = "osm-map-export/1.0"
SOURCE = "© OpenStreetMap contributors (ODbL 1.0), tải qua overpass-api.de"

# nam, tây, bắc, đông: phủ hết mọi mốc của bản đồ hiện tại,
# từ khu công nghiệp Đông Anh ở bắc đến bến xe Giáp Bát ở nam.
BBOX = (20.955, 105.760, 21.170, 105.895)
PAD = 0.004                      # lấy dư ra ngoài mép để đường sát mép không bị đứt ngay
R = 6371008.8

# Chỉ các loại đường xe máy chạy được. Số nhóm (cls) xếp từ lớn đến nhỏ;
# đường nhánh (_link) thuộc nhóm của đường chính.
GROUPS = [
    ("motorway", "trunk", "motorway_link", "trunk_link"),
    ("primary", "primary_link"),
    ("secondary", "secondary_link"),
    ("tertiary", "tertiary_link"),
    ("residential",),
    ("unclassified",),
    ("living_street",),
    ("service",),
    ("road",),
]
CLS = {k: i for i, g in enumerate(GROUPS) for k in g}
DRIVE = sorted(CLS)
GROUP_NAME = ["cao tốc, trục chính", "đường lớn", "đường vừa", "đường nhánh", "phố nhỏ",
              "phố, ngõ chưa xếp loại", "phố buôn bán", "đường phục vụ", "chưa xếp loại"]
# Loại đường của game (CityMap.Kind) theo từng nhóm: 0 đường chính, 1 phố, 2 ngõ.
KIND_BY_CLS = [0, 0, 0, 1, 1, 1, 2, 2, 1]


def kind_of(cls):
    """Nhóm đường OSM -> loại đường của game."""
    return KIND_BY_CLS[cls]


# Cờ của cạnh: bit 1 là cầu, bit 2 là hầm, bit 4 là vòng xuyến.
F_BRIDGE, F_TUNNEL, F_ROUND = 1, 2, 4
YES = {"yes", "true", "1"}


# ------------------------------------------------------------------ tải
class Busy(Exception):
    """Máy chủ bận, quá tải hoặc vùng hỏi quá lớn: chia nhỏ rồi thử lại được."""


def ask(query):
    data = urllib.parse.urlencode({"data": query}).encode()
    for attempt in range(5):
        try:
            req = urllib.request.Request(API, data=data, headers={"User-Agent": UA})
            with urllib.request.urlopen(req, timeout=240) as r:
                return json.loads(r.read().decode("utf-8"))
        except urllib.error.HTTPError as ex:
            if ex.code in (429, 500, 502, 503, 504):
                if attempt < 4:
                    wait = int(ex.headers.get("Retry-After") or 0) or 30 * (attempt + 1)
                    print("  máy chủ trả %d, chờ %d giây" % (ex.code, wait), flush=True)
                    time.sleep(wait)
                    continue
                raise Busy(str(ex))
            raise
        except (urllib.error.URLError, TimeoutError, OSError) as ex:
            if attempt < 4:
                print("  lỗi mạng (%s), thử lại" % ex, flush=True)
                time.sleep(20)
                continue
            raise Busy(str(ex))


def _num(v):
    return ("%.6f" % v).rstrip("0").rstrip(".")


def _box(s, w, n, e):
    return "(%s,%s,%s,%s)" % (_num(s), _num(w), _num(n), _num(e))


def q_highway(s, w, n, e):
    return '[out:json][timeout:180];way["highway"~"^(%s)"]%s;out geom;' % ("|".join(DRIVE), _box(s, w, n, e))


def q_water(s, w, n, e):
    b = _box(s, w, n, e)
    return ('[out:json][timeout:180];(way["natural"="water"]%(b)s;way["waterway"="riverbank"]%(b)s;'
            'way["landuse"="reservoir"]%(b)s;rel["natural"="water"]%(b)s;rel["waterway"="riverbank"]%(b)s;'
            'rel["landuse"="reservoir"]%(b)s;);out geom;' % {"b": b})


def q_river(s, w, n, e):
    return '[out:json][timeout:180];way["waterway"~"^(river|canal)$"]%s;out geom;' % _box(s, w, n, e)


def q_poi(*filters):
    """Mỗi loại mốc hỏi một câu riêng, không gộp trong ngoặc:
    máy chủ hiện tại hay báo lỗi cú pháp với câu gộp."""
    def make(s, w, n, e):
        return "[out:json][timeout:180];%s;out center;" % ";".join(f + _box(s, w, n, e) for f in filters)
    return make


def q_admin(s, w, n, e):
    # phường, xã của Hà Nội (sau sắp xếp đơn vị hành chính thì cấp dưới thành phố là phường, xã)
    return '[out:json][timeout:180];relation["boundary"="administrative"]["admin_level"="6"]%s;out geom;' % _box(s, w, n, e)


LAYERS = {"highway": (q_highway, (5, 4)), "water": (q_water, (1, 1)), "river": (q_river, (1, 1)), "admin": (q_admin, (1, 1)),
          "poi_bus": (q_poi('nwr["amenity"="bus_station"]'), (1, 1)),
          "poi_station": (q_poi('nwr["railway"="station"]'), (1, 1)),
          "poi_market": (q_poi('nwr["amenity"="marketplace"]'), (1, 1)),
          "poi_land": (q_poi('nwr["landuse"~"^(industrial|commercial)$"]'), (1, 1)),
          "poi_place": (q_poi('nwr["place"~"^(suburb|quarter|neighbourhood|village|island|hamlet)$"]'), (1, 1))}


def _tile_path(name):
    return os.path.join(RAW, name + ".json")


def _tile(box, name, make_query, depth):
    if os.path.exists(_tile_path(name)):
        return
    kids = ["%s_%d" % (name, k) for k in range(4)]
    if depth < 2 and all(os.path.exists(_tile_path(k)) for k in kids):
        return
    s, w, n, e = box
    print("  tải %s" % name, flush=True)
    err = None
    try:
        data = ask(make_query(s, w, n, e))
        if data.get("remark"):
            # "remark" là lỗi chạy (hết giờ, hết bộ nhớ); lỗi cú pháp thì chia nhỏ cũng không hết
            err = data["remark"]
            if "parse error" in err.lower():
                raise RuntimeError(err)
    except Busy as ex:
        if depth >= 2:
            raise
        err = str(ex)
    if err:
        print("    lỗi (%s), chia nhỏ ra tải lại" % err, flush=True)
        ms, mw = (s + n) / 2, (w + e) / 2
        subs = [(s, w, ms, mw), (s, mw, ms, e), (ms, w, n, mw), (ms, mw, n, e)]
        for k, sub in enumerate(subs):
            _tile(sub, kids[k], make_query, depth + 1)
        return
    tmp = _tile_path(name) + ".part"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(data, f)
    os.replace(tmp, _tile_path(name))
    print("    %d phần tử" % len(data.get("elements", [])), flush=True)
    time.sleep(2)


def fetch():
    os.makedirs(RAW, exist_ok=True)
    s, w, n, e = BBOX[0] - PAD, BBOX[1] - PAD, BBOX[2] + PAD, BBOX[3] + PAD
    for layer in LAYERS:
        make_query, (rows, cols) = LAYERS[layer]
        print("Tải %s" % layer, flush=True)
        dh, dw = (n - s) / rows, (e - w) / cols
        for r in range(rows):
            for c in range(cols):
                _tile((s + r * dh, w + c * dw, s + (r + 1) * dh, w + (c + 1) * dw),
                      "%s_%d_%d" % (layer, r, c), make_query, 0)


def load_layer(layer):
    elems = {}
    if not os.path.isdir(RAW):
        return elems
    for fn in sorted(os.listdir(RAW)):
        if fn.startswith(layer + "_") and fn.endswith(".json"):
            with open(os.path.join(RAW, fn), encoding="utf-8") as f:
                for el in json.load(f).get("elements", []):
                    elems[el["id"]] = el
    return elems


# ------------------------------------------------------------------ hình học
class Proj:
    """Kinh độ, vĩ độ -> mét tính từ gốc (tâm vùng)."""

    def __init__(self, lat0, lon0):
        self.lat0, self.lon0 = lat0, lon0
        self.kx = math.radians(1.0) * R * math.cos(math.radians(lat0))
        self.kz = math.radians(1.0) * R

    def __call__(self, lat, lon):
        return ((lon - self.lon0) * self.kx, -(lat - self.lat0) * self.kz)


def dist(a, b):
    return math.hypot(b[0] - a[0], b[1] - a[1])


def simplify(pts, tol):
    """Bớt điểm nằm gần thẳng (Douglas-Peucker), giữ hai đầu. Trả về chỉ số các điểm giữ lại."""
    n = len(pts)
    if n < 3:
        return list(range(n))
    keep = [False] * n
    keep[0] = keep[-1] = True
    stack = [(0, n - 1)]
    t2 = tol * tol
    while stack:
        i, j = stack.pop()
        if j - i < 2:
            continue
        ax, ay = pts[i]
        dx, dy = pts[j][0] - ax, pts[j][1] - ay
        best, bk = -1.0, -1
        for k in range(i + 1, j):
            px, py = pts[k]
            t = 0.0 if dx == 0 and dy == 0 else ((px - ax) * dx + (py - ay) * dy) / (dx * dx + dy * dy)
            t = 0.0 if t < 0 else (1.0 if t > 1 else t)
            ex, ey = px - ax - t * dx, py - ay - t * dy
            d = ex * ex + ey * ey
            if d > best:
                best, bk = d, k
        if best > t2:
            keep[bk] = True
            stack.append((i, bk))
            stack.append((bk, j))
    return [k for k in range(n) if keep[k]]


def clip_ring(ring, box):
    """Cắt đa giác theo hình chữ nhật (nam, tây, bắc, đông). Vòng vào phải khép kín."""
    s, w, n, e = box
    out = ring
    for axis, c, above in ((0, s, True), (0, n, False), (1, w, True), (1, e, False)):
        if len(out) < 3:
            return []
        res = []
        for i in range(len(out) - 1):
            a, b = out[i], out[i + 1]
            ia = a[axis] >= c if above else a[axis] <= c
            ib = b[axis] >= c if above else b[axis] <= c
            if ia:
                res.append(a)
            if ia != ib:
                t = (c - a[axis]) / (b[axis] - a[axis])
                p = [0.0, 0.0]
                p[axis] = c
                p[1 - axis] = a[1 - axis] + t * (b[1 - axis] - a[1 - axis])
                res.append((p[0], p[1]))
        if len(res) < 3:
            return []
        res.append(res[0])
        out = res
    return out


def rings_from_members(members):
    """Ghép các đường ngoài của một quan hệ thành vòng kín."""
    segs = [[(g["lat"], g["lon"]) for g in m.get("geometry", [])] for m in members
            if m.get("type") == "way" and m.get("role", "") != "inner" and len(m.get("geometry", [])) >= 2]
    rings = []
    while segs:
        cur = segs.pop()
        while cur[0] != cur[-1] and segs:
            for i, sgm in enumerate(segs):
                if sgm[0] == cur[-1]:
                    cur = cur + sgm[1:]
                elif sgm[-1] == cur[-1]:
                    cur = cur + sgm[::-1][1:]
                else:
                    continue
                segs.pop(i)
                break
            else:
                break
        rings.append(cur)
    return rings


# ------------------------------------------------------------------ đường
def drivable(hw):
    """Các đường chạy được: (id, nhóm, nhãn, danh sách điểm). Đếm sẵn số đường đi qua mỗi điểm."""
    ways, use = [], {}
    for el in sorted(hw.values(), key=lambda e: e["id"]):
        tags = el.get("tags", {})
        if el.get("type") != "way" or tags.get("highway") not in CLS or not el.get("geometry"):
            continue
        pts = [(g["lat"], g["lon"]) for g in el["geometry"]]
        pts = [pts[0]] + [p for i, p in enumerate(pts[1:], 1) if p != pts[i - 1]]
        if len(pts) < 2:
            continue
        ways.append((el["id"], CLS[tags["highway"]], tags, pts))
        for p in pts:
            use[p] = use.get(p, 0) + 1
    return ways, use


def build_network(ways, use, proj, tol, box):
    """Đồ thị đường của game: mỗi cạnh là một đoạn thẳng nối hai nút, như CityMap dựng sẵn."""
    names, name_id = [], {}

    def nid(text):
        if not text:
            return -1
        i = name_id.get(text)
        if i is None:
            i = len(names)
            name_id[text] = i
            names.append(text)
        return i

    nodes, key_id, adj, edges = [], {}, [], []

    def node(key, xz):
        i = key_id.get(key)
        if i is None:
            i = len(nodes)
            key_id[key] = i
            nodes.append([round(xz[0], 1), round(xz[1], 1)])
            adj.append([])
        return i

    s, w, n, e = box

    def inside(p):
        return s <= p[0] <= n and w <= p[1] <= e

    for wid, cls, tags, pts in ways:
        name = nid(tags.get("name"))
        if tags.get("junction") == "roundabout" or tags.get("oneway") in YES:
            oneway = 1
        elif tags.get("oneway") == "-1":
            oneway = -1
        else:
            oneway = 0
        flags = 0
        if tags.get("bridge", "no") not in ("no", "false", "0"):
            flags |= F_BRIDGE
        if tags.get("tunnel", "no") not in ("no", "false", "0", "building_passage"):
            flags |= F_TUNNEL
        if tags.get("junction") == "roundabout":
            flags |= F_ROUND
        # Mỗi đoạn nằm giữa hai ngã (điểm chung với đường khác) là một chuỗi riêng.
        # Phần nằm ngoài vùng lấy dư thì bỏ.
        run = []
        for p in pts + [None]:
            if p is None or not inside(p) or use[p] >= 2:
                if p is not None and inside(p):
                    run.append(p)
                if len(run) >= 2:
                    m = [proj(lat, lon) for lat, lon in run]
                    keep = []
                    for k in simplify(m, tol):
                        # điểm trùng với điểm trước thì bỏ, riêng điểm cuối phải là ngã thật
                        if keep and dist(m[keep[-1]], m[k]) <= 0.05:
                            if k == len(run) - 1:
                                keep[-1] = k
                            continue
                        keep.append(k)
                    for u, v in zip(keep, keep[1:]):
                        a = node(run[u], m[u])
                        b = node(run[v], m[v])
                        adj[a].append(len(edges))
                        adj[b].append(len(edges))
                        edges.append([a, b, kind_of(cls), name, oneway, cls, flags])
                run = [] if p is None or not inside(p) else [p]
            else:
                run.append(p)
    return nodes, edges, adj, names


def prune_deadends(nodes, edges, adj, max_len, inner):
    """Bỏ ngách cụt ngắn (lối vào nhà, lối ra bãi đỗ): chuỗi cạnh không tên hay đường phục vụ,
    dài không quá max_len mét. Đầu cụt nằm ngoài BBOX là đường bị cắt ở mép nên giữ."""
    x0, x1, z0, z1 = inner

    def clipped(i):
        return not (x0 <= nodes[i][0] <= x1 and z0 <= nodes[i][1] <= z1)

    prunable = [ed[3] < 0 or ed[5] >= 6 for ed in edges]
    work = [i for i in range(len(nodes)) if len(adj[i]) == 1]
    removed = 0
    while work:
        i = work.pop()
        if len(adj[i]) != 1 or not prunable[adj[i][0]]:
            continue
        if clipped(i):
            continue
        # đi dọc chuỗi qua các nút chỉ có hai đường
        chain, cur, prev = [], i, -1
        length = 0.0
        while True:
            eid = [x for x in adj[cur] if x != prev]
            if len(eid) != 1:
                break
            eid = eid[0]
            if not prunable[eid]:
                break
            chain.append(eid)
            length += dist(nodes[edges[eid][0]], nodes[edges[eid][1]])
            cur = edges[eid][1] if edges[eid][0] == cur else edges[eid][0]
            prev = eid
            if len(adj[cur]) != 2:
                break
        if length >= max_len:
            continue
        for eid in chain:
            ed = edges[eid]
            adj[ed[0]].remove(eid)
            adj[ed[1]].remove(eid)
            ed[0] = ed[1] = -1
            removed += 1
        for j in (i, cur):
            if len(adj[j]) == 1:
                work.append(j)
            elif len(adj[j]) == 0:
                pass
    return removed


def compact(nodes, edges, adj):
    """Bỏ nút và cạnh không còn dùng, đánh lại số cho liền."""
    nid, new_nodes = {}, []
    for i in range(len(nodes)):
        if any(edges[x][0] >= 0 for x in adj[i]):
            nid[i] = len(new_nodes)
            new_nodes.append(nodes[i])
    eid, new_edges = {}, []
    new_adj = [[] for _ in new_nodes]
    for i in sorted(nid):
        for old in adj[i]:
            if edges[old][0] < 0:
                continue
            if old not in eid:
                eid[old] = len(new_edges)
                new_edges.append([nid[edges[old][0]], nid[edges[old][1]]] + edges[old][2:])
            new_adj[nid[i]].append(eid[old])
    return new_nodes, new_edges, new_adj


# ------------------------------------------------------------------ nước
def build_water(water, proj, tol, box):
    polys = []
    for el in sorted(water.values(), key=lambda e: e["id"]):
        tags = el.get("tags", {})
        rings = []
        if el.get("type") == "way":
            g = [(p["lat"], p["lon"]) for p in el.get("geometry", [])]
            if len(g) >= 4 and g[0] == g[-1]:
                rings = [g]
        elif el.get("type") == "relation":
            rings = rings_from_members(el.get("members", []))
        for ring in rings:
            ring = clip_ring(ring, box)
            if len(ring) < 4:
                continue
            m = [proj(a, b) for a, b in ring]
            m = [m[k] for k in simplify(m, tol)]
            if len(m) >= 4:
                polys.append({"name": tags.get("name", ""), "ring": [[round(p[0], 1), round(p[1], 1)] for p in m[:-1]]})
    return polys


def build_districts(admin, proj, tol, box):
    """Ranh giới các phường, xã: mỗi đơn vị một vòng ngoài, đã cắt theo vùng lấy."""
    out = []
    for el in sorted(admin.values(), key=lambda e: e["id"]):
        for ring in rings_from_members(el.get("members", [])):
            if ring[0] != ring[-1]:
                continue
            ring = clip_ring(ring, box)
            if len(ring) < 4:
                continue
            m = [proj(a, b) for a, b in ring]
            m = [m[k] for k in simplify(m, tol)]
            if len(m) >= 4:
                out.append({"name": el.get("tags", {}).get("name", ""),
                            "ring": [[round(p[0], 1), round(p[1], 1)] for p in m[:-1]]})
    return out


def build_rivers(river, proj, tol):
    lines = []
    for el in sorted(river.values(), key=lambda e: e["id"]):
        g = [(p["lat"], p["lon"]) for p in el.get("geometry", [])]
        if len(g) < 2:
            continue
        m = [proj(a, b) for a, b in g]
        m = [m[k] for k in simplify(m, tol)]
        lines.append({"name": el.get("tags", {}).get("name", ""), "line": [[round(p[0], 1), round(p[1], 1)] for p in m]})
    return lines


# ------------------------------------------------------------------ mốc có thật
# id của game, lớp dữ liệu, điều kiện chọn nhãn. Có nhiều phần tử cùng tên thì lấy phần tử lớn nhất.
# "Khu công nghiệp Đông Anh" của game không có tên thật trong dữ liệu,
# nên lấy khu công nghiệp lớn nhất của huyện Đông Anh là Bắc Thăng Long.
ANCHORS = [
    ("giapbat", "poi_bus", lambda t: t.get("name") == "Bến xe Giáp Bát"),
    ("mydinh", "poi_bus", lambda t: t.get("name") == "Bến xe Mỹ Đình"),
    ("gahanoi", "poi_station", lambda t: t.get("railway") == "station" and t.get("name") == "Hà Nội"),
    ("cholongbien", "poi_market", lambda t: t.get("name") == "Chợ Long Biên"),
    ("chohoa", "poi_market", lambda t: t.get("name") == "Chợ Hoa Quảng An"),
    ("trieukhuc", "poi_place", lambda t: t.get("name") == "Triều Khúc"),
    ("donganh", "poi_land", lambda t: t.get("name") == "Khu công nghiệp Bắc Thăng Long"),
    ("hoguom", "water", lambda t: "Gươm" in t.get("name", "") or "Hoàn Kiếm" in t.get("name", "")),
    ("caulongbien", "highway", lambda t: t.get("name") == "Cầu Long Biên"),
    ("saybay", "highway", lambda t: t.get("name") == "Cầu Nhật Tân"),
    ("hangma", "highway", lambda t: t.get("name") == "Phố Hàng Mã"),
    ("duytan", "highway", lambda t: t.get("name") in ("Phố Duy Tân", "Đường Duy Tân")),
]


def element_points(el):
    """Toạ độ các điểm của một phần tử (đường, quan hệ, điểm)."""
    g = el.get("geometry")
    if g:
        return [(p["lat"], p["lon"]) for p in g]
    ms = [m for m in el.get("members", []) if m.get("geometry")]
    if ms:
        return [(p["lat"], p["lon"]) for m in ms for p in m["geometry"]]
    if "lat" in el:
        return [(el["lat"], el["lon"])]
    return []


def point_along(m, d):
    """Điểm nằm trên đường gấp khúc m, cách đầu một khoảng d."""
    for i in range(len(m) - 1):
        step = dist(m[i], m[i + 1])
        if d <= step or i == len(m) - 2:
            t = 0.0 if step == 0 else min(1.0, d / step)
            return (m[i][0] + (m[i + 1][0] - m[i][0]) * t, m[i][1] + (m[i + 1][1] - m[i][1]) * t)
        d -= step
    return m[0]


def find_anchors(layers, proj):
    """Tọa độ thật (mét) của các mốc có thật trong game."""
    out = {}
    for aid, layer, ok in ANCHORS:
        best, best_size = None, 0.0
        for el in layers[layer].values():
            if not ok(el.get("tags", {})):
                continue
            m = [proj(a, b) for a, b in element_points(el)]
            if "center" in el:
                pos, size = proj(el["center"]["lat"], el["center"]["lon"]), 1.0
            elif len(m) >= 2:
                if layer == "water":
                    pos = (sum(p[0] for p in m) / len(m), sum(p[1] for p in m) / len(m))
                    size = abs(sum(m[i][0] * m[i + 1][1] - m[i + 1][0] * m[i][1] for i in range(len(m) - 1)))
                else:
                    size = sum(dist(m[i], m[i + 1]) for i in range(len(m) - 1))
                    pos = point_along(m, size / 2)
            elif len(m) == 1:
                pos, size = m[0], 1.0
            else:
                continue
            if size > best_size:
                best, best_size = pos, size
        if best is not None:
            out[aid] = [round(best[0], 1), round(best[1], 1)]
    return out


# ------------------------------------------------------------------ ảnh xem trước
COLORS = [(120, 0, 0), (225, 80, 20), (240, 150, 0), (215, 200, 40), (90, 90, 90),
          (150, 150, 150), (160, 120, 190), (205, 205, 205), (205, 205, 205)]


def preview(path, data, box_m, px_km, title=""):
    from PIL import Image, ImageDraw, ImageFont
    x0, x1, z0, z1 = box_m          # mép tây, mép đông, mép bắc, mép nam (mét)
    k = px_km / 1000.0
    img = Image.new("RGB", (int((x1 - x0) * k), int((z1 - z0) * k)), (252, 250, 246))
    d = ImageDraw.Draw(img)

    def px(p):
        return ((p[0] - x0) * k, (p[1] - z0) * k)

    for poly in data["water"]:
        d.polygon([px(p) for p in poly["ring"]], fill=(168, 200, 228))
    for poly in data["rivers"]:
        if len(poly["line"]) >= 2:
            d.line([px(p) for p in poly["line"]], fill=(168, 200, 228), width=3)
    for poly in data.get("districts", []):
        d.line([px(p) for p in poly["ring"]] + [px(poly["ring"][0])], fill=(0, 150, 90), width=2)
    width = 1 if px_km < 150 else 2
    for ed in data["edges"]:
        d.line([px(data["nodes"][ed[0]]), px(data["nodes"][ed[1]])], fill=COLORS[ed[5]], width=width)
    for ed in data["edges"]:
        if ed[6] & F_BRIDGE:
            d.line([px(data["nodes"][ed[0]]), px(data["nodes"][ed[1]])], fill=(30, 70, 200), width=width)
    try:
        font = ImageFont.truetype(FONT, 16)
    except OSError:
        font = ImageFont.load_default()
    for aid, p in data["anchors"].items():
        x, y = px(p)
        d.ellipse([x - 4, y - 4, x + 4, y + 4], fill=(0, 130, 0))
        d.text((x + 6, y - 8), aid, fill=(0, 90, 0), font=font)
    d.rectangle([0, 0, img.width - 1, img.height - 1], outline=(0, 0, 0))
    d.text((8, 6), title, fill=(0, 0, 0), font=font)
    os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
    img.save(path)


# ------------------------------------------------------------------ đổi
def convert(opts):
    raw = opts.get("raw", RAW)
    out = opts.get("out", OUT)
    tol = float(opts.get("tol", 2.0))
    min_comp = float(opts.get("min-comp", 150.0))
    dead = float(opts.get("prune-dead", 0.0))
    proj = Proj((BBOX[0] + BBOX[2]) / 2, (BBOX[1] + BBOX[3]) / 2)
    box = (BBOX[0] - PAD, BBOX[1] - PAD, BBOX[2] + PAD, BBOX[3] + PAD)

    hw = load_layer("highway")
    if not hw:
        sys.exit("Chưa có dữ liệu. Chạy: python -I tools/osm_export.py fetch")
    ways, use = drivable(hw)
    print("Đường chạy được: %d (trong %d đường tải về)" % (len(ways), len(hw)))
    by_cls = [[0, 0.0, 0] for _ in GROUPS]
    for wid, cls, tags, pts in ways:
        m = [proj(a, b) for a, b in pts]
        by_cls[cls][0] += 1
        by_cls[cls][1] += sum(dist(m[i], m[i + 1]) for i in range(len(m) - 1))
        by_cls[cls][2] += 1 if tags.get("name") else 0
    for cls, (cnt, meters, named) in enumerate(by_cls):
        if cnt:
            print("  %-22s %6d đường, %7.1f km, có tên %d%%" % (GROUP_NAME[cls], cnt, meters / 1000, 100 * named // cnt))

    nodes, edges, adj, names = build_network(ways, use, proj, tol, box)
    print("Sau khi ghép đoạn: %d nút, %d cạnh, %d tên" % (len(nodes), len(edges), len(names)))

    # chỉ giữ phần nối liền với phần còn lại của thành phố
    parent = list(range(len(nodes)))

    def find(a):
        while parent[a] != a:
            parent[a] = parent[parent[a]]
            a = parent[a]
        return a

    comp_len = {}
    for ed in edges:
        ra, rb = find(ed[0]), find(ed[1])
        if ra != rb:
            parent[ra] = rb
    for ed in edges:
        r = find(ed[0])
        comp_len[r] = comp_len.get(r, 0.0) + dist(nodes[ed[0]], nodes[ed[1]])
    big = {r for r, ln in comp_len.items() if ln >= min_comp}
    dropped = [ln for r, ln in comp_len.items() if r not in big]
    print("Mảnh rời ngắn hơn %.0f m bỏ đi: %d mảnh, %.1f km" % (min_comp, len(dropped), sum(dropped) / 1000))
    for lst in adj:
        lst[:] = [i for i in lst if find(edges[i][0]) in big]
    if dead > 0:
        p0, p1 = proj(BBOX[2], BBOX[1]), proj(BBOX[0], BBOX[3])
        inner = (min(p0[0], p1[0]), max(p0[0], p1[0]), min(p0[1], p1[1]), max(p0[1], p1[1]))
        print("Ngách cụt ngắn hơn %.0f m bỏ đi: %d cạnh" % (dead, prune_deadends(nodes, edges, adj, dead, inner)))
    nodes, edges, adj = compact(nodes, edges, adj)

    kinds = ["đường chính", "phố", "ngõ"]
    for kind in range(3):
        es = [ed for ed in edges if ed[2] == kind]
        km = sum(dist(nodes[ed[0]], nodes[ed[1]]) for ed in es) / 1000
        print("  %-12s %6d cạnh, %7.1f km" % (kinds[kind], len(es), km))
    nb = sum(1 for ed in edges if ed[6] & F_BRIDGE)
    nt = sum(1 for ed in edges if ed[6] & F_TUNNEL)
    now = sum(1 for ed in edges if ed[4] != 0)
    print("  cầu %d đoạn, hầm %d đoạn, một chiều %d đoạn" % (nb, nt, now))
    for i in range(len(adj)):
        if not adj[i]:
            print("LỖI: nút rỗi", i)
            break

    water_layer = load_layer("water")
    water = build_water(water_layer, proj, 6.0, box)
    rivers = build_rivers(load_layer("river"), proj, 8.0)
    print("Mặt nước: %d đa giác, %d đoạn sông kênh" % (len(water), len(rivers)))
    layers = {"highway": hw, "water": water_layer}
    for layer in LAYERS:
        if layer.startswith("poi_"):
            layers[layer] = load_layer(layer)
    anchors = find_anchors(layers, proj)
    missing = [a[0] for a in ANCHORS if a[0] not in anchors]
    print("Mốc có thật: %d/%d, thiếu: %s" % (len(anchors), len(ANCHORS), ", ".join(missing) or "không"))
    districts = build_districts(load_layer("admin"), proj, 8.0, box)
    print("Phường, xã: %d" % len(districts))

    data = {
        "source": SOURCE, "fetched": time.strftime("%Y-%m-%d"), "bbox": list(BBOX),
        "origin": [proj.lat0, proj.lon0],
        "counts": {"nodes": len(nodes), "edges": len(edges), "water": len(water)},
        "names": names, "nodes": nodes, "edges": edges,
        "water": water, "rivers": rivers, "anchors": anchors, "districts": districts,
    }
    os.makedirs(os.path.dirname(out), exist_ok=True)
    with open(out, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, separators=(",", ":"))
    print("Ghi %s: %.1f MB" % (os.path.relpath(out, ROOT), os.path.getsize(out) / 1048576))

    check_game_names(names)
    if opts.get("preview"):
        base = re.sub(r"\.png$", "", str(opts["preview"]))
        preview(base + "_ca.png", data, (-7200.0, 7200.0, -12300.0, 12300.0), 62,
                "Cả vùng, 14,4 x 24,6 km, 62 px/km")
        guom = data["anchors"].get("hoguom", [2540.0, 3615.0])
        preview(base + "_guom.png", data, (guom[0] - 2200.0, guom[0] + 2200.0, guom[1] - 2200.0, guom[1] + 2200.0),
                360, "Quanh Hồ Gươm, 4,4 x 4,4 km, 360 px/km")
        print("Ảnh xem trước: %s_ca.png, %s_guom.png" % (base, base))


def check_game_names(real_names):
    """So tên phố của bản đồ cũ với tên thật trong dữ liệu."""
    if not os.path.exists(CITY_MAP):
        return
    text = open(CITY_MAP, encoding="utf-8").read()
    game = set(re.findall(r'\[\d+, \d+, \d+, "([^"]+)", Kind\.', text)) | set(re.findall(r'"(Phố [^"]+)"', text))
    prefix = re.compile(r"^(Phố|Đường|Ngõ|Ngách|Đại lộ|Cao tốc|Tuyến|Quốc lộ)\s+")

    def short(s):
        return prefix.sub("", s).strip().casefold()

    have = {short(s) for s in real_names}
    miss = sorted(g for g in game if short(g) not in have)
    print("Tên phố bản đồ cũ: %d, có trong dữ liệu thật: %d, không thấy: %s"
          % (len(game), len(game) - len(miss), ", ".join(miss) or "không"))


def parse_opts(args):
    o, i = {}, 0
    while i < len(args):
        a = args[i]
        if a.startswith("--"):
            if i + 1 < len(args) and not args[i + 1].startswith("--"):
                o[a[2:]] = args[i + 1]
                i += 2
            else:
                o[a[2:]] = True
                i += 1
        else:
            i += 1
    return o


def main():
    # ghi được tiếng Việt ra mọi terminal, kể cả khi chuyển hướng sang tệp
    for stream in (sys.stdout, sys.stderr):
        if hasattr(stream, "reconfigure"):
            stream.reconfigure(encoding="utf-8")
    args = sys.argv[1:]
    cmd = args[0] if args else "all"
    opts = parse_opts(args[1:])
    if cmd == "fetch":
        fetch()
    elif cmd == "convert":
        convert(opts)
    elif cmd == "all":
        fetch()
        convert(opts)
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main()
