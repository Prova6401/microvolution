#!/usr/bin/env python3
"""APK leggero, sotto i 30 MiB, da mandare in chat: solo telefoni a 64 bit, musica e video iniziale più compressi.
Lavora su una copia temporanea: il progetto non cambia. Stessa versione e stessa firma dell'APK completo.
Uso: python tools/light_apk.py uscita.apk   (stesse variabili d'ambiente dell'esportazione Android, vedi docs/DEPLOYMENT.md)"""
import os, re, shutil, subprocess, sys, tempfile
from concurrent.futures import ThreadPoolExecutor
sys.path.insert(0, os.path.dirname(__file__))
from gd import godot, ROOT
sys.stdout.reconfigure(encoding="utf-8", line_buffering=True)
LIMIT = 30 * 1024 * 1024
out = os.path.abspath(sys.argv[1])
tmp = tempfile.mkdtemp(prefix="mv_apk_"); copy = os.path.join(tmp, "p")
try:
    top = {"builds", ".git", "tests", "backend", "relay", "server", "docs", "installer"}
    shutil.copytree(ROOT, copy, ignore=lambda d, names: [n for n in names if os.path.samefile(d, ROOT) and n in top])
    def shrink(path):
        new = path + ".new" + os.path.splitext(path)[1]
        opts = ["-vf", "scale=960:-2", "-c:v", "libtheora", "-q:v", "4", "-c:a", "copy"] if path.endswith(".ogv") else ["-c:a", "libvorbis", "-ar", "24000", "-q:a", "1"]
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", path, *opts, new], check=True)
        if os.path.getsize(new) < os.path.getsize(path): os.replace(new, path)
        else: os.remove(new)
    media = [os.path.join(d, f) for d, _, fs in os.walk(os.path.join(copy, "assets")) for f in fs]
    with ThreadPoolExecutor(6) as ex: list(ex.map(shrink, [f for f in media if f.endswith(".ogv") or f.endswith(".ogg") and os.path.getsize(f) > 60000]))
    cfg = os.path.join(copy, "export_presets.cfg"); s = open(cfg, encoding="utf-8").read()
    s = s.replace("architectures/armeabi-v7a=true", "architectures/armeabi-v7a=false")
    s = re.sub(r'exclude_filter="', 'exclude_filter="assets/icons/export/*, ', s)
    open(cfg, "w", encoding="utf-8", newline="\n").write(s)
    for step in (["--import"], ["--export-release", "Android", out]):
        p = subprocess.run([godot(), "--headless", "--path", copy, *step], stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, encoding="utf-8", errors="replace", timeout=280)
        for l in p.stdout.splitlines():
            if "ERROR" in l or "WARN" in l: print(l[:200])
        if p.returncode: sys.exit("Godot si è fermato: " + step[0])
finally:
    shutil.rmtree(tmp, ignore_errors=True)
size = os.path.getsize(out)
print(f"{out}: {size / 1048576:.1f} MiB")
sys.exit(0 if size < LIMIT else "supera i 30 MiB")
