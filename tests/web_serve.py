#!/usr/bin/env python3
"""Il gioco per il browser (builds/sito) collegato alle copie locali di Supabase e del punto di appoggio: si prova a mano o
da un browser guidato, senza toccare i servizi veri.   python tests/web_serve.py [porta] [--host scenario]
--host: avvia anche un giocatore per computer con quello scenario di tests/play_flow.tscn (per esempio web_host)."""
import http.server, json, os, subprocess, sys
sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "tools"))
from gd import godot, ROOT
import cloud_mock
sys.stdout.reconfigure(encoding="utf-8", line_buffering=True)
env = cloud_mock.start(no_direct=True)
trial = "<script>window.MV_PROVA=" + json.dumps({"url": env["MV_ROOMS_URL"], "key": "prova", "relay": env["MV_ROOMS_RELAY"]}) + "</script>"


class Page(http.server.SimpleHTTPRequestHandler):
    def __init__(self, *a): super().__init__(*a, directory=os.path.join(ROOT, "builds", "sito"))
    def log_message(self, *a): pass
    def end_headers(self): self.send_header("Cache-Control", "no-store"); super().end_headers()
    def do_GET(self):
        if self.path.split("?")[0] not in ("/play/", "/play/index.html"): return super().do_GET()
        out = open(os.path.join(ROOT, "builds", "sito", "play", "index.html"), encoding="utf-8").read().replace("<head>", "<head>" + trial, 1).encode()
        self.send_response(200); self.send_header("Content-Type", "text/html; charset=utf-8"); self.send_header("Content-Length", str(len(out))); self.end_headers(); self.wfile.write(out)


port = next((int(a) for a in sys.argv[1:] if a.isdigit()), 8125)
if "--host" in sys.argv:
    subprocess.Popen([godot(), "--path", ROOT, "res://tests/play_flow.tscn", "--position", "6000,6000", "--audio-driver", "Dummy", "--", sys.argv[sys.argv.index("--host") + 1], "tag=webh"], cwd=ROOT, env=dict(os.environ, **env))
print("pagina di prova: http://localhost:%d/play/" % port)
http.server.ThreadingHTTPServer(("127.0.0.1", port), Page).serve_forever()
