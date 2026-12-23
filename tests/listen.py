"""Слушает «CABLE Output», как это делает Discord, и проверяет, что дошло.
listen.py sound ЧАСТОТА СЕКУНД  - звук саундпада должен дойти громко
listen.py voice                 - голос: пищит в кабель и ждёт, что плеер вернёт звук по кругу"""
import sys, numpy as np, sounddevice as sd
sys.stdout.reconfigure(encoding="utf-8")
wasapi = next(i for i, a in enumerate(sd.query_hostapis()) if "WASAPI" in a["name"])
def device(name, kind):
    for i, d in enumerate(sd.query_devices()):
        if d["hostapi"] == wasapi and d["name"].startswith(name) and d[f"max_{kind}_channels"]: return i, int(d["default_samplerate"]), d[f"max_{kind}_channels"]
    sys.exit(f"нет устройства {name}: {[d['name'] for d in sd.query_devices()]}")
def cable():
    for i, d in enumerate(sd.query_devices()):
        if d["hostapi"] == wasapi and d["max_output_channels"] and "VB-Audio" in d["name"] and "16 Ch" not in d["name"]: return i, int(d["default_samplerate"]), d["max_output_channels"]
    sys.exit("нет входа кабеля")
mic, rate, ch = device("CABLE Output", "input")
seconds = float(sys.argv[3]) if sys.argv[1] == "sound" else 6
rec = sd.InputStream(device=mic, samplerate=rate, channels=min(2, ch)); parts = []
rec.start()
if sys.argv[1] == "voice":
    out, orate, och = cable()
    t = np.arange(int(orate * .8)) / orate
    tone = np.repeat((.25 * np.sin(2 * np.pi * 500 * t))[:, None], min(2, och), 1).astype("float32")
    with sd.OutputStream(device=out, samplerate=orate, channels=min(2, och)) as s:
        parts.append(rec.read(rate // 2)[0]); s.write(tone)
got = sum(map(len, parts))
while got < seconds * rate:
    parts.append(rec.read(rate // 10)[0]); got += len(parts[-1])
a = np.concatenate(parts)[:, 0]; n = rate // 2; best = -99; tail = []
for k in range(0, len(a) - n + 1, n):
    x = a[k:k + n]; db = 20 * np.log10(max(1e-5, np.sqrt(np.mean(x * x))))
    f = np.argmax(np.abs(np.fft.rfft(x * np.hanning(n)))) * rate / n
    print(f"{k / rate:4.1f} с {db:6.1f} дБ {f:6.0f} Гц")
    want = float(sys.argv[2]) if sys.argv[1] == "sound" else 500
    if abs(f - want) < 12:
        best = max(best, db)
        if k / rate >= 3: tail.append(db)
if sys.argv[1] == "sound": sys.exit(0 if best > -22 else "звук не дошёл")
sys.exit(0 if tail and max(tail) > -60 else "голос не прошёл через плеер")
