#!/usr/bin/env python3
"""Lanciatore di Godot per test e strumenti.

Termina subito il processo al primo errore di compilazione (Godot altrimenti resta aperto),
applica un limite di tempo e filtra il rumore. Il codice di uscita riflette l'esito.

  python tools/gd.py [--limit S] [--shot] [--keep] -- <argomenti godot>

Percorso di Godot: variabile d'ambiente GODOT, altrimenti le posizioni comuni.
"""
import glob, os, re, shutil, subprocess, sys, threading, time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FATAL = re.compile(r"Parse Error|Compile Error|Failed to load script")
NOISE = re.compile(r"^\s*$|^Godot Engine|^OpenGL API|DONE|^\x1b?\[ *\d+%|StringName|static string|string_name\.cpp")


def godot():
    env = os.environ.get("GODOT")
    if env:
        return env
    for name in ("godot4", "godot"):
        if shutil.which(name):
            return shutil.which(name)
    for pat in (r"E:\Download\Godot_v4*win64.exe\*console.exe", r"E:\Download\Godot_v4*\*console.exe"):
        hits = sorted(glob.glob(pat))
        if hits:
            return hits[-1]
    sys.exit("Godot non trovato: imposta la variabile d'ambiente GODOT")


def refresh_classes():
    """Rigenera il registro delle classi globali senza aprire l'editor (molto più rapido di --import)."""
    path = os.path.join(ROOT, ".godot", "global_script_class_cache.cfg")
    if not os.path.isdir(os.path.dirname(path)):
        return
    rows = []
    for f in sorted(glob.glob(os.path.join(ROOT, "**", "*.gd"), recursive=True)):
        head = open(f, encoding="utf-8").read(2000)
        name = re.search(r"^class_name\s+(\w+)", head, re.M)
        if name:
            base = re.search(r"^(?:class_name\s+\w+\s+)?extends\s+(\w+)", head, re.M)
            rel = os.path.relpath(f, ROOT).replace(os.sep, "/")
            rows.append('{\n"base": &"%s",\n"class": &"%s",\n"icon": "",\n"is_abstract": false,\n"is_tool": false,\n"language": &"GDScript",\n"path": "res://%s"\n}' % (base.group(1) if base else "RefCounted", name.group(1), rel))
    text = "list=[" + ", ".join(rows) + "]\n"
    if not os.path.exists(path) or open(path, encoding="utf-8").read() != text:
        with open(path, "w", encoding="utf-8", newline="\n") as out:
            out.write(text)


def run(args, limit=40.0, shot=False, out=sys.stdout, max_lines=400):
    refresh_classes()
    cmd = [godot(), "--path", ROOT]
    cmd += ["--position", "6000,6000", "--audio-driver", "Dummy"] if shot else ["--headless"]
    proc = subprocess.Popen(cmd + args, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, encoding="utf-8", errors="replace")
    state = {"fatal": 0.0, "errors": 0, "lines": 0}

    def reader():
        for line in proc.stdout:
            if NOISE.search(line):
                continue
            if "SCRIPT ERROR" in line or line.startswith("ERROR"):
                state["errors"] += 1
            if FATAL.search(line) and not state["fatal"]:
                state["fatal"] = time.time()
            state["lines"] += 1
            if state["lines"] <= max_lines:
                out.write(line)

    th = threading.Thread(target=reader, daemon=True)
    th.start()
    start = time.time()
    code = None
    while code is None:
        code = proc.poll()
        now = time.time()
        if state["fatal"] and now - state["fatal"] > 1.0:
            proc.kill(); code = 3
        elif now - start > limit:
            out.write("LIMITE DI TEMPO %.0fs SUPERATO\n" % limit)
            proc.kill(); code = 4
        time.sleep(0.05)
    th.join(2)
    return code, state["errors"]


if __name__ == "__main__":
    a = sys.argv[1:]
    limit, shot = 40.0, False
    while a and a[0] != "--":
        if a[0] == "--limit":
            limit = float(a[1]); a = a[2:]
        elif a[0] == "--shot":
            shot = True; a = a[1:]
        else:
            sys.exit(__doc__)
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    code, errors = run(a[1:], limit, shot)
    sys.exit(code)
