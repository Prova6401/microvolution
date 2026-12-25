shader_type canvas_item;
render_mode unshaded;
// Fronde: una striscia deformata dalla corrente. INSTANCE_CUSTOM = fase, specie, flessione, luce propria.
uniform vec2 flow = vec2(1.0, 0.0);
uniform vec2 view = vec2(1600.0, 900.0);
uniform vec2 hole = vec2(-9999.0);   // posizione del giocatore sullo schermo
uniform float hole_r = 0.0;
uniform float opacity = 1.0;
uniform float sway = 1.0;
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
	VERTEX = vec2(sin(b) * u + q.x * cos(b) * 0.1, -cos(b) * u + q.x * sin(b) * 0.1);
}

void fragment() {
	int k = int(data.y + 0.5);
	float u = q.y, x = abs(q.x), w = 0.0, vein = 0.0, glow = 0.0;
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
	} else {                      // filamento luminoso con bulbo
		w = 0.085 + 0.36 * smoothstep(0.09, 0.0, abs(u - 0.93));
		glow = smoothstep(0.8, 0.95, u) + 0.2;
	}
	w *= sqrt(clamp(u * 16.0, 0.0, 1.0)) * sqrt(clamp((1.0 - u) * 18.0, 0.0, 1.0));   // estremità arrotondate
	float aa = fwidth(q.x) * 1.3;
	float body = smoothstep(w + aa, w - aa, x);
	vec3 c = tint.rgb * (0.42 + 0.62 * u + vein) * (1.0 - 0.35 * x / max(w, 0.01));
	c += tint.rgb * glow * (0.5 + data.w * (0.9 + 0.3 * sin(TIME * 1.7 + data.x * 9.0)));
	c += vec3(0.7, 1.0, 0.9) * smoothstep(0.12, 0.0, abs(x - w * 0.86)) * 0.1;
	float a = body * tint.a * opacity * smoothstep(1.0, 0.985, u);
	if (hole_r > 0.0) a *= mix(0.2, 1.0, smoothstep(hole_r * 0.55, hole_r, distance(SCREEN_UV * view, hole)));
	COLOR = vec4(c, a);
}
