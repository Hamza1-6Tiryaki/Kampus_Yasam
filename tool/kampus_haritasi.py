"""OpenStreetMap verisinden kampüsün yürüme ağını ve çevrimdışı zeminini üretir.

    python tool/kampus_haritasi.py osm.json          # indirilmiş Overpass cevabı
    python tool/kampus_haritasi.py --indir osm.json  # önce indirir

Çıktı: assets/data/campus_graph.json, assets/data/campus_base.json ve
seed_places.json içindeki konumlar. Veri: © OpenStreetMap katkıcıları (ODbL).
Sahada doğrulanan merdivenler ve kaldırımlar tool/saha_ekleri.json dosyasına
yazılır; sokak numaraları docs/kaldirim_kontrol.png üzerindedir.
"""

import heapq
import json
import math
import re
import subprocess
import sys
from collections import Counter, defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DATA = ROOT / "assets/data"
CAMPUS = 500762438  # OSM: Atatürk Üniversitesi sınırı
BOX = "39.888,41.222,39.915,41.262"
QUERY = f"""[out:json][timeout:60];
(way["highway"]({BOX});way["building"]({BOX});nwr["amenity"]({BOX});
way["leisure"]({BOX});way["natural"="water"]({BOX});
node["barrier"]({BOX});node["highway"="bus_stop"]({BOX}););out body geom;"""

# seed_places.json içinde olmayan, OSM'de adıyla kayıtlı yerler.
EXTRA_PLACES = {
    1503565644: ("astrofizik", "Astrofizik Araştırma ve Uygulama Merkezi"),
    1503566158: ("biyocesitlilik", "Biyoçeşitlilik Bilim Müzesi"),
    468328069: ("bowling", "Bowling Salonu"),
    4628208156: ("tarcin_cafe", "Tarçın Cafe"),
    9332382567: ("halkbank", "Halkbank"),
    1399184722: ("is_bankasi", "Türkiye İş Bankası"),
    1399184762: ("vakifbank", "Vakıfbank"),
    402870918: ("market", "Üniversite Market"),
    1449985618: ("sok_mini", "Şok Mini"),
    1449985624: ("ata_ciftlik", "Ata Çiftlik Satış Mağazası"),
    1448726271: ("aile_sagligi", "Kampüs Eğitim Aile Sağlığı Merkezi"),
    230105565: ("lojman_camii", "Üniversite Lojmanları Camii"),
    400958916: ("saglik_myo", "Sağlık Meslek Yüksekokulu"),
    756525275: ("palandoken_derslik", "Palandöken Dershaneleri"),
    1448725757: ("kedi_evi", "Kedi Evi"),
    520864743: ("konukevi", "Konukevi"),
    1449985622: ("vakif_okullari", "Atatürk Üniversitesi Vakıf Okulları"),
    392454933: ("rektorluk_otopark", "Rektörlük Otoparkı"),
    4219864966: ("cinetekno", "Cinetekno Sinema"),
    468286286: ("kyk_il", "KYK İl Müdürlüğü"),
}

WALK = {
    "footway", "path", "pedestrian", "steps", "cycleway", "living_street",
    "residential", "service", "unclassified", "tertiary", "secondary", "track",
}
FOOT = {"footway", "path", "pedestrian", "steps", "cycleway", "track"}
LAT0 = 39.899
KX = 111320 * math.cos(math.radians(LAT0))
KY = 110540


def xy(lat, lng):
    return (lng * KX, lat * KY)


def ll(p):
    return (round(p[1] / KY, 6), round(p[0] / KX, 6))


def dist(a, b):
    return math.hypot(a[0] - b[0], a[1] - b[1])


def project(p, a, b):
    dx, dy = b[0] - a[0], b[1] - a[1]
    l2 = dx * dx + dy * dy
    t = 0 if l2 == 0 else max(0, min(1, ((p[0] - a[0]) * dx + (p[1] - a[1]) * dy) / l2))
    return (a[0] + t * dx, a[1] + t * dy), t


def inside(p, ring):
    r = False
    for (ax, ay), (bx, by) in zip(ring, ring[1:] + ring[:1]):
        if (ay > p[1]) != (by > p[1]) and p[0] < (bx - ax) * (p[1] - ay) / (by - ay) + ax:
            r = not r
    return r


