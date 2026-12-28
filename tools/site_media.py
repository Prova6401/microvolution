#!/usr/bin/env python3
"""Converte in site/img/ le immagini prodotte da tools/site_media.tscn (tests/output/site/). Servono Pillow e ffmpeg."""
import glob, os, subprocess
from concurrent.futures import ThreadPoolExecutor
from PIL import Image
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC, DST = os.path.join(ROOT, "tests", "output", "site"), os.path.join(ROOT, "site", "img")
os.makedirs(DST, exist_ok=True)
src = lambda n: os.path.join(SRC, n)


def box(im):      # riquadro della parte visibile, ignorando gli aloni appena percettibili
    return im.getchannel("A").point(lambda v: 255 if v > 14 else 0).getbbox()


PICK = {"prima": "prima", "shallow": "shallow3", "coast": "coast4", "sea": "sea5", "ocean": "ocean5"}      # una creatura per mondo


def cut(name, size):
    im = Image.open(src(name + ".png")).convert("RGBA")
    im = im.crop(box(im)); im.thumbnail(size, Image.LANCZOS)
    return im


def creature(name):
    cut(PICK[name], (900, 620)).save(os.path.join(DST, name + ".webp"), quality=86, method=6)


def preview():      # immagine mostrata quando si condivide il collegamento
    from site_logo import raster
    im = Image.open(src("amb_openblue.png")).convert("RGB").resize((1200, 675), Image.LANCZOS).crop((0, 20, 1200, 650)).convert("RGBA")
    for name, wide, x, y in (("prima", 74, 90, 440), ("shallow", 120, 205, 440), ("coast", 180, 375, 440), ("sea", 250, 610, 440), ("ocean", 410, 965, 440)):
        c = cut(PICK[name], (wide, wide)); im.alpha_composite(c, (x - c.width // 2, y - c.height // 2))
    logo = raster(980); im.alpha_composite(logo, (110, 150))
    im.convert("RGB").save(os.path.join(DST, "anteprima.jpg"), quality=88)


def scene(path):
    im = Image.open(path).convert("RGB"); name = os.path.basename(path)[:-4]
    im.save(os.path.join(DST, name + ".webp"), quality=78, method=6)
    small = im.crop((510, 0, 1410, 1080)) if name.startswith("amb_") else im.resize((1100, 619), Image.LANCZOS)      # i fondali sul telefono sono in verticale
    small.save(os.path.join(DST, name + "-m.webp"), quality=74, method=6)


def swim():
    fs = [Image.open(f).convert("RGBA") for f in sorted(glob.glob(src("nuoto_*.png")))][::3]
    bs = [box(f) for f in fs]; b = (min(x[0] for x in bs), min(x[1] for x in bs), max(x[2] for x in bs), max(x[3] for x in bs))
    fs = [f.crop(b) for f in fs]
    for f in fs: f.thumbnail((420, 340), Image.LANCZOS)
    loop = fs + fs[-2:0:-1]      # avanti e indietro: nessuno scatto alla ripresa
    loop[0].save(os.path.join(DST, "nuoto.webp"), save_all=True, append_images=loop[1:], duration=92, loop=0, quality=62, method=4)
    fs[0].save(os.path.join(DST, "nuoto-fermo.webp"), quality=84)


with ThreadPoolExecutor(6) as ex:
    list(ex.map(creature, PICK))
    list(ex.map(scene, glob.glob(src("amb_*.png")) + glob.glob(src("editor_*.png")) + glob.glob(src("geni_*.png"))))
if glob.glob(src("nuoto_*.png")): swim()
preview()
clips = [f for f in (src("partita_0.avi"), src("partita_3.avi"), src("partita_4.avi")) if os.path.exists(f)]
if clips:      # tre mondi, nove secondi l'uno
    args = sum((["-ss", "3", "-t", "9", "-i", f] for f in clips), [])
    join = "".join(f"[{i}:v]scale=1280:-2,setsar=1[v{i}];" for i in range(len(clips))) + "".join(f"[v{i}]" for i in range(len(clips))) + f"concat=n={len(clips)}:v=1:a=0[v]"
    subprocess.run(["ffmpeg", "-v", "error", "-y", *args, "-filter_complex", join, "-map", "[v]", "-an", "-c:v", "libx264", "-crf", "28", "-preset", "slow", "-pix_fmt", "yuv420p", "-movflags", "+faststart", os.path.join(DST, "partita.mp4")], check=True)
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-ss", "8", "-i", clips[min(1, len(clips) - 1)], "-frames:v", "1", src("partita.png")], check=True)
    Image.open(src("partita.png")).convert("RGB").resize((1280, 720), Image.LANCZOS).save(os.path.join(DST, "partita.webp"), quality=78, method=6)
for f in sorted(os.listdir(DST)): print(os.path.getsize(os.path.join(DST, f)) // 1024, "KB", f)
