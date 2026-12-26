shader_type canvas_item;
render_mode unshaded;
// Fondale acquatico: gradiente di profondità, masse di plancton, caustiche, raggi e pulviscolo in parallasse.
// cam e zoom arrivano dalla camera di gioco; nei menu scorrono lentamente.
uniform vec2 view = vec2(1600.0, 900.0);
uniform vec2 cam = vec2(0.0);
uniform float zoom = 1.0;
uniform vec4 deep : source_color = vec4(0.016, 0.19, 0.29, 1.0);
uniform vec4 mid : source_color = vec4(0.043, 0.435, 0.525, 1.0);
uniform vec4 light : source_color = vec4(0.373, 0.89, 0.863, 1.0);
uniform vec4 fog : source_color = vec4(0.05, 0.357, 0.447, 1.0);
uniform vec4 floor_col : source_color = vec4(0.7, 0.75, 0.5, 1.0);
uniform vec4 patch_col : source_color = vec4(0.1, 0.4, 0.25, 1.0);
uniform float floor_amt = 0.0;     // 0 = acqua aperta senza fondo visibile
uniform float caustics = 1.0;
uniform float rays = 1.0;
uniform float specks = 1.0;
uniform float brightness = 1.0;
uniform float t = 0.0;
uniform int quality = 2;
uniform float edge_radius = 0.0;   // raggio del mondo; 0 = nessun bordo

float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
vec2 h22(vec2 p) { float n = h21(p); return vec2(n, h21(p + n + 17.17)); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) { return noise(p) * 0.55 + noise(p * 2.03 + 7.1) * 0.28 + noise(p * 4.1 - 3.7) * 0.17; }

float caustic(vec2 p, float time) {
	vec2 q = p + vec2(noise(p * 0.7 + time * 0.13), noise(p * 0.7 - time * 0.11 + 9.0)) * 1.3;
	float a = abs(sin(q.x * 2.1 + noise(q * 1.3 + time * 0.2) * 4.0));
	float b = abs(sin(q.y * 1.9 + noise(q * 1.2 - time * 0.17 + 4.0) * 4.2));
	return pow(1.0 - min(a, b), 7.0);
}

float dust(vec2 p, float scale, float size, float speed) {
	p = p * scale + vec2(sin(t * 0.05), -t * 0.07) * speed;
	vec2 i = floor(p), f = fract(p) - 0.5;
	vec2 r = h22(i);
	vec2 o = (r - 0.5) * 0.7 + 0.1 * vec2(sin(t * 0.5 + r.x * 20.0), cos(t * 0.4 + r.y * 20.0));
	float d = length(f - o);
	return smoothstep(size, size * 0.2, d) * step(0.62, r.x) * (0.4 + 0.6 * r.y);
}

void fragment() {
	vec2 s = (UV - 0.5) * view;
	vec2 far = (s + cam * 0.25) / 900.0;
	vec2 near = s / zoom + cam;
	float n = fbm(far * 1.4 + t * 0.012);
	float v = UV.y;
	vec3 col = mix(mid.rgb, deep.rgb, smoothstep(-0.05, 0.95, v * 0.72 + n * 0.42));
	col = mix(col, fog.rgb, 0.45 * smoothstep(0.35, 0.85, fbm(far * 0.8 - 5.0)));
	if (floor_amt > 0.01) {
		// Fondale: sabbia a dune e macchie di prateria, appena sotto il piano di gioco.
		vec2 g = s / zoom + cam * 0.94;
		float big = fbm(g / 1500.0 + 11.0);
		float bed = smoothstep(0.52, 0.66, big);
		vec3 sand = floor_col.rgb;
		if (quality >= 1) {
			float bend = noise(g / 340.0) * 7.0;
			float ripple = sin((g.x * 0.5 + g.y * 0.86) / 21.0 + bend);
			sand *= 0.86 + 0.13 * ripple * smoothstep(0.25, 0.6, noise(g / 520.0 + 4.0)) + 0.14 * fbm(g / 85.0);
			if (bed > 0.01) bed = clamp(bed + (fbm(mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * g / 75.0) - 0.5) * 0.8 * bed, 0.0, 1.0);
		}
		vec3 ground = mix(sand, patch_col.rgb * (0.7 + 0.6 * (quality >= 1 && bed > 0.01 ? fbm(mat2(vec2(0.6, 0.8), vec2(-0.8, 0.6)) * g * vec2(1.0, 0.45) / 38.0) : 0.5)), bed * 0.85);
		col = mix(col, ground * mix(mid.rgb * 1.5 + 0.1, vec3(1.0), 0.6) * 0.86, floor_amt * (1.1 - 0.3 * v));
	}
	if (quality >= 1) {
		float mass_a = fbm((s + cam * 0.45) / 620.0 + vec2(3.0, 9.0));
		col = mix(col, deep.rgb * 0.55, 0.5 * (1.0 - floor_amt) * smoothstep(0.5, 0.78, mass_a));
		if (caustics > 0.01) {
			float c = caustic((s * 0.9 + cam * 0.8) / 210.0, t);
			if (quality >= 3) c = c * 0.7 + 0.6 * caustic((s + cam * 0.62) / 120.0 + 31.0, t * 1.2);
			col += light.rgb * c * (0.20 - 0.05 * floor_amt) * caustics * (0.3 + 0.7 * n) * (1.15 - 0.7 * v);
		}
	}
	if (rays > 0.01 && quality >= 1) {
		float a = (s.x + cam.x * 0.18 + s.y * 0.42) / 170.0;
		float r = noise(vec2(a, t * 0.09)) * noise(vec2(a * 2.3 + 11.0, t * 0.13));
		col += light.rgb * smoothstep(0.18, 0.75, r) * 0.42 * rays * pow(1.0 - v * 0.82, 2.2);
	}
	col += light.rgb * 0.10 * smoothstep(0.55, 0.0, v) * min(rays + 0.2, 1.0);
	if (specks > 0.01) {
		float d = dust(near / 1000.0, 9.0, 0.05, 1.0) * 0.55;
		if (quality >= 1) d += dust((s / mix(1.0, zoom, 0.7) + cam * 0.7) / 1000.0 + 3.0, 5.5, 0.09, 1.4) * 0.28;
		if (quality >= 2) d += dust((s + cam * 1.35) / 1000.0 + 8.0, 2.6, 0.16, 2.0) * 0.12;
		col += mix(light.rgb, vec3(1.0), 0.35) * d * specks;
	}
	if (edge_radius > 0.0) {
		float o = smoothstep(edge_radius - 260.0, edge_radius + 500.0, length(near));
		col = mix(col, deep.rgb * 0.12, o * 0.94);
		float ring = smoothstep(26.0, 0.0, abs(length(near) - edge_radius));
		col += light.rgb * ring * 0.35;
	}
	vec2 q = UV - 0.5;
	col *= 1.0 - dot(q, q) * 0.62;
	col *= brightness;
	col += (h21(FRAGCOORD.xy) - 0.5) / 255.0;
	COLOR = vec4(col, 1.0);
}
