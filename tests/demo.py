"""Делает папку с синтезированной музыкой и звуками, чтобы проверять плеер без чужих песен.
python tests/demo.py ПАПКА   (нужны pillow и lameenc)"""
import array, colorsys, io, json, math, random, struct, sys
from pathlib import Path
import lameenc
from PIL import Image, ImageDraw, ImageFilter

RATE = 44100
NAMES = ["Утро", "Дорога", "Снег", "Тихий двор", "Крыши", "Последний трамвай", "Янтарь", "Полночь", "Берег", "Искры",
         "Высота", "Чай с мятой", "Туман", "Перрон", "Лампа", "Ветер", "Длинная тень", "Орбита", "Окна", "Возвращение"]

def cover(n):
    r = random.Random(n)
    h = r.random()
    c = lambda dh, s, v: tuple(int(x * 255) for x in colorsys.hsv_to_rgb((h + dh) % 1, s, v))
    img = Image.new("RGB", (600, 600), c(0, .75, .22))
    d = ImageDraw.Draw(img)
    for i in range(7):
        x, y, s = r.randint(-100, 600), r.randint(-100, 600), r.randint(120, 380)
        d.ellipse([x, y, x + s, y + s], fill=c(r.choice((0, .06, .45)), .7, r.uniform(.35, .95)))
    img = img.filter(ImageFilter.GaussianBlur(28))
    d = ImageDraw.Draw(img)
    x, s = r.randint(140, 260), r.randint(180, 260)
    d.ellipse([x, x, x + s, x + s], fill=c(.05, .35, .97))
    b = io.BytesIO(); img.save(b, "JPEG", quality=88)
    return b.getvalue()

def tune(n, seconds):
    r = random.Random(n)
    root, out = 110 * 2 ** (r.randint(0, 7) / 12), array.array("h")
    chords = [r.choice(((0, 3, 7), (5, 8, 12), (-4, 0, 3), (-2, 2, 5))) for _ in range(8)]
    phases = [0.0] * 5
    for i in range(int(seconds * RATE)):
        t = i / RATE
        beat = t * 2 % 1
        ch = chords[int(t / 2) % 8]
        kick = math.sin(2 * math.pi * (45 * beat + 9 * (1 - math.exp(-beat * 22)))) * math.exp(-beat * 9)
        hat = (r.random() * 2 - 1) * math.exp(-((t * 4 + .5) % 1) * 22) * .16
        v = 0
        for k, semi in enumerate(ch):
            phases[k] += root * 2 ** (semi / 12) * 2 / RATE
            v += (phases[k] % 1 - .5) * .13
        lead = math.sin(2 * math.pi * root * 4 * 2 ** (ch[int(t * 4) % 3] / 12) * t) * math.exp(-(t * 4 % 1) * 4) * .2
        out.append(int(max(-1, min(1, kick * .5 + hat + v + lead)) * 26000))
    return out

def mp3(pcm):
    e = lameenc.Encoder(); e.set_bit_rate(128); e.set_in_sample_rate(RATE); e.set_channels(1); e.set_quality(7); e.silence()
    return bytes(e.encode(pcm.tobytes()) + e.flush())

def id3(title, artist, pic):
    def frame(k, body): return k + struct.pack(">IH", len(body), 0) + body
    text = lambda s: b"\x01" + s.encode("utf-16")
    body = frame(b"TIT2", text(title)) + frame(b"TPE1", text(artist)) + frame(b"APIC", b"\x00image/jpeg\x00\x03\x00" + pic)
    n = len(body)
    return b"ID3\x03\x00\x00" + bytes((n >> s) & 127 for s in (21, 14, 7, 0)) + body

def main(root):
    music, pad = root / "music", root / "pad"
    for d in ("Вечер", "В дорогу"): (music / d).mkdir(parents=True, exist_ok=True)
    pad.mkdir(parents=True, exist_ok=True)
    for i, name in enumerate(NAMES):
        where = music / ("Вечер" if i % 3 == 0 else "В дорогу" if i % 3 == 1 else ".")
        (where / f"{i + 1:02} {name}.mp3").write_bytes(id3(name, "Демо", cover(i)) + mp3(tune(i, 24 if i < 4 else 6)))
    for n, (name, f) in enumerate((("гудок", 330), ("звонок", 880), ("бас", 90))):
        pcm = array.array("h", (int(5000 * math.sin(2 * math.pi * f * i / RATE)) for i in range(RATE * (3 + n))))
        (pad / f"{name}.mp3").write_bytes(mp3(pcm))
    print(len(NAMES), "треков и 3 звука в", root)

main(Path(sys.argv[1]))
