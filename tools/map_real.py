#!/usr/bin/env python3
"""Dựng khu Hồ Gươm đúng tỷ lệ ngoài đời: phố, từng căn nhà theo hình nền, cây, bãi cỏ, lối đi.

    python -I tools/map_real.py fetch                              tải dữ liệu thô về build/osm/raw
    python -I tools/map_real.py build --preview build/osm/ho_guom.png

Mạng phố lấy từ assets/map/hanoi.json bằng cách rút gọn của map_area.py, chỉ khác là không thu nhỏ.
OpenStreetMap có hình nền của hầu hết các căn nhà nhưng ít khi có số tầng, nên số tầng còn thiếu là đoán theo
diện tích và khu phố. Dữ liệu: © OpenStreetMap contributors, giấy phép ODbL 1.0.
"""
import argparse, collections, importlib.util, json, math, os, time, urllib.parse, urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
_spec = importlib.util.spec_from_file_location("map_area", os.path.join(HERE, "map_area.py"))
area = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(area)

ROOT = area.ROOT
RAW = os.path.join(ROOT, "build", "osm", "raw")
OUT = os.path.join(ROOT, "assets", "map", "ho_guom.json")
RECT = (1950, 2550, 3350, 4600)      # mét thật theo gốc của hanoi.json: chợ Đồng Xuân tới quá Nhà hát Lớn
PAD = 60
LAT0, LON0 = 21.0625, 105.8275
K = 6371008.8 * math.pi / 180
KX = K * math.cos(math.radians(LAT0))

# Công trình có mẫu dựng riêng trong game (scripts/world/real_marks.gd): tên trên bản đồ -> mã.
MARKS = {"Nhà hát Lớn": "nhahat", "Nhà thờ Lớn": "nhatho", "Tòa nhà trung tâm Bưu điện Hà Nội": "buudien",
         "Tràng Tiền Plaza": "trangtien", "Chợ Đồng Xuân": "dongxuan", "Ô Quan Chưởng": "oquanchuong",
         "Tháp Rùa": "thaprua", "Đền Ngọc Sơn": "ngocson", "Tháp Bút": "thapbut", "Tháp Hòa Phong": "hoaphong"}
POINTS = {"Tượng đài Lý Thái Tổ": "lythaito", "Đài Tưởng Niệm Vua Lê Thái Tổ": "lethaito", "Cầu Thê Húc": "thehuc"}


def game(q):
    x, z = (q["lon"] - LON0) * KX, (LAT0 - q["lat"]) * K
    return x - (RECT[0] + RECT[2]) / 2, z - (RECT[1] + RECT[3]) / 2


def fetch():
    lat, lon = lambda z: LAT0 - z / K, lambda x: LON0 + x / KX
    b = "(%.6f,%.6f,%.6f,%.6f)" % (lat(RECT[3] + PAD), lon(RECT[0] - PAD), lat(RECT[1] - PAD), lon(RECT[2] + PAD))
    way = lambda *f: "".join('way[%s]%s;' % (q, b) for q in f)
    ask = {"that_nha": way('"building"') + 'relation["building"]%s;' % b,
           "that_canh": way('"natural"="tree_row"', '"leisure"', '"landuse"~"grass|flowerbed"', '"highway"~"footway|pedestrian|path|steps"',
                            '"historic"', '"man_made"') + 'node["natural"="tree"]%s;node["historic"]%s;' % (b, b)}
    os.makedirs(RAW, exist_ok=True)
    for name, q in ask.items():
        data = urllib.parse.urlencode({"data": "[out:json][timeout:180];(%s);out tags geom;" % q}).encode()
        req = urllib.request.Request("https://overpass-api.de/api/interpreter", data, {"User-Agent": "osm-map-export/1.0"})
        raw = urllib.request.urlopen(req, timeout=240).read()
        print(name, len(json.loads(raw)["elements"]), "phần tử")
        with open(os.path.join(RAW, name + ".json"), "wb") as f:
            f.write(raw)
        time.sleep(2)


