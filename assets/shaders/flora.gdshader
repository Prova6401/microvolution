shader_type canvas_item;
render_mode unshaded;
// Fronde: una striscia deformata dalla corrente. INSTANCE_CUSTOM = fase, specie, flessione, luce propria.
uniform vec2 flow = vec2(1.0, 0.0);
uniform vec2 view = vec2(1600.0, 900.0);
uniform vec2 hole = vec2(-9999.0);   // posizione del giocatore sullo schermo
uniform float hole_r = 0.0;
uniform float opacity = 1.0;
uniform float sway = 1.0;
// Semilarghezza della striscia rispetto alla lunghezza, per specie.
const float HALF[10] = float[](0.085, 0.085, 0.12, 0.085, 0.106, 0.04, 0.17, 0.6, 0.19, 0.2);
varying flat vec4 data;
varying flat vec4 tint;
varying vec2 q;

void vertex() {
	data = INSTANCE_CUSTOM;
	tint = COLOR;
	q = vec2(UV.x * 2.0 - 1.0, UV.y);
	float u = q.y;
	float t = TIME * 0.9 + data.x * 6.283;
	float b = data.z * u * u + sway * (0.17 * sin(t + u * 3.1) + 0.06 * sin(t * 2.3 + u * 6.0)) * u;
	float half_w = HALF[clamp(int(data.y + 0.5), 0, 9)];
	VERTEX = vec2(sin(b) * u * 0.85 + q.x * cos(b) * half_w, -cos(b) * u + q.x * sin(b) * half_w);
}

