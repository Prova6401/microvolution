#!/usr/bin/env python3
"""Gestione delle traduzioni in locale/strings.csv.
  python tools/loc.py add < righe     aggiunge o aggiorna righe "CHIAVE|italiano|inglese"
  python tools/loc.py check           elenca chiavi usate nel codice ma mancanti e chiavi senza traduzione"""
import csv, glob, json, os, re, sys
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
CSV = os.path.join(ROOT, "locale", "strings.csv")
sys.stdin.reconfigure(encoding="utf-8"); sys.stdout.reconfigure(encoding="utf-8")

def load():
    with open(CSV, encoding="utf-8", newline="") as f:
        return {r[0]: r[1:] for r in list(csv.reader(f))[1:] if r}

def expected():
    d = lambda n: json.load(open(os.path.join(ROOT, "data", n + ".json"), encoding="utf-8"))
    keys = set()
    keys |= {"PART_" + k.upper() for k in d("parts")}
    looks, bal = d("looks"), d("balance")
    keys |= {"PATTERN_" + k.upper() for k in looks["patterns"]} | {"MATERIAL_" + k.upper() for k in looks["materials"]} | {"PALETTE_" + k.upper() for k in looks["palettes"]}
    keys |= {p + k.upper() + s for k in d("biomes") for p, s in (("BIOME_", ""), ("BIOME_", "_D"))}
    keys |= {"MISSION_" + k.upper() for k in d("missions")} | {"ACH_" + k.upper() for k in d("achievements")}
    keys |= {"AB_" + k.upper() + s for k in d("abilities") for s in ("", "_D")} | {"FOOD_" + k.upper() for k in d("foods")}
    keys |= {"BOOST_" + k.upper() + "_D" for k, v in d("events")["boosts"].items() if isinstance(v, dict)} | {"EVENT_" + k.upper() + "_D" for k in d("events")["types"]}
    keys |= {"EVENT_" + k.upper() for k in d("events")["types"]} | {"SPEC_" + k.upper() + s for k in bal["specializations"] for s in ("", "_D")}
    keys |= {"DIET_" + k.upper() + s for k in bal["diets"] for s in ("", "_D")} | {"BRANCH_" + k.upper() for k in d("tree")} | {"TIER_" + t["id"].upper() for t in bal["mass"]["tiers"]}
    keys |= {"BPSHAPE_" + k for k in ("SPINDLE", "DROP", "ORB", "WORM", "MANTA", "HOURGLASS", "BEAN", "CLUB", "TADPOLE", "LARVA", "LANCELET", "BULKY", "EELET", "HERRING", "BREAM", "PUFFER", "PIKE", "TUNA", "EEL", "SHIELD", "PLACODERM", "LAMPREY", "LOBEFIN", "BOXFISH", "TUNNY", "SHARK", "BLUESHARK", "SUNFISH", "GROUPER")}
    keys |= {p + s["id"].upper() + e for s in d("stages")["list"] for p, e in (("STAGE_", ""), ("STAGE_", "_D"))} | {p + s["id"].upper() + e for s in d("stages")["list"][1:] for p, e in (("ASCEND_", ""), ("ASCEND_", "_D"), ("ASCEND_TO_", ""), ("ASCEND_TO_", "_D"))}
    keys |= {"NEED_" + n["id"].upper() for s in d("stages")["list"] for n in s["needs"]}
    gen = d("genetics")
    keys |= {"GENE_" + k.upper() + s for k in gen["traits"] for s in ("", "_D", "_P")} | {"GFX_" + k.upper() for k in gen["effects"]} | {"GIF_" + k.upper() for k in gen["conditions"]}
    keys |= {"ROLE_" + t["role"].upper() + s for t in gen["traits"].values() for s in ("", "_D")} | {"SYN_" + s["id"].upper() for s in gen["synergies"]}
    keys |= {"MCAT_" + m["cat"].upper() for m in d("missions").values()} | {"PRESENCE_" + k for k in ("ONLINE", "OFFLINE", "PARTY", "GAME", "EDITOR", "MATCHMAKING")} | {"PRIV_" + k for k in ("HIDDEN", "NO_INVITES", "NO_REQUESTS", "NO_JOIN")}
    keys |= {"PSTAT_" + k for k in "FOOD_EATEN KILLS MAX_MASS BEST_LIFE_S SURVIVAL_S DISTANCE EVOLUTIONS SPECIES_CREATED PARTS_UNLOCKED ZONES_FOUND EVENTS_JOINED PARTY_XP XP ALGAE_EATEN".split()}
    for f in glob.glob(os.path.join(ROOT, "scripts", "**", "*.gd"), recursive=True):
        src = open(f, encoding="utf-8").read()
        keys |= {k for k in re.findall(r'"([A-Z][A-Z0-9]*_[A-Z0-9_]*[A-Z0-9])"', src)}
        if "scripts" + os.sep + "ui" in f or "view" in f or f.endswith("scene_manager.gd"):
            keys |= set(re.findall(r'"([A-Z]{2,})"', src)) - {"MICROVOLUTION", "GET", "POST", "PNG", "LT", "RT"}
        if f.endswith("settings_page.gd"):
            keys |= {"SET_" + k.upper() for k in re.findall(r'_(?:line|toggle|slide|pick)\(v, "([a-z_]+)"', src)} | {"SET_VOL_" + k for k in ("MASTER", "MUSIC", "AMBIENCE", "SFX", "UI")} | {"SET_SHOW_" + k for k in ("NAMES", "MINIMAP", "TIPS", "FPS")}
        if f.endswith("settings_manager.gd"):
            keys |= {"SET_ACT_" + k.upper() for k in re.findall(r'"([a-z_0-9]+)": \[-?(?:KEY|MOUSE)', src)}
    for f in glob.glob(os.path.join(ROOT, "backend", "src", "*.js")):
        keys |= set(re.findall(r"'(ERR_[A-Z_]+)'", open(f, encoding="utf-8").read()))
    return keys - {"MV_", } - {k for k in keys if k.startswith("MV_") or k.startswith("_") or k.endswith("_")}

if __name__ == "__main__":
    rows = load()
    if sys.argv[1] == "add":
        n = 0
        for line in sys.stdin:
            p = line.rstrip("\n").split("|")
            if len(p) == 3 and p[0]:
                rows[p[0]] = [x.replace("\\n", "\n") for x in p[1:]]; n += 1
            elif line.strip(): print("riga ignorata:", line.strip())
        with open(CSV, "w", encoding="utf-8", newline="") as f:
            w = csv.writer(f, lineterminator="\n"); w.writerow(["keys", "it", "en"])
            for k in sorted(rows): w.writerow([k] + rows[k])
        print(n, "righe,", len(rows), "totali")
    else:
        miss = sorted(k for k in expected() if k not in rows)
        empty = [k for k, v in rows.items() if len(v) < 2 or not all(x.strip() for x in v)]
        fmt = [k for k, v in rows.items() if len(v) == 2 and re.findall(r"%[sd]", v[0]) != re.findall(r"%[sd]", v[1])]
        print("mancanti:", " ".join(miss) or "nessuna"); print("vuote:", empty or "nessuna"); print("segnaposto diversi:", fmt or "nessuno")
        sys.exit(1 if miss or empty or fmt else 0)
