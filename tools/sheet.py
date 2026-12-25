"""Compone un foglio con più schermate: python tools/sheet.py nome1 nome2 ... [col=2] [w=1000]"""
import sys, os
from PIL import Image
os.chdir(os.path.join(os.path.dirname(__file__), "..", "tests", "output"))
names = [a for a in sys.argv[1:] if "=" not in a]
opt = dict(a.split("=") for a in sys.argv[1:] if "=" in a)
col, w = int(opt.get("col", 2)), int(opt.get("w", 1000))
names = [n for n in names if os.path.exists(n + ".png")]
ims = [Image.open(n + ".png").convert("RGB") for n in names]
ims = [i.resize((w, round(w * i.height / i.width)), Image.LANCZOS) for i in ims]
h = max(i.height for i in ims)
out = Image.new("RGB", (w * col, h * ((len(ims) + col - 1) // col)))
for k, i in enumerate(ims):
    out.paste(i, (k % col * w, k // col * h))
out.save("sheet.png")
print(names)
