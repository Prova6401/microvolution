shader_type canvas_item;
// Bolla d'acqua dell'interfaccia di gioco: vetro sferico con dentro un liquido che sale, scende e ondeggia.
uniform vec4 tint : source_color = vec4(0.37, 0.95, 0.86, 1.0);
uniform vec4 ring_tint : source_color = vec4(1.0, 0.77, 0.42, 1.0);
uniform float edge = 1.36;        // lato del riquadro rispetto al raggio
uniform float level = 1.0;        // quanto liquido c'è
uniform float press = 0.0;
uniform float glow = 0.0;         // alone attorno
uniform float pulse = 0.0;        // onda che si allarga quando torna pronta: 1 -> 0
uniform float ring = -1.0;        // anello esterno riempito da 0 a 1; negativo = niente
uniform float hollow = 0.0;       // 1 = solo il bordo di vetro (mappa, leva a riposo)
uniform float strength = 1.0;
uniform float seed = 0.0;
uniform float calm = 0.0;

void fragment() {
	vec2 p = (UV * 2.0 - 1.0) * edge * (1.0 + press * 0.08);
	float r = length(p);
	vec2 n = p / max(r, 0.001);
	float aa = fwidth(r) * 0.9;
	float disc = 1.0 - smoothstep(1.0 - aa, 1.0 + aa, r);
	float t = TIME * (1.0 - calm) + seed;
	float fres = pow(clamp(r, 0.0, 1.0), 3.2);

	// Vetro: scuro al centro, colorato verso il bordo.
	vec3 col = mix(vec3(0.008, 0.065, 0.1) + tint.rgb * 0.05, tint.rgb * 0.42, fres);
	float a = mix(0.46, 0.74, fres);

	// Liquido con due onde; quasi pieno l'onda si spegne.
	float slack = smoothstep(1.0, 0.93, level) * smoothstep(0.0, 0.06, level);
	float wave = (sin(p.x * 3.6 + t * 2.7) * 0.05 + sin(p.x * 7.1 - t * 3.9) * 0.022) * slack;
	float y = p.y - mix(1.12, -1.12, level) - wave;
	float liq = smoothstep(-aa * 1.5, aa * 1.5, y);
	float depth = clamp((p.y + 1.0) * 0.5, 0.0, 1.0);
	vec3 lc = mix(tint.rgb * 1.1 + 0.08, tint.rgb * tint.rgb * 0.62 + tint.rgb * 0.1, smoothstep(0.08, 1.0, depth));
	lc += tint.rgb * 0.16 * (sin(p.x * 5.0 + sin(p.y * 4.0 + t) * 1.4 + t * 0.7) * 0.5 + 0.5) * (1.0 - r * 0.7);
	float back = smoothstep(-aa * 1.5, aa * 1.5, y + 0.05 + sin(p.x * 4.4 - t * 2.1) * 0.05 * slack);
	col = mix(col, tint.rgb * 0.5, back * 0.55 * slack);
	col = mix(col, lc, liq * 0.94);
	a = mix(a, 0.97, max(liq, back * 0.5 * slack));
	col += vec3(0.55) * exp(-abs(y) * 24.0) * slack;
	for (int i = 0; i < 4; i++) {      // bollicine che salgono nel liquido
		float k = float(i);
		float go = fract(t * (0.16 + 0.05 * k) + k * 0.37 + seed);
		vec2 b = vec2(sin(k * 2.4 + seed * 3.0) * 0.55 + sin(t * 1.7 + k * 2.0) * 0.05, 1.0 - go * 2.0);
		float d = length(p - b);
		float s = 0.035 + 0.02 * fract(k * 0.61);
		col += vec3(0.5) * smoothstep(s + aa, s - aa, d) * smoothstep(s * 0.35, s, d) * liq * (1.0 - go) * 1.2;
	}

	// Luce da sinistra in alto, come il sole attraverso l'acqua.
	vec3 nn = vec3(p, sqrt(max(1.0 - min(r, 1.0) * min(r, 1.0), 0.0)));
	col *= 0.86 + 0.28 * max(dot(nn, normalize(vec3(-0.45, -0.75, 0.6))), 0.0);
	float shine = smoothstep(1.0, 0.0, length((p - vec2(-0.06, -0.63)) / vec2(0.6, 0.25)));
	col += vec3(0.34) * shine * shine;
	a = max(a, shine * 0.5);
	float body = 1.0 - hollow;
	a *= body;
	col *= max(body, 0.001);

	// Bordo: due riflessi opposti e una linea sottile tutt'attorno.
	float rim = smoothstep(0.86, 0.985, r);
	float lit = 0.22 + 0.78 * pow(max(dot(n, vec2(-0.55, -0.83)), 0.0), 2.0) + 0.5 * pow(max(dot(n, vec2(0.55, 0.83)), 0.0), 4.0);
	vec3 edge_col = mix(tint.rgb, vec3(1.0), 0.55);
	float ra = rim * lit * 0.95;
	col = mix(col, edge_col, ra);
	a = max(a, ra);
	col += tint.rgb * press * 0.22 * body;

	col = mix(tint.rgb, col, disc);
	a *= disc;

	// Fuori dalla bolla: ombra morbida, alone, onda, anello.
	float out_d = max(r - 1.0, 0.0);
	float shadow = exp(-max(length(p - vec2(0.0, 0.07)) - 1.0, 0.0) * 13.0) * 0.42 * (1.0 - disc);
	float halo = exp(-out_d * 8.0) * glow * (1.0 - disc) * smoothstep(edge, 1.05, r);
	float w = 1.0 + (1.0 - pulse) * (edge - 1.06);
	float wv = exp(-abs(r - w) * 34.0) * pulse * (1.0 - disc);
	float o = max(halo, wv);
	vec3 oc = mix(vec3(0.0, 0.03, 0.05), tint.rgb, clamp(o / max(o + shadow * smoothstep(edge, 1.0, r), 0.001), 0.0, 1.0));
	float oa = max(o, shadow * smoothstep(edge, 1.0, r));
	col = mix(oc, col, disc);
	a = max(a, oa * (1.0 - disc));
	if (ring >= 0.0) {
		float band = smoothstep(1.045 - aa, 1.045 + aa, r) * (1.0 - smoothstep(1.165 - aa, 1.165 + aa, r));
		float ang = fract(atan(p.x, -p.y) / TAU + 1.0);
		float cap = fwidth(ang);
		if (r < 0.5 || ang > 0.98 || ang < 0.02) cap = 0.004;
		float on = 1.0 - smoothstep(ring - cap, ring + cap, ang);
		if (ring >= 0.999) on = 1.0;
		vec3 rc = mix(vec3(0.0, 0.05, 0.08), mix(ring_tint.rgb, vec3(1.0), 0.18 + 0.2 * smoothstep(1.16, 1.06, r)), on);
		col = mix(col, rc, band);
		a = max(a, band * mix(0.62, 1.0, on));
	}
	COLOR = vec4(col, a * strength) * vec4(1.0, 1.0, 1.0, COLOR.a);
}