def crosses(a, b, ring):
    def side(p, q, r):
        return (q[0] - p[0]) * (r[1] - p[1]) - (q[1] - p[1]) * (r[0] - p[0])
    return any(
        side(a, b, c) * side(a, b, d) < 0 and side(c, d, a) * side(c, d, b) < 0
        for c, d in zip(ring, ring[1:] + ring[:1])
    )


def load(path, download):
    if download:
        subprocess.run(
            ["curl", "-sS", "-m", "90", "-A", "kampus-map-build/1.0", "--data-urlencode",
             f"data={QUERY}", "https://overpass-api.de/api/interpreter", "-o", path],
            check=True,
        )
    return json.loads(Path(path).read_text(encoding="utf-8"))


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    osm = load(args[0], "--indir" in sys.argv)
    ways = [e for e in osm["elements"] if e["type"] == "way" and e.get("geometry")]
    ring = [xy(p["lat"], p["lon"]) for p in next(w for w in ways if w["id"] == CAMPUS)["geometry"]]
    buildings = [
        (w, [xy(p["lat"], p["lon"]) for p in w["geometry"]])
        for w in ways if "building" in w.get("tags", {})
    ]

    def near_campus(p, margin=60):
        return inside(p, ring) or min(
            dist(p, project(p, a, b)[0]) for a, b in zip(ring, ring[1:] + ring[:1])
        ) < margin

    extra = json.loads((ROOT / "tool/saha_ekleri.json").read_text(encoding="utf-8"))
    streets = json.loads((ROOT / "tool/kaldirim_sokaklari.json").read_text(encoding="utf-8"))
    paved = {w for n in extra["kaldirimli_sokaklar"] for w in streets[str(n)]}

    # --- yol parçaları (OSM düğümleri arası)
    pos, links = {}, {}
    for w in ways:
        t = w.get("tags", {})
        if t.get("highway") not in WALK or t.get("foot") == "no" or t.get("access") == "no":
            continue
        ids, geo = w["nodes"], [xy(p["lat"], p["lon"]) for p in w["geometry"]]
        for (i, a), (j, b) in zip(zip(ids, geo), list(zip(ids, geo))[1:]):
            if i == j or not (near_campus(a) and near_campus(b)):
                continue
            pos[i], pos[j] = a, b
            links[frozenset((i, j))] = {
                "kind": "sidewalk" if w["id"] in paved else t["highway"],
                "name": t.get("name"),
                "covered": bool(t.get("tunnel") or t.get("covered")),
            }

    def adjacency():
        adj = defaultdict(set)
        for key in links:
            i, j = tuple(key)
            adj[i].add(j)
            adj[j].add(i)
        return adj

    def components():
        adj, seen, out = adjacency(), set(), []
        for s in adj:
            if s in seen:
                continue
            comp, stack = {s}, [s]
            while stack:
                for n in adj[stack.pop()]:
                    if n not in comp:
                        comp.add(n)
                        stack.append(n)
            seen |= comp
            out.append(comp)
        return sorted(out, key=len, reverse=True)

    grid = defaultdict(list)
    for w, g in buildings:
        xs, ys = [p[0] for p in g], [p[1] for p in g]
        for gx in range(int(min(xs) // 50) - 1, int(max(xs) // 50) + 2):
            for gy in range(int(min(ys) // 50) - 1, int(max(ys) // 50) + 2):
                grid[gx, gy].append((w["id"], g))

    def blocked(a, b, skip=None):
        cells = {(int(p[0] // 50), int(p[1] // 50)) for p in
                 [(a[0] + (b[0] - a[0]) * k / 8, a[1] + (b[1] - a[1]) * k / 8) for k in range(9)]}
        return any(crosses(a, b, g) for c in cells for i, g in grid[c] if i != skip)

    next_id = [-1]

    def attach(p, limit, only=None, skip=None):
        """p noktasına en yakın yola, bina kesmeden bağlanacak düğümü verir."""
        best = []
        for key in links:
            i, j = tuple(key)
            if only is not None and i not in only:
                continue
            q, _ = project(p, pos[i], pos[j])
            d = dist(p, q)
            if d <= limit:
                best.append((d, key, q))
        for d, key, q in sorted(best, key=lambda x: x[0])[:12]:
            if blocked(p, q, skip):
                continue
            i, j = tuple(key)
            for end in (i, j):
                if dist(q, pos[end]) < 2:
                    return end, d
            data = links.pop(key)
            n = next_id[0]
            next_id[0] -= 1
            pos[n] = q
            links[frozenset((i, n))] = dict(data)
            links[frozenset((n, j))] = dict(data)
            return n, d
        return None, None

    # --- OSM'de ucu yola değmeyen kaldırımları en yakın yola bağla
    joined = 0
    for _ in range(400):
        comps = components()
        main_comp, done = comps[0], True
        for comp in comps[1:]:
            pairs = sorted(
                ((min(dist(pos[i], project(pos[i], pos[a], pos[b])[0])
                      for a, b in map(tuple, links) if a in main_comp), i) for i in comp),
                key=lambda x: x[0],
            ) if len(comp) < 200 else []
            for d, i in pairs[:3]:
                if d > 20:
                    break
                n, _ = attach(pos[i], 20, only=main_comp)
                if n is not None:
                    links[frozenset((i, n))] = {"kind": "footway", "name": None, "covered": False}
                    joined += 1
                    done = False
                    break
            if not done:
                break
        if done:
            break
    # Yola değmeden biten uçlar: yanı başındaki yola bağlanmazsa uzun dolaşır.
    def walk(a, b, limit):
        adj, best, queue = adjacency(), {a: 0}, [(0, a)]
        while queue:
            d, n = heapq.heappop(queue)
            if n == b:
                return d
            for m in adj[n]:
                e = d + dist(pos[n], pos[m])
                if e < limit and e < best.get(m, 1e9):
                    best[m] = e
                    heapq.heappush(queue, (e, m))
        return None

    for n in [n for n, near in adjacency().items() if len(near) == 1]:
        own = {k: links.pop(k) for k in list(links) if n in k}
        m, _ = attach(pos[n], 12)
        links.update(own)
        if m is not None and m != n and walk(n, m, 80) is None:
            links[frozenset((n, m))] = {"kind": "footway", "name": None, "covered": False}
            joined += 1
    keep = components()[0]
    for comp in components()[1:]:
        ks = [k for k in links if k <= comp]
        size = sum(dist(*(pos[i] for i in k)) for k in ks)
        gap = min(dist(pos[i], project(pos[i], pos[a], pos[b])[0])
                  for i in comp for a, b in map(tuple, links) if a in keep)
        print("kopuk", round(size), "m, ana ağa", round(gap), "m,",
              Counter(links[k]["kind"] for k in ks).most_common(2), ll(pos[next(iter(comp))]))
    dropped = sum(1 for k in links if not k <= keep)
    for key in [k for k in links if not k <= keep]:
        del links[key]

    # --- mekân girişleri: binanın yola en yakın kenarı
    places = json.loads((DATA / "seed_places.json").read_text(encoding="utf-8"))
    place_list = places if isinstance(places, list) else places["places"]
    known = {p["id"] for p in place_list}
    for e in osm["elements"]:
        if e["id"] not in EXTRA_PLACES or f"p_{EXTRA_PLACES[e['id']][0]}" in known:
            continue
        slug, name = EXTRA_PLACES[e["id"]]
        g = e.get("geometry") or [{"lat": e["lat"], "lon": e["lon"]}]
        known.add(f"p_{slug}")
        # Ölçülmüş puan ve doluluk yok; uydurulmaz.
        place_list.append({
            "id": f"p_{slug}", "nodeId": f"n_{slug}", "name": name, "category": "building",
            "lat": round(sum(p["lat"] for p in g) / len(g), 6),
            "lng": round(sum(p["lon"] for p in g) / len(g), 6),
            "avgRating": None, "dailyMenu": [], "hourlyEstimate": [], "pulse": None,
        })
    (DATA / "seed_places.json").write_text(
        json.dumps(places, ensure_ascii=False, indent=2) + "\n", encoding="utf-8", newline="\n")
    terminals, report = {}, []
    for place in place_list:
        p = xy(place["lat"], place["lng"])
        home = next(((w, g) for w, g in buildings if inside(p, g)), None)
        if home is None:  # iğne binanın hemen yanındaysa
            gap, near_home = min(
                ((min(dist(p, project(p, a, b)[0]) for a, b in zip(g, g[1:])), i)
                 for i, (_, g) in enumerate(buildings)))
            home = buildings[near_home] if gap < 12 else None
        skip = home[0]["id"] if home else None
        candidates = [p]
        if home:
            g = home[1]
            candidates = []
            for a, b in zip(g, g[1:]):
                n = max(1, int(dist(a, b) // 8))
                candidates += [(a[0] + (b[0] - a[0]) * k / n, a[1] + (b[1] - a[1]) * k / n) for k in range(n)]
        scored = []
        segs = [(pos[i], pos[j]) for i, j in map(tuple, links)]
        for c in candidates:
            near = min((dist(c, project(c, a, b)[0]) for a, b in segs), default=1e9)
            scored.append((near, c))
        scored.sort(key=lambda x: x[0])
        # Kapının yeri OSM'de yok; bina yola bakan en çok 4 cepheden bağlanır.
        doors = []
        for near, c in scored:
            if len(doors) == 4 or (doors and near > 45):
                break
            if any(dist(c, o) < 35 for o, _, _ in doors):
                continue
            n, d = attach(c, 45 if doors else 150, skip=skip)
            if n is not None and all(n != o for _, o, _ in doors):
                doors.append((c, n, d))
        if doors:
            terminals[place["nodeId"]] = (doors, place["name"])
            report.append((round(doors[0][2]), len(doors), place["name"],
                           home[0]["tags"].get("name") if home else "-"))
        else:
            sys.exit(f"Yola bağlanamadı: {place['name']}")

    # --- ara noktaları tek parçada birleştir
    adj = adjacency()

    doorsteps = {n for doors, _ in terminals.values() for _, n, _ in doors}

    def merges(n):
        if n in doorsteps or len(adj[n]) != 2:
            return False
        a, b = adj[n]
        x, y = links[frozenset((a, n))], links[frozenset((n, b))]
        return (x["kind"], x["name"], x["covered"]) == (y["kind"], y["name"], y["covered"])

    hard = [n for n in adj if not merges(n)]
    edges, used = [], set()
    for s in sorted(hard, key=str):
        for first in sorted(adj[s], key=str):
            if frozenset((s, first)) in used:
                continue
            chain, length = [s, first], dist(pos[s], pos[first])
            used.add(frozenset((s, first)))
            while merges(chain[-1]) and length < 120:
                nxt = next(x for x in adj[chain[-1]] if x != chain[-2])
                if frozenset((chain[-1], nxt)) in used:
                    break
                used.add(frozenset((chain[-1], nxt)))
                length += dist(pos[chain[-1]], pos[nxt])
                chain.append(nxt)
            edges.append((chain, length, links[frozenset(chain[:2])]))
            tail = chain[-1]
            while merges(tail):  # 120 m'de bölünen yolun kalanı
                rest = [x for x in adj[tail] if frozenset((tail, x)) not in used]
                if not rest:
                    break
                chain, length = [tail, rest[0]], dist(pos[tail], pos[rest[0]])
                used.add(frozenset(chain))
                while merges(chain[-1]) and length < 120:
                    nxt = next(x for x in adj[chain[-1]] if x != chain[-2])
                    if frozenset((chain[-1], nxt)) in used:
                        break
                    used.add(frozenset((chain[-1], nxt)))
                    length += dist(pos[chain[-1]], pos[nxt])
                    chain.append(nxt)
                edges.append((chain, length, links[frozenset(chain[:2])]))
                tail = chain[-1]

    # --- rüzgâra açıklık: 15 m'de bir, 12 m içinde bina var mı
    def exposure(points, covered):
        if covered:
            return 0.05
        hits = total = 0
        for a, b in zip(points, points[1:]):
            n = max(1, int(dist(a, b) // 15))
            for k in range(n):
                p = (a[0] + (b[0] - a[0]) * (k + .5) / n, a[1] + (b[1] - a[1]) * (k + .5) / n)
                total += 1
                hits += any(
                    dist(p, project(p, u, v)[0]) < 12
                    for _, g in grid[int(p[0] // 50), int(p[1] // 50)] for u, v in zip(g, g[1:])
                )
        return round(1 - 0.6 * hits / total, 2)

    def name_of(n):
        return f"k{abs(n)}" if n < 0 else f"o{n}"

    nodes_out, edges_out, ends = {}, [], set()
    for chain, length, data in edges:
        pts = [pos[n] for n in chain]
        a, b = name_of(chain[0]), name_of(chain[-1])
        if a == b:
            continue
        for n, p in ((chain[0], pts[0]), (chain[-1], pts[-1])):
            nid = name_of(n)
            lat, lng = ll(p)
            nodes_out[nid] = {"id": nid, "lat": lat, "lng": lng}
        edge = {
            "id": "", "from": a, "to": b, "meters": round(length, 1),
            "exposure": exposure(pts, data["covered"]),
            "kind": "stairs" if data["kind"] == "steps" else
                    "sidewalk" if data["kind"] == "sidewalk" else
                    "walkway" if data["kind"] in FOOT else "street",
        }
        if data["name"]:
            edge["name"] = data["name"]
        if len(pts) > 2:
            edge["points"] = [list(ll(p)) for p in pts[1:-1]]
        # Kimlik veriden türesin ki eski ihbarlar yanlış yola bağlanmasın.
        key = "-".join(sorted((a, b)))
        edge["id"] = f"y_{key}_{round(length)}"
        mid = ll(pts[len(pts) // 2])
        for stair in extra["merdivenler"]:
            if dist(xy(*mid), xy(stair["lat"], stair["lng"])) < stair.get("metre", 15):
                edge["kind"] = "stairs"
        if edge["kind"] == "stairs":
            edge["stairs"] = True
        if edge["id"] not in ends:
            ends.add(edge["id"])
            edges_out.append(edge)

    # Kapı bağlantıları: yalnızca yolun başında ya da sonunda kullanılır.
    for node_id, (doors, name) in terminals.items():
        lat, lng = ll(doors[0][0])
        nodes_out[node_id] = {"id": node_id, "lat": lat, "lng": lng, "name": name}
        for c, n, d in doors:
            if name_of(n) not in nodes_out:
                sys.exit(f"{name}: kapı düğümü eksik")
            edges_out.append({
                "id": f"y_{node_id}-{name_of(n)}", "from": node_id, "to": name_of(n),
                "meters": round(max(d, 1), 1), "exposure": 0.4, "kind": "access",
                "points": [list(ll(c))],
            })

    source = (f"OpenStreetMap ({osm['osm3s']['timestamp_osm_base'][:10]}), ODbL. "
              "Açıklık değeri yola 12 m'den yakın binalardan hesaplanır.")

    def dump(path, obj, keys):
        parts = [f'"source": {json.dumps(source, ensure_ascii=False)}']
        for k in keys:
            rows = ",\n".join(json.dumps(x, ensure_ascii=False, separators=(",", ":")) for x in obj[k])
            parts.append(f'"{k}": [\n{rows}\n]')
        path.write_text("{\n" + ",\n".join(parts) + "\n}\n", encoding="utf-8", newline="\n")

    dump(DATA / "campus_graph.json",
         {"nodes": sorted(nodes_out.values(), key=lambda n: n["id"]), "edges": edges_out},
         ["nodes", "edges"])

    # --- çevrimdışı zemin
    def shape(w):
        return [c for p in w["geometry"] for c in (round(p["lat"], 5), round(p["lon"], 5))]
    base = defaultdict(list)
    for w in ways:
        t, mid = w.get("tags", {}), w["geometry"][len(w["geometry"]) // 2]
        if not near_campus(xy(mid["lat"], mid["lon"]), 250):
            continue
        if "building" in t:
            base["buildings"].append(shape(w))
        elif t.get("highway") in FOOT:
            base["paths"].append(shape(w))
        elif "highway" in t and t.get("area") != "yes":
            base["roads"].append(shape(w))
        elif t.get("leisure") in ("park", "garden", "pitch", "stadium"):
            base["greens"].append(shape(w))
    dump(DATA / "campus_base.json", base, ["buildings", "roads", "paths", "greens"])

    print("bağlanan kopuk kaldırım", joined, "| atılan kopuk parça", dropped)
    print("düğüm", len(nodes_out), "yol", len(edges_out), Counter(e["kind"] for e in edges_out),
          "km", round(sum(e["meters"] for e in edges_out) / 1000, 1))
    for r in sorted(report, reverse=True):
        print(*r, sep=" | ")


if __name__ == "__main__":
    main()
