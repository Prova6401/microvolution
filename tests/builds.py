"""Quanto rende ogni carattere genetico: crescita, morti e uccisioni di un essere guidato dall'IA, che i caratteri li sa usare.
Uso: python tests/builds.py [traits|late|combos|idle] [--minutes 6] [--seeds 11,23] [--lanes 6]
  traits  ogni carattere da solo, nel mondo in cui si sceglie, a confronto con lo stesso corpo senza caratteri
  late    i caratteri delle prime tre metamorfosi, da soli, nell'oceano
  combos  genomi completi rappresentativi, nell'oceano
  idle    chi resta fermo: quanto cresce chi vive di luce o di nutrienti
Le partite sono poche e il mare è casuale: servono a trovare caratteri inutili o fuori scala, non a distinguere pochi punti percentuali."""
import json, math, os, re, subprocess, sys
from concurrent.futures import ThreadPoolExecutor

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
opt = lambda name, default: sys.argv[sys.argv.index(name) + 1] if name in sys.argv else default
what = sys.argv[1] if len(sys.argv) > 1 and not sys.argv[1].startswith("-") else "traits"
MIN, SEEDS, LANES = float(opt("--minutes", "6")), [int(x) for x in opt("--seeds", "11,23").split(",")], int(opt("--lanes", "6"))
GENES = json.load(open(ROOT + "/data/genetics.json", encoding="utf-8"))["traits"]
DIETS = ["carn", "omni", "herb"]
COMBOS = {
    "carn": {"divoratore": "carn_engulfing,carn_pursuer,carn_macrophage,carn_apex", "ombra": "carn_toxigenic,carn_ambusher,carn_camouflaged,carn_abyssal",
             "spazzino": "carn_scavenger,carn_parasite,carn_pack_hunter,carn_advanced_scavenger"},
    "omni": {"luce": "omni_mixotroph,omni_symbiont,omni_macrofilter,omni_cosmopolitan", "fondale": "omni_detritivore,omni_scavenger,omni_benthic,omni_armor_giant"},
    "herb": {"fortezza": "herb_mucilage,herb_armored,herb_spined,herb_armored_giant", "luce": "herb_photosymbiont,herb_evasive,herb_phytoplankton_filter,herb_ocean_migrant"},
}


def one(job):
    name, diet, genes, stage, seed, pilot = job
    env = dict(os.environ, GENES=genes)
    cmd = [sys.executable, "tools/gd.py", "--limit", "400", "--", "--headless", "res://tests/growth.tscn", "--", ("nuovo-" if pilot == 3 else "hunter-") + diet, str(MIN), str(seed), str(stage), str(pilot)]
    out = subprocess.run(cmd, cwd=ROOT, env=env, capture_output=True, text=True, encoding="utf-8", errors="replace").stdout
    last = re.findall(r"\d+\.0'=(\d+)", out)
    if len(last) < int(MIN):
        return job, None
    num = lambda k: int(re.search(k + r"[ =](\d+)", out).group(1))
    return job, (int(last[-1]), num("morti"), num("kills") + num("swallowed"), num("food_eaten"))


jobs = []
if what in ("traits", "late"):
    for diet in DIETS:
        for stage in ([1, 2, 3, 4] if what == "traits" else [4]):
            jobs += [("(nessuno)", diet, "", stage, s, 0) for s in SEEDS]
            for t, g in GENES.items():
                if g["diet"] == diet and (g["step"] == stage if what == "traits" else g["step"] < 4):
                    jobs += [(t, diet, t, stage, s, 0) for s in SEEDS]
elif what == "combos":
    for diet in DIETS:
        for name, genes in [("(nessuno)", "")] + list(COMBOS[diet].items()):
            for g in genes.split(","):
                assert g == "" or g in GENES, g
            jobs += [(name, diet, genes, 4, s, 0) for s in SEEDS]
else:
    for name, diet, genes in [("(nessuno)", "omni", ""), ("luce", "omni", "omni_mixotroph"), ("nutrienti", "omni", "omni_osmotroph"), ("(nessuno)", "herb", ""), ("luce", "herb", "herb_photosymbiont")]:
        jobs += [(name, diet, genes, stage, SEEDS[0], 3) for stage in (1, 2, 4)]
        jobs += [(name + " attivo", diet, genes, stage, SEEDS[0], 1) for stage in (1, 2, 4)]

with ThreadPoolExecutor(LANES) as pool:
    done = dict(pool.map(one, jobs))
base, rows, seen = {}, [], []
for name, diet, genes, stage, _, pilot in jobs:
    if (name, diet, stage) in seen:
        continue
    seen.append((name, diet, stage))
    got = [done[j] for j in jobs if j[:2] == (name, diet) and j[3] == stage]
    if None in got:
        print("NON RIUSCITA", name, diet, stage)
        continue
    mass = math.exp(sum(math.log(g[0]) for g in got) / len(got))
    if name.startswith("(nessuno)"):
        base[(diet, stage, pilot)] = mass
    ref = base.get((diet, stage, pilot), mass)
    print("%-5s mondo %d  %-28s massa %8d  %+4d%%  morti %.1f  prede %5.1f  bocconi %5.1f" % (diet, stage, name, mass, round(100 * (mass / ref - 1)), *(sum(g[i] for g in got) / len(got) for i in (1, 2, 3))))
