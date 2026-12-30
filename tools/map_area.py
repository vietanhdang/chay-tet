#!/usr/bin/env python3
"""Cắt một khu từ assets/map/hanoi.json và rút gọn thành mạng phố game chạy được.

    python -I tools/map_area.py --preview build/osm/khu_guom.png
    python -I tools/map_area.py --scale 4 --out build/osm/khu_1x4.json

Thu nhỏ tỷ lệ thì phố thật nằm sát nhau hơn bề ngang con đường trong game, nên phải:
gộp hai chiều của đường đôi làm một, bỏ phố chạy song song quá gần phố lớn hơn,
bỏ ngõ cụt, gộp các nút giao dính nhau, rồi bảo đảm từ nút nào cũng tới được mọi nút khác.
Dữ liệu: © OpenStreetMap contributors, giấy phép ODbL 1.0. Chỉ dùng thư viện chuẩn (ảnh xem trước cần Pillow).
"""
import argparse, collections, heapq, json, math, os

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
SRC = os.path.join(ROOT, "assets", "map", "hanoi.json")
OUT = os.path.join(ROOT, "build", "osm", "khu_guom.json")      # bản thu nhỏ chỉ để thử, game dùng ho_guom.json của map_real.py

# Khu thử quanh Hồ Gươm, mét thật theo gốc của hanoi.json: tây, bắc, đông, nam.
RECT = (1150, 1750, 4650, 5100)

# CityMap.Kind và nửa bề ngang (lòng đường + vỉa hè) của từng loại, phải khớp với city_map.gd.
MAIN, STREET, ALLEY, BRIDGE = 0, 1, 2, 3
HALF = {MAIN: 10.5, STREET: 7.1, ALLEY: 2.9, BRIDGE: 7.2}

JOIN = 11.0        # gần hơn mức này coi như cùng một con đường (mét trong game)
SPACE = 33.0       # hai phố song song phải cách nhau từng này mới đủ chỗ cho nhà ở giữa
STEP = 3.0
TRUE_SIZE = False  # map_real.py bật: giữ tỷ lệ thật thì ngõ là ngõ hẹp, không cần chừa chỗ như phố
ALLEY_SPACE = 9.0

# Phố nên giữ trước khi phải bỏ bớt: phố được nhắc trong truyện và phố ai cũng biết.
PREFER = ["Hàng Mã", "Hàng Đào", "Hàng Ngang", "Hàng Đường", "Hàng Bạc", "Hàng Bông", "Hàng Gai",
          "Đinh Tiên Hoàng", "Lê Thái Tổ", "Tràng Tiền", "Phố Huế", "Hàng Bài", "Trần Hưng Đạo"]

# Phố cổ không phải một phường riêng nên phải tự khoanh (mét thật).
OLD_QUARTER = [[1950, 2480], [2420, 2480], [2860, 3000], [2860, 3420], [2440, 3430], [2080, 3560], [1880, 3500], [1870, 2900]]
# Tên phường -> kiểu nhà có sẵn trong CityBuilder.PALETTE.
WARD_STYLE = {"Ba Đình": "badinh", "Tây Hồ": "tayho", "Hai Bà Trưng": "giaiphong", "Hồng Hà": "giaiphong",
              "Long Biên": "longbien", "Bồ Đề": "longbien"}
# Mốc nằm trong khu mà hanoi.json chưa có vị trí.
EXTRA = {"chodem": [2410, 3169]}
# Mốc ngoài khu và mốc bịa: chỉ cần hướng để đặt điểm đón ở mép khu.
FAR = {"phongtro": [-2600, 9000], "benhvien": [1700, 7400], "vanhdai": [-1500, 7000], "toanhaDat": [-3500, 4300],
       "vanphongHung": [-4300, 4000], "nhatamlanh": [-900, 6800]}
DECOR = {"thaprua": [2566, 3858], "ngocson": [2587, 3536]}


def is_alley(name, cls):
    return TRUE_SIZE and cls > 2 and (cls >= 6 or name.startswith(("Ngõ", "Ngách", "Hẻm")))


def lerp(a, b, t):
    return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t)


