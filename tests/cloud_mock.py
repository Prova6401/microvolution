"""Copia locale di Supabase e di un server STUN per le prove: stesse funzioni e stesse regole di
backend/sql/supabase_*.sql, così i test non usano Internet. start() restituisce le variabili d'ambiente per il gioco."""
import atexit, gzip, hashlib, http.server, json, os, random, re, secrets, socket, subprocess, threading, time
rooms, accounts, tokens, tries = {}, {}, {}, {}
ties = {}                        # (chi chiede, chi riceve) -> accettata
lock = threading.RLock()
blocked = False
carrier = None      # rete mobile simulata (tests/carrier.py)
LETTERS = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
calls = []                       # nomi delle funzioni chiamate, in ordine
sha = lambda s: hashlib.sha256(s.encode()).hexdigest()
word = lambda n: "".join(secrets.choice(LETTERS) for _ in range(n))
bad = lambda e: {"ok": False, "error": e}


def hit(key, most, window):
    n, until = tries.get(key, (0, 0))
    if until < time.time(): n, until = 0, time.time() + window
    tries[key] = (n + 1, until)
    return n + 1 <= most


def small(v, most): return isinstance(v, dict) and len(json.dumps(v)) <= most
def num(v, d): return int(v) if isinstance(v, (int, float)) and 0 <= v < 100 else d


def expire():
    for k in [k for k, r in rooms.items() if time.time() - r["beat"] > 12]: del rooms[k]


def new_room(b, info): return {"host": b["p_peer"], "name": b["p_name"], "version": b["p_version"], "addr": b["p_addr"], "info": info, "beat": time.time(), "born": time.time(), "guests": {}, "fails": 0}


def room_enter(b):
    code, peer = b["p_code"], b["p_peer"]
    if not re.fullmatch("[A-Z0-9]{4,12}", code) or not re.fullmatch("[0-9a-f]{32}", peer) or not small(b["p_addr"], 1500) or not small(b["p_info"], 800): return bad("ERR_INPUT")
    expire()
    r = rooms.setdefault(code, new_room(b, b["p_info"]))
    if r["host"] == peer: return {"ok": True, "role": "host"}
    if r["version"] != b["p_version"]: return bad("ERR_VERSION")
    r["guests"][peer] = (time.time(), b["p_addr"])
    return {"ok": True, "role": "guest", "host": {"name": r["name"], "addr": r["addr"], "info": r["info"]}}


def room_beat(b):
    r = rooms.get(b["p_code"])
    if not r or r["host"] != b["p_peer"]: return bad("ERR_ROOM_LOST")
    r.update(beat=time.time(), addr=b["p_addr"], info=b["p_info"])
    return {"ok": True, "guests": [a for t, a in r["guests"].values() if time.time() - t < 20]}


def room_leave(b):
    r = rooms.get(b["p_code"])
    if r and r["host"] == b["p_peer"]: del rooms[b["p_code"]]
    elif r: r["guests"].pop(b["p_peer"], None)
    return {"ok": True}


def apart(a, h):
    """Due reti mobili senza altre strade: la partita non viene proposta."""
    ip = lambda x: str(x.get("pub", "")).split(":")[0]
    return a.get("sym") is True and h.get("sym") is True and ip(a) != ip(h) and not h.get("upnp") and not (h.get("v6") and a.get("v6")) and not (h.get("relay") and a.get("relay"))


def net(b): return {"ok": True, "relay": ""}


def play(b):
    if not re.fullmatch("[0-9a-f]{32}", b["p_peer"]) or not small(b["p_addr"], 1500) or not small(b["p_info"], 800): return bad("ERR_INPUT")
    skip = (b["p_skip"] or [])[:8]
    expire()
    if skip and skip[-1] in rooms: rooms[skip[-1]]["fails"] += 1
    if not b["p_new"]:
        found = []
        for code, r in rooms.items():
            n = max(num(r["info"].get("n"), 1), 1)
            coming = sum(time.time() - t < 6 for t, _ in r["guests"].values())
            if r["info"].get("public") is True and r["version"] == b["p_version"] and r["host"] != b["p_peer"] and code not in skip \
                    and n + coming < min(num(r["info"].get("max"), 8), 16) and (r["fails"] < 3 or n > 1) and not apart(b["p_addr"], r["addr"]):
                found.append((-min(n, 2), r["fails"], r["born"], code))
        if found:
            code = min(found)[3]; r = rooms[code]
            r["guests"][b["p_peer"]] = (time.time(), b["p_addr"])
            ips = [str(x.get("pub", "")).split(":")[0] for x in (r["addr"], b["p_addr"])]
            same = "" in ips or ips[0] == ips[1]
            return {"ok": True, "role": "guest", "code": code, "host": {"name": r["name"], "info": r["info"], "addr": r["addr"] if same else {k: v for k, v in r["addr"].items() if k != "lan"}}}
    code = word(8)
    rooms[code] = new_room(b, dict(b["p_info"], public=True))
    return {"ok": True, "role": "host", "code": code}


