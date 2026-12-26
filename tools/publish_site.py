#!/usr/bin/env python3
"""Pubblica site/ sul ramo gh-pages, da cui GitHub Pages legge il sito. Prima salvare le modifiche con un commit.
Il gioco per il browser (/play) viene da builds/web, fatto con tools/build_web.py; se manca resta quello già pubblicato.
Uso: python tools/publish_site.py"""
import os, subprocess, sys, tempfile
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
WEB = os.path.join(ROOT, "builds", "web")
INDEX = os.path.join(tempfile.mkdtemp(), "indice")      # indice a parte: quello del progetto non si tocca
def git(*a): return subprocess.run(["git", "-c", "safe.directory=" + ROOT.replace("\\", "/"), "-c", "core.autocrlf=false", *a], cwd=ROOT, check=True, capture_output=True, text=True, env={**os.environ, "GIT_INDEX_FILE": INDEX}).stdout.strip()
def add(sha, path): git("update-index", "--add", "--cacheinfo", f"100644,{sha},{path}")
if subprocess.run(["git", "-c", "safe.directory=" + ROOT.replace("\\", "/"), "status", "--porcelain", "site"], cwd=ROOT, check=True, capture_output=True, text=True).stdout.strip(): sys.exit("Ci sono modifiche a site/ non salvate: fare prima un commit.")
try: old = git("rev-parse", "--verify", "refs/heads/gh-pages")
except subprocess.CalledProcessError: old = ""
git("read-tree", "HEAD:site")
if os.path.exists(os.path.join(WEB, "gioco.js")):
    for d, _, files in os.walk(WEB):
        for f in files: add(git("hash-object", "-w", "--no-filters", os.path.join(d, f)), "play/" + os.path.relpath(os.path.join(d, f), WEB).replace("\\", "/"))
elif old:
    for line in git("ls-tree", "-r", old, "play/").splitlines():
        meta, path = line.split("\t")
        if path == "play/gioco.js" or path.startswith("play/v-"): add(meta.split()[2], path)
tree = git("write-tree")
if old and git("rev-parse", old + "^{tree}") == tree: print("Sito già aggiornato.")
else:
    new = git("commit-tree", tree, *(["-p", old] if old else []), "-m", "Sito da " + git("rev-parse", "--short", "HEAD"))
    git("update-ref", "refs/heads/gh-pages", new)
git("push", "origin", "gh-pages"); print("Ramo gh-pages inviato.")
