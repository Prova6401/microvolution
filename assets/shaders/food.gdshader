shader_type canvas_item;
render_mode unshaded;
// Un'unica passata per tutto il cibo: la forma dipende dal tipo in INSTANCE_CUSTOM.x.
uniform float glow = 1.0;
varying flat vec4 data;
varying flat vec4 tint;
varying vec2 p;

float seg(vec2 q, vec2 a, vec2 b) { vec2 pa = q - a, ba = b - a; return length(pa - ba * clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0)); }
mat2 rot(float a) { float s = sin(a), c = cos(a); return mat2(vec2(c, s), vec2(-s, c)); }

void vertex() {
	data = INSTANCE_CUSTOM;
	tint = COLOR;
	p = UV * 2.0 - 1.0;
	float ph = data.y * 6.283;
	VERTEX = rot(TIME * (0.25 + data.y * 0.3) * (data.y > 0.5 ? 1.0 : -1.0) + ph) * VERTEX * (1.0 + 0.06 * sin(TIME * 2.0 + ph));
	VERTEX *= data.z;
}

void fragment() {
	int k = int(data.x + 0.5);
	vec3 c = tint.rgb;
	float r = length(p), a = atan(p.y, p.x), ph = data.y * 6.283;
	float d = 1.0, inner = 0.0, halo = 0.0;
	if (k == 0) {                       // alga: ciuffo di foglie
		float leaf = 0.55 + 0.32 * cos(a * 3.0 + ph);
		d = r - leaf * 0.72;
		inner = 0.5 + 0.5 * cos(a * 3.0 + ph) - smoothstep(0.02, 0.05, abs(fract(a * 3.0 / 6.283 + ph / 6.283 + 0.5) - 0.5)) * 0.25;
	} else if (k == 1) {                // plancton: diatomea con raggi
		float ray = smoothstep(0.75, 1.0, cos(a * 8.0)) * 0.34;
		d = r - 0.42 - ray;
		inner = smoothstep(0.3, 0.05, r) + 0.3 * smoothstep(0.06, 0.0, abs(r - 0.3));
	} else if (k == 2) {                // spora: guscio con puntini
		d = r - 0.66 - 0.05 * cos(a * 12.0);
		inner = smoothstep(0.09, 0.0, abs(r - 0.52)) + smoothstep(0.16, 0.08, length(vec2(abs(p.x) - 0.2, abs(p.y) - 0.2)));
	} else if (k == 3) {                // detrito: scaglia irregolare
		d = r - 0.5 - 0.13 * sin(a * 3.0 + ph) - 0.09 * sin(a * 5.0 - ph * 2.0) - 0.04 * sin(a * 11.0 + ph);
		inner = 0.4 * sin(p.x * 11.0 + ph) * sin(p.y * 9.0) + 0.2;
	} else if (k == 4) {                // resti: grappolo di vescicole
		d = min(min(length(p - vec2(0.24, 0.1)) - 0.4, length(p + vec2(0.3, -0.05)) - 0.34), length(p - vec2(0.0, -0.32)) - 0.3);
		inner = smoothstep(0.2, 0.0, length(p - vec2(0.2, 0.08))) + smoothstep(0.16, 0.0, length(p + vec2(0.3, -0.05)));
	} else if (k == 5) {                // minerale: cristallo sfaccettato
		vec2 q = abs(p);
		d = max(q.x * 0.866 + q.y * 0.5, q.y) - 0.6;
		inner = step(0.0, p.x * p.y) * 0.45 + smoothstep(0.03, 0.0, abs(p.x)) * 0.5 + smoothstep(0.03, 0.0, abs(p.y)) * 0.3;
		halo = 0.35;
	} else if (k == 6) {                // nettare: goccia luminosa
		d = r - 0.44 - 0.04 * sin(TIME * 3.0 + ph);
		inner = smoothstep(0.42, 0.0, r) * 1.3;
		halo = 0.8;
	} else {                            // elica di DNA
		float w = sin(p.x * 5.6 + TIME * 2.2 + ph);
		float x = smoothstep(0.86, 0.74, abs(p.x));
		float s1 = abs(p.y - w * 0.36), s2 = abs(p.y + w * 0.36);
		float rung = smoothstep(0.03, 0.01, abs(fract(p.x * 3.4) - 0.5) / 3.4) * step(abs(p.y), abs(w) * 0.36);
		d = min(min(s1, s2) - 0.085, 0.07 - rung * 0.14) + (1.0 - x);
		inner = smoothstep(0.08, 0.0, min(s1, s2)) * 0.9;
		halo = 0.75;
	}
	float px = fwidth(r) * 1.3;
	float body = smoothstep(px, -px, d);
	float rim = smoothstep(0.16, 0.0, abs(d + 0.05)) * body;
	vec3 col = c * (0.62 + 0.5 * clamp(inner, -0.4, 1.2)) + vec3(1.0) * (rim * 0.24 + clamp(inner - 0.75, 0.0, 1.0) * 0.45);
	float spec = smoothstep(0.17, 0.0, length(p - vec2(-0.2, -0.26))) * body * 0.5;
	float h = exp(-max(d, 0.0) * 5.0) * (0.13 + halo * (0.55 + 0.15 * sin(TIME * 2.4 + ph))) * glow * smoothstep(1.0, 0.7, r);
	COLOR = vec4(mix(c * 1.15 + 0.1, col + spec, body), max(body * 0.94, h) * tint.a);
}