def verify(d, created):
    try:
        led = d["ledger"]
        if len(json.dumps(d)) > 900000 or len(d["creatures"]) > 64 or len(led) > 1700 or len(d["name"]) > 24 or not isinstance(d["stats"], dict) or not isinstance(d["owned"], list): return "ERR_CLOUD_DATA"
        amounts = [e["amount"] for e in led]
        minutes = min(max((created - 1798156800) / 60, 0), 43200) + max((time.time() - created) / 60, 0)
        if sum(amounts) != d["dna"] or d["dna"] < 0 or sum(e["type"] == "grant" for e in led) != 1: return "ERR_CLOUD_DATA"
        if not 0 <= d["xp"] <= 40000 + 500 * minutes or sum(a for a in amounts if a > 0) > 62000 + 200 * minutes: return "ERR_CLOUD_DATA"
        return ""
    except (KeyError, TypeError): return "ERR_CLOUD_DATA"


def new_token(k):
    t = secrets.token_hex(32); tokens[sha(t)] = k
    return t


def new_recovery(a):
    c = "-".join(word(5) for _ in range(3)); a["recovery"] = sha(a["id"] + c)
    return c


def lock_up(p, salt=None):
    salt = salt or secrets.token_hex(8)
    return salt + hashlib.pbkdf2_hmac("sha256", p.encode(), salt.encode(), 1000).hex()


def session(b): return accounts.get(tokens.get(sha(b["p_token"] or "")))


def register(b):
    name = b["p_name"].strip(); k = name.lower()
    if not re.fullmatch(r"[^\W_][\w -]{1,14}[^\W_]", name): return bad("ERR_USERNAME")
    if not re.fullmatch("[0-9a-f]{64}", b["p_pass"]): return bad("ERR_PASSWORD")
    if not hit("signup", 12, 3600): return bad("ERR_RATE")
    e = verify(b["p_doc"], time.time())
    if e: return bad(e)
    if k in accounts: return bad("ERR_USERNAME_TAKEN")
    a = accounts[k] = {"id": secrets.token_hex(8), "name": name, "pass": lock_up(b["p_pass"]), "created": time.time(), "rev": 1, "doc": b["p_doc"], "friend_code": word(8), "online": 0, "place": {}}
    return {"ok": True, "name": name, "recovery": new_recovery(a), "token": new_token(k), "rev": 1}


def login(b):
    k = b["p_name"].strip().lower()
    if not hit("login:" + k, 10, 300): return bad("ERR_RATE")
    a = accounts.get(k)
    if not a or lock_up(b["p_pass"], a["pass"][:16]) != a["pass"]: return bad("ERR_LOGIN")
    tries.pop("login:" + k)
    return {"ok": True, "name": a["name"], "token": new_token(k), "rev": a["rev"], "doc": a["doc"]}


def recover(b):
    k = b["p_name"].strip().lower(); a = accounts.get(k)
    if not hit("recover:" + k, 5, 900): return bad("ERR_RATE")
    if not a or a["recovery"] != sha(a["id"] + b["p_code"].strip().upper()): return bad("ERR_RECOVERY")
    a["pass"] = lock_up(b["p_pass"])
    for t in [t for t, x in tokens.items() if x == k]: del tokens[t]
    return {"ok": True, "name": a["name"], "recovery": new_recovery(a), "token": new_token(k), "rev": a["rev"], "doc": a["doc"]}


def load(b):
    a = session(b)
    if not a: return bad("ERR_SESSION")
    return {"ok": True, "rev": a["rev"], "name": a["name"]} | ({} if a["rev"] == b["p_rev"] else {"doc": a["doc"]})


