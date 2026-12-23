"""Рисует иконку: три обложки по дуге. python installer/icon.py"""
from pathlib import Path
from PIL import Image, ImageDraw
here, k = Path(__file__).parent, 4
img = Image.new("RGBA", (256 * k, 256 * k))
d = ImageDraw.Draw(img)
def box(x, y, s, r, fill): d.rounded_rectangle([x * k, y * k, (x + s) * k, (y + s) * k], r * k, fill)
box(0, 0, 256, 58, "#0b0b0d")
box(48, 30, 46, 6, "#6f6a62")
box(78, 83, 90, 9, "#e6dccb")
box(48, 180, 46, 6, "#6f6a62")
for i, h in enumerate((26, 54, 34)):
    x, y = 186 + i * 17, 128
    d.rounded_rectangle([x * k, (y - h / 2) * k, (x + 9) * k, (y + h / 2) * k], 4.5 * k, "#e6dccb")
img = img.resize((256, 256), Image.LANCZOS)
img.save(here / "lenta.png")
img.save(here / "lenta.ico", sizes=[(n, n) for n in (16, 20, 24, 32, 40, 48, 64, 128, 256)])
