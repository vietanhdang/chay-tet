#!/usr/bin/env python3
"""Dán ảnh chụp thật lên mặt nhà của vài phố nổi tiếng, từ ảnh 360 trên Mapillary.

    python -I tools/pho_anh.py tai              tải ảnh dọc các phố trong STREETS về build/osm/mly (cần mã truy cập)
    python -I tools/pho_anh.py cat [--xem DIR]  cắt, nối thành assets/map/anh_pho/*.webp và anh_pho.json
    python -I tools/pho_anh.py thu              tự kiểm tra phép cắt bằng ảnh giả, không cần mạng

Mỗi đoạn phố, mỗi bên: đo máy ảnh cách mặt nhà bao xa (so các ảnh chồng nhau), chọn cho từng mét phố tấm ảnh ít bị xe và người
che nhất, khớp nét, cân màu, nối theo đường ít lệch nhất. Ảnh ghép được chia theo từng căn nhà trong ho_guom.json; cạnh nhà nào
có ảnh thì game dán ảnh, còn lại vẫn là nhà dựng 3D. Chạy lại map_real.py thì phải chạy lại `cat`.
Mã truy cập (Client Token) đặt trong build/osm/mapillary_token.txt, chỉ gửi tới graph.mapillary.com.
Ảnh: © người chụp trên Mapillary, CC BY-SA 4.0. Tệp ghép ra là bản phái sinh nên phải giữ cùng giấy phép và ghi nguồn.
"""
import argparse, collections, glob, hashlib, json, math, os, sys, time, warnings, urllib.parse, urllib.request
from concurrent.futures import ProcessPoolExecutor, ThreadPoolExecutor
import numpy as np
from PIL import Image, ImageFilter
from scipy import ndimage

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
MAP = os.path.join(ROOT, "assets", "map", "ho_guom.json")
RAW = os.path.join(ROOT, "build", "osm", "mly")
OUT = os.path.join(ROOT, "assets", "map", "anh_pho")
TOKEN = os.path.join(ROOT, "build", "osm", "mapillary_token.txt")
# giống map_real.py
RECT = (1950, 2550, 3350, 4600)
LAT0, LON0 = 21.0625, 105.8275
K = 6371008.8 * math.pi / 180
KX = K * math.cos(math.radians(LAT0))

STREETS = ["Phố Hàng Đào", "Phố Hàng Ngang", "Phố Hàng Đường", "Phố Hàng Gai", "Phố Hàng Bạc", "Phố Hàng Mã"]
PREFER = "bemaps2_hn"    # một buổi sáng nắng đi qua gần hết các phố trên: màu và bóng nắng đều nhau
BUS = [(581, -1, 45, 62), (462, 1, 33, 45)]      # xe buýt che kín cửa hàng: (đoạn, bên, từ, tới), để nhà 3D
EYE = 1.7                # máy ảnh cao hơn chân nhà
TOP = 16.0               # cao nhất còn cắt ảnh
PPM = 48                 # điểm ảnh mỗi mét
TILE = 10.0              # mỗi tấm ảnh dài chừng này mét phố; bản web giải nén ngay trong khung hình nên tấm to thì khựng
PAD = 6.0                # lấy dư hai đầu đoạn phố cho nhà ở góc
BRIGHT = 104.0           # độ sáng giữa của mặt nhà
NOI = 2                  # đổi số này khi sửa pick() hoặc strip()
STEP = 0.25              # chọn ảnh theo từng khúc này

# nén mất chút nét cho nhẹ tệp, có sẵn bản thu nhỏ, và đừng để Godot tự đổi kiểu nén khi thấy dùng trong cảnh 3D
IMPORT = """[remap]

importer="texture"
type="CompressedTexture2D"

[params]

compress/mode=1
compress/lossy_quality=0.8
mipmaps/generate=true
mipmaps/preserve_alpha_test_coverage=true
detect_3d/compress_to=0
"""


def to_game(lon, lat):
    return (lon - LON0) * KX - (RECT[0] + RECT[2]) / 2, (LAT0 - lat) * K - (RECT[1] + RECT[3]) / 2


def to_lonlat(p):
    return (p[0] + (RECT[0] + RECT[2]) / 2) / KX + LON0, LAT0 - (p[1] + (RECT[1] + RECT[3]) / 2) / K


class Line:
    """Một đoạn phố: gốc, hướng, và hướng ngang (bên +1)."""

    def __init__(self, d, i):
        e = d["edges"][i]
        self.i, self.name = i, d["names"][e[3]]
        a, b = np.array(d["nodes"][e[0]], float), np.array(d["nodes"][e[1]], float)
        self.o, self.len = a, float(np.linalg.norm(b - a))
        self.u = (b - a) / self.len
        self.n = np.array([-self.u[1], self.u[0]])
        self.half = e[5] / 2 + e[6]

    def at(self, p):
        q = np.asarray(p, float) - self.o
        return float(q @ self.u), float(q @ self.n)

    def point(self, t, s):
        return self.o + self.u * t + self.n * s


def lines(d):
    return [Line(d, i) for i, e in enumerate(d["edges"]) if d["names"][e[3]] in STREETS]


# ------------------------------------------------------------------ tải ảnh
def ask(q, token):
    # mã đi trong tiêu đề, không nằm trên đường dẫn
    req = urllib.request.Request("https://graph.mapillary.com/" + q, headers={"Authorization": "OAuth " + token})
    for k in range(5):
        try:
            return json.load(urllib.request.urlopen(req, timeout=60))
        except Exception as e:
            code = getattr(e, "code", 0)
            if code in (401, 403) or k == 4:
                sys.exit("Mapillary trả lỗi %s: %s" % (code, "mã truy cập sai hoặc hết hạn" if code in (401, 403) else e))
            time.sleep(1.5 * (k + 1))


