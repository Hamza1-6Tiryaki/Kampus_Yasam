"""Hat ve durak listesinden assets/data/bus_lines.json dosyasını üretir.

    python tool/otobus_hatlari.py <ham-klasor> <osm-duraklar.json> <osm-yollar.json>

Ham klasör: hatlar/<kod>.json (durak sırası ve ekrandaki işaret yerleri) ile
duraklar.json (ad ve geçen hatlar). Hat, durak adı ve sırası Erzurum Kart
uygulamasının herkese açık "Hatlar" ekranından okunmuştur. Konumlar, OSM'deki
numaralı duraklara göre hizalanır (yaklaşık 10 m); güzergâh OSM yolları
üzerinde hesaplanır. Yol ve numaralı duraklar: © OpenStreetMap (ODbL).
"""

import heapq
import json
import math
import random
import re
import statistics
import sys
from collections import defaultdict
from pathlib import Path

import numpy as np
from scipy.optimize import linear_sum_assignment

ROOT = Path(__file__).resolve().parent.parent
LAT0 = 39.9
KX = 111320 * math.cos(math.radians(LAT0))
KY = 110950
PIN = range(34, 42)  # durak işaretinin ekrandaki eni; araç ve uç işaretleri başka boyda


def xy(lat, lng):
    return (lng * KX, lat * KY)


def ll(p):
    return (round(p[1] / KY, 6), round(p[0] / KX, 6))


def merc(p):
    lat, lng = p[1] / KY, p[0] / KX
    return (lng, -math.degrees(math.log(math.tan(math.pi / 4 + math.radians(lat) / 2))))


def unmerc(x, y):
    lat = math.degrees(2 * math.atan(math.exp(math.radians(-y))) - math.pi / 2)
    return xy(lat, x)


def similarity(pairs):
    n = len(pairs)
    s = [sum(p[0][i] for p in pairs) / n for i in (0, 1)]
    t = [sum(p[1][i] for p in pairs) / n for i in (0, 1)]
    k = sum((a[i] - s[i]) * (b[i] - t[i]) for a, b in pairs for i in (0, 1)) / sum(
        (a[i] - s[i]) ** 2 for a, _ in pairs for i in (0, 1))
    return k, t[0] - k * s[0], t[1] - k * s[1]


def align(known, pins, tol=5):
    """Konumu bilinen duraklardan ekran -> harita dönüşümünü bulur."""
    known = [merc(p) for p in known]
    pairs = [(a, b) for i, a in enumerate(known) for b in known[i + 1:] if math.dist(a, b) > .004]
    random.Random(1).shuffle(pairs)
    best = (0,)
    tree = np.array(pins)
    for a, b in pairs[:16]:
        dx, dy = b[0] - a[0], b[1] - a[1]
        length = math.hypot(dx, dy)
        for p in pins:
            for q in pins:
                ex, ey = q[0] - p[0], q[1] - p[1]
                size = math.hypot(ex, ey)
                if size < 50:
                    continue
                k = size / length
                if math.hypot(ex - k * dx, ey - k * dy) > 5:
                    continue
                tx, ty = p[0] - k * a[0], p[1] - k * a[1]
                pts = np.array([(tx + k * c[0], ty + k * c[1]) for c in known])
                d = np.min(np.linalg.norm(pts[:, None] - tree[None], axis=2), axis=1)
                hits = int((d < tol).sum())
                if hits > best[0]:
                    best = (hits, k, tx, ty)
    if best[0] < 3:
        return None
    _, k, tx, ty = best
    for _ in range(3):
        found = []
        for c in known:
            m = min(pins, key=lambda m: math.dist((tx + k * c[0], ty + k * c[1]), m))
            if math.dist((tx + k * c[0], ty + k * c[1]), m) < tol + 3:
                found.append((c, m))
        if len(found) < 3:
            return None
        k, tx, ty = similarity(found)
    return k, tx, ty, len(found)


