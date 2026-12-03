# Makes a one-page scanned-style PDF whose picture is JPEG 2000 (JPXDecode), as many scanners produce.
# Usage: python3 scripts/make-jpx-pdf.py out.pdf
import io, sys
from PIL import Image, ImageDraw, ImageFont

out = sys.argv[1]
im = Image.new("L", (620, 877), 240)
d = ImageDraw.Draw(im)
try:
    font = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSerif.ttf", 22)
except OSError:
    font = ImageFont.load_default()
for i in range(20):
    d.text((50, 60 + i * 36), f"JPX scan line {i + 1}: renal tubule sodium", fill=20, font=font)
buf = io.BytesIO()
im.save(buf, "JPEG2000", quality_mode="rates", quality_layers=[20])
jpx = buf.getvalue()
objs = [
    b"<< /Type /Catalog /Pages 2 0 R >>",
    b"<< /Type /Pages /Kids [3 0 R] /Count 1 >>",
    b"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] /Resources << /XObject << /Im0 4 0 R >> >> /Contents 5 0 R >>",
    b"<< /Type /XObject /Subtype /Image /Width 620 /Height 877 /ColorSpace /DeviceGray /BitsPerComponent 8 /Filter /JPXDecode /Length %d >>\nstream\n" % len(jpx) + jpx + b"\nendstream",
    b"<< /Length 34 >>\nstream\nq 595 0 0 842 0 0 cm /Im0 Do Q\nendstream",
]
pdf = bytearray(b"%PDF-1.5\n")
offs = []
for i, o in enumerate(objs, 1):
    offs.append(len(pdf))
    pdf += b"%d 0 obj\n" % i + o + b"\nendobj\n"
x = len(pdf)
pdf += b"xref\n0 %d\n0000000000 65535 f \n" % (len(objs) + 1)
for o in offs:
    pdf += b"%010d 00000 n \n" % o
pdf += b"trailer\n<< /Size %d /Root 1 0 R >>\nstartxref\n%d\n%%%%EOF\n" % (len(objs) + 1, x)
open(out, "wb").write(pdf)
