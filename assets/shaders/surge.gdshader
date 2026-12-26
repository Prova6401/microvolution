shader_type canvas_item;
render_mode unshaded;
// Metamorfosi: un'ondata di luce e bolle parte dalla creatura, copre lo schermo e si riapre sul nuovo mondo.
uniform vec2 view = vec2(1600.0, 900.0);
uniform vec2 center = vec2(800.0, 450.0);
uniform float cover = 0.0;      // 0 niente, 1 schermo coperto
uniform float open_ = 0.0;      // 0 coperto, 1 di nuovo tutto visibile
uniform float t = 0.0;
uniform bool plain = false;     // movimento ridotto: solo dissolvenza
uniform vec4 col_a : source_color = vec4(0.62, 0.98, 0.95, 1.0);
uniform vec4 col_b : source_color = vec4(0.03, 0.4, 0.55, 1.0);

float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float noise(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y); }

float bubbles(vec2 q, float scale, float speed) {
	q *= scale;
	q.y += t * speed;
	vec2 i = floor(q), f = fract(q) - 0.5;
	float r1 = h21(i), r2 = h21(i + 7.7);
	float rad = 0.12 + 0.26 * r1;
	float d = length(f - vec2(r1 - 0.5, r2 - 0.5) * 0.35 - vec2(0.05 * sin(t * 2.0 + r2 * 9.0), 0.0));
	float ring = smoothstep(rad, rad - 0.05, d) * (0.25 + 0.75 * smoothstep(rad - 0.12, rad, d));
	return (ring + smoothstep(0.06, 0.0, length(f - vec2(r1 - 0.5, r2 - 0.5) * 0.35 + rad * 0.4))) * step(0.45, r2);
}

void fragment() {
	vec2 s = UV * view;
	vec2 q = (s - center) / view.y;
	float r = length(q), a = atan(q.y, q.x);
	float reach = length(max(center, view - center)) / view.y + 0.35;
	float rough = 0.14 * noise(vec2(a * 2.2 + 9.0, t * 0.7)) + 0.07 * noise(vec2(a * 7.0, t * 1.3));
	float edge_in = cover * reach - rough * (1.0 - cover);
	float edge_out = open_ * (reach + 0.3) - 0.2 - rough;
	float inside = smoothstep(edge_in + 0.02, edge_in - 0.16, r) * smoothstep(edge_out - 0.02, edge_out + 0.22, r);
	vec3 c = mix(col_a.rgb, col_b.rgb, smoothstep(0.0, 1.1, r + 0.25 * noise(q * 3.0 - t * 0.5)) * (0.55 + 0.45 * open_));
	c += 0.1 * noise(vec2(a * 9.0, r * 3.0 - t * 1.6));
	float b = bubbles(q, 5.0, 1.3) * 0.5 + bubbles(q + 3.1, 9.0, 2.0) * 0.35 + bubbles(q + 8.4, 16.0, 2.9) * 0.25;
	c += b * 0.55;
	float rim = smoothstep(0.1, 0.0, abs(r - edge_in + 0.05)) * (1.0 - step(0.999, cover)) + smoothstep(0.12, 0.0, abs(r - edge_out - 0.08)) * step(0.001, open_);
	c += rim * 0.35;
	float alpha = clamp(inside + rim * 0.3 * step(0.01, cover) * (1.0 - open_), 0.0, 1.0);
	if (plain) {
		c = mix(col_a.rgb, col_b.rgb, 0.6);
		alpha = cover * (1.0 - open_);
	}
	COLOR = vec4(c, alpha);
}
