#!/usr/bin/env python3
"""Carico: server dedicato con N client reali (predefinito 16) più bot. python tests/load_test.py [n] [secondi]"""
import json, os, subprocess, sys, threading, time, urllib.request
sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "tools"))
from gd import godot, ROOT, FATAL, refresh_classes
n, secs = int(sys.argv[1]) if len(sys.argv) > 1 else 16, int(sys.argv[2]) if len(sys.argv) > 2 else 25
refresh_classes()
PORT, HP = 25860, 25862
env = dict(os.environ, MV_PORT=str(PORT), MV_WS_PORT="0", MV_HEALTH_PORT=str(HP), MV_SEED="42", MV_SERVER_SECRET="carico", MV_BACKEND_URL="")
base = [godot(), "--headless", "--path", ROOT]
srv = subprocess.Popen(base + ["res://server/server_main.tscn"], env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, encoding="utf-8", errors="replace")
lines = []
threading.Thread(target=lambda: [lines.append(l) for l in srv.stdout], daemon=True).start()
get = lambda p: json.loads(urllib.request.urlopen(f"http://127.0.0.1:{HP}{p}", timeout=3).read())
try:
    end = time.time() + 25
    while not any("pronto enet" in l for l in lines) and time.time() < end: time.sleep(0.1)
    cl = subprocess.Popen(base + ["--script", "res://tests/load_clients.gd", "--", f"url=enet://127.0.0.1:{PORT}", f"n={n}", f"secs={secs}"], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, encoding="utf-8", errors="replace")
    got = []
    reader = threading.Thread(target=lambda: [got.append(l) for l in cl.stdout], daemon=True)
    reader.start()      # senza lettura continua il client resta fermo sulla pipe
    ms = []
    time.sleep(8)
    while cl.poll() is None and len(ms) < secs:
        ms.append(get("/metrics")); time.sleep(1)
    cl.wait(60); reader.join(2)
    out = "".join(got)
    print("".join(l for l in out.splitlines(True) if l.startswith(("REPORT", "avvio")) or "SCRIPT ERROR" in l).strip())
    live = [m for m in ms if m["players"] >= n]
    if not live: print("giocatori visti:", [(m["players"], m["creatures"], m["uptime"], m["bytes_in"]) for m in ms], "".join(lines[-12:]))
    ticks = [m["tick_ms"] for m in live]
    print(json.dumps({"giocatori": n, "campioni": len(live), "tick_medio_ms": round(sum(ticks) / max(len(ticks), 1), 2), "tick_max_ms": max([m["tick_max_ms"] for m in live] or [0]), "snapshot_ms": live[-1]["snap_ms"] if live else None, "ai_ms": live[-1]["ai_ms"] if live else None, "creature": live[-1]["creatures"] if live else None, "errori": sum("ERROR" in l for l in lines)}))
finally:
    if srv.poll() is None: srv.kill()