def save(b):
    a = session(b)
    if not a: return bad("ERR_SESSION")
    if not hit("save:" + a["id"], 120, 600): return bad("ERR_RATE")
    if a["rev"] != b["p_rev"] and b["p_force"] is not True: return bad("ERR_CLOUD_CONFLICT") | {"rev": a["rev"], "doc": a["doc"]}
    e = verify(b["p_doc"], a["created"])
    if e: return bad(e)
    kept = 0                      # i caratteri genetici già confermati di un essere non si cambiano, nemmeno forzando
    for line, g in (a["doc"].get("genetics") or {}).items():
        new = b["p_doc"]
        if a["doc"]["races"].get(line) == new.get("races", {}).get(line, 0):
            mine = new.setdefault("genetics", {}).get(line, {}).get("traits", {})
            if mine != mine | g["traits"]: new["genetics"][line] = {"version": 1, "traits": mine | g["traits"]}; kept = 1
    rev = a["rev"] + 1; had = a["doc"]["stats"].get("world", 0)      # il mondo più avanzato raggiunto non torna indietro
    if had > b["p_doc"]["stats"].get("world", 0): b["p_doc"]["stats"]["world"] = had; a.update(doc=b["p_doc"], rev=rev + 1)
    else: a.update(doc=b["p_doc"], rev=rev + kept)
    return {"ok": True, "rev": rev}


def logout(b):
    tokens.pop(sha(b["p_token"] or ""), None)
    return {"ok": True}


def delete(b):
    a = session(b)
    if not a: return bad("ERR_SESSION")
    if lock_up(b["p_pass"], a["pass"][:16]) != a["pass"]: return bad("ERR_LOGIN")
    k = a["name"].lower(); del accounts[k]
    for t in [t for t in ties if k in t]: del ties[t]
    for t in [t for t, x in tokens.items() if x == k]: del tokens[t]
    return {"ok": True}


def board(b):
    s = b["p_stat"]
    if s not in ("xp", "max_mass", "best_life_s", "kills", "algae_eaten", "zones_found"): return bad("ERR_STAT")
    rows = [{"name": a["name"], "value": round(a["doc"]["xp"] if s == "xp" else a["doc"]["stats"].get(s, 0))} for a in accounts.values()]
    return {"ok": True, "rows": sorted([r for r in rows if r["value"] > 0], key=lambda r: -r["value"])[:50]}


def card(k):
    a = accounts[k]
    return {"name": a["name"], "xp": a["doc"]["xp"], "avatar": a["doc"].get("avatar", "cell")}


def friends(b):
    a = session(b); p = b["p_place"]
    if not a: return bad("ERR_SESSION")
    if not hit("friends:" + a["id"], 60, 60): return bad("ERR_RATE")
    here = {}
    if isinstance(p, dict) and re.fullmatch("[A-Z0-9]{4,12}", str(p.get("room", ""))):
        here = {"room": p["room"], "open": p.get("open") is True, "coop": p.get("coop") is True, "stage": num(p.get("stage"), 0) if num(p.get("stage"), 0) < 10 else 0}
    elif isinstance(p, dict) and p.get("solo") is True: here = {"solo": True}
    a.update(online=0 if p is None else time.time(), place=here)
    me = a["name"].lower(); mates = []
    for (x, y), yes in ties.items():
        if yes and me in (x, y):
            o = y if x == me else x; on = accounts[o]["online"] > time.time() - 75
            mates.append(card(o) | {"on": on, "place": accounts[o]["place"] if on else {}})
    return {"ok": True, "code": a["friend_code"], "friends": sorted(mates, key=lambda f: f["name"].lower()),
            "incoming": [card(x) for (x, y), yes in ties.items() if y == me and not yes], "outgoing": [card(y) for (x, y), yes in ties.items() if x == me and not yes]}


def friend_add(b):
    a = session(b); c = re.sub("[^A-Za-z0-9]", "", str(b["p_code"] or "")[:40]).upper()
    if not a: return bad("ERR_SESSION")
    if not hit("friend:" + a["id"], 20, 600): return bad("ERR_RATE")
    me = a["name"].lower(); o = next((k for k, x in accounts.items() if x["friend_code"] == c), None)
    if o is None: return bad("ERR_FRIEND_CODE")
    if o == me: return bad("ERR_SELF")
    if ties.get((me, o)) or ties.get((o, me)): return bad("ERR_ALREADY_FRIENDS")
    if sum(me in t for t in ties) >= 200 or sum(t[1] == o and not yes for t, yes in ties.items()) >= 50 or sum(o in t for t in ties) >= 250: return bad("ERR_FRIENDS_FULL")
    if (o, me) in ties:
        ties[(o, me)] = True
        return {"ok": True, "friends": True, "name": accounts[o]["name"]}
    ties.setdefault((me, o), False)
    return {"ok": True, "friends": False, "name": accounts[o]["name"]}


