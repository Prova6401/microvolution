#!/usr/bin/env python3
"""Pubblica site/ sul ramo gh-pages, da cui GitHub Pages legge il sito. Prima salvare le modifiche con un commit.
Uso: python tools/publish_site.py"""
import os, subprocess, sys
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
def git(*a): return subprocess.run(["git", "-c", "safe.directory=" + ROOT.replace("\\", "/"), *a], cwd=ROOT, check=True, capture_output=True, text=True).stdout.strip()
if git("status", "--porcelain", "site"): sys.exit("Ci sono modifiche a site/ non salvate: fare prima un commit.")
tree = git("rev-parse", "HEAD:site")
try: old = git("rev-parse", "--verify", "refs/heads/gh-pages")
except subprocess.CalledProcessError: old = ""
if old and git("rev-parse", old + "^{tree}") == tree: print("Sito già aggiornato.")
else:
    new = git("commit-tree", tree, *(["-p", old] if old else []), "-m", "Sito da " + git("rev-parse", "--short", "HEAD"))
    git("update-ref", "refs/heads/gh-pages", new)
git("push", "origin", "gh-pages"); print("Ramo gh-pages inviato.")
