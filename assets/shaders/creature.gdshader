shader_type canvas_item;
// Shader unico per corpo e parti. Vedi CreatureMeshBuilder per il significato degli attributi.

uniform vec4 col_p : source_color = vec4(0.12, 0.72, 0.69, 1.0);
uniform vec4 col_s : source_color = vec4(0.04, 0.37, 0.52, 1.0);
uniform vec4 col_t : source_color = vec4(0.8, 1.0, 0.95, 1.0);
uniform vec4 col_glow : source_color = vec4(0.4, 1.0, 0.95, 1.0);
uniform int pattern_id = 0;
uniform vec4 pat_a = vec4(1.0, 0.5, 0.0, 0.6);   // scala, densità, rotazione, contrasto
uniform vec4 pat_b = vec4(1.0, 0.7, 7.0, 0.2);   // distribuzione, intensità, seed, deformazione
uniform vec4 mat_a = vec4(1.0, 0.7, 0.8, 0.1);   // gradiente, quantità, alpha, iridescenza
uniform vec4 mat_b = vec4(0.5, 0.25, 0.7, 0.0);  // lucidità, bioluminescenza, traslucenza, stadio evolutivo
uniform float body_len = 130.0;
uniform float body_w = 28.0;

uniform float clock = 0.0;
uniform float swim_phase = 0.0;
uniform float swim_amp = 3.0;
uniform float flag_phase = 0.0;
uniform float flag_amp = 1.0;
uniform float bend = 0.0;
uniform float stretch = 0.0;
uniform float mouth_open = 0.0;
uniform vec2 look = vec2(0.6, 0.0);
uniform float rot = 0.0;
uniform float hurt = 0.0;
uniform float fade = 1.0;
uniform float ambient = 1.0;
uniform float dissolve = 0.0;
uniform float shimmer = 0.0;
uniform float quality = 1.0;

varying float v_kind;
varying vec4 v_c1;
varying vec2 v_rest;
varying vec4 v_tint;
varying float v_phase;

float spine(float t) {
	float env = 0.10 + 0.9 * t * t;
	return swim_amp * env * sin(swim_phase - t * 4.6) + bend * (t - 0.32) * abs(t - 0.32) * body_len;
}

vec2 turn(vec2 p, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec2(p.x * c - p.y * s, p.x * s + p.y * c);
}

void vertex() {
	v_kind = CUSTOM0.x;
	v_c1 = CUSTOM1;
	v_rest = VERTEX;
	v_tint = COLOR;
	v_phase = CUSTOM0.z;
	int k = int(CUSTOM0.x + 0.5);
	float t = CUSTOM0.y;
	float slope = -(spine(t + 0.03) - spine(t - 0.03)) / (0.06 * body_len);
	float ang = atan(slope);
	vec2 p = VERTEX;
	float pulse = 0.018 * sin(clock * 1.7 - t * 3.0);
	if (k == 1) {
		p.y += CUSTOM1.x * pulse;
		p.x -= CUSTOM1.x * sin(ang);
		p.y += spine(t);
	} else {
		vec2 anchor = CUSTOM1.xy;
		vec2 rel = p - anchor;
		if (CUSTOM0.w > 0.0) {
			float speed = (k == 11) ? 2.6 : ((k == 3) ? 0.8 : 1.0);
			float wave = CUSTOM0.w * flag_amp * sin(flag_phase * speed + CUSTOM0.z);
			rel += vec2(-sin(CUSTOM1.z), cos(CUSTOM1.z)) * wave;
		}
		if (k == 7) rel = turn(rel, CUSTOM1.w * (mouth_open * 0.55 - 0.1));
		if (k == 9) rel *= 1.0 + mouth_open * 0.3;
		if (k == 8) rel *= 1.0 + 0.06 * sin(clock * 2.3 + CUSTOM0.z);
		p = anchor + turn(rel, ang);
		p.y += anchor.y * pulse;
		p.x -= anchor.y * sin(ang) * 0.15;
		p.y += spine(t);
	}
	p *= vec2(1.0 + stretch, 1.0 - stretch * 0.8);
	VERTEX = p;
}

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

vec2 hash2(vec2 p) {
	float n = hash(p);
	return vec2(n, hash(p + n + 17.0));
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.55 * noise(p) + 0.28 * noise(p * 2.1 + 9.0);
	if (quality > 0.5) v += 0.17 * noise(p * 4.3 + 21.0);
	return v;
}

