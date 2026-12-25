#!/usr/bin/env python3
"""Prova online completa: backend con database temporaneo, server dedicato, due client che usano
davvero l'interfaccia. Durata: circa un minuto."""
import os, secrets, subprocess, sys, tempfile, threading, time, urllib.request
sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "tools"))
from gd import godot, ROOT, FATAL, refresh_classes
sys.stdout.reconfigure(encoding="utf-8", line_buffering=True)

API, PORT, WS, HP = 25670, 25660, 25661, 25662
refresh_classes()
tmp = tempfile.mkdtemp(prefix="mv_flow_")
secret = secrets.token_hex(16)
env = dict(os.environ, MV_SERVER_SECRET=secret, MV_API_PORT=str(API), MV_DB=os.path.join(tmp, "t.db"), MV_SIGNUPS_PER_HOUR="100",
           MV_BACKEND_URL=f"http://127.0.0.1:{API}", MV_PORT=str(PORT), MV_WS_PORT=str(WS), MV_HEALTH_PORT=str(HP), MV_SEED="42", MV_NAME="Prova", MV_FLOW_DIR=tmp)
player_env = {k: v for k, v in env.items() if k != "MV_SERVER_SECRET"}      # i client non conoscono il segreto


def start(cmd, e):
    p = subprocess.Popen(cmd, cwd=ROOT, env=e, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, encoding="utf-8", errors="replace")
    p.lines = []
    def run():
        for line in p.stdout:
            p.lines.append(line)
            if FATAL.search(line): p.kill()
    p.reader = threading.Thread(target=run, daemon=True); p.reader.start()
    return p


def wait_line(p, text, limit):
    end = time.time() + limit
    while time.time() < end and p.poll() is None:
        if any(text in l for l in p.lines): return
        time.sleep(0.05)
    raise SystemExit(f"non avviato ({text}):\n" + "".join(p.lines[-30:]))


procs = []
failed = 0
try:
    back = start(["node", "backend/src/main.js"], env); procs.append(back)
    wait_line(back, "pronto su", 8)
    srv = start([godot(), "--headless", "--path", ROOT, "res://server/server_main.tscn"], env); procs.append(srv)
    wait_line(srv, "pronto enet", 20)
    players = {}
    for role in ("a", "b"):
        players[role] = start([godot(), "--path", ROOT, "--position", "6000,6000", "--audio-driver", "Dummy", "res://tests/play_flow.tscn", "--", f"online_{role}", f"tag=on_{role}"], player_env)
        procs.append(players[role])
    end = time.time() + 130
    while time.time() < end and any(p.poll() is None for p in players.values()): time.sleep(0.2)
    for role, p in players.items():
        done = p.poll() is not None
        if not done: p.kill()
        p.reader.join(2)
        print(f"--- giocatore {role.upper()} (uscita {p.poll()})")
        for l in p.lines:
            if l.startswith(("PASS", "FAIL", "FLOW")) or "SCRIPT ERROR" in l or "res://" in l and "at:" in l: print(l.rstrip()[:200])
        failed += 0 if done and p.returncode == 0 and any("FLOW" in l and ": OK" in l for l in p.lines) else 1
    urllib.request.urlopen(urllib.request.Request(f"http://127.0.0.1:{HP}/shutdown", method="POST", headers={"X-Server-Secret": secret}), timeout=3).read()
    try: srv.wait(12)
    except subprocess.TimeoutExpired: pass
    bad = [l for p in (srv, back) for l in p.lines if "SCRIPT ERROR" in l or "ERRORE" in l]
    print("--- server: uscita", srv.poll(), "| errori:", len(bad)); print("".join(bad[:10]))
    failed += 1 if srv.poll() != 0 or bad else 0
finally:
    for p in procs:
        if p.poll() is None: p.kill()
print("ONLINE FLOW:", "OK" if not failed else "FALLITO")
sys.exit(1 if failed else 0)