def seg_near(p, a, b):
    """Khoảng cách từ p tới đoạn ab và tỉ lệ t của chân đường vuông góc."""
    dx, dy = b[0] - a[0], b[1] - a[1]
    l2 = dx * dx + dy * dy
    t = 0.0 if l2 == 0 else max(0.0, min(1.0, ((p[0] - a[0]) * dx + (p[1] - a[1]) * dy) / l2))
    return math.dist(p, (a[0] + dx * t, a[1] + dy * t)), t


def path_len(pts):
    return sum(math.dist(pts[i], pts[i + 1]) for i in range(len(pts) - 1))


def simplify(pts, tol):
    if len(pts) < 3:
        return list(pts)
    k, far = 0, 0.0
    for i in range(1, len(pts) - 1):
        d = seg_near(pts[i], pts[0], pts[-1])[0]
        if d > far:
            k, far = i, d
    if far <= tol:
        return [pts[0], pts[-1]]
    return simplify(pts[:k + 1], tol)[:-1] + simplify(pts[k:], tol)


def resample(pts, step):
    n = max(1, int(round(path_len(pts) / step)))
    want, out, i, acc = path_len(pts) / n, [pts[0]], 0, 0.0
    for k in range(1, n):
        target = want * k
        while i < len(pts) - 2 and acc + math.dist(pts[i], pts[i + 1]) < target:
            acc += math.dist(pts[i], pts[i + 1])
            i += 1
        out.append(lerp(pts[i], pts[i + 1], (target - acc) / max(1e-9, math.dist(pts[i], pts[i + 1]))))
    return out + [pts[-1]]


def in_ring(p, ring):
    hit = False
    for i in range(len(ring)):
        a, b = ring[i - 1], ring[i]
        if (a[1] > p[1]) != (b[1] > p[1]) and p[0] < (b[0] - a[0]) * (p[1] - a[1]) / (b[1] - a[1]) + a[0]:
            hit = not hit
    return hit