// x = distanza dal centro cella più vicino, y = differenza col secondo, z = id cella
vec3 cells(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	float d1 = 8.0;
	float d2 = 8.0;
	float id = 0.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 h = hash2(i + g);
			float d = length(g + h - f);
			if (d < d1) { d2 = d1; d1 = d; id = h.x; }
			else if (d < d2) { d2 = d; }
		}
	}
	return vec3(d1, d2 - d1, id);
}

float pattern(vec2 rest, float t, float s) {
	if (pattern_id == 0) return 0.0;
	float dens = pat_a.y;
	vec2 q = turn(rest / 24.0 * pat_a.x, pat_a.z) + pat_b.z * vec2(1.37, 2.11);
	q += (vec2(noise(q * 1.3), noise(q * 1.3 + 40.0)) - 0.5) * pat_b.w * 2.6;
	float soft = mix(0.32, 0.03, pat_a.w);
	float m = 0.0;
	if (pattern_id == 1) { vec3 c = cells(q); m = 1.0 - smoothstep(0.0, soft, c.x - mix(0.18, 0.55, dens) * (0.6 + 0.6 * c.z)); }
	else if (pattern_id == 2) m = smoothstep(-soft, soft, sin(q.x * 3.4) - 1.0 + 2.0 * dens);
	else if (pattern_id == 3) m = smoothstep(-soft, soft, sin(q.x * 2.0 + fbm(q * 1.6) * 7.0) - 0.9 + 1.8 * dens);
	else if (pattern_id == 4) { vec2 g = fract(q * 1.7) - 0.5; m = 1.0 - smoothstep(0.0, soft, length(g) - mix(0.08, 0.4, dens)); }
	else if (pattern_id == 5) { vec3 c = cells(q * 1.1); m = c.z < dens ? smoothstep(0.02, 0.12 + soft, c.y) : 0.0; }
	else if (pattern_id == 6) { vec3 c = cells(q * 1.3); m = 1.0 - smoothstep(0.0, soft + 0.04, c.y - mix(0.02, 0.22, dens)); }
	else if (pattern_id == 7) m = smoothstep(-soft, soft, sin(t * 26.0 * pat_a.x + pat_b.z) - 1.0 + 2.0 * dens);
	else if (pattern_id == 8) m = smoothstep(-soft, soft, sin(q.y * 4.0 + sin(q.x * 2.2) * 1.4) - 1.0 + 2.0 * dens);
	else if (pattern_id == 9) m = smoothstep(-soft, soft, fbm(q * 1.1) - 0.72 + 0.45 * dens) * 0.6 + smoothstep(-soft, soft, fbm(q * 1.4 + 60.0) - 0.75 + 0.4 * dens) * 0.4;
	else if (pattern_id == 10) { float v = abs(fbm(q * 1.5) - 0.5); m = 1.0 - smoothstep(0.0, soft * 0.4 + 0.02, v - mix(0.004, 0.05, dens)); }
	else if (pattern_id == 11) { vec2 c = vec2((t - 0.42) * body_len / body_w, s); m = smoothstep(-soft, soft, sin(atan(c.y, c.x) * floor(6.0 * pat_a.x + 3.0) + pat_b.z) - 1.0 + 2.0 * dens); }
	else if (pattern_id == 12) m = smoothstep(-soft, soft, fbm(q + vec2(0.0, step(0.0, s) * 30.0)) - 0.75 + 0.5 * dens) * smoothstep(-0.4, 0.6, s * sign(sin(pat_b.z)) + 0.2);
	else if (pattern_id == 13) { vec2 g = q * vec2(1.6, 1.9); g.x += step(1.0, mod(g.y, 2.0)) * 0.5; vec2 f = fract(g) - vec2(0.5, 0.0); m = smoothstep(0.0, soft + 0.05, length(f) - mix(0.75, 0.35, dens)); }
	else if (pattern_id == 14) m = smoothstep(-soft, soft, sin(length(vec2((t - 0.4) * body_len, s * body_w)) * 0.32 * pat_a.x + pat_b.z) - 1.0 + 2.0 * dens);
	else if (pattern_id == 15) m = smoothstep(-soft, soft, sin((t * body_len / 24.0 + abs(s) * 0.9) * 3.6 * pat_a.x + pat_b.z) - 1.0 + 2.0 * dens);
	else if (pattern_id == 16) { vec2 g = floor(q * 2.0); vec2 f = fract(q * 2.0); if (hash(g) > 0.5) f.x = 1.0 - f.x; float d = min(abs(length(f) - 0.5), abs(length(f - 1.0) - 0.5)); m = 1.0 - smoothstep(0.0, soft * 0.6 + 0.03, d - mix(0.05, 0.22, dens)); }
	else { vec3 c = cells(q * 1.5); m = (1.0 - smoothstep(0.0, 0.1 + soft * 0.4, c.x - 0.05)) + (1.0 - smoothstep(0.0, 0.03, c.y - 0.012)) * 0.35 * step(1.0 - dens, c.z); }
	float place_mask = mix(1.0, smoothstep(0.15, 0.95, 1.0 - abs(s)), 1.0 - pat_b.x);
	return clamp(m, 0.0, 1.0) * pat_b.y * place_mask;
}

