# Makes a scanned-book test PDF (every page one big grey picture of text) for the reader speed check.
# Usage: python3 scripts/make-scan-pdf.py out.pdf [pages]
import io, random, sys
from reportlab.lib.pagesizes import A4
from reportlab.pdfgen import canvas
from reportlab.lib.utils import ImageReader
from PIL import Image, ImageDraw, ImageFont

out = sys.argv[1]
pages = int(sys.argv[2]) if len(sys.argv) > 2 else 60
random.seed(3)
words = "heart renal glucose insulin cardiac output pressure volume plasma sodium potassium nephron tubule".split()
try:
    font = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSerif.ttf", 30)
except OSError:
    font = ImageFont.load_default()
c = canvas.Canvas(out, pagesize=A4)
W, H = A4
for p in range(pages):
    im = Image.new("L", (1654, 2339), 238)
    d = ImageDraw.Draw(im)
    y = 150
    while y < 2200:
        d.text((130, y), " ".join(random.choice(words) for _ in range(14)), fill=30, font=font)
        y += 46
    noise = Image.effect_noise(im.size, 14)
    im = Image.blend(im, noise, 0.08)
    buf = io.BytesIO()
    im.save(buf, "JPEG", quality=70)
    buf.seek(0)
    c.drawImage(ImageReader(buf), 0, 0, W, H)
    c.showPage()
c.save()
