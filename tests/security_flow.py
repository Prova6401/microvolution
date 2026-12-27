#!/usr/bin/env python3
"""Integrazione backend + server dedicato: due giocatori onesti in party e un client ostile.
Verifica autorità del server, biglietti, ricompense salvate, bonus di gruppo e stabilità. Circa 30 s."""
import json, os, secrets, subprocess, sys, tempfile, threading, time, urllib.error, urllib.request
sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "tools"))
from gd import godot, ROOT, FATAL, refresh_classes
sys.stdout.reconfigure(encoding="utf-8", line_buffering=True)

API, PORT, WS, HP = 25770, 25760, 25761, 25762
refresh_classes()
tmp = tempfile.mkdtemp(prefix="mv_sec_")
secret = secrets.token_hex(16)
env = dict(os.environ, MV_SERVER_SECRET=secret, MV_API_PORT=str(API), MV_DB=os.path.join(tmp, "t.db"), MV_SIGNUPS_PER_HOUR="100",
           MV_BACKEND_URL=f"http://127.0.0.1:{API}", MV_PORT=str(PORT), MV_WS_PORT=str(WS), MV_HEALTH_PORT=str(HP), MV_SEED="42")
clean = {k: v for k, v in env.items() if k not in ("MV_SERVER_SECRET", "MV_BACKEND_URL")}
failed = 0


def check(name, ok, info=""):
    global failed
    failed += 0 if ok else 1
    print(("PASS " if ok else "FAIL ") + name + (f"  {info}" if info != "" else ""))


def start(cmd, e):
    p = subprocess.Popen(cmd, cwd=ROOT, env=e, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, encoding="utf-8", errors="replace")
    p.lines = []
    def run():
        for line in p.stdout:
            p.lines.append(line)
            if FATAL.search(line): p.kill()
    threading.Thread(target=run, daemon=True).start()
    return p


def wait_line(p, text, limit):
    end = time.time() + limit
    while time.time() < end and p.poll() is None:
        if any(text in l for l in p.lines): return
        time.sleep(0.05)
    raise SystemExit(f"non avviato ({text}):\n" + "".join(p.lines[-30:]))


def http(method, path, body=None, token=None, base=f"http://127.0.0.1:{API}", headers={}):
    h = {"content-type": "application/json", **headers}
    if token: h["authorization"] = "Bearer " + token
    r = urllib.request.Request(base + path, method=method, headers=h, data=None if body is None else json.dumps(body).encode())
    try: return json.loads(urllib.request.urlopen(r, timeout=5).read())
    except urllib.error.HTTPError as e: return json.loads(e.read())


def creature(name):
    part = lambda i, t, s, sym=0: dict(id=i, t=t, s=s, sym=sym, n=2, rot=0, sc=1, len=1, wid=1, cur=0, var=0, col="", al=1, gl=0, z=0)
    who = "c_" + secrets.token_hex(9)
    return dict(v=3, id=who, line=who, era=0, owner="", name=name, body=dict(nodes=[dict(g=0, w=20, y=0, a=0), dict(g=24, w=29, y=0, a=0), dict(g=26, w=25, y=0, a=0), dict(g=24, w=14, y=0, a=0)]),
                parts=[part("mouth_filter", 0.04, 0), part("eye_simple", 0.2, 0.52, 1), part("flag_simple", 1, 0)],
                colors=dict(p="#1fb8b0", s="#0a5f86", t="#c9fff2", app="#4fe0c8", eye="#0d2b3a", mem="#9ff5ff", glow="#5ffff0"), pattern=dict(id="none"), material=dict(id="membrane"), diet="herb", spec="none")


def user(name):
    g = http("POST", "/v1/auth/guest", {"name": name})
    c = creature(name)
    assert http("POST", "/v1/creatures/save", {"blueprint": c, "buy": True}, g["token"])["ok"]
    return dict(token=g["token"], id=g["account"], creature=c["id"], name=name)


def finish(p, limit):
    try: p.wait(limit)
    except subprocess.TimeoutExpired: p.kill()
    time.sleep(0.2)
    out = "".join(p.lines)
    rep = [l for l in p.lines if l.startswith("REPORT ")]
    if not rep or "SCRIPT ERROR" in out: print("OUTPUT:", out[:1500])
    return json.loads(rep[0][7:]) if rep else {}


