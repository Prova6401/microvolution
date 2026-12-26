#!/usr/bin/env python3
"""Versione per il browser, usata da site/play/index.html. Esporta il gioco e prepara:
  builds/web/     gioco.js (versione e pesi) e v-<impronta>/ con motore e dati: publish_site.py li mette in /play
  builds/sito/    il sito completo, per provarlo qui (python -m http.server --directory builds/sito)
Uso: python tools/build_web.py [--no-export]"""
import hashlib, json, os, shutil, subprocess, sys
from gd import godot
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RAW, WEB, SITE = (os.path.join(ROOT, "builds", d) for d in ("web_export", "web", "sito"))
FILES = ["index.js", "index.wasm", "index.pck", "index.audio.worklet.js", "index.audio.position.worklet.js"]
def fresh(d): shutil.rmtree(d, ignore_errors=True); os.makedirs(d)
if "--no-export" not in sys.argv:
    fresh(RAW)
    out = subprocess.run([godot(), "--headless", "--path", ROOT, "--export-release", "Web", os.path.join(RAW, "index.html")], stdin=subprocess.DEVNULL, capture_output=True, text=True, encoding="utf-8", errors="replace")
    if out.returncode or not os.path.exists(os.path.join(RAW, "index.wasm")): sys.exit("Esportazione non riuscita:\n" + (out.stdout + out.stderr)[-3000:])
h = hashlib.sha256()
for f in FILES: h.update(open(os.path.join(RAW, f), "rb").read())
ver = "v-" + h.hexdigest()[:10]
fresh(WEB); os.makedirs(os.path.join(WEB, ver))
for f in FILES: shutil.copy2(os.path.join(RAW, f), os.path.join(WEB, ver, f))
info = {"versione": ver, "pesi": {f"{ver}/{f}": os.path.getsize(os.path.join(RAW, f)) for f in ("index.wasm", "index.pck")}, "file": [f"{ver}/{f}" for f in FILES]}
open(os.path.join(WEB, "gioco.js"), "w", encoding="utf-8", newline="\n").write("window.GIOCO = " + json.dumps(info) + ";\n")
shutil.rmtree(SITE, ignore_errors=True)
shutil.copytree(os.path.join(ROOT, "site"), SITE)
shutil.copytree(WEB, os.path.join(SITE, "play"), dirs_exist_ok=True)
print(ver, {f: round(os.path.getsize(os.path.join(RAW, f)) / 1e6, 1) for f in FILES[1:3]})
