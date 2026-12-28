"""Ders Bilgi Paketi'nden inen dosyaları assets/data/dersler.json.gz yapar.

    python tool/dersler.py <indirilen klasör>

İndirme sırası: tool/dersler_indir içinde indir.py, bos.py, ders.py, ders2.py
(saniyede 5 istek, yaklaşık bir saat).
Klasör: agac.json, ilk.json, plan/, plan25/, ders/ ve ders2/. Öğretim elemanı adları alınmaz.
Yalnızca ders planı bulunan örgün programlar girer.
"""
import collections
import gzip
import json
import pathlib
import re
import sys

SOURCE = pathlib.Path(sys.argv[1])
OUT = pathlib.Path(__file__).parent.parent / "assets/data/dersler.json.gz"


def load(path):
    return json.loads(path.read_text(encoding="utf-8")) or [] if path.exists() else []


def clean(text):
    text = re.sub(r"<[^>]+>", " ", str(text or "")).replace("&nbsp;", " ").replace("&amp;", "&")
    return re.sub(r"\s+", " ", text).strip()


TITLE = r"(?:Prof|Doç|Dr|Op|Uzm|Arş|Öğr)\s*\.?\s*(?:Gör|Üyesi|Dr|Ü)?\b\.?"


def topic(text):
    """Konudan öğretim elemanı adını çıkarır: "... (Prof. Dr. Ad Soyad)" """
    text = re.sub(rf"\s*[(\[][^()\[\]]*{TITLE}[^()\[\]]*[)\]]?", "", clean(text))
    text = re.sub(rf"\s*[-–/,:]\s*(?:{TITLE}\s*)+[^-–:]*$", "", text)
    return text[:220].strip()


def prerequisite(text):
    text = clean(text)
    plain = re.sub(r"[\W_]+", "", text.lower())
    return "" if len(plain) < 5 or re.search(r"yok|bulunma|koşulsuz|aranma|hayır|y[üu]z ?y[üu]ze|gerek[a-zı]*m[ie]|zorunlu|seçmeli|none", text.lower()) else text[:200]


def label(text):
    """"Fizik I (63158)   [-1]" -> "Fizik I" """
    return re.sub(r"\s*\(\d+\)\s*(\[.*?\])?\s*$", "", clean(text))


def number(value):
    n = float(value or 0)
    return int(n) if n == int(n) else n


def main():
    courses, index, programs, count = [], {}, [], collections.Counter()
    first = load(SOURCE / "ilk.json")  # ders -> ders/ klasöründeki dosyanın bölümü
    for node in load(SOURCE / "agac.json"):
        plan, year = load(SOURCE / f"plan/{node['id']}.json"), "2026-2027"
        if not plan:
            plan, year = load(SOURCE / f"plan25/{node['id']}.json"), "2025-2026"
        rows = []
        for d in plan:
            key = d["DersID"]
            if not key:  # "Toplam Zorunlu" satırı
                continue
            # Haftalık konuyu her bölümün hocası ayrı girer; başka bölümünki kullanılmaz.
            info = load(SOURCE / (f"ders/{key}.json" if first[key] == node["id"]
                                  else f"ders2/{key}_{node['id']}.json")) or {}
            c = {"name": label(d["DersAdi"])}
            weeks = [topic(w) for w in info.get("konu", [])]
            while weeks and not weeks[-1]:
                weeks.pop()
            if sum(map(bool, weeks)) >= 5:  # birkaç satır, plan sayılmaz
                c["weeks"], c["year"] = [w or "-" for w in weeks], info["yil"]
                count["konulu"] += 1
            if pre := prerequisite(info.get("onkosul")):
                c["pre"] = pre
            mid = [float(p or 0) for n, p in info.get("olcme", []) if n and "ara s" in n.lower()]
            if len(mid) == 1 and 0 < mid[0] <= 100:
                c["mid"] = number(mid[0])
            key = (key, json.dumps(c, sort_keys=True))  # aynı içerik bir kez yazılır
            if key not in index:
                index[key] = len(courses)
                courses.append(c)
            row = [index[key], int(d["Donem"] or 0), number(d["AKTS"]), int(d["DersTipi"] == "Zorunlu"),
                   clean(d["DersKodu"])]  # aynı dersin kodu bölüme göre değişir
            if row not in rows:
                rows.append(row)
        if rows:
            programs.append({"id": node["id"], "name": re.sub(r"\s*Programı", "", label(node["yol"][-1])),
                             "faculty": label(node["yol"][0]), "year": year, "plan": rows})
    raw = json.dumps({"programs": programs, "courses": courses}, ensure_ascii=False, separators=(",", ":"))
    OUT.write_bytes(gzip.compress(raw.encode(), 9, mtime=0))
    print(len(programs), "program", len(courses), "ders", dict(count),
          f"{len(raw) / 1e6:.1f} MB -> {OUT.stat().st_size / 1e6:.2f} MB")


main()
