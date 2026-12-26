#!/usr/bin/env python3
"""Converte in site/img/ le immagini prodotte da tools/site_media.tscn (tests/output/site/). Servono Pillow e ffmpeg."""
import glob, os, re, subprocess, sys
from concurrent.futures import ThreadPoolExecutor
from PIL import Image
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC, DST = os.path.join(ROOT, "tests", "output", "site"), os.path.join(ROOT, "site", "img")
os.makedirs(DST, exist_ok=True)
src = lambda n: os.path.join(SRC, n)


def box(im):      # riquadro della parte visibile, ignorando gli aloni appena percettibili
    return im.getchannel("A").point(lambda v: 255 if v > 14 else 0).getbbox()


def creature(path):
    im = Image.open(path).convert("RGBA")
    im = im.crop(box(im)); im.thumbnail((760, 520), Image.LANCZOS)
    im.save(os.path.join(DST, os.path.basename(path)[:-4] + ".webp"), quality=84, method=6)


def scene(path):
    im = Image.open(path).convert("RGB"); name = os.path.basename(path)[:-4]
    for w, tag in ((1920, ""), (960, "-m")):
        im.resize((w, round(w * im.height / im.width)), Image.LANCZOS).save(os.path.join(DST, name + tag + ".webp"), quality=78, method=6)


def swim():
    fs = [Image.open(f).convert("RGBA") for f in sorted(glob.glob(src("nuoto_*.png")))][::2]
    bs = [box(f) for f in fs]; b = (min(x[0] for x in bs), min(x[1] for x in bs), max(x[2] for x in bs), max(x[3] for x in bs))
    fs = [f.crop(b) for f in fs]
    for f in fs: f.thumbnail((520, 400), Image.LANCZOS)
    loop = fs + fs[-2:0:-1]      # avanti e indietro: nessuno scatto alla ripresa
    loop[0].save(os.path.join(DST, "nuoto.webp"), save_all=True, append_images=loop[1:], duration=62, loop=0, quality=74, method=4)
    fs[0].save(os.path.join(DST, "nuoto-fermo.webp"), quality=84)


with ThreadPoolExecutor(6) as ex:
    list(ex.map(creature, [f for f in glob.glob(src("*.png")) if re.match(r"(prima|goccia\d|mare\d+|pesce\d)\.png", os.path.basename(f))]))
    list(ex.map(scene, glob.glob(src("amb_*.png")) + glob.glob(src("editor_*.png")) + glob.glob(src("albero_*.png"))))
swim()
if os.path.exists(src("partita.avi")):
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-ss", "4", "-i", src("partita.avi"), "-t", "22", "-an", "-c:v", "libx264", "-crf", "27", "-preset", "slow", "-pix_fmt", "yuv420p", "-movflags", "+faststart", os.path.join(DST, "partita.mp4")], check=True)
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-ss", "9", "-i", src("partita.avi"), "-frames:v", "1", src("partita.png")], check=True)
    Image.open(src("partita.png")).convert("RGB").save(os.path.join(DST, "partita.webp"), quality=78, method=6)
for f in sorted(os.listdir(DST)): print(os.path.getsize(os.path.join(DST, f)) // 1024, "KB", f)
