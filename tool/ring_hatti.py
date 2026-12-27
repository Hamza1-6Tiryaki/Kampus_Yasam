"""Resmî ring haritasından assets/data/ring_lines.json dosyasını üretir.

    python tool/ring_hatti.py <osm-kampus.json> <osm-yollar.json>

Güzergâh ve durak yerleri: Atatürk Üniversitesi "Öğrenci Ring Servisi" haritası
(eski.atauni.edu.tr, Kampüste Yaşam > Ulaşım; tarihsiz). Haritadaki noktalar
bilinen binalarla hizalanır, güzergâh OSM yollarına oturtulur (ODbL).
Saatler: Ekim 2024 bölüm duyuruları.
"""

import json
import math
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).parent))
from otobus_hatlari import ROOT, Router, ll, simplify, xy  # noqa: E402

# Haritadaki yeri (1024 px genişlikte görüntü) -> OSM'deki bina
LANDMARKS = {
    "roundabout": (326, 293),
    756200119: (393, 318),   # Mühendislik Fakültesi
    756200120: (508, 303),   # Rektörlük
    1425956468: (178, 482),  # Hukuk
    1425859774: (120, 572),  # Mimarlık
    1425956467: (246, 458),  # Eczacılık
    468328067: (253, 256),   # Ziraat Gıda
    468286288: (478, 409),   # Mediko / Yemekhane
    772676932: (455, 437),   # Çalışma Salonu
}
STOPS = [  # (ad, haritadaki nokta)
    ("Yurtlar", (515, 447)),
    ("Nenehatun Kültür Merkezi", (575, 408)),
    ("Giriş Kapısı", (668, 213)),
    ("Rektörlük Karşısı", (509, 282)),
    ("Mühendislik Fakültesi (Uçak Karşısı)", (378, 293)),
    ("Morfoloji Çıkışı", (342, 294)),
    ("Ziraat Tarım Makinaları", (300, 273)),
    ("Ziraat Gıda Mühendisliği", (254, 274)),
    ("Veterinerlik Fakültesi", (222, 230)),
    ("Eczacılık Fakültesi", (280, 448)),
    ("Güzel Sanatlar Fakültesi", (262, 474)),
    ("Hukuk Fakültesi", (209, 506)),
    ("Mimarlık Fakültesi", (117, 527)),
    ("KYK Erkek Yurtları", (90, 597)),
    ("Kalp Damar Durağı", (170, 582)),
    ("Hemşirelik", (277, 548)),
    ("Diş Hekimliği (Güvenlik Girişi)", (292, 407)),
    ("Fen - İktisat Fakültesi Arası", (414, 389)),
    ("Yemekhane Önü (Bankamatikler)", (461, 389)),
]
# Haritada noktası olmayan, listede adı geçen duraklar
UNPLACED = ["İlahiyat", "Kültür Sitesi", "HGS Kayıt", "Ziraat Fakültesi Dekanlığı"]
PATH = [  # duraklar (ad) ve dönüş noktaları (piksel), geçiş sırasıyla
    "Yurtlar", (508, 406), (528, 348), (552, 395), "Nenehatun Kültür Merkezi", (609, 414),
    (623, 322), (658, 280), "Giriş Kapısı", (538, 272), "Rektörlük Karşısı",
    "Mühendislik Fakültesi (Uçak Karşısı)", "Morfoloji Çıkışı", "Ziraat Tarım Makinaları",
    "Ziraat Gıda Mühendisliği", "Veterinerlik Fakültesi", (223, 161), (120, 161), (120, 297),
    (168, 299), (300, 274), (316, 330), "Eczacılık Fakültesi", "Güzel Sanatlar Fakültesi",
    "Hukuk Fakültesi", "Mimarlık Fakültesi", (71, 537), (41, 524), (50, 587), "KYK Erkek Yurtları",
    "Kalp Damar Durağı", (250, 560), "Hemşirelik", (330, 522), (277, 462),
    "Diş Hekimliği (Güvenlik Girişi)", (332, 388), "Fen - İktisat Fakültesi Arası",
    "Yemekhane Önü (Bankamatikler)", (505, 389), (508, 406), "Yurtlar",
]
TIMES = ["07:40", "08:30", "09:30", "10:30", "11:30", "12:30", "13:30", "14:30", "15:30"]


def main():
    osm = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8"))["elements"]
    ways = {e["id"]: e for e in osm if e["type"] == "way" and e.get("geometry")}
    rows, target, names = [], [], []
    for key, p in LANDMARKS.items():
        g = ways[893597131 if key == "roundabout" else key]["geometry"]
        lat = (min(q["lat"] for q in g) + max(q["lat"] for q in g)) / 2
        lng = (min(q["lon"] for q in g) + max(q["lon"] for q in g)) / 2
        rows.append([p[0], p[1], 1])
        target.append(xy(lat, lng))
        names.append(key)
    A, *_ = np.linalg.lstsq(np.array(rows, float), np.array(target), rcond=None)
    miss = np.linalg.norm(np.array(rows, float) @ A - np.array(target), axis=1)
    print("bina sapmaları (m):", dict(zip(names, miss.round().astype(int).tolist())))

    def place(p):
        return tuple((np.array([p[0], p[1], 1.0]) @ A).tolist())

    where = {name: place(p) for name, p in STOPS}
    router = Router(json.loads(Path(sys.argv[2]).read_text(encoding="utf-8"))["elements"])

    def snap(p, limit=90):
        near = router.near(p, limit)
        return min(near, key=lambda c: math.dist(p, c[1]))[1] if near else p

    where = {n: snap(p) for n, p in where.items()}
    points = [where[p] if isinstance(p, str) else snap(place(p)) for p in PATH]
    path, bad = router.match(points)
    km = sum(math.dist(a, b) for a, b in zip(path, path[1:])) / 1000
    print("uzunluk", round(km, 1), "km, yolsuz parça", bad)
    ids = {n: f"ring_{i:02d}" for i, (n, _) in enumerate(STOPS, 1)}
    out = {
        "source": "Atatürk Üniversitesi Öğrenci Ring Servisi haritası (tarihsiz); "
                  "saatler Ekim 2024 duyurusu; yollar OpenStreetMap, ODbL.",
        "stops": [{"id": ids[n], "name": n, "lat": ll(where[n])[0], "lng": ll(where[n])[1]}
                  for n, _ in STOPS],
        "lines": [{
            "code": "RİNG", "name": "Öğrenci Ring Servisi",
            "stops": [ids[p] for p in PATH if isinstance(p, str)],
            "departures": TIMES,
            "note": "Saatler Ekim 2024 duyurusundan; değişmiş olabilir. Güncelini "
                    "kampüsteki panodan doğrula. Haritada yeri belli olmayan duraklar: "
                    + ", ".join(UNPLACED) + ".",
            "path": [c for p in simplify(path) for c in ll(p)],
        }],
    }
    (ROOT / "assets/data/ring_lines.json").write_text(
        json.dumps(out, ensure_ascii=False, indent=1) + "\n", encoding="utf-8", newline="\n")
    return out


if __name__ == "__main__":
    main()
