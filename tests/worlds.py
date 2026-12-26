#!/usr/bin/env python3
"""Lo stesso mondo su piattaforme diverse: Windows (motore di sviluppo) e browser (WebAssembly, altra libreria matematica).
  python tests/worlds.py export   crea builds/prove_web e scrive le impronte di Windows
  python tests/worlds.py serve    pubblica la versione browser su http://localhost:8099 e confronta le impronte che arrivano"""
import http.server, os, re, subprocess, sys
sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "tools"))
from gd import godot, ROOT, refresh_classes
sys.stdout.reconfigure(encoding="utf-8", line_buffering=True)
WEB, REF = os.path.join(ROOT, "builds", "prove_web"), os.path.join(ROOT, "tests", "output", "worlds.txt")
marks = lambda t: re.findall(r"MONDO \d+ \d+ \d+ rocce \d+", t)
if sys.argv[1:] == ["export"]:
    refresh_classes(); os.makedirs(WEB, exist_ok=True)
    out = subprocess.run([godot(), "--headless", "--path", ROOT, "res://tests/worlds.tscn"], stdout=subprocess.PIPE, text=True, encoding="utf-8", errors="replace").stdout
    open(REF, "w", encoding="utf-8").write("\n".join(marks(out))); print(len(marks(out)), "impronte di Windows")
    r = subprocess.run([godot(), "--headless", "--path", ROOT, "--export-release", "Prove Web", os.path.join(WEB, "index.html")], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, encoding="utf-8", errors="replace")
    page = os.path.join(WEB, "index.html"); s = open(page, encoding="utf-8").read()
    s = s.replace("<head>", "<head><script>const _l=console.log;let all='';console.log=(...a)=>{_l(...a);all+=a.join(' ')+'\\n';if(all.includes('MONDI: fine')){fetch('/esito',{method:'POST',body:all});all=''}}</script>", 1)
    open(page, "w", encoding="utf-8").write(s); print("versione browser pronta" if r.returncode == 0 else r.stdout[-800:])
    sys.exit(r.returncode)


class H(http.server.SimpleHTTPRequestHandler):
    def __init__(self, *a): super().__init__(*a, directory=WEB)
    def log_message(self, *a): pass
    def do_POST(self):
        got = marks(self.rfile.read(int(self.headers["Content-Length"])).decode("utf-8", "replace")); want = open(REF, encoding="utf-8").read().split("\n")
        self.send_response(204); self.end_headers()
        bad = [(a, b) for a, b in zip(want, got) if a != b]
        print("MONDI UGUALI:" if got and not bad and len(got) == len(want) else "MONDI DIVERSI:", len(got) - len(bad), "su", len(want), bad[:3]); sys.stdout.flush()
        if not bad and got: os._exit(0)
        os._exit(1)


http.server.ThreadingHTTPServer(("127.0.0.1", 8099), H).serve_forever()
