#!/usr/bin/env python3
"""Esegue l'intera batteria. Corsie parallele indipendenti; i test della stessa corsia vanno in fila.
  python tests/run_all.py            tutto (circa 4 minuti)
  python tests/run_all.py --headless solo i test che non aprono finestre
Risultati completi in tests/output/run/<nome>.txt; riepilogo in tests/output/run/summary.json"""
import json, os, re, subprocess, sys, threading, time
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "tests", "output", "run")
os.makedirs(OUT, exist_ok=True)
sys.stdout.reconfigure(encoding="utf-8", line_buffering=True)
py = sys.executable
flow = lambda name, tag: (name, [py, "tools/gd.py", "--limit", "100", "--shot", "--", "res://tests/play_flow.tscn", "--", name, "tag=" + tag], ROOT)
LANES = [
    [("unit", [py, "tools/gd.py", "--limit", "80", "--", "res://tests/unit/unit.tscn"], ROOT), ("parity", ["node", "tests/unit/parity.mjs"], ROOT),
     ("translations", [py, "tools/loc.py", "check"], ROOT), ("backend", ["node", "--test", "test/"], os.path.join(ROOT, "backend")), ("security", [py, "tests/security_flow.py"], ROOT)],
    [("net_smoke", [py, "tests/net_smoke.py"], ROOT)],
]
VISUAL = [[flow("first_run", "fr")], [flow("match", "fm"), flow("touch", "ft"), flow("sea", "fs"), flow("store", "fb")]]      # una finestra alla volta: chi perde il fuoco perde i tasti premuti
LAST = [("online", [py, "tests/online_flow.py"], ROOT)]
results = {}


def run(name, cmd, cwd):
    t = time.time()
    p = subprocess.run(cmd, cwd=cwd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, encoding="utf-8", errors="replace")
    open(os.path.join(OUT, name + ".txt"), "w", encoding="utf-8").write(p.stdout)
    fails = [l for l in p.stdout.splitlines() if re.match(r"FAIL |✖|.*SCRIPT ERROR", l)]
    ok = p.returncode == 0 and not any("SCRIPT ERROR" in l for l in fails)
    n = len(re.findall(r"^PASS ", p.stdout, re.M))
    results[name] = {"ok": ok, "seconds": round(time.time() - t, 1), "pass": n, "fail": fails[:8]}
    print(("OK    " if ok else "ROTTO ") + f"{name:14s} {results[name]['seconds']:6.1f} s  " + ("  ".join(fails[:4]) if not ok else ""))


def lane(jobs):
    for j in jobs: run(*j)


def together(lanes):
    ts = [threading.Thread(target=lane, args=(l,)) for l in lanes]
    [t.start() for t in ts]; [t.join() for t in ts]


headless = "--headless" in sys.argv
start = time.time()
together(LANES + ([] if headless else VISUAL[:1]))
if not headless:
    together(VISUAL[1:])
    lane([("account", [py, "tests/account_flow.py"], ROOT), ("open", [py, "tests/friends_flow.py", "--open"], ROOT), ("friends", [py, "tests/friends_flow.py"], ROOT), ("friends_sea", [py, "tests/friends_flow.py", "--sea"], ROOT)])
    lane(LAST)
json.dump(results, open(os.path.join(OUT, "summary.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
bad = [n for n, r in results.items() if not r["ok"]]
print(f"TOTALE: {len(results) - len(bad)}/{len(results)} gruppi in {time.time() - start:.0f} s" + (f" — falliti: {', '.join(bad)}" if bad else ""))
sys.exit(1 if bad else 0)
