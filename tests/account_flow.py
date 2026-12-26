#!/usr/bin/env python3
"""Account in rete, dall'interfaccia: creazione, salvataggio, accesso da un secondo dispositivo, progressi diversi,
uscita, recupero, cancellazione. Supabase è una copia locale (tests/cloud_mock.py); con --live si usa quello vero.
Con --release usa il motore finale."""
import os, subprocess, sys
sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "tools"))
from gd import godot, ROOT, refresh_classes
import cloud_mock
sys.stdout.reconfigure(encoding="utf-8", line_buffering=True)
env = dict(os.environ, MV_FLOW_LIVE="1") if "--live" in sys.argv else dict(os.environ, **cloud_mock.start())
refresh_classes()
exe = os.path.join(ROOT, "builds", "prove", "prove.exe")
game = [exe] if "--release" in sys.argv else [godot(), "--path", ROOT, "res://tests/play_flow.tscn"]
try:
    p = subprocess.run(game + ["--position", "100,60", "--audio-driver", "Dummy", "--", "account", "tag=ac"], cwd=ROOT, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, encoding="utf-8", errors="replace", timeout=120)
    out, code = p.stdout, p.returncode
except subprocess.TimeoutExpired as e:
    out, code = (e.stdout or b"").decode("utf-8", "replace") if isinstance(e.stdout, bytes) else e.stdout or "", 1
    print("FAIL tempo scaduto")
for l in out.splitlines():
    if l.startswith(("PASS", "FAIL", "FLOW")) or "ERROR" in l or ("res://" in l and "at:" in l): print(l[:220])
sys.exit(0 if code == 0 and "FLOW account: OK" in out and "SCRIPT ERROR" not in out else 1)
