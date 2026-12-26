#!/usr/bin/env python3
"""Logo del sito in SVG, dagli stessi tratti del gioco (scripts/ui/widgets/logo.gd)."""
import math, os
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
G = {"M": [[0, 1, 0, .12, .14, 0, .5, .62, .86, 0, 1, .12, 1, 1]], "I": [[0, 0, 0, 1]], "R": [[0, 1, 0, 0, .5, 0, .8, .1, .88, .3, .8, .5, .5, .6, 0, .6], [.48, .6, .92, 1]],
     "V": [[0, 0, .5, 1, 1, 0]], "L": [[0, 0, 0, .86, .12, 1, .8, 1]], "U": [[0, 0, 0, .6, .1, .86, .32, 1, .62, 1, .84, .86, .94, .6, .94, 0]], "T": [[0, 0, 1, 0], [.5, 0, .5, 1]], "N": [[0, 1, 0, 0, .94, 1, .94, 0]]}
W = {"M": .92, "I": .02, "C": .84, "R": .72, "O": 1.0, "V": .92, "L": .62, "U": .8, "T": .82, "N": .78}
H, w = 100, 10.5
f = lambda v: f"{v:.1f}".rstrip("0").rstrip(".")


def shapes():
    """Per ogni lettera: (tipo, colore, dati) in un riquadro alto 116."""
    x, out = 8.0, []
    for i, ch in enumerate("MICROVOLUTION"):
        gw, t = W[ch] * H, .12 + .12 * math.sin(i * .8)
        c, r = tuple(round(a + (b - a) * t) for a, b in zip((234, 252, 255), (95, 242, 220))), H / 2 - w / 2
        if ch == "O":
            out.append(("o", c, (x + gw / 2, 58, r)))
        elif ch == "C":
            out.append(("c", c, (x + gw * .55, 58, r)))
        else:
            out.append(("l", c, [[(x + s[j] * gw, 8 + w / 2 + (H - w) * s[j + 1]) for j in range(0, len(s), 2)] for s in G[ch]]))
        x += gw + 30
    return x - 22, out


def svg():
    width, out = shapes(); parts = []
    for kind, c, d in out:
        col = "#%02x%02x%02x" % c
        if kind == "o":
            parts.append(f'<circle cx="{f(d[0])}" cy="{d[1]}" r="{f(d[2])}" fill="#5ff2dc" fill-opacity=".13" stroke="{col}"/><circle cx="{f(d[0] + 3)}" cy="60" r="{f(d[2] * .3)}" fill="#5ff2dc" stroke="none"/>')
        elif kind == "c":
            dx, dy = d[2] * math.cos(.82), d[2] * math.sin(.82)
            parts.append(f'<path d="M{f(d[0] + dx)} {f(58 + dy)}A{f(d[2])} {f(d[2])} 0 1 1 {f(d[0] + dx)} {f(58 - dy)}" stroke="{col}"/>')
        else:
            parts.append(f'<path d="{"".join("M" + "L".join(f"{f(px)} {f(py)}" for px, py in line) for line in d)}" stroke="{col}"/>')
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {f(width)} 116" fill="none" stroke-width="{w}" stroke-linecap="round" stroke-linejoin="round">' + "".join(parts) + "</svg>\n"


def raster(wide):
    """Lo stesso logo come immagine trasparente (Pillow), largo wide."""
    from PIL import Image, ImageDraw
    width, out = shapes(); k = wide * 3 / width; im = Image.new("RGBA", (wide * 3, round(116 * k))); d = ImageDraw.Draw(im); h = w * k / 2
    def stroke(points, c):
        d.line(points, fill=c, width=round(w * k), joint="curve")
        for px, py in (points[0], points[-1]): d.ellipse((px - h, py - h, px + h, py + h), fill=c)
    for kind, c, data in out:
        if kind == "l":
            for line in data: stroke([(px * k, py * k) for px, py in line], c + (255,))
        else:
            cx, cy, r = (v * k for v in data); a = .82 if kind == "c" else 0
            stroke([(cx + r * math.cos(a + (2 * math.pi - 2 * a) * j / 90), cy + r * math.sin(a + (2 * math.pi - 2 * a) * j / 90)) for j in range(91)], c + (255,))
            if kind == "o": d.ellipse((cx + 3 * k - r * .3, cy + 2 * k - r * .3, cx + 3 * k + r * .3, cy + 2 * k + r * .3), fill=(95, 242, 220, 255))
    return im.resize((wide, round(116 * wide / width)), Image.LANCZOS)


if __name__ == "__main__":
    open(os.path.join(ROOT, "site", "img", "logo.svg"), "w", encoding="utf-8", newline="\n").write(svg())
