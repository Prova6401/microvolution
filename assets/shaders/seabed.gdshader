shader_type canvas_item;
render_mode unshaded;
// Piccoli abitanti e oggetti del fondale marino. INSTANCE_CUSTOM.x = tipo, .y = variazione.
varying flat vec4 data;
varying flat vec4 tint;
varying vec2 p;

float h21(vec2 q) { q = fract(q * vec2(123.34, 456.21)); q += dot(q, q + 45.32); return fract(q.x * q.y); }

void vertex() {
	data = INSTANCE_CUSTOM;
	tint = COLOR;
	p = UV * 2.0 - 1.0;
}

void fragment() {
	int k = int(data.x + 0.5);
	float r = length(p), a = atan(p.y, p.x), d = 1.0, l = 0.0;
	vec3 c = tint.rgb;
	if (k == 0) {                 // stella marina
		float f = cos(a * 5.0) * 0.5 + 0.5;
		d = r - mix(0.3, 0.92, pow(f, 1.5));
		l = 0.35 * smoothstep(0.06, 0.0, abs(sin(a * 2.5)) * r) + 0.25 * step(0.6, h21(floor(p * 9.0))) - 0.1;
	} else if (k == 1) {          // conchiglia a ventaglio
		vec2 q = p - vec2(0.0, 0.55);
		float rr = length(q), ang = atan(q.x, -q.y);
		d = max(rr - 1.2 - 0.05 * cos(ang * 14.0), abs(ang) - 0.85);
		d = min(d, max(abs(p.x) - 0.26, abs(p.y - 0.55) - 0.1));
		l = 0.3 * cos(ang * 14.0) + 0.2 * sin(rr * 18.0);
	} else if (k == 2) {          // riccio
		float s = 0.5 + 0.5 * cos(a * 26.0 + data.y * 9.0);
		d = r - 0.44 - 0.46 * pow(s, 4.0);
		c = mix(c, vec3(0.16, 0.1, 0.22), 0.75);
		l = 0.5 * smoothstep(0.4, 0.0, r) + 0.3 * smoothstep(0.3, 0.9, r);
	} else if (k == 3) {          // ciottoli
		d = min(min(length((p - vec2(-0.35, 0.15)) * vec2(1.0, 1.35)) - 0.42, length((p - vec2(0.42, -0.1)) * vec2(1.2, 1.0)) - 0.36), length(p - vec2(0.0, -0.5)) - 0.22);
		c = mix(c, vec3(0.55, 0.56, 0.52), 0.8);
		l = 0.25 - p.y * 0.4;
	} else {                      // corallo cervello
		d = r - 0.8 - 0.05 * sin(a * 6.0 + data.y * 9.0);
		vec2 q = p * 5.0 + data.y * 20.0;
		l = 0.45 * smoothstep(0.35, 0.0, abs(sin(q.x + 1.5 * sin(q.y * 0.9)) * 0.6)) - 0.1;
	}
	float aa = fwidth(r) * 1.4;
	float body = smoothstep(aa, -aa, d);
	float shade = 0.72 + l + 0.24 * (-p.x * 0.4 - p.y * 0.7);
	float shadow = 0.3 * smoothstep(0.25, -0.1, d);
	COLOR = vec4(mix(vec3(0.0, 0.04, 0.06), c * shade, body), max(body * 0.95, shadow) * tint.a);
}
