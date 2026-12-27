shader_type canvas_item;
render_mode unshaded;
// Aree circolari: sorgenti termiche, eventi, nubi. mode 0 evento, 1 sorgente, 2 nube, 3 corrente, 4 vortice, 5 gioco.
uniform int mode = 0;
uniform vec4 col : source_color = vec4(0.5, 1.0, 0.7, 1.0);
uniform vec2 dir = vec2(1.0, 0.0);
uniform float strength = 1.0;

float h21(vec2 q) { q = fract(q * vec2(123.34, 456.21)); q += dot(q, q + 45.32); return fract(q.x * q.y); }
float noise(vec2 q) { vec2 i = floor(q), f = fract(q); f = f * f * (3.0 - 2.0 * f); return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y); }
float fbm(vec2 q) { return noise(q) * 0.6 + noise(q * 2.2 + 5.0) * 0.4; }

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p), t = TIME, a = 0.0;
	vec3 c = col.rgb;
	if (mode == 0) {
		float ring = smoothstep(0.012, 0.0, abs(r - 0.96)) * (0.35 + 0.65 * step(0.4, fract(atan(p.y, p.x) / 6.2832 * 36.0 + t * 0.05)));
		a = ring * 0.6 + smoothstep(1.0, 0.0, r) * 0.1 * (0.7 + 0.6 * fbm(p * 4.0 + t * 0.12));
	} else if (mode == 1) {
		float n = fbm(p * 3.4 - vec2(0.0, t * 0.35));
		float crack = smoothstep(0.1, 0.0, abs(fbm(p * 5.0 + col.r * 9.0) - 0.5)) * smoothstep(0.62, 0.1, r);
		c = mix(vec3(0.75, 0.13, 0.03), vec3(1.0, 0.82, 0.35), crack * (0.75 + 0.25 * sin(t * 3.0)));
		a = crack * 0.95 + smoothstep(1.0, 0.0, r) * n * 0.5;
	} else if (mode == 2) {
		float n = fbm(p * 3.0 + vec2(t * 0.2, -t * 0.15));
		a = smoothstep(1.0, 0.35, r + (n - 0.5) * 0.6) * (0.35 + 0.55 * n);
		c = mix(c * 0.5, c, n);
	} else if (mode == 4) {             // vortice: bracci che girano nel verso di dir.x e si stringono al centro
		float an = atan(p.y, p.x) * sign(dir.x);
		float arm = 0.5 + 0.5 * sin(an * 3.0 - log(r + 0.05) * 5.0 - t * 3.2);
		float n = noise(vec2(an * 5.0 - t * 2.6, r * 14.0));
		a = (smoothstep(0.55, 1.0, arm) * 0.34 + smoothstep(0.6, 0.95, n) * 0.35) * smoothstep(1.0, 0.55, r) * smoothstep(0.02, 0.16, r);
		c = mix(c, vec3(0.0, 0.1, 0.16), smoothstep(0.22, 0.0, r));
		a = max(a, 0.5 * smoothstep(0.16, 0.0, r));
	} else if (mode == 5) {             // area di gioco: bordo doppio che pulsa e onde verso il centro
		float ring = smoothstep(0.02, 0.0, abs(r - 0.96)) + 0.5 * smoothstep(0.012, 0.0, abs(r - 0.9));
		float waves = smoothstep(0.06, 0.0, abs(fract(r * 2.0 + t * 0.35) - 0.5)) * smoothstep(0.2, 0.9, r);
		a = (ring * (0.65 + 0.35 * sin(t * 4.0)) + waves * 0.16 + 0.07) * step(r, 0.985);
	} else {
		vec2 d = normalize(dir);
		vec2 q = vec2(dot(p, d), dot(p, vec2(-d.y, d.x)));
		float n = noise(vec2(q.x * 3.0 - t * 1.7, q.y * 26.0));
		a = smoothstep(0.66, 0.95, n) * smoothstep(1.0, 0.5, r) * 0.55;
	}
	COLOR = vec4(c, clamp(a * strength, 0.0, 1.0));
}