def load(name):
    with open(os.path.join(RAW, name + ".json"), encoding="utf-8") as f:
        return json.load(f)["elements"]


def signed(r):
    return sum(r[i - 1][0] * r[i][1] - r[i][0] * r[i - 1][1] for i in range(len(r))) / 2


def rnd(*key):
    """Số 0..1 cố định theo khóa, chạy lại vẫn ra đúng thành phố cũ."""
    h = 2166136261
    for c in repr(key).encode():
        h = (h ^ c) * 16777619 & 0xFFFFFFFF
    h ^= h >> 15
    return (h * 2246822519 & 0xFFFFFFFF) / 4294967296


def tidy(r, tol=0.25):
    """Bỏ đỉnh trùng và đỉnh gần như nằm trên cạnh; chiều đi luôn như nhau."""
    r = [p for i, p in enumerate(r) if math.dist(p, r[i - 1]) > 0.15]
    i = 0
    while len(r) > 3 and i < len(r):
        if area.seg_near(r[i], r[i - 1], r[(i + 1) % len(r)])[0] < tol:
            r.pop(i)
            i = max(0, i - 1)
        else:
            i += 1
    return r if len(r) < 3 or signed(r) > 0 else r[::-1]


class Cells:
    """Băm không gian: tra nhanh thứ nào nằm gần một điểm."""

    def __init__(self, size):
        self.size, self.cells = size, collections.defaultdict(list)

    def put(self, item, x0, z0, x1, z1):
        s = self.size
        for i in range(int(x0 // s), int(x1 // s) + 1):
            for j in range(int(z0 // s), int(z1 // s) + 1):
                self.cells[i, j].append(item)

    def at(self, p):
        return self.cells.get((int(p[0] // self.size), int(p[1] // self.size)), ())


def houses():
    """[(hình nền, thẻ)], bỏ các mảnh quá nhỏ."""
    out = []
    for e in load("that_nha"):
        t = e.get("tags", {})
        if t.get("building") in (None, "roof", "construction", "no"):
            continue
        g = e.get("geometry") or max((m["geometry"] for m in e.get("members", ()) if m.get("role") == "outer" and m.get("geometry")), key=len, default=None)
        if not g:
            continue
        r = tidy([game(q) for q in g][:-1])
        if len(r) >= 3 and signed(r) > 7.0:
            out.append([r, t])
    return out


def road_widths(out, blocks, inside):
    """Bề ngang từng đoạn phố đo từ nhà hai bên; bên nào trống (hồ, vườn hoa) thì theo bên kia."""
    nodes = out["nodes"]
    for e in out["edges"]:
        a, b = nodes[e[0]], nodes[e[1]]
        l = math.dist(a, b)
        nx, nz = -(b[1] - a[1]) / l, (b[0] - a[0]) / l
        gaps = []
        for k in range(1, max(2, int(l / 5))):
            p = area.lerp(a, b, k / max(2, int(l / 5)))
            for s in (-1, 1):
                d = 1.5
                while d < 17 and not inside((p[0] + nx * s * d, p[1] + nz * s * d)):
                    d += 0.5
                if d < 17:
                    gaps.append(d)
        gaps.sort()
        main = e[2] == area.MAIN
        if e[2] == area.ALLEY:
            half = max(1.7, min(3.4, gaps[int(len(gaps) * 0.3)] if len(gaps) > 3 else 2.3))
            e += [round((half - 0.3) * 2, 1), 0.3]
            continue
        half = gaps[int(len(gaps) * 0.3)] if len(gaps) > 3 else (10.5 if main else 6.5)
        half = max(7.5 if main else 4.0, min(12.5 if main else 9.0, half))
        walk = max(0.9, min(3.6, half * 0.3))
        e += [round((half - walk) * 2, 1), round(walk, 1)]


def densify(r, near):
    """Cạnh nhà dài vắt ngang một con ngõ thì thêm đỉnh, để đẩy được phần lấn ra khỏi lòng ngõ."""
    out = []
    for i, p in enumerate(r):
        q = r[(i + 1) % len(r)]
        out.append(p)
        n = int(math.dist(p, q) / 1.5)
        for k in range(1, n):
            m = area.lerp(p, q, k / n)
            if any(area.seg_near(m, a, b)[0] < half for a, b, half in near(m)):
                out.append(m)
    return out


def push_out(r, near):
    """Nhà lấn vào lòng phố (do gộp hai chiều làm một, do vẽ lệch) thì lùi các đỉnh ra mép vỉa hè."""
    for _ in range(3):
        moved, res = False, []
        for p in r:
            for a, b, half in near(p):
                d, t = area.seg_near(p, a, b)
                if d < half - 0.05:
                    foot = area.lerp(a, b, t)
                    c = (sum(q[0] for q in r) / len(r) - foot[0], sum(q[1] for q in r) / len(r) - foot[1])
                    l = math.dist(a, b)
                    n = (-(b[1] - a[1]) / l, (b[0] - a[0]) / l)
                    s = 1 if n[0] * c[0] + n[1] * c[1] > 0 else -1
                    p = (foot[0] + n[0] * s * half, foot[1] + n[1] * s * half) if 0 < t < 1 else p
                    moved = True
            res.append(p)
        r = res
        if not moved:
            break
    return r


def soften(net):
    """Khúc phố uốn mà có đoạn quá ngắn thì mặt đường rộng bị gãy khúc: gộp hai đỉnh sát nhau."""
    again = True
    while again:
        again = False
        for e in sorted(net.edges, key=net.length):
            a, b = net.edges[e][:2]
            if net.length(e) > 17.0:
                break
            gone = next((n for n in (a, b) if len(net.adj[n]) == 2), None)
            if gone is not None:
                net.merge(gone, b if gone == a else a)
                again = True
                break


def fill_gaps(out, kept, blocked, on_road):
    """Mặt phố OSM chưa vẽ nhà thì xếp thêm nhà ống cho kín dãy; vườn hoa, mặt hồ và bãi sông để nguyên."""
    keep_out = [w["ring"] for w in out["water"]] + out["parks"] + [d["ring"] for d in out["districts"] if d["name"] == "Hồng Hà"]
    keep_out += [m["ring"] for m in out["marks"].values() if len(m["ring"]) > 2]
    keep_out += [[(v[i] / 10, v[i + 1] / 10) for i in range(1, len(v), 2)] for v in out["paths"] if v[0] == 0]      # quảng trường
    for k in ("nhahat", "nhatho"):      # khoảng sân trước công trình lớn
        r = out["marks"][k]["ring"]
        c = (sum(p[0] for p in r) / len(r), sum(p[1] for p in r) / len(r))
        keep_out.append([(c[0] + 85 * math.cos(t * 0.5236), c[1] + 85 * math.sin(t * 0.5236)) for t in range(12)])
    new = []
    for e in out["edges"]:
        a, b = out["nodes"][e[0]], out["nodes"][e[1]]
        l, half = math.dist(a, b), e[5] / 2 + e[6] + 0.1
        u = ((b[0] - a[0]) / l, (b[1] - a[1]) / l)
        for s in (-1, 1):
            n = (-u[1] * s, u[0] * s)
            at = lambda x, d: (a[0] + u[0] * x + n[0] * (half + d), a[1] + u[1] * x + n[1] * (half + d))
            x = 6.0
            while x < l - 10.0:
                w = 4.0 + 2.2 * rnd("rong", e[0], e[1], s, round(x))
                spots = [at(x + w * k, d) for k in (0.02, 0.5, 0.98) for d in (0.3, 4.0, 8.0, 11.0, 14.0)]
                if any(blocked(p, -1) or on_road(p, -0.05) or any(area.in_ring(p, r) for r in keep_out + new[-1:]) for p in spots):
                    x += 1.5
                    continue
                r = [at(x, 0), at(x + w, 0), at(x + w, 11.0), at(x, 11.0)]
                r = r if signed(r) > 0 else r[::-1]
                if any(area.in_ring(p, q) for p in spots for q in new):
                    x += 1.5
                    continue
                new.append(r)
                x += w + 0.02
    return [(r, {}, signed(r), False) for r in new]


def floors_of(t, size, old, key):
    for k, per in (("building:levels", 1.0), ("height", 3.4)):
        try:
            return max(1, min(35, round(float(t[k].split()[0]) / per)))
        except (KeyError, ValueError, IndexError):
            pass
    r = rnd("tang", key)
    if size < 18:
        return 1 + (r > 0.5)
    if size > 900:
        return 4 + int(r * 4)
    if size > 350:
        return 3 + int(r * 4)
    return (2, 2, 3, 3, 3, 4, 4, 5)[int(r * 8)] if old else (3, 3, 4, 4, 5, 5, 6, 7)[int(r * 8)]


def build(preview=None):
    with open(area.SRC, encoding="utf-8") as f:
        data = json.load(f)
    area.SPACE, area.TRUE_SIZE = 14.0, True      # không thu nhỏ thì phố chỉ cần cách nhau đúng như ngoài đời
    net, _, _ = area.build(data, RECT, 1.0)
    soften(net)
    net.straighten()
    net.open_traps()
    out = area.export(data, net, RECT, 1.0)
    out["parks"] = [tidy([game(q) for q in e["geometry"]][:-1]) for e in load("that_canh")
                    if e.get("tags", {}).get("leisure") in ("park", "garden") and len(e.get("geometry", ())) > 3]
    area.check(out)

    raw = houses()
    grid = Cells(20.0)
    for i, (r, _) in enumerate(raw):
        grid.put(i, min(p[0] for p in r), min(p[1] for p in r), max(p[0] for p in r), max(p[1] for p in r))
    road_widths(out, raw, lambda p: any(area.in_ring(p, raw[i][0]) for i in grid.at(p)))

    roads = Cells(20.0)
    for e in out["edges"]:
        a, b, half = out["nodes"][e[0]], out["nodes"][e[1]], e[5] / 2 + e[6]
        g = half + 7
        roads.put((a, b, half), min(a[0], b[0]) - g, min(a[1], b[1]) - g, max(a[0], b[0]) + g, max(a[1], b[1]) + g)
    on_road = lambda p, more=0.0: any(area.seg_near(p, a, b)[0] < h + more for a, b, h in roads.at(p))

    old = area.OLD_QUARTER
    cx, cz = (RECT[0] + RECT[2]) / 2, (RECT[1] + RECT[3]) / 2
    marks, kept, lost = {}, [], 0
    for r, t in raw:
        c = (sum(p[0] for p in r) / len(r), sum(p[1] for p in r) / len(r))
        name = t.get("name", "")
        if name in MARKS:
            marks[MARKS[name]] = {"ring": [[round(v, 1) for v in p] for p in r]}
            continue
        if abs(c[0]) > out["size"][0] / 2 + PAD or abs(c[1]) > out["size"][1] / 2 + PAD:
            continue
        size = signed(r)
        q = tidy(push_out(densify(r, roads.at), roads.at))
        if len(q) < 3 or signed(q) < max(7.0, size * 0.3) or on_road((sum(p[0] for p in q) / len(q), sum(p[1] for p in q) / len(q)), -0.5):
            lost += 1
            continue
        kept.append((q, t, signed(q), area.in_ring((c[0] + cx, c[1] + cz), old)))

    out["marks"] = marks
    # sân đền và cầu Thê Húc được vẽ như nhà: đã có mẫu riêng
    wet = [w["ring"] for w in out["water"] if not w["river"]]
    pen = marks["thapbut"]["ring"][0]
    kept = [h for h in kept if not area.in_ring(pen, h[0]) and not any(area.in_ring(area.lerp(h[0][0], h[0][len(h[0]) // 2], 0.5), w) for w in wet)]
    grid = Cells(20.0)
    for i, h in enumerate(kept):
        r = h[0]
        grid.put(i, min(p[0] for p in r), min(p[1] for p in r), max(p[0] for p in r), max(p[1] for p in r))
    trees, grass, paths = [], [], []
    near_rect = lambda p: abs(p[0]) < out["size"][0] / 2 + PAD and abs(p[1]) < out["size"][1] / 2 + PAD
    for e in load("that_canh"):
        t = e.get("tags", {})
        name = t.get("name", "")
        if name in MARKS or name in POINTS:
            g = [game(q) for q in (e.get("geometry") or [e])]
            marks.setdefault(MARKS.get(name) or POINTS[name], {"ring": [[round(v, 1) for v in p] for p in g]})
            continue
        if t.get("natural") == "tree":
            p = game(e)
            if near_rect(p) and not any(area.in_ring(p, kept[i][0]) for i in grid.at(p)) and not on_road(p, -1.0):
                trees.append([round(v, 1) for v in p])
            continue
        g = [game(q) for q in e.get("geometry", ())]
        if len(g) < 2 or not near_rect(g[0]):
            continue
        if t.get("natural") == "tree_row":
            trees += [[round(v, 1) for v in p] for p in area.resample(g, 9.0) if not on_road(p, -1.0)]
        elif t.get("landuse") in ("grass", "flowerbed") or t.get("leisure") in ("park", "garden"):
            r = tidy(g[:-1])
            if len(r) > 2:
                grass.append([{"grass": 0, "flowerbed": 1}.get(t.get("landuse"), 2)] + [round(v * 10) for p in r for v in p])
        elif t.get("highway") in ("footway", "pedestrian", "path", "steps") and t.get("footway") not in ("crossing", "sidewalk") and t.get("tunnel") != "yes":
            if t.get("area") == "yes" or (t["highway"] == "pedestrian" and g[0] == g[-1]):
                paths.append([0] + [round(v * 10) for p in tidy(g[:-1]) for v in p])
            elif not t.get("bridge"):
                paths.append([24] + [round(v * 10) for p in area.simplify(g, 0.3) for v in p])
    out["paths"] = paths
    extra = fill_gaps(out, kept, lambda p, me: any(area.in_ring(p, kept[i][0]) for i in grid.at(p)), on_road)
    for h in extra:
        r = h[0]
        grid.put(len(kept), min(p[0] for p in r), min(p[1] for p in r), max(p[0] for p in r), max(p[1] for p in r))
        kept.append(h)
    del out["parks"]
    blocked = lambda p, me: any(i != me and area.in_ring(p, kept[i][0]) for i in grid.at(p))
    rows, faces = [], collections.Counter()
    for i, (r, t, size, is_old) in enumerate(kept):
        codes = ""
        for k in range(len(r)):      # cạnh k nối đỉnh k tới đỉnh k + 1: P mặt phố, H hông trống, T tường chung
            a, b = r[k], r[(k + 1) % len(r)]
            l = math.dist(a, b)
            m, n = area.lerp(a, b, 0.5), ((b[1] - a[1]) / l, -(b[0] - a[0]) / l)
            code = "H"
            for d in (0.6, 1.5, 2.5, 4.0, 5.5, 8.0, 11.0, 14.0, 18.0, 22.0):
                p = (m[0] + n[0] * d, m[1] + n[1] * d)
                if blocked(p, i):
                    code = "T" if d < 2 else "H"
                    break
                if l > 2.2 and on_road(p, 0.3) and any(abs((e[1][0] - e[0][0]) * n[0] + (e[1][1] - e[0][1]) * n[1]) < 0.75 * math.dist(e[0], e[1])
                                                       and area.seg_near(p, e[0], e[1])[0] < e[2] + 0.3 for e in roads.at(p)):
                    code = "P"
                    break
            codes += code
            faces[code] += 1
        kind = t.get("building")
        style = 2 if kind in ("church", "cathedral", "temple", "pagoda") else (1 if size > 350 or kind in ("office", "commercial", "hotel", "government", "hospital", "retail") and size > 180 else 0)
        rows.append([floors_of(t, size, is_old, (round(r[0][0]), round(r[0][1]))), style, codes] + [round(v * 10) for p in r for v in p])

    out.update(houses=rows, trees=trees, grass=grass, paths=paths, marks=marks)
    with open(OUT, "w", encoding="utf-8", newline="\n") as f:
        json.dump(out, f, ensure_ascii=False, separators=(",", ":"))
    ws = sorted(e[5] for e in out["edges"])
    print("khu %d x %d m · %d nút, %d đoạn phố, lòng đường vừa nhất %.1f m" % (*out["size"], len(out["nodes"]), len(out["edges"]), ws[len(ws) // 2]))
    print("%d căn nhà (bỏ %d căn nằm giữa lòng phố), cạnh %s" % (len(rows), lost, dict(faces)))
    print("xếp thêm %d căn ở mặt phố chưa có hình nền" % len(extra))
    print("%d cây, %d mảng xanh, %d lối đi, mốc: %s · %d KB" % (len(trees), len(grass), len(paths), ", ".join(sorted(marks)), os.path.getsize(OUT) // 1024))
    if preview:
        draw(preview, out)


def draw(path, out, k=3.0):
    from PIL import Image, ImageDraw
    w, h = out["size"]
    img = Image.new("RGB", (int(w * k), int(h * k)), (232, 228, 220))
    d = ImageDraw.Draw(img)
    px = lambda p: ((p[0] + w / 2) * k, (p[1] + h / 2) * k)
    ring = lambda v: [px((v[i] / 10, v[i + 1] / 10)) for i in range(0, len(v), 2)]
    for a in out["water"]:
        d.polygon([px(p) for p in a["ring"]], fill=(140, 185, 175))
    for g in out["grass"]:
        d.polygon(ring(g[1:]), fill=(178, 208, 150))
    for g in out["paths"]:
        if g[0]:
            d.line(ring(g[1:]), fill=(214, 190, 160), width=int(2.4 * k))
    for e in out["edges"]:
        a, b = out["nodes"][e[0]], out["nodes"][e[1]]
        for wd, col in ((e[5] + e[6] * 2, (250, 248, 240)), (e[5], (120, 120, 128))):
            d.line([px(a), px(b)], fill=col, width=int(wd * k))
    for r in out["houses"]:
        q = ring(r[3:])
        d.polygon(q, fill=[(236, 196, 150), (200, 170, 200), (240, 150, 150)][r[1]], outline=(120, 90, 70))
        for i, c in enumerate(r[2]):
            if c == "P":
                d.line([q[i], q[(i + 1) % len(q)]], fill=(210, 30, 30), width=3)
    for x, z in out["trees"]:
        q = px((x, z))
        d.ellipse([q[0] - 6, q[1] - 6, q[0] + 6, q[1] + 6], fill=(60, 130, 60))
    for m in out["marks"].values():
        q = [px(p) for p in m["ring"]]
        if len(q) > 2:
            d.polygon(q, fill=(40, 70, 200))
    img.save(path)


if __name__ == "__main__":
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("viec", choices=["fetch", "build"])
    ap.add_argument("--preview", help="vẽ thêm ảnh PNG (cần Pillow)")
    o = ap.parse_args()
    fetch() if o.viec == "fetch" else build(o.preview)
