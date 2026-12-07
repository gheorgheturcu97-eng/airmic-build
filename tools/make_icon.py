"""Generates the 1024x1024 app icon (no transparency) for Air Mic."""
import sys
from PIL import Image, ImageDraw, ImageFilter

S = 1024
out = sys.argv[1]
img = Image.new("RGB", (S, S), (0, 0, 0))

# Charcoal vertical gradient background.
bg = ImageDraw.Draw(img)
for y in range(S):
    v = int(10 + 18 * (1 - y / S))
    bg.line([(0, y), (S, y)], fill=(v, v, v))

# Orange glow.
glow = Image.new("RGB", (S, S), (0, 0, 0))
gd = ImageDraw.Draw(glow)
gd.ellipse([150, 150, 874, 874], fill=(255, 102, 0))
glow = glow.filter(ImageFilter.GaussianBlur(90))
img = Image.blend(img, Image.composite(glow, img, Image.new("L", (S, S), 150)), 1.0)

# Orange disc with diagonal gradient.
disc = Image.new("RGB", (S, S))
dd = ImageDraw.Draw(disc)
for i in range(S):
    t = i / S
    r = 255
    g = int(140 - 80 * t)
    b = int(30 - 30 * t)
    dd.line([(i, 0), (0, i)], fill=(r, g, b))
    dd.line([(S - 1, i), (i, S - 1)], fill=(int(255 - 50 * t), int(60 - 20 * t), 0))
mask = Image.new("L", (S, S), 0)
ImageDraw.Draw(mask).ellipse([212, 212, 812, 812], fill=255)
img.paste(disc, (0, 0), mask)

# Microphone glyph (black).
d = ImageDraw.Draw(img)
black = (0, 0, 0)
d.rounded_rectangle([432, 300, 592, 560], radius=80, fill=black)       # capsule
d.arc([372, 380, 652, 640], start=0, end=180, fill=black, width=34)     # holder
d.rectangle([495, 636, 529, 712], fill=black)                           # stem
d.rounded_rectangle([432, 700, 592, 734], radius=17, fill=black)        # base

# Subtle top highlight ring.
hl = Image.new("L", (S, S), 0)
ImageDraw.Draw(hl).arc([230, 230, 794, 794], start=200, end=330, fill=110, width=6)
img.paste((255, 220, 180), (0, 0), hl)

img.save(out, "PNG")
print("wrote", out)
