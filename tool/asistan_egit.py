"""AtaAsistan'ın Anlam Ağı'nı eğitir: 2048-48-N, int8.

    python tool/asistan_egit.py egit  <egitim klasörü>       çapraz sınama ve model
    python tool/asistan_egit.py sinav <sınav dosyaları...>   dondurulmuş modeli ölçer

Satır biçimi: etiket<SEKME>cümle. Öznitelikler lib/services/assistant_model.dart
ile birebir aynı olmalıdır; örnek çıktılar testte karşılaştırılır.
"""
import base64
import json
import math
import pathlib
import re
import sys

import numpy as np

ROOT = pathlib.Path(__file__).parent.parent
MODEL = ROOT / "assets/data/asistan_model.json"
INPUT, HIDDEN = 2048, 48
LABELS = ("mazeret agno_dusuk dc_dd mezuniyet kayit_kacirdim cap yandal yatay_gecis yaz_okulu staj "
          "devamsizlik tek_ders itiraz ekle_sil kayit_dondurma "
          "takvim_final takvim_but takvim_kayit takvim_ders takvim_yaz belge kutuphane sks kariyer fakulte "
          "bilinmeyen sohbet").split()
FOLD = str.maketrans("çÇğĞıIİöÖşŞüÜâÂîÎûÛ", "ccggiiioossuuaaiiuu")


def simplify(text):
    text = text.translate(FOLD).lower().replace("'", "").replace("’", "")
    return " ".join(re.sub(r"[^a-z0-9]+", " ", text).split())


def bucket(piece, kind):  # FNV-1a, 32 bit
    h = (2166136261 ^ (kind * 16777619)) & 0xFFFFFFFF
    for c in piece.encode():
        h = ((h ^ c) * 16777619) & 0xFFFFFFFF
    return (h ^ (h >> 15)) % INPUT


def features(text):
    words = simplify(text).split()
    out = set()
    for i, w in enumerate(words):
        out.add(bucket(w, 1))
        if i + 1 < len(words):
            out.add(bucket(w + " " + words[i + 1], 2))
        d = f"<{w}>"
        for n in (3, 5):
            out.update(bucket(d[j:j + n], n) for j in range(len(d) - n + 1))
    return sorted(out)


def matrix(texts):
    x = np.zeros((len(texts), INPUT), np.float32)
    for r, t in enumerate(texts):
        f = features(t)
        if f:
            x[r, f] = 1 / math.sqrt(len(f))
    return x


def read(paths):
    rows, seen = [], set()
    for p in paths:
        for line in pathlib.Path(p).read_text(encoding="utf-8").splitlines():
            label, _, text = line.strip().partition("\t")
            key = simplify(text)
            if label.strip() in LABELS and key and key not in seen:
                seen.add(key)
                rows.append((LABELS.index(label.strip()), text.strip()))
    return np.array([r[0] for r in rows]), [r[1] for r in rows]


def train(x, y, seed=0, epochs=60):
    rng = np.random.default_rng(seed)
    k = len(LABELS)
    p = [rng.normal(0, 0.1, (INPUT, HIDDEN)), np.zeros(HIDDEN),
         rng.normal(0, 0.1, (HIDDEN, k)), np.zeros(k)]
    m, v, t = [np.zeros_like(a) for a in p], [np.zeros_like(a) for a in p], 0
    target = np.full((len(y), k), 0.05 / k)
    target[np.arange(len(y)), y] += 0.95
    for epoch in range(epochs):
        rate = 0.01 * (1 - epoch / epochs) + 0.0005
        order = rng.permutation(len(y))
        for s in range(0, len(y), 32):
            b = order[s:s + 32]
            # Kelime düşürme: tek bir kelimeye bağlanmasın.
            xb = x[b] * (rng.random((len(b), INPUT)) > 0.2)
            a = np.maximum(xb @ p[0] + p[1], 0)
            drop = (rng.random(a.shape) > 0.3) / 0.7
            h = a * drop
            z = h @ p[2] + p[3]
            q = np.exp(z - z.max(1, keepdims=True))
            q /= q.sum(1, keepdims=True)
            dz = (q - target[b]) / len(b)
            dh = (dz @ p[2].T) * drop * (a > 0)
            g = [xb.T @ dh + 1e-4 * p[0], dh.sum(0), h.T @ dz + 1e-4 * p[2], dz.sum(0)]
            t += 1
            for i in range(4):
                m[i] = 0.9 * m[i] + 0.1 * g[i]
                v[i] = 0.999 * v[i] + 0.001 * g[i] ** 2
                p[i] -= rate * (m[i] / (1 - 0.9 ** t)) / (np.sqrt(v[i] / (1 - 0.999 ** t)) + 1e-8)
    return p


def predict(p, x):
    z = np.maximum(x @ p[0] + p[1], 0) @ p[2] + p[3]
    q = np.exp(z - z.max(1, keepdims=True))
    return q / q.sum(1, keepdims=True)


def quantize(p):
    def q8(a):
        s = float(np.abs(a).max()) / 127
        return np.round(a / s).astype(np.int8), s
    (w1, s1), (w2, s2) = q8(p[0]), q8(p[2])
    return {"input": INPUT, "hidden": HIDDEN, "labels": LABELS,
            "w1": base64.b64encode(w1.tobytes()).decode(), "s1": s1, "b1": [round(float(a), 5) for a in p[1]],
            "w2": base64.b64encode(w2.tobytes()).decode(), "s2": s2, "b2": [round(float(a), 5) for a in p[3]]}


def load():
    d = json.loads(MODEL.read_text(encoding="utf-8"))
    arr = lambda k, s: np.frombuffer(base64.b64decode(d[k]), np.int8).reshape(s)
    k = len(d["labels"])
    return [arr("w1", (INPUT, HIDDEN)) * d["s1"], np.array(d["b1"]),
            arr("w2", (HIDDEN, k)) * d["s2"], np.array(d["b2"])]


def report(q, y, texts=None):
    top = q.argmax(1)
    conf = q.max(1)
    print(f"doğruluk %{100 * (top == y).mean():.1f}  ilk üçte %{100 * np.mean([a in b for a, b in zip(y, np.argsort(-q, 1)[:, :3])]):.1f}  ({len(y)} cümle)")
    for limit in (0.4, 0.5, 0.6, 0.7):
        sure = conf >= limit
        print(f"  güven ≥ {limit}: cümlelerin %{100 * sure.mean():.0f}'i, içinde doğruluk %{100 * (top == y)[sure].mean():.1f}")
    if texts:
        for i in np.where(top != y)[0]:
            print(f"  {LABELS[y[i]]} yerine {LABELS[top[i]]} ({conf[i]:.2f}): {texts[i]}")


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    if sys.argv[1] == "egit":
        files = sorted(pathlib.Path(sys.argv[2]).glob("*.txt"))
        y, texts = read(files)
        x = matrix(texts)
        print({l: int((y == i).sum()) for i, l in enumerate(LABELS)})
        fold = np.random.default_rng(1).integers(0, 5, len(y))
        q = np.zeros((len(y), len(LABELS)))
        for f in range(5):
            q[fold == f] = predict(train(x[fold != f], y[fold != f], f), x[fold == f])
        print("çapraz sınama:")
        report(q, y)
        MODEL.write_text(json.dumps(quantize(train(x, y))) + "\n", encoding="utf-8", newline="\n")
        print("int8 modelin eğitim doğruluğu:", (predict(load(), x).argmax(1) == y).mean())
    else:
        y, texts = read(sys.argv[2:])
        report(predict(load(), matrix(texts)), y, texts)
