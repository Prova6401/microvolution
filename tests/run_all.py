#!/usr/bin/env python3
"""Esegue l'intera batteria. Corsie parallele indipendenti; i test della stessa corsia vanno in fila.
  python tests/run_all.py            tutto (circa 10 minuti)
  python tests/run_all.py --headless solo i test che non aprono finestre
  python tests/run_all.py sea store  solo i gruppi indicati (nomi del riepilogo)
Risultati completi in tests/output/run/<nome>.txt; riepilogo in tests/output/run/summary.json"""
import json, os, re, subprocess, sys, threading, time
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "tests", "output", "run")
os.makedirs(OUT, exist_ok=True)
sys.stdout.reconfigure(encoding="utf-8", line_buffering=True)
py = sys.executable
flow = lambda name, tag, limit=170: (name, [py, "tools/gd.py", "--limit", str(limit), "--shot", "--", "res://tests/play_flow.tscn", "--", name, "tag=" + tag], ROOT)
LANES = [
    *[[(f"unit{i}", [py, "tools/gd.py", "--limit", "200", "--", "--headless", "res://tests/unit/unit.tscn", "--", f"part={i}/4"], ROOT)] for i in range(1, 5)],
    *[[(f"genes{i}", [py, "tools/gd.py", "--limit", "200", "--", "--headless", "res://tests/unit/genes.tscn", "--", f"part={i}/3"], ROOT)] for i in range(1, 4)],
]
AFTER = [      # la prova di parità confronta ciò che scrivono le prove unitarie
    [("parity", ["node", "tests/unit/parity.mjs"], ROOT), ("translations", [py, "tools/loc.py", "check"], ROOT),
     ("backend", ["node", "--test", "test/"], os.path.join(ROOT, "backend")), ("security", [py, "tests/security_flow.py"], ROOT), ("relay", ["node", "tests/unit/relay.mjs"], ROOT)],
    [("net_smoke", [py, "tests/net_smoke.py"], ROOT)],
]
VISUAL = [[flow("first_run", "fr"), flow("veteran", "fv"), flow("match", "fm"), flow("touch", "ft"), flow("store", "fb"), flow("leave", "fl"), flow("sea", "fs", 300), flow("genes", "fg"),
           *[(f"quit{i}", [py, "tools/gd.py", "--limit", "40", "--shot", "--", "res://tests/quit.tscn", "--", str(i), "0.1"], ROOT) for i in (0, 4)]]]      # una finestra alla volta: chi perde il fuoco perde i tasti premuti
friends = lambda name, *args: (name, [py, "tests/friends_flow.py", *args], ROOT)
ROOMS = [[("account", [py, "tests/account_flow.py"], ROOT)], [friends("open", "--open"), friends("friends")], [friends("mates", "--mates"), friends("friends_sea", "--sea")], [friends("asks", "--asks")]]
HARD = [[friends("hard_open", "--open", "--blocked")], [friends("hard_friends", "--blocked")]]      # reti che rifiutano il collegamento diretto
LAST = [("online", [py, "tests/online_flow.py"], ROOT)]
results = {}


def run(name, cmd, cwd):
    t = time.time()
    p = subprocess.run(cmd, cwd=cwd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, encoding="utf-8", errors="replace")
    open(os.path.join(OUT, name + ".txt"), "w", encoding="utf-8").write(p.stdout)
    fails = [l for l in p.stdout.splitlines() if re.match(r"FAIL |✖|.*SCRIPT ERROR|.*Parse Error", l)]
    ok = p.returncode == 0 and not any("SCRIPT ERROR" in l for l in fails)
    n = len(re.findall(r"^PASS ", p.stdout, re.M))
    if p.returncode and not fails: fails = [f"codice di uscita {p.returncode} (0x{p.returncode & 0xffffffff:X})"]
    results[name] = {"ok": ok, "seconds": round(time.time() - t, 1), "pass": n, "fail": fails[:8]}
    print(("OK    " if ok else "ROTTO ") + f"{name:14s} {results[name]['seconds']:6.1f} s  " + ("  ".join(dict.fromkeys(fails[:8])) if not ok else ""), flush=True)


def lane(jobs):
    for j in jobs: run(*j)


def together(lanes):
    lanes = [l for l in lanes if l]
    ts = [threading.Thread(target=lane, args=(l,)) for l in lanes]
    [t.start() for t in ts]; [t.join() for t in ts]


wanted = [a for a in sys.argv[1:] if not a.startswith("-")]
pick = lambda lanes: [[j for j in l if not wanted or j[0] in wanted] for l in lanes]
headless = "--headless" in sys.argv
start = time.time()
together(pick(LANES))
together(pick(AFTER))
if not headless:
    together(pick(VISUAL))
    together(pick(ROOMS[:1]))
    together(pick(ROOMS[1:]))
    together(pick(HARD))
    together(pick([LAST]))
json.dump(results, open(os.path.join(OUT, "summary.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
bad = [n for n, r in results.items() if not r["ok"]]
print(f"TOTALE: {len(results) - len(bad)}/{len(results)} gruppi in {time.time() - start:.0f} s" + (f" — falliti: {', '.join(bad)}" if bad else ""))
sys.exit(1 if bad else 0)