vec3 rainbow(float x) {
	return 0.5 + 0.5 * cos(6.2832 * (x + vec3(0.0, 0.33, 0.67)));
}

float band(float x, float a, float b, float w) {
	return smoothstep(a - w, a + w, x) * (1.0 - smoothstep(b - w, b + w, x));
}

// Skin: colori propri sul dorso, senza toccare la tavolozza. t: dalla testa alla coda, s: da un fianco all'altro (-1..1).
vec3 livery(vec2 rest, float t, float s) {
	float a = body_len / max(body_w, 1.0);
	vec2 p = vec2((t - 0.5) * a, s);              // stesse proporzioni in lungo e in largo
	const vec3 white = vec3(0.97, 0.98, 1.0);
	float e = 0.012;
	if (pattern_id == 18) return mix(mix(vec3(0.0, 0.57, 0.27), white, smoothstep(0.345 - e, 0.345 + e, t)), vec3(0.81, 0.13, 0.2), smoothstep(0.655 - e, 0.655 + e, t));
	if (pattern_id == 19) {
		vec3 c = mix(vec3(0.75, 0.1, 0.19), white, smoothstep(-0.12, 0.12, sin((s + 1.0) * 6.5 * 3.14159)));
		float canton = (1.0 - smoothstep(0.42 - e, 0.42 + e, t)) * (1.0 - smoothstep(0.06, 0.1, s));
		vec2 g = vec2(t * a * 4.2, (s + 1.0) * 4.2);
		g.x += step(1.0, mod(g.y, 2.0)) * 0.5;
		vec2 f = fract(g) - 0.5;
		float star = 1.0 - smoothstep(0.2, 0.27, length(f) * (1.0 + 0.32 * cos(atan(f.y, f.x) * 5.0)));
		return mix(c, mix(vec3(0.09, 0.17, 0.42), white, star), canton);
	}
	if (pattern_id == 20) return mix(mix(vec3(0.0, 0.2, 0.62), white, smoothstep(0.345 - e, 0.345 + e, t)), vec3(0.9, 0.16, 0.2), smoothstep(0.655 - e, 0.655 + e, t));
	if (pattern_id == 21) return mix(mix(vec3(0.05), vec3(0.86, 0.05, 0.05), smoothstep(-0.36, -0.3, s)), vec3(1.0, 0.8, 0.05), smoothstep(0.3, 0.36, s));
	if (pattern_id == 22) return mix(vec3(0.76, 0.06, 0.13), vec3(1.0, 0.78, 0.08), band(s, -0.5, 0.5, 0.03));
	if (pattern_id == 23) return mix(vec3(0.8, 0.03, 0.18), white, smoothstep(0.52, 0.56, length(p)));
	if (pattern_id == 24) {
		vec3 c = mix(vec3(1.0, 0.85, 0.0), vec3(0.0, 0.55, 0.24), smoothstep(0.96, 1.0, abs(p.x) / (a * 0.4) + abs(p.y) / 0.82));
		float r = length(p);
		c = mix(vec3(0.0, 0.15, 0.45), c, smoothstep(0.4, 0.43, r));
		return mix(c, white, (1.0 - smoothstep(0.04, 0.07, abs(length(p - vec2(0.12, 0.95)) - 0.98))) * (1.0 - smoothstep(0.38, 0.4, r)));
	}
	if (pattern_id == 25) {
		float k = a * 0.5;
		float d1 = abs(p.x / k - p.y) * 0.7;
		float d2 = abs(p.x / k + p.y) * 0.7;
		float d = min(d1, d2);
		vec3 c = mix(vec3(0.0, 0.14, 0.41), white, 1.0 - smoothstep(0.17, 0.2, d));
		c = mix(c, vec3(0.78, 0.06, 0.18), 1.0 - smoothstep(0.06, 0.08, d));
		float q = min(abs(p.x), abs(p.y));
		c = mix(c, white, 1.0 - smoothstep(0.3, 0.33, q));
		return mix(c, vec3(0.78, 0.06, 0.18), 1.0 - smoothstep(0.17, 0.2, q));
	}
	if (pattern_id == 26) {
		vec2 g = rest / 15.0 + 3.0;
		g.x += step(1.0, mod(g.y, 2.0)) * 0.5;
		float id = hash(floor(g) + 3.0);
		vec3 dot_c = id < 0.25 ? vec3(0.95, 0.18, 0.25) : (id < 0.5 ? vec3(0.15, 0.55, 0.98) : (id < 0.75 ? vec3(1.0, 0.78, 0.1) : vec3(0.2, 0.8, 0.4)));
		vec3 c = mix(dot_c, white, smoothstep(0.32, 0.37, length(fract(g) - 0.5)));
		return mix(vec3(0.95, 0.1, 0.16), c, smoothstep(0.08, 0.1, t));
	}
	if (pattern_id == 27) return mix(vec3(0.1, 0.08, 0.06), vec3(1.0, 0.78, 0.12), smoothstep(-0.2, 0.2, sin(t * 24.0 + 0.6)));
	if (pattern_id == 28) {
		float w = sin(p.x * 9.0 + (noise(rest / 9.0) - 0.5) * 5.0 + abs(s) * 1.5);
		vec3 c = mix(vec3(1.0, 0.56, 0.14), vec3(1.0, 0.93, 0.82), smoothstep(0.55, 0.95, abs(s)));
		return mix(c, vec3(0.09, 0.05, 0.03), smoothstep(0.45, 0.7, w) * smoothstep(0.05, 0.3, abs(s) + 0.12));
	}
	if (pattern_id == 29) {
		vec3 c = mix(vec3(0.96, 0.24, 0.32), vec3(0.86, 1.0, 0.76), smoothstep(0.66, 0.7, abs(s)));
		c = mix(c, vec3(0.1, 0.48, 0.2), smoothstep(0.76, 0.8, abs(s)));
		vec2 g = rest / 12.0;
		g.x += step(1.0, mod(g.y, 2.0)) * 0.5;
		return mix(vec3(0.1, 0.05, 0.05), c, max(smoothstep(0.13, 0.17, length((fract(g) - 0.5) * vec2(0.7, 1.3))), smoothstep(0.52, 0.56, abs(s))));
	}
	if (pattern_id == 30) return rainbow(s * 0.42 + 0.05 * sin(p.x * 4.0 + clock)) * 0.92 + 0.08;
	if (pattern_id == 31) {
		float sheen = pow(0.5 + 0.5 * sin(p.x * 5.0 + s * 2.4 + clock * 0.9 + noise(rest / 14.0) * 3.0), 3.0);
		return mix(vec3(0.72, 0.44, 0.07), vec3(1.0, 0.92, 0.55), sheen);
	}
	if (pattern_id == 32) {
		float neb = fbm(rest / 17.0 + vec2(clock * 0.04, 0.0));
		vec3 c = mix(vec3(0.03, 0.02, 0.12), vec3(0.5, 0.18, 0.82), smoothstep(0.35, 0.75, neb));
		c = mix(c, vec3(0.1, 0.62, 0.9), smoothstep(0.55, 0.85, fbm(rest / 13.0 + 31.0)) * 0.6);
		vec3 st = cells(rest / 6.5);
		return c + (1.0 - smoothstep(0.03, 0.12, st.x)) * step(0.35, st.z) * (0.6 + 0.4 * sin(clock * 3.0 + st.z * 40.0));
	}
	vec3 cr = cells(rest / 11.0);
	float hot = 1.0 - smoothstep(0.03, 0.16, cr.y);
	return mix(vec3(0.11, 0.06, 0.055) * (0.8 + 0.6 * cr.z), mix(vec3(1.0, 0.25, 0.03), vec3(1.0, 0.85, 0.3), hot * (0.6 + 0.4 * sin(clock * 1.6 + cr.z * 9.0))), hot);
}

