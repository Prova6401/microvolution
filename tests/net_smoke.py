#!/usr/bin/env python3
"""Integrazione di rete senza backend: un server headless e più client in processi separati.
ENet + WebSocket nello stesso mondo, party, riconnessione, latenza elevata. Durata: circa 25 s."""
import json, os, subprocess, sys, threading, time, urllib.request
sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "tools"))
from gd import godot, ROOT, FATAL
sys.stdout.reconfigure(encoding="utf-8", line_buffering=True)

PORT, WS, HP = 25560, 25561, 25562
env = dict(os.environ, MV_PORT=str(PORT), MV_WS_PORT=str(WS), MV_HEALTH_PORT=str(HP), MV_SEED="42", MV_SERVER_SECRET="smoke-secret", MV_BACKEND_URL="")
base = [godot(), "--headless", "--path", ROOT]
srv = subprocess.Popen(base + ["res://server/server_main.tscn"], env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, encoding="utf-8", errors="replace")


def collect(p):
    """Legge l'output in un thread e termina il processo se lo script non compila."""
    p.lines = []
    def run():
        for line in p.stdout:
            p.lines.append(line)
            if FATAL.search(line): p.kill()
    threading.Thread(target=run, daemon=True).start()
    return p


def finish(p, limit):
    try: p.wait(limit)
    except subprocess.TimeoutExpired: p.kill()
    time.sleep(0.2)
    return "".join(p.lines)


collect(srv)


def http(path, method="GET", headers={}):
    r = urllib.request.Request(f"http://127.0.0.1:{HP}{path}", method=method, headers=headers)
    return json.loads(urllib.request.urlopen(r, timeout=3).read())


def client(**kw):
    args = [f"{k}={v}" for k, v in kw.items()]
    return collect(subprocess.Popen(base + ["--script", "res://tests/net_client.gd", "--"] + args, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, encoding="utf-8", errors="replace"))


failed = 0
def check(name, ok, info=""):
    global failed
    failed += 0 if ok else 1
    print(("PASS " if ok else "FAIL ") + name + ("  " + str(info) if info != "" else ""))


try:
    deadline = time.time() + 10
    while not any("pronto enet" in l for l in srv.lines):
        if srv.poll() is not None or time.time() > deadline:
            raise SystemExit("server non avviato:\n" + "".join(srv.lines))
        time.sleep(0.05)
    check("health check", http("/health")["ok"])
    enet, ws = f"enet://127.0.0.1:{PORT}", f"ws://127.0.0.1:{WS}"
    procs = {
        "enet": client(url=enet, name="Alfa", party="AMICI", secs=16, meet=1),
        "ws": client(url=ws, name="Beta", party="AMICI", secs=16, meet=1),
        "drop": client(url=enet, name="Gamma", secs=16, drop=6),
        "lag": client(url=enet, name="Delta", secs=16, lag=250, jitter=60, loss=0.08),
    }
    time.sleep(11)
    live = http("/metrics")
    rep = {}
    for k, p in procs.items():
        out = finish(p, 25)
        line = [l for l in out.splitlines() if l.startswith("REPORT ")]
        errs = [l for l in out.splitlines() if "SCRIPT ERROR" in l]
        if not line or errs: print(k, "OUTPUT:", out[:1500])
        rep[k] = json.loads(line[0][7:]) if line else {}
    for k, r in rep.items(): print("  ", k, json.dumps({x: r.get(x) for x in ("mass", "travelled", "snapshots", "ping", "avg_correction", "max_correction", "kbps_in", "bots", "players", "mates", "resumed")}))
    check("quattro client reali connessi insieme", live["players"] >= 4, live["players"])
    check("client ENet vede il client WebSocket", "Beta" in rep["enet"].get("players", []))
    check("client WebSocket vede il client ENet", "Alfa" in rep["ws"].get("players", []))
    check("bot condivisi visibili ai client", sum(r.get("bots", 0) > 0 for r in rep.values()) >= 2)      # dipende da dove si nasce
    check("party di due membri sincronizzato", rep["enet"].get("mates") == 1 and rep["ws"].get("mates") == 1)
    check("alimentazione e crescita sincronizzate", sum(r.get("mass", 0) > 10.1 for r in rep.values()) >= 3 and max(r.get("mass", 0) for r in rep.values()) > 10.5)
    check("riconnessione con stesso organismo", rep["drop"].get("resumed") is True and rep["drop"].get("phase") in (3, 4))
    check("predizione precisa in rete locale", rep["enet"].get("avg_correction", 99) < 3.0, rep["enet"].get("avg_correction"))
    check("giocabile con 250 ms, 60 ms jitter, 8% perdita", rep["lag"].get("travelled", 0) > 500 and rep["lag"].get("phase") in (3, 4), rep["lag"].get("avg_correction"))
    check("tick entro il budget", live["tick_ms"] < 25, f"{live['tick_ms']} ms (max {live['tick_max_ms']})")
    print("   metriche server:", json.dumps(live))
    http("/shutdown", "POST", {"X-Server-Secret": "smoke-secret"})
    out = finish(srv, 12)
    check("arresto controllato del server", srv.returncode == 0 and "arresto completato" in out, srv.returncode)
    errs = [l for l in out.splitlines() if "ERROR" in l and "still in use at exit" not in l]
    check("nessun errore di script nel server", not errs, "\n".join(errs[:6]))
finally:
    if srv.poll() is None: srv.kill()
print("FALLITI:", failed)
sys.exit(1 if failed else 0)
