#!/usr/bin/env python3
"""Logo del sito in SVG, dagli stessi tratti del gioco (scripts/ui/widgets/logo.gd)."""
import math, os
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
G = {"M": [[0, 1, 0, .12, .14, 0, .5, .62, .86, 0, 1, .12, 1, 1]], "I": [[0, 0, 0, 1]], "R": [[0, 1, 0, 0, .5, 0, .8, .1, .88, .3, .8, .5, .5, .6, 0, .6], [.48, .6, .92, 1]],
     "V": [[0, 0, .5, 1, 1, 0]], "L": [[0, 0, 0, .86, .12, 1, .8, 1]], "U": [[0, 0, 0, .6, .1, .86, .32, 1, .62, 1, .84, .86, .94, .6, .94, 0]], "T": [[0, 0, 1, 0], [.5, 0, .5, 1]], "N": [[0, 1, 0, 0, .94, 1, .94, 0]]}
W = {"M": .92, "I": .02, "C": .84, "R": .72, "O": 1.0, "V": .92, "L": .62, "U": .8, "T": .82, "N": .78}
H, w, x, out = 100, 10.5, 8.0, []
f = lambda v: f"{v:.1f}".rstrip("0").rstrip(".")
for i, ch in enumerate("MICROVOLUTION"):
    gw, t = W[ch] * H, .12 + .12 * math.sin(i * .8)
    c = "#%02x%02x%02x" % tuple(round(a + (b - a) * t) for a, b in zip((234, 252, 255), (95, 242, 220)))
    if ch == "O":
        r = H / 2 - w / 2
        out.append(f'<circle cx="{f(x + gw / 2)}" cy="58" r="{f(r)}" fill="#5ff2dc" fill-opacity=".13" stroke="{c}"/><circle cx="{f(x + gw / 2 + 3)}" cy="60" r="{f(r * .3)}" fill="#5ff2dc" stroke="none"/>')
    elif ch == "C":
        r, cx = H / 2 - w / 2, x + gw * .55
        dx, dy = r * math.cos(.82), r * math.sin(.82)
        out.append(f'<path d="M{f(cx + dx)} {f(58 + dy)}A{f(r)} {f(r)} 0 1 1 {f(cx + dx)} {f(58 - dy)}" stroke="{c}"/>')
    else:
        d = "".join("M" + "L".join(f"{f(x + s[j] * gw)} {f(8 + w / 2 + (H - w) * s[j + 1])}" for j in range(0, len(s), 2)) for s in G[ch])
        out.append(f'<path d="{d}" stroke="{c}"/>')
    x += gw + 30
width = x - 30 + 8
open(os.path.join(ROOT, "site", "img", "logo.svg"), "w", encoding="utf-8", newline="\n").write(
    f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {f(width)} 116" fill="none" stroke-width="{w}" stroke-linecap="round" stroke-linejoin="round">' + "".join(out) + "</svg>\n")
print(width)
