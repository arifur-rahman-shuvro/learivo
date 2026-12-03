# Makes a textbook-like test PDF for the reader speed check: dense text, tables, lines and a picture
# on many pages. Usage: python3 scripts/make-heavy-pdf.py out.pdf [pages]
import random, sys
from reportlab.lib.pagesizes import A4
from reportlab.pdfgen import canvas
from reportlab.lib.utils import ImageReader
from PIL import Image

out = sys.argv[1]
pages = int(sys.argv[2]) if len(sys.argv) > 2 else 120
random.seed(7)
words = "heart renal glucose insulin cardiac output pressure volume plasma sodium potassium nephron tubule filtration gradient receptor enzyme membrane cortex medulla artery vein capillary valve atrium ventricle systole diastole".split()
img = Image.effect_noise((400, 300), 60).convert("RGB")
c = canvas.Canvas(out, pagesize=A4)
W, H = A4
for p in range(1, pages + 1):
    c.setFont("Helvetica-Bold", 16)
    c.drawString(40, H - 50, f"Chapter {p // 10 + 1}. Physiology - part {p}")
    c.setFont("Helvetica", 8.5)
    y = H - 80
    while y > 60:
        line = " ".join(random.choice(words) for _ in range(16))
        c.drawString(40, y, line)
        y -= 11
    for i in range(30):
        c.line(40, 60 + i * 3, W - 40, 60 + i * 3 + random.random() * 4)
    if p % 3 == 0:
        c.drawImage(ImageReader(img), 300, 300, 240, 180)
    c.showPage()
c.save()