def tai():
    if not os.path.exists(TOKEN) or not open(TOKEN, encoding="utf-8").read().strip():
        sys.exit("Chưa có mã truy cập: dán Client Token vào " + os.path.relpath(TOKEN, ROOT))
    token = open(TOKEN, encoding="utf-8").read().strip()
    d = json.load(open(MAP, encoding="utf-8"))
    ls = lines(d)
    cells = {(int(p[0] // 50), int(p[1] // 50)) for l in ls for t in np.arange(-10, l.len + 10, 10) for p in [l.point(t, 0)]}

    def cell(k):
        a, b = to_lonlat((k[0] * 50, k[1] * 50)), to_lonlat((k[0] * 50 + 50, k[1] * 50 + 50))
        q = {"fields": "id,captured_at,computed_geometry,computed_rotation,sequence,creator", "is_pano": "true", "limit": 1000,
             "bbox": "%.7f,%.7f,%.7f,%.7f" % (a[0], b[1], b[0], a[1])}
        return ask("images?" + urllib.parse.urlencode(q), token).get("data", [])
    with ThreadPoolExecutor(8) as p:
        found = {i["id"]: i for r in p.map(cell, sorted(cells)) for i in r if "computed_geometry" in i and "computed_rotation" in i}
    use = {}
    for l in ls:
        seqs = collections.defaultdict(list)
        for i in found.values():
            t, s = l.at(to_game(*i["computed_geometry"]["coordinates"]))
            if -PAD - 4 < t < l.len + PAD + 4 and abs(s) < 7:
                seqs[i["sequence"]].append({"id": i["id"], "t": t, "s": s, "r": i["computed_rotation"], "by": i["creator"]["username"], "at": i["captured_at"]})
        part = lambda v: len({int(c["t"] // 5) for c in v if 0 < c["t"] < l.len}) * 5 / l.len
        good = lambda v: part(v) + (0.25 if v[0]["by"] == PREFER else 0)
        if not seqs:
            continue
        v = sorted(max(seqs.values(), key=good), key=lambda c: c["t"])
        keep = []
        for c in v:      # đứng đợi đèn đỏ thì có cả chục ảnh một chỗ
            if not keep or c["t"] - keep[-1]["t"] > 1.8:
                keep.append(c)
        use[l.i] = keep
        print("%-16s đoạn %3d dài %3.0f m: %d ảnh của %s, phủ %d%%" % (l.name, l.i, l.len, len(keep), keep[0]["by"], min(100, part(v) * 100)))
    os.makedirs(RAW, exist_ok=True)

    def one(i):
        f = os.path.join(RAW, i + ".jpg")
        if not os.path.exists(f):
            url = ask(i + "?fields=thumb_original_url", token)["thumb_original_url"]
            with urllib.request.urlopen(url, timeout=120) as r, open(f + ".tam", "wb") as w:
                w.write(r.read())
            os.replace(f + ".tam", f)
    ids = sorted({c["id"] for v in use.values() for c in v})
    with ThreadPoolExecutor(8) as p:
        list(p.map(one, ids))
    json.dump({str(k): v for k, v in use.items()}, open(os.path.join(RAW, "pho.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    print("%d ảnh trong %s" % (len(ids), os.path.relpath(RAW, ROOT)))


# ------------------------------------------------------------------ chiếu ảnh
def rot(v):
    """Vectơ trục-góc của OpenSfM (đông, bắc, trên sang hệ máy ảnh: phải, xuống, trước)."""
    v = np.asarray(v, float)
    a = np.linalg.norm(v)
    if a < 1e-9:
        return np.eye(3)
    k = v / a
    X = np.array([[0, -k[2], k[1]], [k[2], 0, -k[0]], [-k[1], k[0], 0]])
    return np.eye(3) + math.sin(a) * X + (1 - math.cos(a)) * X @ X


def pixels(R, ray, w, h):
    """Tia trong hệ đông-bắc-trên -> toạ độ trên ảnh 360."""
    c = ray @ R.T
    lon = np.arctan2(c[..., 0], c[..., 2])
    lat = np.arctan2(-c[..., 1], np.hypot(c[..., 0], c[..., 2]))
    return (lon / (2 * math.pi) + 0.5) * w - 0.5, (0.5 - lat / math.pi) * h - 0.5


def sample(img, x, y):
    h, w = img.shape[:2]
    x0, y0 = np.floor(x).astype(int), np.floor(y).astype(int)
    fx, fy = (x - x0)[..., None], (y - y0)[..., None]
    g = lambda yy, xx: img[np.clip(yy, 0, h - 1), xx % w].astype(np.float32)
    return (g(y0, x0) * (1 - fx) + g(y0, x0 + 1) * fx) * (1 - fy) + (g(y0 + 1, x0) * (1 - fx) + g(y0 + 1, x0 + 1) * fx) * fy


def look(c, img, l, side, far, ts, ys):
    """Mặt nhà nhìn từ một ảnh 360: cột theo mét dọc phố, hàng theo độ cao."""
    dt = ts - c["t"]
    size = np.broadcast_shapes(np.shape(dt), np.shape(ys))
    e, s = l.u[0] * dt + l.n[0] * side * far, l.u[1] * dt + l.n[1] * side * far      # z của game hướng nam
    x, y = pixels(rot(c["r"]), np.stack([np.broadcast_to(v, size) for v in (e, -s, ys - EYE)], -1), img.shape[1], img.shape[0])
    return sample(img, x, y)


def shift(a, b, m=24, n=6):
    """Độ lệch (cột, hàng) để b khớp a nhất, so bằng nét chứ không bằng màu; kèm độ tin cậy. Lệch ít được ưu tiên hơn, vì cửa cuốn, lan can lặp lại đều."""
    g = []
    for v in (a, b):
        v = ndimage.gaussian_filter(np.log(v.mean(-1) + 12), 1.6)
        g.append(np.stack([np.diff(v, axis=1)[1:], np.diff(v, axis=0)[:, 1:]]).astype(np.float32))
    H, W = g[0].shape[1:]
    core, best = g[0][:, n:-n, m:-m], (-2.0, 0, 0)
    one = (core ** 2).sum()
    for dy in range(-n, n + 1):
        for dx in range(-m, m + 1):
            q = g[1][:, n + dy:H - n + dy, m + dx:W - m + dx]
            v = float((core * q).sum() / (np.sqrt(one * (q ** 2).sum()) + 1e-6)) - 0.1 * (abs(dx) / m) ** 2 - 0.05 * abs(dy) / n
            best = max(best, (v, dx, dy))
    return best


def seam(cost):
    """Đường cắt từ trên xuống đi qua chỗ hai ảnh giống nhau nhất."""
    H, W = cost.shape
    acc = cost.copy()
    for y in range(1, H):
        p = np.pad(acc[y - 1], 1, constant_values=np.inf)
        acc[y] += np.minimum(np.minimum(p[:-2], p[2:]) + 1.0, p[1:-1])
    x = np.zeros(H, int)
    x[-1] = acc[-1].argmin()
    for y in range(H - 2, -1, -1):
        lo, hi = max(x[y + 1] - 1, 0), min(x[y + 1] + 2, W)
        x[y] = lo + acc[y, lo:hi].argmin()
    return x


def opened(c, raw):
    return np.asarray(Image.open(os.path.join(raw, c["id"] + ".jpg")).convert("RGB"))


def grads(a):
    g = a.mean(-1)
    return np.stack([np.diff(g, axis=1)[1:], np.diff(g, axis=0)[:, 1:]])


FARS = 2.2 * 1.065 ** np.arange(31)      # từ 2,2 tới 14,5 m, càng gần càng chia mịn


def depth(l, cams, wall, raw):
    """Vệt máy ảnh cách mặt nhà mỗi bên bao xa. Đoán sai thì cùng một căn nhà nhìn từ hai chỗ đứng sẽ lệch nhau dọc phố, nên lấy
    khoảng cách mà các cặp ảnh trùng khít nhất; hai bên cộng lại không được xa bề rộng phố trong bản đồ."""
    s0 = float(np.median([c["s"] for c in cams]))
    pairs = []
    for i, a in enumerate(cams):
        b = next((b for b in cams[i + 1:] if b["t"] - a["t"] > 3.5), None)
        if b and b["t"] - a["t"] < 8:
            pairs.append((a, b))
    pairs = pairs[::max(1, len(pairs) // 22)]
    score = np.zeros((2, len(FARS)))
    q, m = 0.08, 2
    for a, b in pairs:
        im = [np.asarray(Image.open(os.path.join(raw, c["id"] + ".jpg")).convert("RGB").resize((2048, 1024)).filter(ImageFilter.GaussianBlur(1.5))) for c in (a, b)]
        mid = (a["t"] + b["t"]) / 2
        gt, gy = np.meshgrid(np.arange(mid - 4, mid + 4, q), np.arange(7.0, 1.8, -q))
        for j, side in enumerate((-1, 1)):
            for k, far in enumerate(FARS):
                g = [grads(look(c, v, l, side, max(1.5, far - side * (c["s"] - s0)), gt, gy)) for c, v in zip((a, b), im)]
                H, W = g[0].shape[1:]
                core = g[0][:, m:-m, m:-m]
                n = math.sqrt((core ** 2).sum()) + 1e-6
                score[j, k] += max(float((core * p).sum()) / (n * math.sqrt((p ** 2).sum()) + 1e-6)
                                   for y in range(-m, m + 1) for x in range(-m, m + 1) for p in [g[1][:, m + y:H - m + y, m + x:W - m + x]]) / len(pairs)
    score = ndimage.gaussian_filter1d(score, 0.8, axis=1)
    norm = (score - np.median(score, 1, keepdims=True)) / (score.max(1, keepdims=True) - np.median(score, 1, keepdims=True) + 0.02)
    wide = FARS[:, None] + FARS[None] - (wall[-1] + wall[1])
    both = norm[0][:, None] + norm[1][None] - (np.maximum(np.abs(wide) - 1.0, 0) / 3.0) ** 2
    i, j = np.unravel_index(both.argmax(), both.shape)

    def fine(row, k):      # đỉnh nằm giữa hai mức thử
        if 0 < k < len(FARS) - 1:
            a, b, c = row[k - 1:k + 2]
            if a - 2 * b + c < 0:
                return float(FARS[k] * 1.065 ** np.clip((a - c) / (2 * (a - 2 * b + c)), -0.5, 0.5))
        return float(FARS[k])
    out = {-1: fine(score[0], i), 1: fine(score[1], j), "s0": s0, "khớp": (float(score[0, i]), float(score[1, j]))}
    # các cặp ảnh còn lệch đều về một phía thì khoảng cách vẫn sai: chỉnh theo đúng độ lệch đó
    for side in (-1, 1):
        for _ in range(3):
            k = []
            for a, b in pairs[::max(1, len(pairs) // 12)]:
                mid = (a["t"] + b["t"]) / 2
                gt, gy = np.meshgrid(np.arange(mid - 3.4, mid + 3.4, 0.07), np.arange(7.5, 0.9, -0.07))
                v = [look(c, np.asarray(Image.open(os.path.join(raw, c["id"] + ".jpg")).convert("RGB").resize((2048, 1024))), l, side, f, gt, gy) for c, f in zip((a, b), reach((a, b), side, out))]
                fit, dx, _ = shift(*v)
                if fit > 0.12:
                    k.append(dx * 0.07 / (b["t"] - a["t"]))
            if len(k) < 4 or abs(np.median(k)) < 0.02:
                break
            out[side] = float(np.clip(out[side] / (1 - np.clip(np.median(k), -0.3, 0.25)), 2.0, 16.0))
    out["rộng"] = out[-1] + out[1] - wall[-1] - wall[1]
    return out


def reach(cams, side, far):
    return [max(1.8, far[side] - side * (c["s"] - far["s0"])) for c in cams]


def pick(l, cams, side, far, ts, raw):
    """Mỗi khúc phố lấy ảnh nào: đứng gần, và phần sát đất không khác hẳn những ảnh khác (xe, người chắn ngang)."""
    q = 0.12
    gy = np.arange(3.6, 0.2, -q)[:, None]
    n = len(ts)
    cost = np.full((len(cams), n), 1e3, np.float32)
    view = np.full((len(cams), len(gy), n, 3), np.nan, np.float32)
    for i, c in enumerate(cams):
        k = np.nonzero(np.abs(ts - c["t"]) < 7.5)[0]
        if len(k):
            im = np.asarray(Image.open(os.path.join(raw, c["id"] + ".jpg")).convert("RGB").resize((1024, 512)))
            view[i][:, k] = look(c, im, l, side, far[i], ts[k][None], gy)
            cost[i, k] = (np.abs(ts[k] - c["t"]) / 2.2) ** 2
    with warnings.catch_warnings(), np.errstate(all="ignore"):
        warnings.simplefilter("ignore")      # chỗ không có ảnh nào
        mid = np.nanmedian(view, 0)
        odd = np.abs(view - mid).max(-1) > 60
        some = np.isfinite(view[..., 0]).sum(0).max(0) >= 3      # có từ ba ảnh trở lên mới biết ảnh nào lạ
    odd = np.where(some[None], odd.mean(1), 0)
    cost += np.maximum(odd - 0.22, 0) * 26
    # đường đi rẻ nhất: đổi ảnh thì tốn thêm một ít
    acc, back = cost[:, 0].copy(), np.zeros((len(cams), n), int)
    for x in range(1, n):
        j = int(acc.argmin())
        stay = acc <= acc[j] + 2.2
        back[:, x] = np.where(stay, np.arange(len(cams)), j)
        acc = np.where(stay, acc, acc[j] + 2.2) + cost[:, x]
    r = np.zeros(n, int)
    r[-1] = acc.argmin()
    for x in range(n - 1, 0, -1):
        r[x - 1] = back[r[x], x]
    return r, cost[r, np.arange(n)] < 500


def strip(l, cams, side, far, t0, t1, raw, lap=1.0):
    """Mặt phố phẳng một bên từ t0 tới t1: (ảnh, cột nào có ảnh)."""
    W, H = int(round((t1 - t0) * PPM)), int(TOP * PPM)
    ts, ys = t0 + (np.arange(W) + 0.5) / PPM, TOP - (np.arange(H) + 0.5) / PPM
    grid = np.arange(t0 + STEP / 2, t1, STEP)
    who, ok = pick(l, cams, side, far, grid, raw)
    runs = []      # [ảnh, từ, tới]
    for x, i in enumerate(who):
        a = t0 + x * STEP
        if runs and runs[-1][0] == i:
            runs[-1][2] = a + STEP
        else:
            runs.append([int(i), a, a + STEP])
    imgs = {i: opened(cams[i], raw) for i, _, _ in runs}
    q, fix, gain = 0.05, [], [np.zeros(3)]
    for (i, _, m), (j, _, _) in zip(runs, runs[1:]):
        gt, gy = np.meshgrid(np.arange(m - 3.0, m + 3.0, q), np.arange(7.5, 0.9, -q))
        a, b = (look(cams[k], imgs[k], l, side, far[k], gt, gy) for k in (i, j))
        v, dx, dy = shift(a, b)
        fix.append((dx * q, -dy * q) if v > 0.12 else (0.0, 0.0))
        k = (a.mean(-1) > 25) & (a.mean(-1) < 215) & (b.mean(-1) > 25) & (b.mean(-1) < 215)
        step = np.log(np.median(a[k], 0) / np.maximum(np.median(b[k], 0), 1)) if k.sum() > 200 else np.zeros(3)
        gain.append(gain[-1] * 0.9 + np.clip(step * 0.4 + step.mean() * 0.6, -0.3, 0.3))
    gain = np.array(gain)
    gain = np.exp(np.clip(gain - np.median(gain, 0), -0.3, 0.3))
    out, last = np.zeros((H, W, 3), np.float32), -1
    for r, (i, a, b) in enumerate(runs):
        first, end = r == 0, r == len(runs) - 1
        col = np.nonzero((ts >= a - (0 if first else lap)) & (ts <= b + (0 if end else lap)))[0]
        if not len(col):
            continue
        t, c = ts[col], (a + b) / 2
        left = np.clip((c - t) / max(c - a, 0.3), 0, 1) if not first else t * 0
        right = np.clip((t - c) / max(b - c, 0.3), 0, 1) if not end else t * 0
        lx, ly = fix[r - 1] if not first else (0, 0)
        rx, ry = fix[r] if not end else (0, 0)
        im = look(cams[i], imgs[i], l, side, far[i], (t + (left * lx - right * rx) / 2)[None], ys[:, None] + ((left * ly - right * ry) / 2)[None]) * gain[r]
        n = last - col[0] + 1
        if n < 4:
            out[:, col] = im
        else:
            n = min(n, len(col))
            old, new = out[:, col[:n]], im[:, :n]
            cut = seam(np.abs(old - new).sum(-1) + 2.0)
            k = np.clip((np.arange(n)[None] - cut[:, None]) / 6 + 0.5, 0, 1)[..., None]
            out[:, col[:n]] = old * (1 - k) + new * k
            out[:, col[n:]] = im[:, n:]
        last = max(last, col[-1])
    return out.clip(0, 255), np.repeat(ok, int(STEP * PPM))[:W]


# ------------------------------------------------------------------ mái nhà và tán cây
def soft(m, r):
    """Trung bình trong ô vuông cạnh 2r+1."""
    p = np.pad(m.astype(np.float32), r + 1, mode="edge").cumsum(0).cumsum(1)
    n = 2 * r + 1
    return (p[n:, n:] - p[:-n, n:] - p[n:, :-n] + p[:-n, :-n])[:m.shape[0], :m.shape[1]] / n ** 2


def sky(rgb):
    """Phần trời nối liền từ mép trên xuống; dây điện, cột đèn đứng giữa trời cũng tính là trời."""
    lum, sat = rgb.mean(-1), rgb.max(-1) - rgb.min(-1)
    cold = rgb[..., 2] - rgb[..., 0]
    s = (lum > 185) & (sat < 48) & ((cold > -6) | (lum > 232)) | (cold > 12) & (lum > 140)
    lab, _ = ndimage.label(soft(s, 11) > 0.5)
    ids = np.unique(lab[0])
    m = np.isin(lab, ids[ids > 0])
    m |= s & (soft(m, 8) > 0.05)
    # tường trắng dễ bị nhầm là trời: dưới một mảng nhà thì vẫn là nhà, dưới tán lá mới đúng là trời
    lab, n = ndimage.label(~m)
    size = np.bincount(lab.ravel(), minlength=n + 1) / PPM ** 2
    wall = np.isin(lab, [k for k in range(1, n + 1) if size[k] > 0.5]) & (leaves(rgb) < 0.4)
    wall &= soft(wall, 6) > 0.8      # mép lá, cột mảnh không đỡ được gì
    # khoảng trống cao quá một tầng thì là trời thật sau cột đèn, mái hiên
    H, W = m.shape
    row = np.arange(H)[:, None]
    above = np.maximum.accumulate(np.where(m, -1, row), axis=0)
    below = np.minimum.accumulate(np.where(m, H, row)[::-1], axis=0)[::-1]
    m &= ~((np.cumsum(wall, axis=0) > 6) & (below - above < 3.6 * PPM))
    m = ndimage.binary_opening(np.pad(m, ((24, 0), (24, 24)), constant_values=True), np.ones((9, 25)))[24:, 24:-24]
    m |= ~ndimage.binary_opening(np.pad(~m, ((0, 0), (24, 24)), mode="edge"), np.ones((1, 37)))[:, 24:-24]      # vệt mảnh dựng đứng
    lab, _ = ndimage.label(~m)
    ids = np.unique(lab[-1])
    return ~np.isin(lab, ids[ids > 0])      # mẩu nào không dính xuống đất thì bỏ


def leaves(rgb):
    """Tán cây che mái: lá xanh, hoặc mảng tối lẫn đốm trời."""
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    lum = rgb.mean(-1)
    green = (g > r + 6) & (g > b + 6)
    spot = (soft(lum > 170, 10) > 0.05) & (soft(lum < 75, 10) > 0.3)
    return soft(green | spot, 14)


def roofline(rgb, m):
    """Mỗi cột cao tới đâu vẫn còn liền nhà từ dưới lên, và cột nào bị tán cây che."""
    H, W = m.shape
    solid = np.cumsum(m[::-1], axis=0) < 5
    leaf = leaves(rgb) > 0.5
    ys = TOP - (np.arange(H) + 0.5) / PPM
    return solid.sum(0) / PPM, soft((leaf & ~m & (ys[:, None] > 4.6)).sum(0)[None] > 2.2 * PPM, int(0.7 * PPM))[0] > 0.5


def balance(rgb, m):
    """Bên khuất nắng thì tối, bên có nắng thì cháy: đưa cả hai về gần cùng một mức sáng, bớt ám màu."""
    k = ~m
    k[:-int(9 * PPM)] = False
    mid = np.median(rgb[k][::97], 0)
    g = np.clip(BRIGHT / mid.mean(), 0.8, 1.55) * np.clip((mid.mean() / mid) ** 0.6, 0.85, 1.18)
    v = rgb * g
    return np.where(v > 200, 200 + 55 * (1 - np.exp(-(v - 200) / 55)), v)


def bleed(rgb, m):
    """Tô màu mép mái ngược lên phần trời, để ảnh thu nhỏ không viền trắng."""
    first = np.minimum((~m).argmax(0) + 3, len(rgb) - 1)
    return np.where(m[..., None], rgb[first, np.arange(rgb.shape[1])][None], rgb)


# ------------------------------------------------------------------ chia ảnh cho từng căn nhà
def fronts(d, ls):
    """Cạnh giáp phố của từng căn: {(đoạn, bên): [[t0, t1, xa tim, nhà, cạnh, xuôi chiều]]}."""
    out = collections.defaultdict(list)
    for h, v in enumerate(d["houses"]):
        if v[1] == 2:
            continue
        r = [(v[i] / 10, v[i + 1] / 10) for i in range(3, len(v), 2)]
        for k, code in enumerate(v[2]):
            if code != "P":
                continue
            p, q = r[k], r[(k + 1) % len(r)]
            best = None
            for l in ls:
                (tp, sp), (tq, sq) = l.at(p), l.at(q)
                mid, s = (tp + tq) / 2, (sp + sq) / 2
                if abs(tq - tp) < 0.8 * math.dist(p, q) or not -1.0 < mid < l.len + 1.0 or not l.half - 0.5 < abs(s) < 15 or sp * sq < 0:
                    continue
                # mặt nhà phải quay ra phía đường
                if (tq - tp) * s > 0 and (best is None or abs(s) < best[0]):
                    best = (abs(s), l, tp, tq, 1 if s > 0 else -1)
            if best:
                s, l, tp, tq, side = best
                out[l.i, side].append([min(tp, tq), max(tp, tq), s, h, k, tp < tq])
    for v in out.values():
        v.sort()
    return out


def crossing(d, l, p):
    """Chỗ này có con đường khác đi qua không."""
    for i, e in enumerate(d["edges"]):
        if i != l.i:
            a, b = np.array(d["nodes"][e[0]]), np.array(d["nodes"][e[1]])
            t = np.clip((p - a) @ (b - a) / ((b - a) @ (b - a)), 0, 1)
            if np.linalg.norm(p - a - (b - a) * t) < e[5] / 2 + e[6] + 0.2:
                return True
    return False


def one_side(job):
    l, cams, side, far, fs, raw, see = job
    far = reach(cams, side, far)
    t0, t1 = -PAD, l.len + PAD
    # nối ảnh là khâu lâu nhất: lưu lại, chỉ làm lại khi ảnh, khoảng cách hay cách nối đổi
    key = hashlib.md5(repr((cams, np.round(far, 2).tolist(), t0, t1, PPM, TOP, EYE, STEP, NOI)).encode()).hexdigest()[:16]
    keep = os.path.join(raw, "dai_%d_%d_%s.npz" % (l.i, side, key))
    if os.path.exists(keep):
        z = np.load(keep)
        rgb, ok = z["rgb"].astype(np.float32), z["ok"]
    else:
        rgb, ok = strip(l, cams, side, far, t0, t1, raw)
        for old in glob.glob(os.path.join(raw, "dai_%d_%d_*.npz" % (l.i, side))):
            os.remove(old)
        np.savez(keep, rgb=rgb.astype(np.uint8), ok=ok)
    at = t0 + (np.arange(len(ok)) + 0.5) / PPM
    for i, b, x, y in BUS:
        if (i, b) == (l.i, side):
            ok &= (at < x) | (at > y)
    m = sky(rgb)
    top, tree = roofline(rgb, m)
    H = rgb.shape[0]
    rgb = balance(rgb, m)
    if see:
        v = rgb.copy()
        v[m] = (255, 0, 255)
        v[:12, tree] = (0, 160, 0)
        v[-12:, ~np.resize(ok, v.shape[1])] = (255, 0, 0)
        for f in fs:
            x = int((f[0] - t0) * PPM)
            if 0 < x < v.shape[1]:
                v[-60:, x:x + 3] = (0, 255, 255)
        v = v[:, ::-side]      # nhìn từ lòng đường
        Image.fromarray(v.clip(0, 255).astype(np.uint8)).resize((v.shape[1] // 3, H // 3)).save(os.path.join(see, "%s_%d_%s.jpg" % (l.name[4:].replace(" ", ""), l.i, "tay" if side < 0 else "dong")), quality=88)
    return l.i, side, bleed(rgb, m).astype(np.uint8), m, top, tree, ok


def cat(raw=RAW, out=OUT, see=None):
    f = os.path.join(raw, "pho.json")
    if not os.path.exists(f):
        sys.exit("Chưa có ảnh, chạy `tai` trước.")
    use = json.load(open(f, encoding="utf-8"))
    d = json.load(open(MAP, encoding="utf-8"))
    ls = [l for l in lines(d) if len(use.get(str(l.i), ())) > 3]
    fs = fronts(d, lines(d))
    walls = {l.i: {s: max(l.half, float(np.median([v[2] for v in fs[l.i, s]]))) if fs[l.i, s] else l.half + 0.2 for s in (-1, 1)} for l in ls}
    if see:
        os.makedirs(see, exist_ok=True)
    ls.sort(key=lambda l: -l.len)
    with ProcessPoolExecutor(min(12, os.cpu_count() or 4)) as p:
        clock = time.time()
        far = dict(zip([l.i for l in ls], p.map(depth, ls, [use[str(l.i)] for l in ls], [walls[l.i] for l in ls], [raw] * len(ls))))
        for l in ls:
            f = far[l.i]
            print("%-16s đoạn %3d: máy ảnh tới nhà %.1f / %.1f m (khớp %.2f / %.2f), rộng hơn bản đồ %+.1f m" % (l.name, l.i, f[-1], f[1], *f["khớp"], f["rộng"]))
        print("đo %d s" % (time.time() - clock))
        done = list(p.map(one_side, [(l, use[str(l.i)], s, far[l.i], fs[l.i, s], raw, see) for l in ls for s in (-1, 1)]))
    print("ghép xong %d s" % (time.time() - clock))
    os.makedirs(out, exist_ok=True)
    for old in glob.glob(os.path.join(out, "*.webp*")):
        os.remove(old)
    by = {l.i: l for l in ls}
    pics, tiles, houses, fills, trees = [], [], collections.defaultdict(list), [], []
    for i, side, rgb, m, top, tree, ok in done:
        l = by[i]
        x = lambda t: int(round((t + PAD) * PPM))
        W = rgb.shape[1]
        parts = []      # [t0, t1, nhà, cạnh, xuôi chiều, xa]
        end, last = None, None
        for a, b, s, h, k, fwd in fs[i, side]:
            a, b = max(a, -PAD), min(b, l.len + PAD)
            if b - a < 0.6 or ok[x(a):x(b)].mean() < 0.9:
                continue
            if end is not None and a - end > 0.12:      # khe giữa hai căn
                gap, dist = (end + a) / 2, min(last, s)
                if a - end < 12 and not crossing(d, l, l.point(gap, side * (dist + 0.5))) and ok[x(end):x(a)].all():
                    parts.append([end, a, -1, 0, True, dist])
            parts.append([a, b, h, k, fwd, s])
            if end is None or b > end:
                end, last = b, s
        # gom các căn liền nhau thành từng tấm
        k = 0
        while k < len(parts):
            j, t0 = k, parts[k][0]
            while j + 1 < len(parts) and parts[j + 1][1] - t0 < TILE:
                j += 1
            t1 = max(p[1] for p in parts[k:j + 1])
            xa, xb = max(0, x(t0) - 2), min(W, x(t1) + 2)
            high = min(TOP, float((~m[:, xa:xb]).any(1)[::1].sum()) / PPM + 0.2)
            y0 = int((TOP - high) * PPM)
            name = "%d_%s_%d" % (i, "t" if side < 0 else "d", round((t0 + PAD) * 10))
            pics.append((np.dstack([rgb, np.where(m, 0, 255)]).astype(np.uint8)[y0:, xa:xb], os.path.join(out, name + ".webp")))
            u = lambda t: round(((t + PAD) * PPM - xa) / (xb - xa), 5)
            tall = (rgb.shape[0] - y0) / PPM
            for a, b, h, c, fwd, s in parts[k:j + 1]:
                roof = top[x(a):max(x(b), x(a) + 1)]
                body = round(float(np.clip(np.percentile(roof, 15), 2.6, TOP)), 2)
                if h >= 0:
                    houses[h].append([c, len(tiles), *((u(a), u(b)) if fwd else (u(b), u(a))), body])
                elif body > 2.7:
                    p, q = l.point(a, side * s), l.point(b, side * s)
                    if side < 0:      # cùng chiều vòng với cạnh nhà
                        p, q, a, b = q, p, b, a
                    fills.append([len(tiles), *[round(float(v), 2) for v in (*p, *q)], u(a), u(b), body])
            tiles.append([name, round(tall, 3)])
            k = j + 1
        # cây che mặt nhà: trồng cây 3D đúng chỗ
        run = np.flatnonzero(np.diff(np.r_[0, tree.astype(int), 0])).reshape(-1, 2)
        for a, b in run:
            w = (b - a) / PPM
            for z in range(max(1, round(w / 9))):
                t = (a + (b - a) * (z + 0.5) / max(1, round(w / 9))) / PPM - PAD
                if w > 2.5 and 3 < t < l.len - 3:
                    q = l.point(t, side * (l.half - 0.9))
                    trees.append([round(float(q[0]), 1), round(float(q[1]), 1), 9.5, round(min(8.0, max(5.0, w)), 1)])
    # ảnh gộp nhỏ của mọi tấm, dùng khi còn ở xa
    small = [Image.fromarray(v).resize((max(8, v.shape[1] // 6), max(8, v.shape[0] // 6)), Image.LANCZOS) for v, _ in pics]
    x = y = tall = 0
    spot = []
    for v in small:
        if x + v.width + 8 > 2048:
            x, y, tall = 0, y + tall + 8, 0
        spot.append((x + 4, y + 4))
        x, tall = x + v.width + 8, max(tall, v.height)
    far = Image.new("RGBA", (2048, (y + tall + 8 + 3) // 4 * 4))
    for v, at, t in zip(small, spot, tiles):
        for dx, dy in ((-3, 0), (3, 0), (0, 3)):      # viền cùng màu, để thu nhỏ không lẫn sang tấm bên
            far.paste(v, (at[0] + dx, at[1] + dy))
        far.paste(v, at)
        t += [round(q, 6) for q in (at[0] / far.width, at[1] / far.height, v.width / far.width, v.height / far.height)]
    pics.append((np.asarray(far), os.path.join(out, "xa.webp")))
    for _, f in pics:
        with open(f + ".import", "w", encoding="utf-8", newline="\n") as w:
            w.write(IMPORT)
    with ThreadPoolExecutor(12) as p:
        list(p.map(lambda v: Image.fromarray(v[0]).save(v[1], quality=84, method=5), pics))
    who = collections.Counter(c["by"] for l in ls for c in use[str(l.i)])
    sign = hashlib.md5(json.dumps(d["houses"]).encode()).hexdigest()[:12]
    json.dump({"source": "Mapillary, CC BY-SA 4.0: " + ", ".join(sorted(who)), "streets": sorted({l.name for l in ls}), "map": sign, "count": len(d["houses"]),
               "tiles": tiles, "houses": houses, "fills": fills, "trees": trees, "images": sorted({c["id"] for l in ls for c in use[str(l.i)]})},
              open(out + ".json", "w", encoding="utf-8", newline="\n"), ensure_ascii=False, separators=(",", ":"))
    size = sum(os.path.getsize(q) for q in glob.glob(os.path.join(out, "*.webp")))
    print("%d tấm, %.1f MB · %d căn dán ảnh, %d khe lấp, %d cây" % (len(tiles), size / 1e6, len(houses), len(fills), len(trees)))


# ------------------------------------------------------------------ tự kiểm tra
def fake(raw, l, walls, off):
    """Ảnh 360 giả: hai dãy nhà vẽ sẵn, máy ảnh nghiêng ngả như đầu người đi xe, vị trí ghi lệch đi `off`."""
    from PIL import ImageDraw
    os.makedirs(raw, exist_ok=True)
    rng = np.random.default_rng(5)
    L, P, T = l.len + 40, 40, -20.0
    pic = {}
    for side in (-1, 1):
        im = Image.new("RGB", (int(L * P), int(TOP * P)), (226, 232, 238))
        dr, t = ImageDraw.Draw(im), 0.0
        while t < L:
            w, hh = rng.uniform(3, 6), rng.uniform(5, 13)
            c = tuple(int(v) for v in rng.uniform(60, 180, 3))
            dr.rectangle([t * P, (TOP - hh) * P, (t + w) * P - 2, TOP * P], fill=c)
            for f in range(int(hh // 3)):
                a = rng.uniform(.15, .4)
                dr.rectangle([(t + w * a) * P, (TOP - f * 3 - 2.4) * P, (t + w * (a + .4)) * P, (TOP - f * 3 - 1) * P], fill=(40, 45, 50))
            t += w
        pic[side] = np.asarray(im)
    W, H = 2048, 1024
    lon = ((np.arange(W) + 0.5) / W - 0.5) * 2 * math.pi
    lat = (0.5 - (np.arange(H) + 0.5) / H) * math.pi
    lon, lat = np.meshgrid(lon, lat)
    cam = np.stack([np.cos(lat) * np.sin(lon), -np.sin(lat), np.cos(lat) * np.cos(lon)], -1)
    head = math.atan2(l.u[0], -l.u[1])
    cams = []
    for i, t in enumerate(np.arange(-8, l.len + 9, 3.2)):
        a = head + rng.uniform(-.5, .5)
        base = np.array([[math.cos(a), -math.sin(a), 0], [0, 0, -1], [math.sin(a), math.cos(a), 0]])
        R = rot(rng.uniform(-.12, .12, 3)) @ base
        ang = math.acos(max(-1, min(1, (np.trace(R) - 1) / 2)))
        v = np.array([R[2, 1] - R[1, 2], R[0, 2] - R[2, 0], R[1, 0] - R[0, 1]]) / (2 * math.sin(ang)) * ang
        s = float(rng.uniform(-1, 1))
        w = cam @ R
        g = np.stack([w[..., 0], -w[..., 1]], -1)
        along, across = g @ l.u, g @ l.n
        img = np.full((H, W, 3), 228, np.uint8)
        img[w[..., 2] < 0] = (110, 110, 112)
        for side in (-1, 1):
            k = (walls[side] - s * side) / np.where(across * side > 1e-3, across * side, np.nan)
            tt, yy = t + along * k, EYE + w[..., 2] * k
            hit = np.isfinite(k) & (yy > 0) & (yy < TOP) & (tt > T) & (tt < T + L)
            img[hit] = pic[side][((TOP - yy[hit]) * P).astype(int).clip(0, int(TOP * P) - 1), ((tt[hit] - T) * P).astype(int).clip(0, int(L * P) - 1)]
        Image.fromarray(img).save(os.path.join(raw, "g%d.jpg" % i), quality=92)
        cams.append({"id": "g%d" % i, "t": float(t), "s": s - off, "r": v.tolist(), "by": "ảnh giả"})
    return cams, pic, P, T


def thu():
    raw = os.path.join(ROOT, "build", "osm", "mly_thu")
    l = lines(json.load(open(MAP, encoding="utf-8")))[-1]
    l.len = min(l.len, 45.0)
    walls, off = {-1: 6.5, 1: 7.5}, 1.8
    cams, pic, P, T = fake(raw, l, walls, off)
    got = depth(l, cams, walls, raw)
    want = {s: walls[s] - s * (got["s0"] + off) for s in walls}
    print("xa %.1f / %.1f m, đo ra %.1f / %.1f m" % (want[-1], want[1], got[-1], got[1]))
    bad = max(abs(got[s] - want[s]) for s in walls) > 0.45
    for side in (-1, 1):
        far = reach(cams, side, {**got, side: want[side]})
        im, ok = strip(l, cams, side, far, 0.0, 40.0, raw)
        real = Image.fromarray(pic[side][:, int(-T * P):int((40 - T) * P)]).resize((im.shape[1], im.shape[0]))
        rate = float((np.abs(im - np.asarray(real, float)).max(-1) > 40).mean())
        bad |= rate > 0.04 or not ok.all()
        print("bên %d: %.2f%% điểm ảnh lệch" % (side, rate * 100))
    print("HỎNG" if bad else "ĐẠT")
    sys.exit(int(bad))


if __name__ == "__main__":
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("lam", choices=["tai", "cat", "thu"])
    ap.add_argument("--xem", help="lưu dải ảnh từng bên phố vào thư mục này để soát")
    o = ap.parse_args()
    cat(see=o.xem) if o.lam == "cat" else {"tai": tai, "thu": thu}[o.lam]()
