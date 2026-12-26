#!/usr/bin/env python3
"""Partita tra amici completa: tre giochi veri con interfaccia, il primo ospita, poi esce; il secondo host
viene chiuso di colpo. Rubrica delle stanze e STUN sono copie locali con le stesse regole di
backend/sql/supabase_rooms.sql: la prova non usa Internet. Durata: circa un minuto e mezzo.
Con --sea: due giocatori in stadi diversi."""
import http.server, json, os, re, socket, subprocess, sys, tempfile, threading, time
sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "tools"))
from gd import godot, ROOT, FATAL, refresh_classes
sys.stdout.reconfigure(encoding="utf-8", line_buffering=True)
rooms, lock = {}, threading.Lock()


def call(name, b):
    now = time.time()
    with lock:
        code, peer = b["p_code"], b["p_peer"]
        if name == "mv_room_enter":
            if not re.fullmatch("[A-Z0-9]{4,12}", code) or not re.fullmatch("[0-9a-f]{32}", peer): return {"ok": False, "error": "ERR_INPUT"}
            for k in [k for k, r in rooms.items() if now - r["beat"] > 12]: del rooms[k]
            r = rooms.setdefault(code, {"host": peer, "name": b["p_name"], "version": b["p_version"], "addr": b["p_addr"], "info": b["p_info"], "beat": now, "guests": {}})
            if r["host"] == peer: return {"ok": True, "role": "host"}
            if r["version"] != b["p_version"]: return {"ok": False, "error": "ERR_VERSION"}
            r["guests"][peer] = (now, b["p_addr"])
            return {"ok": True, "role": "guest", "host": {"name": r["name"], "addr": r["addr"], "info": r["info"]}}
        r = rooms.get(code)
        if name == "mv_room_beat":
            if not r or r["host"] != peer: return {"ok": False, "error": "ERR_ROOM_LOST"}
            r.update(beat=now, addr=b["p_addr"], info=b["p_info"])
            return {"ok": True, "guests": [a for t, a in r["guests"].values() if now - t < 20]}
        if r and r["host"] == peer: del rooms[code]
        elif r: r["guests"].pop(peer, None)
        return {"ok": True}


class Handler(http.server.BaseHTTPRequestHandler):
    def do_POST(self):
        out = json.dumps(call(self.path.strip("/"), json.loads(self.rfile.read(int(self.headers["Content-Length"]))))).encode()
        self.send_response(200); self.send_header("Content-Length", str(len(out))); self.end_headers(); self.wfile.write(out)
    def log_message(self, *a): pass


def stun(sock):
    while True:
        try: d, (ip, port) = sock.recvfrom(600)
        except ConnectionResetError: continue
        if len(d) == 20 and d[:2] == b"\0\1":
            x = bytes(a ^ b for a, b in zip(socket.inet_aton(ip), b"\x21\x12\xa4\x42"))
            sock.sendto(b"\1\1\0\x0c" + d[4:20] + b"\0\x20\0\x08\0\1" + (port ^ 0x2112).to_bytes(2, "big") + x, (ip, port))


web = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Handler)
threading.Thread(target=web.serve_forever, daemon=True).start()
udp = socket.socket(socket.AF_INET, socket.SOCK_DGRAM); udp.bind(("127.0.0.1", 0))
threading.Thread(target=stun, args=(udp,), daemon=True).start()
refresh_classes()
tmp = tempfile.mkdtemp(prefix="mv_friends_")
env = dict(os.environ, MV_ROOMS_URL=f"http://127.0.0.1:{web.server_port}/", MV_ROOMS_KEY="prova", MV_ROOMS_STUN=f"127.0.0.1:{udp.getsockname()[1]}", MV_NO_UPNP="1", MV_FLOW_DIR=tmp)
if "--live" in sys.argv:      # rubrica Supabase e STUN veri, sempre su questo PC
    for k in ("MV_ROOMS_URL", "MV_ROOMS_KEY", "MV_ROOMS_STUN"): env.pop(k)
    env["MV_FLOW_CODE"] = "T" + os.urandom(5).hex()
exe = os.path.join(ROOT, "builds", "prove", "prove.exe")      # --release: preset "Prove Windows", motore finale
GAME = ([exe] if "--release" in sys.argv else [godot(), "--path", ROOT, "res://tests/play_flow.tscn"]) + ["--position", "6000,6000", "--audio-driver", "Dummy"]
sea = "--sea" in sys.argv      # due giocatori, uno passa in mare e poi l'host esce
procs, killed, failed = {}, "" if sea else None, 0
try:
    for role in "ab" if sea else "abc":
        p = subprocess.Popen(GAME + ["--", f"{'crossing' if sea else 'friends'}_{role}", f"tag={'cr' if sea else 'am'}_{role}"], cwd=ROOT, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, encoding="utf-8", errors="replace")
        p.lines = []
        def read(p=p):
            for line in p.stdout:
                p.lines.append(line)
                if FATAL.search(line): p.kill()
        p.reader = threading.Thread(target=read, daemon=True); p.reader.start()
        procs[role] = p
    end = time.time() + 200
    while time.time() < end and any(p.poll() is None for p in procs.values()):
        roles = {r: os.path.join(tmp, r + "_role") for r in "bc"}
        if killed is None and all(os.path.exists(f) for f in roles.values()):
            time.sleep(0.5)
            killed = next((r for r, f in roles.items() if "host" in open(f, encoding="utf-8").read()), "")
            if killed: procs[killed].kill(); print("chiuso di colpo l'host:", killed.upper())
        time.sleep(0.2)
    for role, p in procs.items():
        done = p.poll() is not None
        if not done: p.kill()
        p.reader.join(2)
        print(f"--- giocatore {role.upper()} (uscita {p.poll()})")
        for l in p.lines:
            if l.startswith(("PASS", "FAIL", "FLOW")) or "ERROR" in l or ("res://" in l and "at:" in l): print(l.rstrip()[:220])
        bad = any(l.startswith("FAIL") or "SCRIPT ERROR" in l for l in p.lines)
        failed += 1 if bad or (role != killed and not (done and any("FLOW" in l and ": OK" in l for l in p.lines))) else 0
    if not killed and not sea: failed += 1; print("FAIL passaggio dell'host mai avvenuto")
finally:
    for p in procs.values():
        if p.poll() is None: p.kill()
print("FRIENDS FLOW:", "OK" if not failed else "FALLITO")
sys.exit(1 if failed else 0)
