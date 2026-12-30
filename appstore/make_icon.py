"""Draws the 1024x1024 app icon. Run: python3 appstore/make_icon.py
App Store icons must be square, with no transparency and no rounded corners (iOS rounds them)."""
from PIL import Image, ImageDraw, ImageFilter
import math, os

S = 1024
out = os.path.join(os.path.dirname(__file__), "..", "ResumeBuilder", "Resources",
                   "Assets.xcassets", "AppIcon.appiconset", "AppIcon-1024.png")

def lerp(a, b, t): return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))

# Diagonal indigo to violet gradient
img = Image.new("RGB", (S, S))
px = img.load()
c1, c2 = (66, 99, 255), (150, 82, 242)
for y in range(S):
    for x in range(S):
        px[x, y] = lerp(c1, c2, (x + y) / (2 * S - 2))

# Soft light from the top left
glow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
ImageDraw.Draw(glow).ellipse((-300, -360, 760, 520), fill=(255, 255, 255, 46))
glow = glow.filter(ImageFilter.GaussianBlur(170))
img = Image.alpha_composite(img.convert("RGBA"), glow)

# Page, with a soft shadow
page = (292, 212, 732, 812)
shadow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
ImageDraw.Draw(shadow).rounded_rectangle((page[0], page[1] + 26, page[2], page[3] + 26), 44, fill=(20, 10, 90, 120))
shadow = shadow.filter(ImageFilter.GaussianBlur(28))
img = Image.alpha_composite(img, shadow)

d = ImageDraw.Draw(img)
d.rounded_rectangle(page, 44, fill=(255, 255, 255, 255))

# Resume content: a header block and lines of text in the accent colour
accent = (84, 94, 245)
muted = (214, 218, 240)
d.ellipse((352, 276, 440, 364), fill=accent)                     # photo
d.rounded_rectangle((470, 286, 672, 316), 15, fill=accent)       # name
d.rounded_rectangle((470, 336, 626, 358), 11, fill=muted)        # title
d.rounded_rectangle((352, 410, 672, 428), 9, fill=accent)        # section rule
for i, w in enumerate((320, 290, 320, 240)):
    y = 462 + i * 46
    d.rounded_rectangle((352, y, 352 + w, y + 20), 10, fill=muted)
d.rounded_rectangle((352, 664, 672, 682), 9, fill=accent)
for i, w in enumerate((300, 250)):
    y = 714 + i * 46
    d.rounded_rectangle((352, y, 352 + w, y + 20), 10, fill=muted)

# Sparkle (the AI help) at the top right of the page
def sparkle(cx, cy, r, fill):
    pts = []
    for k in range(8):
        ang = math.pi / 4 * k - math.pi / 2
        rad = r if k % 2 == 0 else r * 0.28
        pts.append((cx + rad * math.cos(ang), cy + rad * math.sin(ang)))
    d.polygon(pts, fill=fill)

sparkle(742, 262, 118, (255, 214, 90, 255))
sparkle(842, 392, 48, (255, 255, 255, 235))

os.makedirs(os.path.dirname(out), exist_ok=True)
img.convert("RGB").save(out, "PNG")
print("wrote", os.path.normpath(out))