void fragment() {
	int k = int(v_kind + 0.5);
	vec2 light = turn(vec2(-0.45, -0.75), -rot);
	vec3 col = v_tint.rgb;
	float alpha = v_tint.a;
	float emit = 0.0;
	float glow = fract(v_c1.w + 0.0001) / 0.9;
	int style = int(mod(v_c1.w + 0.0001, 10.0));
	int var_id = int(floor(v_c1.w / 10.0 + 0.00001));

	if (k == 0) {
		float f = 1.0 - UV.y;
		float g = mat_b.y * (0.8 + 0.2 * sin(clock * 1.9));
		col = col_glow.rgb;
		alpha = f * f * (0.10 + 0.55 * g);
		emit = 1.0;
	} else if (k == 1) {
		vec2 n2 = v_c1.yz;
		float r = clamp(length(n2), 0.0, 1.0);
		float t = UV.x;
		float s = UV.y;
		float fw = max(fwidth(r), 0.001);
		vec3 n = vec3(n2, sqrt(max(1.0 - r * r, 0.0)));
		float g = mat_a.x < 0.5 ? 0.0 : (mat_a.x < 1.5 ? smoothstep(0.1, 0.95, t) : r * r);
		col = mix(col_p.rgb, col_s.rgb, g * mat_a.y);
		bool dressed = pattern_id >= 18;
		float m = dressed ? 0.0 : pattern(v_rest, t, s);
		col = mix(col, col_t.rgb, m);
		// Interno cellulare: nucleo, vacuoli e citoplasma in movimento lento.
		float inner = 1.0 - smoothstep(0.45, 0.95, r);
		if (quality > 0.2) {
			vec3 vac = cells(v_rest / 13.0 + vec2(sin(clock * 0.21), cos(clock * 0.17)) * 0.5);
			float vesicle = (1.0 - smoothstep(0.16, 0.24, vac.x)) * step(0.45, vac.z);
			col = mix(col, col * 1.35 + 0.05, vesicle * inner * mat_b.z * 0.55);
		}
		vec2 nc = v_rest - vec2(body_len * 0.02, sin(clock * 0.5) * 1.5);
		float nuc = length(nc / vec2(1.25, 1.0)) / (body_w * 0.42);
		col = mix(col, mix(col_s.rgb, col_glow.rgb, 0.25) * 0.75, (1.0 - smoothstep(0.75, 1.0, nuc)) * 0.6 * mat_b.z);
		col += col_glow.rgb * exp(-nuc * nuc * 5.0) * 0.22 * mat_b.z;
		if (mat_b.w > 0.5) {
			// 1 larve: fasci muscolari a V sotto la pelle. 2 protopesci: cuoio a placche. 3 pesci: dorso scuro, squame, linea laterale. 4 grandi pesci: controluce liscio e fasce tenui.
			float along = t * body_len / max(body_w, 1.0);
			float back = 1.0 - smoothstep(0.0, 0.62, abs(s));
			float trunk = smoothstep(0.24, 0.36, t);
			if (mat_b.w < 1.5) {
				float seg = abs(fract(along * 2.1 - abs(s) * 0.55) - 0.5) * 2.0;
				col *= 1.0 - 0.26 * (1.0 - smoothstep(0.0, 0.32, seg)) * trunk * (1.0 - smoothstep(0.82, 0.96, r));
				col = mix(col, col_s.rgb, back * 0.3);
				col = mix(col, mix(col_p.rgb, vec3(1.0), 0.35), (1.0 - smoothstep(0.03, 0.09, abs(s))) * trunk * 0.35);
			} else if (mat_b.w < 2.5) {
				vec3 pl = cells(vec2(along * 1.9, s * 2.1) + pat_b.z);
				float seam = 1.0 - smoothstep(0.03, 0.13, pl.y);
				float head = 1.0 - trunk;
				col = mix(col, col_s.rgb, back * 0.4);
				col *= (0.88 + 0.24 * pl.z) * (1.0 - seam * mix(0.24, 0.42, head));
				col += (1.0 - seam) * smoothstep(0.35, 0.0, pl.x) * 0.07;
			} else if (mat_b.w > 3.5) {
				float belly = smoothstep(0.42, 0.74, abs(s) + 0.05 * sin(along * 3.0 + pat_b.z));
				col = mix(col, col_s.rgb, (1.0 - belly) * 0.6);
				col = mix(col, mix(col_t.rgb, vec3(1.0), 0.4), belly * 0.62);
				col *= 1.0 - 0.16 * smoothstep(0.55, 0.9, sin(along * 5.6 + abs(s) * 1.4)) * trunk * (1.0 - belly);
				col *= 1.0 - 0.22 * (1.0 - smoothstep(0.01, 0.04, abs(abs(s) - 0.52))) * trunk;
			} else {
				col = mix(col, col_s.rgb, back * 0.62);
				col = mix(col, mix(col_p.rgb, vec3(1.0), 0.45), smoothstep(0.55, 0.95, abs(s)) * 0.4);
				col *= 1.0 - 0.3 * (1.0 - smoothstep(0.015, 0.05, abs(abs(s) - 0.6))) * trunk;
				if (quality > 0.2) {
					vec2 sc = vec2(along * 5.2, s * 5.0);
					sc.x += step(1.0, mod(sc.y, 2.0)) * 0.5;
					vec2 sf = fract(sc) - vec2(0.15, 0.5);
					col *= 1.0 + (smoothstep(0.5, 0.75, length(sf)) * -0.22 + 0.06) * trunk;
				}
			}
			// Testa più liscia e compatta del tronco.
			if (abs(mat_b.w - 2.0) > 0.5) col = mix(col, mix(col, col_p.rgb, 0.4), 1.0 - trunk);
		}
		if (dressed) col = mix(col, livery(v_rest, t, s), 0.94);
		float diff = clamp(dot(n, normalize(vec3(light, 0.75))), 0.0, 1.0);
		col *= 0.62 + 0.55 * diff;
		// Membrana: bordo luminoso con sottile linea scura interna.
		float rim = smoothstep(0.74, 0.93, r);
		col = mix(col, mix(col_p.rgb, vec3(1.0), 0.42) * (0.75 + 0.4 * diff), rim * (dressed ? 0.22 : (mat_b.w > 0.5 ? 0.3 : 0.62)));
		col *= 1.0 - 0.18 * smoothstep(0.62, 0.74, r) * (1.0 - rim);
		float iri = mat_a.w;
		col = mix(col, col * 0.55 + rainbow(r * 0.9 + diff * 0.6 + t * 0.8 + clock * 0.03) * 0.6, iri * (0.25 + 0.6 * r) * 0.75);
		float spec = pow(clamp(dot(n, normalize(vec3(light * 0.75, 0.85))), 0.0, 1.0), mix(8.0, 46.0, mat_b.x));
		col += vec3(0.9, 1.0, 1.0) * spec * mat_b.x * 0.75;
		emit = mat_b.y * (0.25 * rim + 0.75 * m) * (0.75 + 0.25 * sin(clock * 1.9 - t * 5.0));
		col = mix(col, col_glow.rgb, emit * 0.45);
		alpha = mix(mat_a.z * 0.9, 1.0, max(rim, dressed ? 0.95 : m * 0.5)) * (1.0 - smoothstep(1.0 - fw * 1.5, 1.0, r));
	} else if (k == 2 || k == 11) {
		float u = UV.x;
		float shade = sqrt(max(1.0 - u * u, 0.0));
		col = mix(col * 0.72, mix(col, vec3(1.0), 0.25), shade) * (0.85 + 0.25 * UV.y);
		if (style == 1) {
			float suck = 1.0 - smoothstep(0.22, 0.3, length(vec2((u - 0.35) * 0.9, fract(UV.y * 9.0) - 0.5)));
			col = mix(col, vec3(1.0, 0.93, 0.9), suck * 0.55);
		}
		emit = glow;
		alpha *= (1.0 - smoothstep(0.72, 1.0, abs(u))) * (1.0 - smoothstep(0.9, 1.0, UV.y) * 0.8) * 0.96;
	} else if (k == 3) {
		float rays = 0.5 + 0.5 * cos(UV.x * 24.0);
		float edge = smoothstep(0.80, 0.97, UV.y) * (1.0 - smoothstep(0.985, 1.0, UV.y));
		col = mix(col * 0.8, mix(col, vec3(1.0), 0.45), rays * 0.35 + edge * 0.65);
		col += rainbow(UV.x * 0.4 + UV.y * 0.7) * mat_a.w * 0.22;
		emit = glow;
		alpha *= (0.42 + 0.22 * rays + 0.4 * edge) * smoothstep(0.0, 0.08, 1.0 - abs(UV.x)) * (1.0 - smoothstep(0.97, 1.0, UV.y));
	} else if (k == 4 || k == 7) {
		float u = UV.x;
		col = mix(col * 0.7, mix(col, vec3(1.0), 0.55), UV.y * 0.75);
		col *= 0.8 + 0.4 * clamp(0.5 - u * sign(light.y + 0.0001) * -0.6, 0.0, 1.0);
		col += pow(max(1.0 - abs(u + 0.3), 0.0), 6.0) * 0.3;
		emit = k == 4 ? glow : 0.0;
		alpha *= 1.0 - smoothstep(0.80, 1.0, abs(u));
	} else if (k == 5) {
		float d = length(UV);
		float px = max(fwidth(d), 0.01);
		vec2 lk = look * 0.36;
		vec3 iris = col;
		vec3 white_ = mix(vec3(0.93, 0.99, 1.0), iris, 0.08);
		if (style == 5) { white_ = mix(vec3(0.05, 0.07, 0.12), iris, 0.25); lk *= 0.5; }
		if (style == 3) white_ = mix(white_, col_s.rgb, 0.45);
		vec3 e = white_;
		vec2 ip = UV - lk;
		float ir = length(ip);
		float isz = style == 5 ? 0.8 : (style == 2 ? 0.52 : 0.6);
		float fibers = 0.8 + 0.25 * noise(vec2(atan(ip.y, ip.x) * 6.0, ir * 5.0));
		e = mix(e, iris * fibers, 1.0 - smoothstep(isz - px, isz + px, ir));
		vec2 pp = ip;
		if (var_id == 1) pp *= vec2(2.4, 0.85);
		else if (var_id == 2) pp *= vec2(0.85, 2.4);
		else if (var_id == 3) pp *= 1.0 + 0.45 * cos(atan(ip.y, ip.x) * 5.0);
		float ps = isz * (style == 4 ? 0.34 : 0.56);
		e = mix(e, vec3(0.01, 0.02, 0.04), 1.0 - smoothstep(ps - px, ps + px, length(pp)));
		if (style == 1) {
			vec3 c = cells(UV * 3.2);
			e = mix(iris * (0.45 + 0.75 * c.z), vec3(0.02, 0.03, 0.06), 1.0 - smoothstep(0.03, 0.12, c.y));
			e += 0.35 * (1.0 - smoothstep(0.0, 0.3, length(UV - light * 0.45)));
		}
		if (style == 6) e = mix(e, col_glow.rgb, 0.6 * (1.0 - smoothstep(0.02, 0.09, abs(ir - 0.78))));
		e *= 0.72 + 0.4 * clamp(1.0 - dot(UV, -light) * 0.6 - d * 0.35, 0.0, 1.0);
		e += (1.0 - smoothstep(0.10, 0.22, length(UV - light * 0.42))) * 0.85;
		float blink = step(0.985, fract(clock * 0.19 + hash(floor(v_c1.xy))));
		e = mix(e, mix(col_p.rgb, col_s.rgb, 0.4) * 0.9, blink * 0.95);
		col = mix(e, mix(col_p.rgb, vec3(0.02, 0.05, 0.08), 0.55), smoothstep(0.86, 0.95, d));
		if (style == 4 || style == 6) emit = 0.35;
		emit = max(emit, glow * 0.8);
		alpha *= 1.0 - smoothstep(1.0 - px * 1.5, 1.0, d);
	} else if (k == 6) {
		float d = length(UV);
		float px = max(fwidth(d), 0.01);
		vec3 n = vec3(UV, sqrt(max(1.0 - d * d, 0.0)));
		float ridge = style == 1 ? abs(sin(atan(UV.y, UV.x + 0.9) * 9.0)) : abs(sin((UV.x + UV.y * UV.y * 0.35) * 6.5));
		col *= 0.72 + 0.32 * smoothstep(0.0, 0.35, ridge);
		col *= 0.65 + 0.6 * clamp(dot(n, normalize(vec3(light, 0.7))), 0.0, 1.0);
		col += pow(clamp(dot(n, normalize(vec3(light * 0.8, 0.8))), 0.0, 1.0), 26.0) * 0.5;
		col = mix(col, col * 0.45, smoothstep(0.84, 0.94, d));
		emit = glow;
		alpha *= 1.0 - smoothstep(1.0 - px * 1.5, 1.0, d);
	} else if (k == 8) {
		float d = length(UV);
		float pulse = 0.75 + 0.25 * sin(clock * 2.6 + v_phase);
		float core = 1.0 - smoothstep(0.0, 0.75, d);
		col = mix(col * 0.75, vec3(1.0), core * 0.75 * pulse);
		col += (1.0 - smoothstep(0.08, 0.2, length(UV - light * 0.45))) * 0.4;
		emit = 0.55 + 0.45 * glow;
		alpha *= 1.0 - smoothstep(0.86, 1.0, d);
	} else if (k == 9) {
		float d = length(UV);
		float px = max(fwidth(d), 0.01);
		float a = atan(UV.y, UV.x);
		float open = 0.46 + 0.26 * mouth_open;
		vec3 lip = mix(col, vec3(1.0), 0.18) * (0.78 + 0.4 * clamp(dot(UV, light) + 0.4, 0.0, 1.0));
		vec3 cavity = mix(vec3(0.10, 0.02, 0.05), col * 0.25, 0.4);
		float hole = d;
		if (style == 3 || style == 1) hole = length(UV * vec2(1.35, 0.85));
		if (style == 4) lip *= 0.8 + 0.25 * sin(d * 26.0 - clock * 3.0);
		if (style == 6) lip *= 0.75 + 0.35 * step(0.0, sin(a * 8.0));
		col = mix(cavity, lip, smoothstep(open - px, open + px, hole));
		if (style == 2 || style == 5 || style == 6 || style == 7 || style == 3) {
			float nt = style == 5 ? 20.0 : (style == 3 ? 9.0 : 13.0);
			float tooth = abs(fract(a / 6.2832 * nt) - 0.5) * 2.0;
			float depth = (style == 7 ? 0.34 : 0.24) * (1.0 - tooth);
			float in_tooth = step(open - depth, hole) * (1.0 - step(open + 0.03, hole));
			col = mix(col, vec3(0.97, 0.99, 0.92), in_tooth);
		}
		if (style == 8 || style == 0) col = mix(col, col_t.rgb, 0.3 * step(0.0, sin(a * 11.0)) * smoothstep(open, open + 0.1, d));
		emit = glow;
		alpha *= 1.0 - smoothstep(1.0 - px * 1.5, 1.0, d);
	} else if (k == 10) {
		float v = UV.y;
		col = mix(col, vec3(1.0), 0.25 + 0.4 * smoothstep(0.75, 0.95, v));
		emit = glow;
		alpha *= (style == 1 ? 0.28 : 0.46) * (0.7 + 0.6 * smoothstep(0.6, 0.93, v)) * (1.0 - smoothstep(0.95, 1.0, v));
	} else if (k == 12) {
		float d = style == 5 ? abs(UV.x) : length(UV);
		emit = glow;
		alpha *= 0.78 * (1.0 - smoothstep(0.72, 1.0, min(d, 1.0)));
	} else if (k == 13) {
		float d = length(UV);
		float ring = 1.0 - smoothstep(0.10, 0.2, abs(d - 0.76));
		ring += 0.6 * (1.0 - smoothstep(0.08, 0.16, abs(d - 0.36)));
		emit = 0.35 + glow * 0.6 + 0.2 * sin(clock * 2.0 + v_phase);
		alpha *= clamp(ring, 0.0, 1.0);
	} else if (k == 14) {
		float d = length(UV);
		vec3 n = vec3(UV, sqrt(max(1.0 - d * d, 0.0)));
		col *= 0.65 + 0.6 * clamp(dot(n, normalize(vec3(light, 0.7))), 0.0, 1.0);
		col += pow(clamp(dot(n, normalize(vec3(light * 0.8, 0.8))), 0.0, 1.0), 18.0) * 0.4;
		emit = glow;
		alpha *= 1.0 - smoothstep(0.86, 1.0, d);
	} else {
		float d = length(UV);
		float swirl = 0.5 + 0.5 * sin(atan(UV.y, UV.x) * 3.0 + d * 7.0 - clock * 1.6 + v_phase);
		col = mix(col * 0.45, mix(col, vec3(1.0), 0.3), swirl * (1.0 - d * 0.4));
		col = mix(col, col * 0.4, smoothstep(0.8, 0.95, d));
		emit = 0.25 + glow * 0.6;
		alpha *= 0.94 * (1.0 - smoothstep(0.88, 1.0, d));
	}

	col *= mix(ambient, 1.0, clamp(emit, 0.0, 1.0));
	col = mix(col, vec3(1.0, 0.72, 0.66), hurt * 0.65);
	if (shimmer > 0.0) col += rainbow(v_rest.x * 0.012 + clock * 0.8) * shimmer * 0.35;
	if (dissolve > 0.0) {
		float d = noise(v_rest * 0.12) * 0.7 + noise(v_rest * 0.31) * 0.3;
		alpha *= smoothstep(dissolve - 0.08, dissolve + 0.08, d + 0.08);
		col = mix(col, col_glow.rgb, (1.0 - smoothstep(0.0, 0.18, abs(d - dissolve))) * 0.8);
	}
	COLOR = vec4(col, alpha * fade);
}
