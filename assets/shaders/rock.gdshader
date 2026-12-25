shader_type canvas_item;
render_mode unshaded;
// Roccia organica illuminata dall'alto: il contorno resta vicino al cerchio usato dalle collisioni.
uniform int quality = 2;
uniform vec4 light_col : source_color = vec4(0.5, 0.95, 0.95, 1.0);
varying flat vec4 data;
varying flat vec4 tint;
varying vec2 p;
varying flat vec2 lit;

float h21(vec2 q) { q = fract(q * vec2(123.34, 456.21)); q += dot(q, q + 45.32); return fract(q.x * q.y); }
float noise(vec2 q) { vec2 i = floor(q), f = fract(q); f = f * f * (3.0 - 2.0 * f); return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y); }
// Le ottave sono ruotate tra loro: altrimenti si vede la griglia del rumore.
float fbm(vec2 q) {
	const mat2 m = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	float v = noise(q) * 0.56;
	q = m * q * 1.93 + 3.1;
	v += noise(q) * 0.3;
	if (quality > 0) { q = m * q * 2.07 + 9.2; v += noise(q) * 0.14; } else v += 0.07;
	return v;
}

void vertex() {
	data = INSTANCE_CUSTOM;
	tint = COLOR;
	p = (UV * 2.0 - 1.0) * 1.32;
}

float shape(vec2 q) {
	float a = atan(q.y, q.x);
	return 1.0 + 0.055 * sin(a * 3.0 + data.x * 6.283) + 0.035 * sin(a * 5.0 - data.x * 17.0) + 0.05 * (noise(vec2(cos(a), sin(a)) * 3.0 + data.x * 40.0) - 0.5);
}

float height(vec2 q) {
	float d = length(q) / shape(q);
	return sqrt(max(1.0 - d * d, 0.0)) * 0.9 + (fbm(q * 2.2 * data.y + data.x * 60.0) - 0.5) * 0.36;
}

void fragment() {
	float d = length(p) / shape(p);
	float aa = fwidth(d) * 1.4;
	float body = smoothstep(1.0 + aa, 1.0 - aa, d);
	float e = 0.06;
	float h = height(p);
	vec3 n = normalize(vec3(h - height(p + vec2(e, 0.0)), h - height(p + vec2(0.0, e)), e * 1.5));
	float l = clamp(dot(n, normalize(vec3(-0.45, -0.7, 0.6))), 0.0, 1.0);
	float tex = fbm(p * 5.0 * data.y + data.x * 20.0);
	vec3 c = tint.rgb * (0.32 + 0.95 * l) * (0.78 + 0.44 * tex);
	float moss = smoothstep(0.52, 0.72, fbm(p * 3.0 + data.x * 90.0)) * smoothstep(0.3, 0.8, l);
	c = mix(c, light_col.rgb * vec3(0.35, 0.62, 0.45), moss * data.z);
	c += light_col.rgb * pow(clamp(1.0 - abs(d - 0.93) * 9.0, 0.0, 1.0), 2.0) * l * 0.3;
	c *= 1.0 - smoothstep(0.72, 1.0, d) * 0.35 * (1.0 - l);
	float shadow = smoothstep(1.32, 0.98, length(p - vec2(0.05, 0.09)) / shape(p)) * 0.42;
	COLOR = vec4(mix(vec3(0.0, 0.03, 0.05), c, body), max(body, shadow));
}