procs = []
try:
    back = start(["node", "backend/src/main.js"], env); procs.append(back)
    wait_line(back, "pronto su", 8)
    gd = [godot(), "--headless", "--path", ROOT]
    srv = start(gd + ["res://server/server_main.tscn"], env); procs.append(srv)
    wait_line(srv, "pronto enet", 20)
    users = {n: user(n) for n in ("Alfa", "Beta", "Pirata")}
    end = time.time() + 5
    while not http("GET", "/v1/servers", token=users["Alfa"]["token"]).get("servers") and time.time() < end: time.sleep(0.1)
    code = http("POST", "/v1/party/create", {}, users["Alfa"]["token"])["party"]["code"]
    http("POST", "/v1/party/join", {"code": code}, users["Beta"]["token"])
    play = {n: http("POST", "/v1/play", {}, u["token"]) for n, u in users.items()}
    check("biglietti emessi, stesso server per il party", play["Alfa"]["server"]["id"] == play["Beta"]["server"]["id"])
    sh = lambda script, *args: start(gd + ["--script", f"res://tests/{script}", "--", *args], clean)
    honest = {n: sh("net_client.gd", f"url=enet://127.0.0.1:{PORT}" if n == "Alfa" else f"url=ws://127.0.0.1:{WS}", f"name={n}", f"ticket={play[n]['ticket']}", "secs=19", "meet=1") for n in ("Alfa", "Beta")}
    pirate = sh("net_attack.gd", f"url=enet://127.0.0.1:{PORT}", f"ticket={play['Pirata']['ticket']}", f"other={users['Alfa']['creature']}")
    procs += [*honest.values(), pirate]
    r = finish(pirate, 40)
    print("   ostile:", json.dumps(r, ensure_ascii=False))
    check("biglietti falsi respinti", r.get("biglietto_falso_0") == "ERR_TICKET" and r.get("biglietto_falso_64") == "ERR_TICKET")
    check("biglietto usabile una volta sola", r.get("biglietto_riusato") == "ERR_TICKET")
    check("parti non possedute mai in gioco", r.get("dentro") and r.get("parti_in_gioco") == 3 and r.get("parti_dopo") == 3)
    check("massa non modificabile dal client", r.get("massa") and r["massa"][1] - r["massa"][0] < 8, r.get("massa"))
    check("comandi in eccesso: nessun vantaggio di velocità", 0 < r.get("spostamento_3s", 0) <= r.get("limite_onesto_3s", 0), f"{r.get('spostamento_3s')} su {r.get('limite_onesto_3s')} unità")
    reps = {n: finish(p, 30) for n, p in honest.items()}
    check("i giocatori onesti giocano senza interruzioni", all(x.get("phase") in (3, 4) and x.get("travelled", 0) > 200 and not x.get("lost") for x in reps.values()), {n: x.get("travelled") for n, x in reps.items()})
    print("   onesti:", json.dumps(reps, ensure_ascii=False)[:1500])
    check("compagni sincronizzati", all(x.get("mates") == 1 for x in reps.values()))
    m = http("GET", "/metrics", base=f"http://127.0.0.1:{HP}")
    check("comportamenti sospetti registrati", m["suspicious"] > 10, m["suspicious"])
    time.sleep(1.0)
    for n in ("Alfa", "Beta"):
        p = http("GET", "/v1/profile", token=users[n]["token"])["profile"]
        check(f"{n}: XP salvati con bonus di gruppo", p["xp"] > 0 and p["stats"].get("party_xp", 0) > 0, f"xp {p['xp']}, dna {p['dna']}, xp in party {p['stats'].get('party_xp', 0):.1f}")
        led = http("GET", "/v1/ledger", token=users[n]["token"])["entries"]
        check(f"{n}: saldo uguale alla somma del registro", sum(e["amount"] for e in led) == p["dna"])
    p = http("GET", "/v1/profile", token=users["Pirata"]["token"])["profile"]
    check("il client ostile non ha guadagnato DNA illecito", p["dna"] < 2150, p["dna"])
    http("POST", "/shutdown", {}, base=f"http://127.0.0.1:{HP}", headers={"X-Server-Secret": secret})
    try: srv.wait(12)
    except subprocess.TimeoutExpired: pass
    bad = [l for p in (srv, back) for l in p.lines if ("ERROR" in l or "ERRORE" in l) and "resources still in use" not in l]
    check("server integro e chiuso in modo controllato", srv.poll() == 0 and not bad, "".join(bad[:8]))
finally:
    for p in procs:
        if p.poll() is None: p.kill()
print("SECURITY:", "OK" if not failed else f"{failed} FALLITI")
sys.exit(1 if failed else 0)