def friend_set(b):
    a = session(b); o = str(b["p_name"] or "").strip().lower()
    if not a: return bad("ERR_SESSION")
    me = a["name"].lower()
    if b["p_yes"] is True:
        if ties.get((o, me)) is not False: return bad("ERR_NO_REQUEST")
        ties[(o, me)] = True
        return {"ok": True}
    gone = [t for t in ((me, o), (o, me)) if t in ties]
    for t in gone: del ties[t]
    return {"ok": True} if gone else bad("ERR_NO_REQUEST")


FUNCS = {"mv_room_enter": room_enter, "mv_room_beat": room_beat, "mv_room_leave": room_leave, "mv_net": net, "mv_play": play, "mv_acc_register": register, "mv_acc_login": login,
         "mv_acc_recover": recover, "mv_acc_load": load, "mv_acc_save": save, "mv_acc_logout": logout, "mv_acc_delete": delete, "mv_board": board, "mv_friends": friends, "mv_friend_add": friend_add, "mv_friend_set": friend_set}


class Handler(http.server.BaseHTTPRequestHandler):
    def do_POST(self):
        body = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        name = self.path.strip("/")
        with lock:
            calls.append(name)
            res = json.loads(json.dumps(FUNCS[name](body)))
            for a in ([res["host"]["addr"]] if "host" in res else []) + res.get("guests", []):
                if carrier: carrier.translate(body["p_addr"], a)
                if blocked: a.update(pub="192.0.2.1:24560", lan=["192.0.2.2:24560"], v6="", upnp="")      # indirizzi che non rispondono mai
            out = json.dumps(res).encode()
        self.send_response(200)
        if self.headers["Origin"]:      # browser: compresso e con le stesse intestazioni di Supabase
            out = gzip.compress(out); self.send_header("Content-Encoding", "gzip")
            self.send_header("Access-Control-Allow-Origin", self.headers["Origin"]); self.send_header("Access-Control-Expose-Headers", "Content-Encoding, Content-Type")
        self.send_header("Content-Length", str(len(out))); self.end_headers(); self.wfile.write(out)
    def do_OPTIONS(self):
        self.send_response(204); self.send_header("Access-Control-Allow-Origin", self.headers["Origin"] or "*"); self.send_header("Access-Control-Allow-Headers", "content-type, apikey"); self.end_headers()
    def log_message(self, *a): pass


def stun(sock):
    while True:
        try: d, (ip, port) = sock.recvfrom(600)
        except ConnectionResetError: continue
        if len(d) == 20 and d[:2] == b"\0\1":
            x = bytes(a ^ b for a, b in zip(socket.inet_aton(ip), b"\x21\x12\xa4\x42"))
            sock.sendto(b"\1\1\0\x0c" + d[4:20] + b"\0\x20\0\x08\0\1" + (port ^ 0x2112).to_bytes(2, "big") + x, (ip, port))


def start_relay():
    """Punto di appoggio locale (relay/local.mjs), con le stesse regole di quello su Cloudflare. Muore con questo programma."""
    p = subprocess.Popen(["node", os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "relay", "local.mjs")], stdout=subprocess.PIPE, text=True)
    atexit.register(p.kill)
    return "ws://127.0.0.1:" + p.stdout.readline().split()[1]


def start(no_direct=False, relay=True, mobile=None):
    """no_direct: due reti che rifiutano ogni collegamento diretto. relay: con il punto di appoggio.
    mobile: una rete mobile simulata (Carrier) tra due gruppi di giocatori."""
    global blocked, carrier
    blocked, carrier = no_direct, mobile
    web = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Handler)
    threading.Thread(target=web.serve_forever, daemon=True).start()
    udp = socket.socket(socket.AF_INET, socket.SOCK_DGRAM); udp.bind(("127.0.0.1", 0))
    threading.Thread(target=stun, args=(udp,), daemon=True).start()
    return {"MV_ROOMS_URL": f"http://127.0.0.1:{web.server_port}/", "MV_ROOMS_KEY": "prova", "MV_ROOMS_STUN": f"127.0.0.1:{udp.getsockname()[1]}", "MV_NO_UPNP": "1", "MV_ROOMS_RELAY": start_relay() if relay else ""}


if __name__ == "__main__":      # python tests/cloud_mock.py porta: resta in ascolto, per provare il gioco nel browser
    import sys
    srv = http.server.ThreadingHTTPServer(("127.0.0.1", int(sys.argv[1])), Handler)
    print("in ascolto su", srv.server_port, flush=True); srv.serve_forever()