void fragment() {
	int k = int(data.y + 0.5);
	float u = q.y, x = abs(q.x), w = 0.0, vein = 0.0, glow = 0.0;
	float shape_d = 9.0, veil = 0.0;      // forme non riconducibili a una larghezza
	vec3 tone = vec3(1.0);
	if (k == 0) {                 // foglia larga con lobi
		w = sin(clamp(u, 0.0, 1.0) * 3.14159) * 0.85 * (0.82 + 0.18 * abs(sin(u * 21.0)));
		vein = smoothstep(0.09, 0.0, x) * 0.5;
	} else if (k == 1) {          // laminaria con foglioline alternate
		float s = fract(u * 7.0 + (q.x > 0.0 ? 0.5 : 0.0));
		w = 0.13 + sin(s * 3.14159) * 0.72 * (1.0 - u * 0.55);
		vein = smoothstep(0.13, 0.08, x) * 0.35;
	} else if (k == 2) {          // corallo: rami spessi con punte chiare
		w = 0.42 * (1.0 - u * 0.35) + 0.24 * smoothstep(0.86, 0.97, u) + 0.07 * sin(u * 40.0);
		glow = smoothstep(0.8, 1.0, u) * 0.6;
	} else if (k == 3) {          // tubo sedimentario ad anelli
		w = 0.34 + 0.1 * smoothstep(0.85, 1.0, u);
		vein = 0.3 * step(0.5, fract(u * 11.0));
	} else if (k == 5) {          // posidonia: nastro sottile, punta arrotondata e un po' secca
		w = 0.92 * (1.0 - 0.35 * u * u);
		vein = 0.35 * smoothstep(0.3, 0.05, x) + 0.12 * step(0.5, fract(q.x * 2.5));
		tone = mix(vec3(1.0), vec3(1.25, 1.02, 0.62), smoothstep(0.72, 1.0, u) * step(0.4, fract(data.x * 7.0)));
	} else if (k == 6) {          // laminaria: stelo, vescica e grandi foglie dal bordo ondulato
		float side = q.x > 0.0 ? 0.5 : 0.0;
		float s = fract(u * 5.0 + side);
		float lx = clamp((x - 0.05) / 0.93, 0.0, 1.0);
		float mid = 0.2 + 0.5 * lx;
		float lw = 0.23 * pow(sin(clamp(lx * 0.95 + 0.05, 0.0, 1.0) * 3.14159), 0.7) * (1.0 + 0.12 * sin(lx * 34.0));
		float leaf = lw - abs(s - mid);
		float bladder = 0.055 - length(vec2((x - 0.12) * 0.55, (s - 0.2) * 0.5));
		float stem = 0.055 - x;
		shape_d = max(max(leaf, bladder * 3.0), stem * 3.0) * smoothstep(1.0, 0.93, u + lx * 0.04);
		vein = 0.45 * smoothstep(0.035, 0.0, abs(s - mid)) + 0.35 * step(0.0, bladder) + 0.25 * step(0.0, stem);
		w = 1.0;
	} else if (k == 7) {          // gorgonia: ventaglio di rami che si dividono
		vec2 g = vec2(q.x * 0.62, u);
		float r = length(g), ang = atan(g.x, g.y);
		float level = floor(clamp(r * 4.0, 0.0, 3.0));
		float n = 5.0 * pow(2.0, level);
		float wob = 0.06 * sin(r * 26.0 + data.x * 20.0);
		float line = abs(fract((ang + wob) * n / 3.14159 + 0.5) - 0.5) / n * 3.14159 * r;
		float link = abs(fract(r * 11.0 + 0.35 * sin(ang * 17.0)) - 0.5) / 11.0;
		float edge = 0.86 + 0.09 * sin(ang * 7.0 + data.x * 12.0) - r;
		float fan = min(edge, (1.12 - abs(ang)) * r);
		shape_d = min(max(0.02 * (1.25 - r) + 0.004 - line, 0.007 - link), fan) * 6.0;
		shape_d = max(shape_d, min(0.035 - abs(g.x), 0.22 - u) * 6.0);
		veil = 0.3 * smoothstep(0.0, 0.05, fan);
		vein = 0.35;
		w = 1.0;
	} else if (k == 8) {          // spugna a tubo: canna larga con l'imboccatura scura
		w = 0.44 + 0.34 * smoothstep(0.1, 0.95, u) + 0.03 * sin(u * 30.0 + q.x * 5.0);
		float mouth = length(vec2(q.x / 0.62, (u - 0.93) / 0.055));
		vein = 0.18 * sin(q.x * 16.0) * step(1.0, mouth) + 0.5 * smoothstep(0.3, 0.0, abs(mouth - 1.1));
		tone = mix(vec3(0.22), vec3(1.0), smoothstep(0.8, 1.0, mouth));
	} else if (k == 9) {          // rametto con foglie ovali a coppie
		float s = fract(u * 7.0);
		float lx = (x - 0.5) / 0.46;
		float leaf = 1.0 - lx * lx - pow((s - 0.35 - 0.3 * x) / 0.3, 2.0);
		shape_d = max(leaf * 0.3, (0.07 - x) * 2.0) * smoothstep(1.0, 0.95, u);
		vein = 0.3 * smoothstep(0.05, 0.0, abs(s - 0.35 - 0.3 * x));
		w = 1.0;
	} else {                      // filamento luminoso con bulbo
		w = 0.085 + 0.36 * smoothstep(0.09, 0.0, abs(u - 0.93));
		glow = smoothstep(0.8, 0.95, u) + 0.2;
	}
	w *= sqrt(clamp(u * 16.0, 0.0, 1.0)) * sqrt(clamp((1.0 - u) * 18.0, 0.0, 1.0));   // estremità arrotondate
	float aa = fwidth(q.x) * 1.3;
	float body = smoothstep(w + aa, w - aa, x);
	if (shape_d < 8.0) {
		float sa = max(fwidth(shape_d), 0.0001);
		body = max(smoothstep(-sa, sa, shape_d), veil);
	}
	vec3 c = tint.rgb * (0.42 + 0.62 * u + vein) * (1.0 - 0.35 * x / max(w, 0.01));
	c *= tone;
	c += tint.rgb * glow * (0.5 + data.w * (0.9 + 0.3 * sin(TIME * 1.7 + data.x * 9.0)));
	c += vec3(0.7, 1.0, 0.9) * smoothstep(0.12, 0.0, abs(x - w * 0.86)) * (shape_d < 8.0 ? 0.0 : 0.1);
	float a = body * tint.a * opacity * smoothstep(1.0, 0.985, u);
	if (hole_r > 0.0) a *= mix(0.2, 1.0, smoothstep(hole_r * 0.55, hole_r, distance(SCREEN_UV * view, hole)));
	COLOR = vec4(c, a);
}
