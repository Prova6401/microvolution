#!/usr/bin/env python3
"""Partite ospitate dai giocatori: giochi veri con interfaccia, uno per giocatore. Rubrica delle stanze e STUN sono
copie locali (tests/cloud_mock.py): la prova non usa Internet. Durata: circa un minuto e mezzo.
  (nessuna opzione)  tre amici con lo stesso codice: il primo ospita, poi esce; il secondo host viene chiuso di colpo
  --sea              due giocatori in stadi diversi
  --mates            due account: codice amico, richiesta, presenza, "Raggiungi", rimozione
  --asks             in partita: amicizia e party chiesti e accettati senza uscire, poi chi ospita se ne va
  --open             tre giocatori che premono solo "Gioca"
  --blocked          reti che rifiutano ogni collegamento diretto: tutto passa dal punto di appoggio (si unisce alle altre)
  --mobile=RUOLI     quei giocatori (a, b, c) sono sui dati mobili, gli altri a casa: rete simulata da tests/carrier.py
  --near             con --mobile: porte esterne in fila, come in molte reti vere (altrimenti a caso, il caso peggiore)
  --no-relay         senza punto di appoggio, come nelle versioni fino alla 0.5.1
  --older=CARTELLA   il giocatore B usa un'altra copia del progetto (una versione precedente che deve ancora incontrarsi)
  --live             usa la rubrica Supabase e i server STUN veri, sempre su questo PC
  --release          usa il motore finale (preset "Prove Windows")"""
import os, subprocess, sys, tempfile, threading, time
sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "tools"))
from gd import godot, ROOT, FATAL, refresh_classes
import cloud_mock
from carrier import Carrier
sys.stdout.reconfigure(encoding="utf-8", line_buffering=True)
refresh_classes()
tmp = tempfile.mkdtemp(prefix="mv_friends_")
mobile = next((a.split("=", 1)[1] for a in sys.argv if a.startswith("--mobile=")), "")
carrier = Carrier("--near" in sys.argv) if mobile else None
env = dict(os.environ, **cloud_mock.start("--blocked" in sys.argv, "--no-relay" not in sys.argv, carrier), MV_FLOW_DIR=tmp)
if "--live" in sys.argv:      # rubrica Supabase e STUN veri, sempre su questo PC
    for k in ("MV_ROOMS_URL", "MV_ROOMS_KEY", "MV_ROOMS_STUN", "MV_ROOMS_RELAY"): env.pop(k)
    env["MV_FLOW_CODE"] = "T" + os.urandom(5).hex()
    env["MV_FLOW_LIVE"] = "1"
exe = os.path.join(ROOT, "builds", "prove", "prove.exe")      # --release: preset "Prove Windows", motore finale
GAME = ([exe] if "--release" in sys.argv else [godot(), "--path", ROOT, "res://tests/play_flow.tscn"]) + ["--position", "6000,6000", "--audio-driver", "Dummy"]
sea, opened, mates, asks = "--sea" in sys.argv, "--open" in sys.argv, "--mates" in sys.argv, "--asks" in sys.argv      # sea: uno passa in mare e poi l'host esce
scene, short = ("asks", "as") if asks else ("mates", "ma") if mates else ("crossing", "cr") if sea else (("open", "op") if opened else ("friends", "am"))
older = next((a.split("=", 1)[1] for a in sys.argv if a.startswith("--older=")), "")
procs, killed, failed = {}, "" if sea or opened or mates or asks else None, 0
try:
    for role in "ab" if sea or mates else "abc":
        game = [older if x == ROOT else x for x in GAME] if older and role == "b" else GAME
        p = subprocess.Popen(game + ["--", f"{scene}_{role}", f"tag={short}_{role}"], cwd=ROOT, env=dict(env, MV_ROOMS_STUN=carrier.stun_env()) if role in mobile else env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, encoding="utf-8", errors="replace")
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
            if l.startswith(("PASS", "FAIL", "FLOW", "FAN", "KNOCK")) or "ERROR" in l or ("res://" in l and "at:" in l): print(l.rstrip()[:220])
        bad = any(l.startswith("FAIL") or "SCRIPT ERROR" in l for l in p.lines)
        failed += 1 if bad or (role != killed and not (done and any("FLOW" in l and ": OK" in l for l in p.lines))) else 0
    if not killed and not sea and not opened and not mates and not asks: failed += 1; print("FAIL passaggio dell'host mai avvenuto")
finally:
    for p in procs.values():
        if p.poll() is None: p.kill()
if carrier: print("rete mobile simulata:", carrier.stats)
print("FRIENDS FLOW:", "OK" if not failed else "FALLITO")
sys.exit(1 if failed else 0)
