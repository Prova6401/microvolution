// Vetro acquatico: sagoma, bordo luminoso, ombra e stati di interazione.
uniform vec2 rect_size = vec2(100.0, 40.0);
uniform float radius = 18.0;
uniform vec4 tint : source_color = vec4(0.03, 0.12, 0.18, 0.5);
uniform vec4 accent : source_color = vec4(0.37, 1.0, 0.9, 1.0);
uniform float active_mix = 0.0;
uniform float hover = 0.0;
uniform float press = 0.0;
uniform float focus = 0.0;
uniform float shadow = 0.35;
uniform float edge = 1.0;
uniform float dim = 0.0;

varying vec2 px;

float box(vec2 p, vec2 b, float r) {
	vec2 q = abs(p) - b + r;
	return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - r;
}

vec2 normal_at(vec2 c, vec2 b, float r) {
	float e = 0.6;
	vec2 g = vec2(box(c + vec2(e, 0.0), b, r) - box(c - vec2(e, 0.0), b, r), box(c + vec2(0.0, e), b, r) - box(c - vec2(0.0, e), b, r));
	return g / max(length(g), 0.0001);
}

// Composizione comune: base è il colore dello sfondo già filtrato (o vuoto nel profilo leggero).
vec4 compose(vec2 c, vec2 b, float d, float aa, vec3 base, float base_alpha) {
	float inside = smoothstep(aa, -aa, d);
	vec2 n = normal_at(c, b, radius);
	float light = dot(n, normalize(vec2(-0.45, -1.0)));
	float rim = smoothstep(-2.2, -0.2, d) * inside;
	float inner = smoothstep(-22.0, 0.0, d);
	vec3 col = mix(base, tint.rgb, tint.a);
	col = mix(col, mix(col, accent.rgb, 0.42), active_mix);
	float v = c.y / max(b.y, 1.0);
	col += accent.rgb * 0.05 * (1.0 - v) * (1.0 - tint.a * 0.5) * edge;
	col += vec3(0.6, 0.95, 1.0) * inner * inner * 0.06 * edge;
	col += vec3(0.75, 0.98, 1.0) * rim * (0.16 + 0.42 * max(light, 0.0) + 0.14 * max(-light, 0.0)) * edge;
	col += accent.rgb * (hover * (0.07 + 0.16 * inner * inner) + active_mix * rim * 0.45);
	col = mix(col, col * 0.72 + accent.rgb * 0.08, press);
	float ring = smoothstep(1.6 + aa, 1.6 - aa, abs(d - 2.8)) * focus;
	float alpha = inside * max(base_alpha, max(tint.a, rim * 0.6));
	float sh = shadow * exp(-max(d - 1.0, 0.0) / 9.0) * (1.0 - inside) * smoothstep(24.0, 12.0, d);
	vec4 outc = vec4(mix(vec3(0.0, 0.03, 0.06), col, step(0.001, inside)), max(alpha, sh));
	outc = mix(outc, vec4(accent.rgb, 1.0), ring);
	outc.rgb = mix(outc.rgb, vec3(dot(outc.rgb, vec3(0.3, 0.59, 0.11))) * 0.7, dim);
	return outc;
}