class Net:
    """Mạng phố đang dựng. Cạnh: [a, b, tên, cls, oneway]; oneway=1 nghĩa là chỉ đi a -> b."""
    CELL = 40.0

    def __init__(self):
        self.pos, self.edges, self.adj, self.grid = [], {}, collections.defaultdict(set), collections.defaultdict(set)
        self._next = 0

    def node(self, p):
        self.pos.append(tuple(p))
        return len(self.pos) - 1

    def _cells(self, a, b):
        n = int(math.dist(a, b) / (self.CELL * 0.5)) + 1
        for k in range(n + 1):
            p = lerp(a, b, k / n)
            yield int(p[0] // self.CELL), int(p[1] // self.CELL)

    def add(self, a, b, name, cls, oneway):
        if a == b or self.between(a, b) is not None:
            return None
        e, self._next = self._next, self._next + 1
        self.edges[e] = [a, b, name, cls, oneway]
        self.adj[a].add(e)
        self.adj[b].add(e)
        for c in self._cells(self.pos[a], self.pos[b]):
            self.grid[c].add(e)
        return e

    def drop(self, e):
        a, b = self.edges.pop(e)[:2]
        self.adj[a].discard(e)
        self.adj[b].discard(e)
        for c in self._cells(self.pos[a], self.pos[b]):
            self.grid[c].discard(e)

    def between(self, a, b):
        return next((e for e in self.adj[a] if b in self.edges[e][:2]), None)

    def other(self, e, n):
        a, b = self.edges[e][:2]
        return b if a == n else a

    def length(self, e):
        return math.dist(self.pos[self.edges[e][0]], self.pos[self.edges[e][1]])

    def half(self, e):
        _, _, name, cls, _ = self.edges[e]
        return HALF[MAIN if cls <= 2 else (ALLEY if is_alley(name, cls) else STREET)]

    def near(self, p, r):
        """Các cạnh cách p không quá r: [(khoảng cách, cạnh, t)], gần nhất đứng đầu."""
        cx, cy, k = int(p[0] // self.CELL), int(p[1] // self.CELL), int(r // self.CELL) + 1
        found = set().union(*(self.grid.get((cx + i, cy + j), ()) for i in range(-k, k + 1) for j in range(-k, k + 1)))
        out = []
        for e in found:
            d, t = seg_near(p, self.pos[self.edges[e][0]], self.pos[self.edges[e][1]])
            if d <= r:
                out.append((d, e, t))
        return sorted(out)

    def split(self, e, t):
        """Nút trên cạnh e tại tỉ lệ t; sát đầu cạnh thì dùng luôn nút có sẵn."""
        a, b, name, cls, ow = self.edges[e]
        l = self.length(e)
        if t * l < 6.0:
            return a
        if (1 - t) * l < 6.0:
            return b
        n = self.node(lerp(self.pos[a], self.pos[b], t))
        self.drop(e)
        self.add(a, n, name, cls, ow)
        self.add(n, b, name, cls, ow)
        return n

    def cos(self, e, d):
        a, b = self.pos[self.edges[e][0]], self.pos[self.edges[e][1]]
        return ((b[0] - a[0]) * d[0] + (b[1] - a[1]) * d[1]) / max(1e-9, math.dist(a, b))

    # ------------------------------------------------------------ thêm một phố
    def insert(self, pts, name, cls, oneway):
        pts = resample(pts, STEP)
        n = len(pts)
        dirs = []
        for i in range(n):
            a, b = pts[max(0, i - 1)], pts[min(n - 1, i + 1)]
            l = max(1e-9, math.dist(a, b))
            dirs.append(((b[0] - a[0]) / l, (b[1] - a[1]) / l))
        close = [self.near(p, JOIN) for p in pts]
        # đoạn trùng với đường đã có: hai nửa ngược chiều gộp lại thành đường hai chiều
        same = collections.Counter()
        for i in range(n):
            for _, e, _ in close[i][:1]:
                c = self.cos(e, dirs[i])
                if abs(c) > 0.87 and (oneway == 0 or c < 0):
                    same[e] += 1
        for e, cnt in same.items():
            if cnt >= 3 and cnt * STEP > self.length(e) * 0.4:
                self.edges[e][4] = 0
        i = 0
        while i < n:
            if close[i]:
                i += 1
                continue
            j = i
            while j + 1 < n and not close[j + 1]:
                j += 1
            self._insert_run(pts, dirs, i, j, name, cls, oneway)
            i = j + 1

    def _insert_run(self, pts, dirs, i, j, name, cls, oneway):
        run = pts[i:j + 1]
        whole = i > 0 and j + 1 < len(pts)      # hai đầu đều chạm đường có sẵn
        if whole and path_len(run) < 12.0:
            return
        side, space = 0, ALLEY_SPACE if is_alley(name, cls) else SPACE
        for k in range(i, j + 1):
            if any(abs(self.cos(e, dirs[k])) > 0.87 and 0.0 < t < 1.0 for _, e, t in self.near(pts[k], space)):
                side += 1
        if side > 0.35 * len(run) and (whole or path_len(run) > 25.0):
            return
        ends = []
        for k, inside in ((i - 1, i > 0), (j + 1, j + 1 < len(pts))):
            hit = self.near(pts[k], JOIN + 3.0) if inside else []
            ends.append(self.split(hit[0][1], hit[0][2]) if hit else None)
        if ends[0] is not None and ends[0] == ends[1]:
            return
        line = [self.pos[ends[0]]] if ends[0] is not None else []
        line += run
        line += [self.pos[ends[1]]] if ends[1] is not None else []
        line = simplify(line, 1.0 if is_alley(name, cls) else 2.5)
        prev = ends[0] if ends[0] is not None else self.node(line[0])
        for q in line[1:-1]:
            m = self.node(q)
            self.add(prev, m, name, cls, oneway)
            prev = m
        self.add(prev, ends[1] if ends[1] is not None else self.node(line[-1]), name, cls, oneway)

    def close_gaps(self, ways, reach=80.0):
        """Phố bị đứt vì đoạn giữa quá sát phố khác thì lần theo đường thật để nối lại.
        Lượt đầu nối phố với chính nó ở chỗ đứt, lượt sau nối các đầu cụt còn lại vào phố gần nhất."""
        graph = collections.defaultdict(list)
        key = lambda p: (round(p[0], 1), round(p[1], 1))
        for pts, _, _, _ in ways:
            for a, b in zip(pts, pts[1:]):
                graph[key(a)].append(key(b))
                graph[key(b)].append(key(a))
        spots = list(graph)
        for same_name in (True, False):
            for n in list(self.adj):
                for mine in list(self.adj[n]):
                    if mine not in self.edges:
                        continue
                    name = self.edges[mine][2]
                    if same_name:
                        ends_here = name and sum(self.edges[e][2] == name for e in self.adj[n]) == 1
                    else:
                        ends_here = len(self.adj[n]) == 1
                    if ends_here:
                        self._close_one(graph, spots, n, mine, name if same_name else None, reach)

    def _close_one(self, graph, spots, n, mine, want, reach):
        here = self.pos[n]
        start = min(spots, key=lambda q: math.dist(q, here))
        heap, prev, seen = [(math.dist(start, here), start)], {start: None}, set()
        while heap:
            d, q = heapq.heappop(heap)
            if q in seen or d > reach:
                continue
            seen.add(q)
            for _, e, t in self.near(q, JOIN * 0.8):
                if n in self.edges[e][:2] or (want and self.edges[e][2] != want):
                    continue
                line, r = [], q
                while r is not None:
                    line.append(r)
                    r = prev[r]
                hit = lerp(self.pos[self.edges[e][0]], self.pos[self.edges[e][1]], t)
                line = [here] + line[::-1] + [hit]
                if self._doubles(line):
                    continue
                _, _, name, cls, _ = self.edges[mine]
                line, a = simplify(line, 4.0), n
                end = self.split(e, t)
                for p in line[1:-1]:
                    b = self.node(p)
                    self.add(a, b, name, cls, 0)
                    a = b
                self.add(a, end, name, cls, 0)
                return
            for o in graph[q]:
                if o not in seen:
                    prev.setdefault(o, q)
                    heapq.heappush(heap, (d + math.dist(q, o), o))

    def _doubles(self, line):
        """Đoạn nối có chạy sát song song với phố đã có không (đi một vòng rồi quay về chỗ cũ)."""
        pts = resample(line, STEP)
        bad = 0
        for a, b in zip(pts, pts[1:]):
            l = max(1e-9, math.dist(a, b))
            way = ((b[0] - a[0]) / l, (b[1] - a[1]) / l)
            bad += any(abs(self.cos(e, way)) > 0.8 and 0.0 < t < 1.0 for _, e, t in self.near(a, 18.0))
        return bad > 0.4 * len(pts)

    def detour(self, a, b, limit):
        """Đường ngắn nhất giữa hai chỗ (cạnh, t) trong mạng, không kể một chiều; quá limit thì thôi."""
        (e, t), (f, k) = a, b
        if e == f:
            return abs(t - k) * self.length(e)
        goal = {self.edges[f][0]: k * self.length(f), self.edges[f][1]: (1 - k) * self.length(f)}
        heap, seen = [(t * self.length(e), self.edges[e][0]), ((1 - t) * self.length(e), self.edges[e][1])], set()
        heapq.heapify(heap)
        best = math.inf
        while heap:
            d, n = heapq.heappop(heap)
            if d > min(limit, best):
                break
            if n in seen:
                continue
            seen.add(n)
            if n in goal:
                best = min(best, d + goal[n])
            for o in self.adj[n]:
                heapq.heappush(heap, (d + self.length(o), self.other(o, n)))
        return best

    def relink(self, ways):
        """Đoạn nối ngắn giữa hai phố bị bỏ lúc chèn: ngoài đời đi thẳng qua mà trong mạng phải đi vòng xa thì nối lại."""
        made = 0
        for pts, name, cls, ow in ways:
            l = path_len(pts)
            if l < 4.0:
                continue
            for part in ([pts] if l < 60.0 else [pts, resample(pts, 30.0)[:2], resample(pts, 30.0)[-2:]]):
                l = path_len(part)
                ends = [self.near(p, JOIN + 3.0) for p in (part[0], part[-1])]
                if not all(ends):
                    continue
                a, b = ((h[0][1], h[0][2]) for h in ends)
                limit = 2.0 * l + 60.0
                if self.detour(a, b, limit) < limit:
                    continue
                n = self.split(*a)
                far = self.near(part[-1], JOIN + 3.0)[0]
                m = self.split(far[1], far[2])
                if n == m or self.between(n, m) is not None:
                    continue
                line = simplify([self.pos[n]] + [p for p in part[1:-1] if min(math.dist(p, self.pos[n]), math.dist(p, self.pos[m])) > 9.0] + [self.pos[m]], 2.5)
                for p in line[1:-1]:
                    q = self.node(p)
                    self.add(n, q, name, cls, ow)
                    n = q
                self.add(n, m, name, cls, ow)
                made += 1
        return made

    # ------------------------------------------------------------ dọn mạng
    def prune(self):
        stack = [n for n in list(self.adj) if len(self.adj[n]) == 1]
        while stack:
            n = stack.pop()
            if len(self.adj[n]) == 1:
                e = next(iter(self.adj[n]))
                o = self.other(e, n)
                self.drop(e)
                stack.append(o)

    def unfold(self):
        """Phố đi tới rồi gập ngược lại sát chính nó: bỏ, vì hai chiều sẽ chồng mặt đường lên nhau."""
        for n in list(self.adj):
            if len(self.adj[n]) == 2:
                p, q = (self.pos[self.other(e, n)] for e in self.adj[n])
                u = (p[0] - self.pos[n][0], p[1] - self.pos[n][1])
                v = (q[0] - self.pos[n][0], q[1] - self.pos[n][1])
                if u[0] * v[0] + u[1] * v[1] > 0.85 * math.hypot(*u) * math.hypot(*v):
                    for e in list(self.adj[n]):
                        self.drop(e)

    def merge(self, gone, keep):
        """Dồn nút gone vào keep; hai cạnh thành trùng nhau thì chỉ giữ một."""
        for e in list(self.adj[gone]):
            a, b, name, cls, ow = self.edges[e]
            self.drop(e)
            a, b = (keep if a == gone else a), (keep if b == gone else b)
            old = self.between(a, b) if a != b else None
            if old is None:
                self.add(a, b, name, cls, ow)
            else:
                self.edges[old][4] = 0

    def contract(self):
        """Hai nút giao sát tới mức mặt đường chồng lên nhau thì gộp làm một."""
        again = True
        while again:
            again = False
            for e in sorted(self.edges, key=self.length):
                a, b = self.edges[e][:2]
                da, db = len(self.adj[a]), len(self.adj[b])
                ra, rb = max(map(self.half, self.adj[a])), max(map(self.half, self.adj[b]))
                limit = (ra + rb) * (0.85 if TRUE_SIZE else 1.15) if da > 2 and db > 2 else (max(ra, rb) * 1.3 if da > 2 or db > 2 else 9.0)
                if self.length(e) < limit:
                    keep, gone = (a, b) if (ra, da) >= (rb, db) else (b, a)
                    self.merge(gone, keep)
                    again = True
                    break

    def straighten(self):
        """Bỏ nút gãy gần như thẳng để đoạn đường dài ra, nhà mặt phố liền dãy."""
        for n in list(self.adj):
            if len(self.adj[n]) != 2:
                continue
            e, f = self.adj[n]
            if self.edges[e][2:4] != self.edges[f][2:4]:
                continue
            a, b = self.other(e, n), self.other(f, n)
            if a == b or self.between(a, b) is not None or seg_near(self.pos[n], self.pos[a], self.pos[b])[0] > 2.5:
                continue
            into = 0 if self.edges[e][4] == 0 else (1 if self.edges[e][1] == n else -1)
            onto = 0 if self.edges[f][4] == 0 else (1 if self.edges[f][0] == n else -1)
            if into != onto:
                continue
            name, cls = self.edges[e][2:4]
            self.drop(e)
            self.drop(f)
            self.add(*((a, b) if into >= 0 else (b, a)), name, cls, abs(into))

    def keep_largest(self):
        seen, best = set(), set()
        for s in list(self.adj):
            if s in seen or not self.adj[s]:
                continue
            comp, stack = {s}, [s]
            while stack:
                n = stack.pop()
                for e in self.adj[n]:
                    o = self.other(e, n)
                    if o not in comp:
                        comp.add(o)
                        stack.append(o)
            seen |= comp
            if len(comp) > len(best):
                best = comp
        for e in [e for e, v in self.edges.items() if v[0] not in best]:
            self.drop(e)

    def reach(self, start, back=False):
        seen, stack = {start}, [start]
        while stack:
            n = stack.pop()
            for e in self.adj[n]:
                a, b, _, _, ow = self.edges[e]
                if ow and (b if back else a) != n:
                    continue
                o = self.other(e, n)
                if o not in seen:
                    seen.add(o)
                    stack.append(o)
        return seen

    def open_traps(self):
        """Phố một chiều nào làm một chỗ vào được mà không ra được thì cho đi hai chiều."""
        start = max(self.adj, key=lambda n: len(self.adj[n]))
        opened = 0
        for back in (False, True):
            while True:
                ok = self.reach(start, back)
                stuck = [e for e, v in self.edges.items() if (v[0] in ok) != (v[1] in ok)]
                if not stuck:
                    break
                self.edges[stuck[0]][4] = 0
                opened += 1
        return opened


def chains(data, inside, scale):
    """Nối các đoạn cùng tên, cùng loại thành từng phố dài giữa hai ngã rẽ."""
    nodes, names = data["nodes"], data["names"]
    adj, keep = collections.defaultdict(list), []
    for a, b, _, name, ow, cls, _ in data["edges"]:
        nm = names[name] if name >= 0 else ""
        if (cls <= 6 or TRUE_SIZE and nm) and inside(nodes[a]) and inside(nodes[b]):
            if nm.startswith(("Hướng đi", "Vòng xoay")):
                nm = ""
            adj[a].append(len(keep))
            adj[b].append(len(keep))
            keep.append((a, b, nm, cls, ow))
    used, out = set(), []

    def follow(n, i):
        while len(adj[n]) == 2:
            j = adj[n][0] if adj[n][1] == i else adj[n][1]
            if j in used or keep[j][2:] != keep[i][2:] or (keep[j][4] and (keep[j][0] == n) != (keep[i][1] == n)):
                return
            used.add(j)
            n = keep[j][1] if keep[j][0] == n else keep[j][0]
            yield n
            i = j

    for i, (a, b, nm, cls, ow) in enumerate(keep):
        if i not in used:
            used.add(i)
            line = list(follow(a, i))[::-1] + [a, b] + list(follow(b, i))
            out.append(([(nodes[n][0] / scale, nodes[n][1] / scale) for n in line], nm, cls, ow))
    return out


def build(data, rect, scale):
    x0, z0, x1, z1 = rect
    inside = lambda p: x0 <= p[0] <= x1 and z0 <= p[1] <= z1
    ways = chains(data, inside, scale)
    total = collections.Counter()
    for pts, nm, cls, _ in ways:
        total[nm] += path_len(pts)

    def rank(w):
        pts, nm, cls, _ = w
        liked = any(k in nm for k in PREFER) and not nm.startswith(("Ngõ", "Ngách"))
        alley = nm.startswith(("Ngõ", "Ngách", "Hẻm"))
        return ("Cầu " not in nm, 0 if cls <= 1 else (1 if liked else 1 + cls), alley or not nm, -total[nm], nm, -path_len(pts))

    net = Net()
    for pts, nm, cls, ow in sorted(ways, key=rank):
        net.insert(pts, nm, cls, ow)
    net.close_gaps(ways)
    if TRUE_SIZE:
        net.relink([w for w in ways if w[2] <= 5])
    for _ in range(4):
        net.unfold()
        net.prune()
        net.keep_largest()
        net.contract()
        net.straighten()
    net.prune()
    opened = net.open_traps()
    return net, total, opened


def export(data, net, rect, scale):
    x0, z0, x1, z1 = rect
    cx, cz = (x0 + x1) / 2 / scale, (z0 + z1) / 2 / scale
    game = lambda p: [round(p[0] / scale - cx, 1), round(p[1] / scale - cz, 1)]
    pad = 400
    box_hit = lambda ring: (max(p[0] for p in ring) > x0 - pad and min(p[0] for p in ring) < x1 + pad
                            and max(p[1] for p in ring) > z0 - pad and min(p[1] for p in ring) < z1 + pad)
    water = []
    for w in data["water"]:
        r = w["ring"]
        area = abs(sum(r[i - 1][0] * r[i][1] - r[i][0] * r[i - 1][1] for i in range(len(r)))) / 2
        if box_hit(r) and area / scale ** 2 > 400:
            water.append({"name": w["name"], "river": area > 3e6 or (not w["name"] and area > 1e5), "ring": [game(p) for p in r]})
    rivers = [w["ring"] for w in water if w["river"]]

    ids = {n: i for i, n in enumerate(sorted(n for n in net.adj if net.adj[n]))}
    nodes = [[round(net.pos[n][0] - cx, 1), round(net.pos[n][1] - cz, 1)] for n in ids]
    names, edges = [], []
    for a, b, nm, cls, ow in net.edges.values():
        pa, pb = nodes[ids[a]], nodes[ids[b]]
        wet = sum(any(in_ring(lerp(pa, pb, (k + 0.5) / 12), r) for r in rivers) for k in range(12))
        kind = BRIDGE if wet >= 4 else (MAIN if cls <= 2 else (ALLEY if is_alley(nm, cls) else STREET))
        nm = nm or "Phố nhỏ"
        if nm not in names:
            names.append(nm)
        edges.append([ids[a], ids[b], kind, names.index(nm), ow])

    def on_road(p, taken=()):
        # mỗi mốc ngoài khu một đoạn phố riêng, không dồn chung một chỗ
        free = lambda e: all(math.dist(lerp(nodes[e[0]], nodes[e[1]], 0.5), q) > 140 for q in taken)
        return min((seg_near(p, nodes[e[0]], nodes[e[1]]) + (e,) for e in edges if e[2] not in (BRIDGE, ALLEY) and free(e)), key=lambda q: q[0])

    marks, taken = {}, []
    for lid, p in {**FAR, **data["anchors"], **EXTRA}.items():
        if x0 <= p[0] <= x1 and z0 <= p[1] <= z1:
            marks[lid] = game(p) + [1]
            continue
        # ngoài khu: đi từ tâm khu về phía mốc, lấy chỗ gần mép nhất còn có đường
        mx, mz = (x0 + x1) / 2, (z0 + z1) / 2
        k = min(((x1 - x0) / 2) / max(1, abs(p[0] - mx)), ((z1 - z0) / 2) / max(1, abs(p[1] - mz)))
        _, t, e = on_road(game([mx + (p[0] - mx) * k, mz + (p[1] - mz) * k]), taken)
        q = lerp(nodes[e[0]], nodes[e[1]], max(0.3, min(0.7, t)))
        marks[lid] = [round(q[0], 1), round(q[1], 1), 0]
        taken.append(q)

    areas = [{"id": "phoco", "name": "Phố cổ", "ring": [game(p) for p in OLD_QUARTER]}]
    for d in data["districts"]:
        if box_hit(d["ring"]):
            short = d["name"].replace("Phường ", "").replace("Xã ", "")
            areas.append({"id": WARD_STYLE.get(short, "dongda"), "name": short, "ring": [game(p) for p in d["ring"]]})
    w, h = (x1 - x0) / scale, (z1 - z0) / scale
    return {"source": data["source"], "scale": scale, "size": [round(w, 1), round(h, 1)], "names": names, "nodes": nodes,
            "edges": edges, "water": water, "districts": areas, "landmarks": marks,
            "decor": {k: game(p) for k, p in DECOR.items()}}


def check(out):
    """Những điều game cần: mạng liền, đi đâu cũng tới, không ngõ cụt, không đoạn quá ngắn."""
    n = len(out["nodes"])
    fwd, back, deg = collections.defaultdict(list), collections.defaultdict(list), collections.Counter()
    for a, b, _, _, ow in out["edges"]:
        fwd[a].append(b); back[b].append(a)
        if not ow:
            fwd[b].append(a); back[a].append(b)
        deg[a] += 1; deg[b] += 1
    for g in (fwd, back):
        seen, stack = {0}, [0]
        while stack:
            for o in g[stack.pop()]:
                if o not in seen:
                    seen.add(o); stack.append(o)
        assert len(seen) == n, "có nút không tới được: %d/%d" % (len(seen), n)
    assert min(deg.values()) >= 2, "còn ngõ cụt"
    assert all(math.dist(out["nodes"][e[0]], out["nodes"][e[1]]) > 5 for e in out["edges"]), "còn đoạn quá ngắn"


def preview(path, out, k=2.0):
    from PIL import Image, ImageDraw, ImageFont
    w, h = out["size"]
    img = Image.new("RGB", (int(w * k), int(h * k)), (226, 220, 208))
    d = ImageDraw.Draw(img)
    px = lambda p: ((p[0] + w / 2) * k, (p[1] + h / 2) * k)
    for a in out["districts"][:1]:
        d.polygon([px(p) for p in a["ring"]], fill=(240, 222, 190))
    for a in out["water"]:
        d.polygon([px(p) for p in a["ring"]], fill=(190, 160, 130) if a["river"] else (140, 185, 175))
    col = {MAIN: (225, 120, 60), STREET: (110, 110, 118), BRIDGE: (170, 50, 50)}
    for grow, shade in ((1, (250, 248, 240)), (0, None)):
        for a, b, kind, _, _ in out["edges"]:
            wd = HALF[kind] * 2 if grow else {MAIN: 14, STREET: 9, BRIDGE: 12}[kind]
            d.line([px(out["nodes"][a]), px(out["nodes"][b])], fill=shade or col[kind], width=int(wd * k))
            for q in (a, b):
                x, y = px(out["nodes"][q])
                r = wd * k / 2
                d.ellipse([x - r, y - r, x + r, y + r], fill=shade or col[kind])
    try:
        font = ImageFont.truetype(os.path.join(ROOT, "assets", "fonts", "BeVietnamPro-SemiBold.ttf"), 14)
    except OSError:
        font = ImageFont.load_default()
    done = collections.defaultdict(list)
    for a, b, kind, nm, ow in sorted(out["edges"], key=lambda e: -math.dist(out["nodes"][e[0]], out["nodes"][e[1]])):
        pa, pb = px(out["nodes"][a]), px(out["nodes"][b])
        m = lerp(pa, pb, 0.5)
        if ow:
            q = lerp(pa, pb, 0.62)
            d.line([lerp(pa, pb, 0.4), q], fill=(255, 255, 255), width=2)
            d.ellipse([q[0] - 3, q[1] - 3, q[0] + 3, q[1] + 3], fill=(255, 255, 255))
        if all(math.dist(m, o) > 400 for o in done[nm]):
            done[nm].append(m)
            d.text(m, out["names"][nm], fill=(20, 20, 60), font=font, anchor="mm", stroke_width=2, stroke_fill=(255, 255, 255))
    for lid, (x, z, real) in out["landmarks"].items():
        q = px((x, z))
        d.ellipse([q[0] - 6, q[1] - 6, q[0] + 6, q[1] + 6], fill=(0, 130, 0) if real else (150, 150, 0))
        d.text((q[0] + 8, q[1] - 8), lid, fill=(0, 90, 0), font=font)
    os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
    img.save(path)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--scale", type=float, default=3.0, help="thu nhỏ mấy lần (mặc định 3)")
    ap.add_argument("--out", default=OUT)
    ap.add_argument("--preview", help="vẽ thêm ảnh PNG")
    o = ap.parse_args()
    with open(SRC, encoding="utf-8") as f:
        data = json.load(f)
    net, total, opened = build(data, RECT, o.scale)
    out = export(data, net, RECT, o.scale)
    check(out)
    with open(o.out, "w", encoding="utf-8", newline="\n") as f:
        json.dump(out, f, ensure_ascii=False, separators=(",", ":"))
    kept = sum(net.length(e) for e in net.edges)
    lens = sorted(net.length(e) for e in net.edges)
    print("1:%g · khu %d x %d m · %d nút, %d đoạn, %d tên phố" % (o.scale, *out["size"], len(out["nodes"]), len(out["edges"]), len(out["names"])))
    print("giữ %.1f km trong %.1f km đường · đoạn vừa nhất %.0f m · mở hai chiều %d đoạn" % (kept / 1000, sum(total.values()) / 1000, lens[len(lens) // 2], opened))
    print("cầu:", sorted({out["names"][e[3]] for e in out["edges"] if e[2] == BRIDGE}))
    if o.preview:
        preview(o.preview, out)


if __name__ == "__main__":
    main()