def main():
    raw, stops_file, roads_file = Path(sys.argv[1]), sys.argv[2], sys.argv[3]
    info = json.loads((raw / "duraklar.json").read_text(encoding="utf-8"))
    osm = defaultdict(list)
    for e in json.loads(Path(stops_file).read_text(encoding="utf-8"))["elements"]:
        t = e.get("tags", {})
        ref = t.get("ref") or (t.get("name") if (t.get("name") or "").isdigit() else None)
        if e["type"] == "node" and ref:
            osm[ref].append(xy(e["lat"], e["lon"]))
    fixed = {k: v[0] for k, v in osm.items() if len(v) == 1}
    truth = dict(fixed)
    if "--sina" in sys.argv:  # numaralı durakların yarısını saklayıp tahmin et
        hidden = sorted(fixed)[::2]
        fixed = {k: v for k, v in fixed.items() if k not in hidden}

    lines = {}
    for f in sorted((raw / "hatlar").glob("*.json")):
        d = json.loads(f.read_text(encoding="utf-8"))
        y = d["yon"][0]
        pins = sorted({((b[0] + b[2]) / 2 * 1.5, (b[1] + b[3]) / 2 * 1.5)
                       for b in y["isaret"] if b[2] - b[0] in PIN})
        lines[d["kod"]] = {"name": d["ad"], "title": y["ad"], "stops": y["durak"], "pins": pins}

    # --- ekran -> harita: önce OSM numaralarıyla, sonra çözülen duraklarla
    pos, world, fits = dict(fixed), {}, {}

    def solve():
        for code, line in lines.items():
            known = [pos[c] for c in dict.fromkeys(line["stops"]) if c in pos]
            fit = align(known, line["pins"]) if len(known) >= 3 else None
            if fit is None:
                continue
            k, tx, ty, hits = fit
            fits[code] = (hits, len(known), 111320 * math.cos(math.radians(LAT0)) / k)
            world[code] = [unmerc((x - tx) / k, (y - ty) / k) for x, y in line["pins"]]
        # Bütün hatlardaki yakın noktalar tek durak yeridir. Uzun hatların
        # ekranı küçük ölçekli olduğundan konumu, en yakından bakan hat belirler.
        spots = []
        for code in sorted(world, key=lambda c: fits[c][2]):
            scale = fits[code][2]
            free = []
            for p in world[code]:
                near = [(math.dist(s["p"], p), n) for n, s in enumerate(spots)
                        if math.dist(s["p"], p) < 14 + 1.6 * (scale + s["scale"])]
                free.append((p, near))
            pairs = sorted((d, k, n) for k, (_, near) in enumerate(free) for d, n in near)
            taken, done = set(), set()
            for d, k, n in pairs:
                if k not in done and n not in taken:
                    done.add(k)
                    taken.add(n)
                    spots[n]["lines"].add(code)
            spots += [{"p": p, "scale": scale, "lines": {code}}
                      for k, (p, _) in enumerate(free) if k not in done]
        codes = sorted({c for code in world for c in lines[code]["stops"]})
        member = {c: {l for l in world if c in lines[l]["stops"]} for c in codes}
        neighbours = defaultdict(list)
        for code in world:
            s = lines[code]["stops"]
            for a, b in zip(s, s[1:]):
                neighbours[a].append(b)
                neighbours[b].append(a)
        guess = {c: pos[c] for c in codes if c in pos}
        result = {}
        for _ in range(14):
            for _ in range(30):  # komşu durakların ortası
                for c in codes:
                    if c in fixed:
                        continue
                    n = [result.get(m) or guess.get(m) for m in neighbours[c]]
                    n = [p for p in n if p]
                    if n:
                        guess[c] = tuple(sum(p[i] for p in n) / len(n) for i in (0, 1))
            cost = np.zeros((len(codes), len(spots)))
            for i, c in enumerate(codes):
                g = fixed.get(c) or guess.get(c)
                for j, s in enumerate(spots):
                    wrong = len(member[c] ^ s["lines"])
                    d = math.dist(g, s["p"]) if g else 3000
                    cost[i, j] = wrong * 700 + (d * 20 if c in fixed else min(d, 4000))
            rows, cols = linear_sum_assignment(cost)
            new = {codes[i]: spots[j]["p"] for i, j in zip(rows, cols)
                   if len(member[codes[i]] ^ spots[j]["lines"]) <= max(1, len(member[codes[i]]) // 2)}
            if new == result:
                break
            result = new
        refine(lines, world, result, fixed, spots, member)
        return result, len(spots)

    result, before = {}, -1
    while len(world) != before:
        before = len(world)
        result, spots = solve()
        pos = {**result, **fixed}
    pos = {**result, **fixed}
    missing = [c for c in lines if c not in world]
    print("hat", len(lines), "hizalanan", len(world), "hizalanamayan", missing)
    print("durak yeri", spots, "eşleşen durak", len(result),
          "eksik", sorted({c for l in world for c in lines[l]["stops"]} - set(pos))[:20])
    check = [c for c in truth if c in result and (c not in fixed or "--sina" not in sys.argv)]
    errors = sorted(math.dist(result[c], truth[c]) for c in check)
    if errors:
        print("OSM'ye göre sapma: ortanca", round(errors[len(errors) // 2]), "m, en çok",
              [round(e) for e in errors[-8:]], "/", len(errors))
    if "--sina" in sys.argv:
        return

    router = Router(json.loads(Path(roads_file).read_text(encoding="utf-8"))["elements"])
    out_lines, used = [], set()
    for code in sorted(world, key=natural):
        line = lines[code]
        ids = [c for c in line["stops"] if c in pos and c in info]
        ids = [c for k, c in enumerate(ids) if k == 0 or c != ids[k - 1]]
        # Durak kartı bu hattı gösterdiği hâlde listede okunamayan durak, yolu
        # en az uzatan yere girer.
        lost = [c for c in info if code in info[c]["hat"] and c not in ids and c in pos]
        for _ in range(len(lost)):
            detour, k, c = min(
                (math.dist(pos[a], pos[c]) + math.dist(pos[c], pos[b]) - math.dist(pos[a], pos[b]), k, c)
                for c in lost for k, (a, b) in enumerate(zip(ids, ids[1:]), 1))
            ids.insert(k, c)
            lost.remove(c)
        path, bad = router.match([pos[c] for c in ids])
        used |= set(ids)
        km = sum(math.dist(a, b) for a, b in zip(path, path[1:])) / 1000
        print(f"  {code:6} durak {len(ids)}/{len(line['stops'])} {km:5.1f} km  yolsuz {bad}")
        out_lines.append({
            "code": code, "name": tidy(line["name"]), "stops": ids,
            "path": [c for p in simplify(path) for c in ll(p)],
        })
    stops = [{"id": c, "name": tidy(stop_name(info[c]["ad"])), "lat": ll(pos[c])[0], "lng": ll(pos[c])[1]}
             for c in sorted(used) if c in info]
    rows = ",\n".join(json.dumps(s, ensure_ascii=False, separators=(",", ":")) for s in stops)
    lrows = ",\n".join(json.dumps(s, ensure_ascii=False, separators=(",", ":")) for s in out_lines)
    source = ("Hat ve durak listesi: Erzurum Kart uygulaması, Hatlar ekranı (27.12.2026). "
              "Yol ve numaralı duraklar: OpenStreetMap, ODbL. Konumlar yaklaşıktır.")
    (ROOT / "assets/data/bus_lines.json").write_text(
        f'{{\n"source": {json.dumps(source, ensure_ascii=False)},\n"stops": [\n{rows}\n],\n'
        f'"lines": [\n{lrows}\n]\n}}\n', encoding="utf-8", newline="\n")
    print("yazıldı: durak", len(stops), "hat", len(out_lines))


def refine(lines, world, result, fixed, spots, member):
    """Durakları boş yere taşıyarak ya da ikisini değişerek toplam yolu kısaltır."""
    around = defaultdict(list)
    for code in world:
        s = lines[code]["stops"]
        for k, c in enumerate(s):
            around[c].append((s[k - 1] if k else None, s[k + 1] if k + 1 < len(s) else None))
    where = {tuple(s["p"]): n for n, s in enumerate(spots)}
    at = {c: where[tuple(p)] for c, p in result.items()}
    owner = {n: c for c, n in at.items()}

    def local(c, n, moved):
        p, total = spots[n]["p"], 900 * len(member[c] ^ spots[n]["lines"])
        for pair in around[c]:
            for m in pair:
                if m is None or m == c:
                    continue
                q = spots[moved[m]]["p"] if m in moved else (
                    spots[at[m]]["p"] if m in at else fixed.get(m))
                if q:
                    total += math.dist(p, q)
        return total

    free_codes = [c for c in member if c not in fixed]
    fixed_at = {at[c] for c in fixed if c in at}
    for _ in range(12):
        changed = 0
        for c in free_codes:
            anchors = [spots[at[m]]["p"] if m in at else fixed.get(m)
                       for pair in around[c] for m in pair if m]
            anchors = [a for a in anchors if a]
            if not anchors:
                continue
            best = (-1, None)
            for n, s in enumerate(spots):
                if n in fixed_at or n == at.get(c):
                    continue
                if len(member[c] ^ s["lines"]) > max(1, len(member[c]) // 2):
                    continue
                if min(math.dist(s["p"], a) for a in anchors) > 1500:
                    continue
                b = owner.get(n)
                if b is None:
                    old = local(c, at[c], {}) if c in at else 5000
                    gain = old - local(c, n, {})
                elif c in at and b not in fixed:
                    if len(member[b] ^ spots[at[c]]["lines"]) > max(1, len(member[b]) // 2):
                        continue
                    old = local(c, at[c], {}) + local(b, n, {})
                    moved = {c: n, b: at[c]}
                    gain = old - local(c, n, moved) - local(b, at[c], moved)
                else:
                    continue
                if gain > best[0]:
                    best = (gain, n)
            gain, n = best
            if n is None or gain < 5:
                continue
            b, old = owner.get(n), at.get(c)
            at[c], owner[n] = n, c
            if b is not None:
                at[b], owner[old] = old, b
            elif old is not None:
                del owner[old]
            changed += 1
        if not changed:
            break
    result.clear()
    result.update({c: spots[n]["p"] for c, n in at.items()})


def natural(code):
    m = re.match(r"([A-Z-]*)(\d*)(.*)", code)
    return (m[1], int(m[2] or 0), m[3])


def stop_name(text):
    """Uygulama adı İngilizce kuralla küçültür: İ -> i + nokta, I -> i."""
    return text.replace("i\u0307", "\0").replace("i", "ı").replace("\0", "i")


def tidy(text):
    """Büyük/küçük harfi karışık adları düzeltir, baştaki durak numarasını atar."""
    text = re.sub(r"\b\d{5} - ", "", text.replace("\n", " ")).strip()
    small = {"nolu", "ve", "ile"}
    keep = {"etü", "kyk", "trt", "mng", "avm", "toki", "ptt"}
    out = []
    for word in re.split(r"(\s+|-|/|\(|\.)", text.replace("İ", "i").replace("I", "ı").lower()):
        if word in keep:
            word = word.replace("i", "İ").upper()
        elif word and word not in small:
            head = "İ" if word[0] == "i" else word[0].upper()
            word = head + word[1:]
        out.append(word)
    return "".join(out).replace("Duraği", "Durağı")


def simplify(points, tol=3):
    if len(points) < 3:
        return points
    keep, stack = {0, len(points) - 1}, [(0, len(points) - 1)]
    while stack:
        a, b = stack.pop()
        best, at = 0, None
        for i in range(a + 1, b):
            d = math.dist(points[i], project(points[i], points[a], points[b])[0])
            if d > best:
                best, at = d, i
        if at is not None and best > tol:
            keep.add(at)
            stack += [(a, at), (at, b)]
    return [points[i] for i in sorted(keep)]


def project(p, a, b):
    dx, dy = b[0] - a[0], b[1] - a[1]
    l2 = dx * dx + dy * dy
    t = 0 if l2 == 0 else max(0, min(1, ((p[0] - a[0]) * dx + (p[1] - a[1]) * dy) / l2))
    return (a[0] + t * dx, a[1] + t * dy), t


class Router:
    """OSM yolları üzerinde tek yönlere uyan durak-durak güzergâh."""

    COST = {"service": 1.6, "residential": 1.15, "living_street": 1.4}

    def __init__(self, ways):
        self.pos, self.out, self.grid = {}, defaultdict(list), defaultdict(list)
        for w in ways:
            t = w.get("tags", {})
            if t.get("access") in ("no", "private") and t.get("bus") != "yes":
                continue
            one = t.get("oneway") in ("yes", "1", "true") or t.get("junction") == "roundabout"
            back = t.get("oneway") == "-1"
            k = self.COST.get(t["highway"], 1)
            pts = [xy(p["lat"], p["lon"]) for p in w["geometry"]]
            for (i, a), (j, b) in zip(zip(w["nodes"], pts), list(zip(w["nodes"], pts))[1:]):
                self.pos[i], self.pos[j] = a, b
                d = math.dist(a, b)
                if not back:
                    self.add(i, j, d, k)
                if back or not one:
                    self.add(j, i, d, k)

    def add(self, i, j, d, k):
        self.out[i].append((j, d * k))
        a, b = self.pos[i], self.pos[j]
        for s in range(int(d // 60) + 2):
            f = min(1, s * 60 / d) if d else 0
            cell = (int((a[0] + (b[0] - a[0]) * f) // 80), int((a[1] + (b[1] - a[1]) * f) // 80))
            if (i, j) not in self.grid[cell]:
                self.grid[cell].append((i, j))

    def near(self, p, limit=60):
        found, cx, cy = {}, int(p[0] // 80), int(p[1] // 80)
        for gx in (-1, 0, 1):
            for gy in (-1, 0, 1):
                for i, j in self.grid[cx + gx, cy + gy]:
                    a, b = self.pos[i], self.pos[j]
                    q, t = project(p, a, b)
                    d = math.dist(p, q)
                    if d > limit:
                        continue
                    # Trafik sağdan akar: durak, gidiş yönünün sağında kalır.
                    left = (b[0] - a[0]) * (p[1] - a[1]) - (b[1] - a[1]) * (p[0] - a[0]) > 0
                    found[i, j] = (d + (15 if left and d > 3 else 0), q)
        return sorted(((c, q, i, j) for (i, j), (c, q) in found.items()), key=lambda x: x[0])[:8]

    def reach(self, start, targets, limit):
        best, prev, queue, left = {start: 0}, {}, [(0, start)], set(targets)
        while queue and left:
            d, n = heapq.heappop(queue)
            if d > best[n]:
                continue
            left.discard(n)
            for m, w in self.out[n]:
                e = d + w
                if e < limit and e < best.get(m, 1e18):
                    best[m] = e
                    prev[m] = n
                    heapq.heappush(queue, (e, m))
        return best, prev

    def match(self, stops):
        cands = [self.near(p) or [(0, p, None, None)] for p in stops]
        cost, trail = [[c[0] * 4 for c in cands[0]]], []
        for k in range(1, len(stops)):
            gap = math.dist(stops[k - 1], stops[k])
            limit = gap * 3 + 900
            row, back = [1e15] * len(cands[k]), [None] * len(cands[k])
            for ai, (_, q, i, j) in enumerate(cands[k - 1]):
                if j is None:
                    tree = None
                else:
                    tree = self.reach(j, {c[2] for c in cands[k] if c[2]}, limit)
                for bi, (c, r, u, v) in enumerate(cands[k]):
                    if tree is None or u is None:
                        d, nodes = gap * 6 + 2000, None
                    elif (i, j) == (u, v) and math.dist(self.pos[i], r) >= math.dist(self.pos[i], q):
                        d, nodes = math.dist(q, r), []
                    elif u in tree[0]:
                        d = math.dist(q, self.pos[j]) + tree[0][u] + math.dist(self.pos[u], r)
                        nodes = (tree[1], j, u)
                    else:
                        d, nodes = gap * 6 + 2000, None
                    total = cost[-1][ai] + d + c * 4
                    if total < row[bi]:
                        row[bi], back[bi] = total, (ai, nodes)
            cost.append(row)
            trail.append(back)
        at = min(range(len(cost[-1])), key=lambda n: cost[-1][n])
        pieces, bad = [], 0
        for k in range(len(stops) - 1, 0, -1):
            ai, nodes = trail[k - 1][at]
            r, q = cands[k][at][1], cands[k - 1][ai][1]
            middle = []
            if nodes is None:
                bad += 1
            elif nodes:
                prev, first, n = nodes
                middle = [n]
                while n != first:
                    n = prev[n]
                    middle.append(n)
                middle = [self.pos[n] for n in reversed(middle)]
            pieces.append([q, *middle, r])
            at = ai
        path = []
        for piece in reversed(pieces):
            path += piece if not path else piece[1:]
        return path, bad


if __name__ == "__main__":
    main()
