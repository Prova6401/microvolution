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
	int k = int(data.x + 0.5);
	float turn = TIME * (0.25 + data.y * 0.3) * (data.y > 0.5 ? 1.0 : -1.0) + ph;
	if (k >= 8 && k <= 10) turn = (data.y - 0.5) * 1.1 + 0.1 * sin(TIME * 0.9 + ph);       // piante: radicate, ondeggiano
	else if (k == 11) turn = ph + 0.22 * sin(TIME * 0.7 + ph);                              // carne: galleggia pesante
	else if (k == 12) turn = ph + 0.3 * sin(TIME * 1.3 + ph) + 0.09 * sin(TIME * 11.0 + ph); // gamberetto: guizza
	VERTEX = rot(turn) * VERTEX * (1.0 + (k >= 8 ? 0.02 : 0.06) * sin(TIME * 2.0 + ph));
	VERTEX *= data.z;
}

void fragment() {
	int k = int(data.x + 0.5);
	vec3 c = tint.rgb;
	float r = length(p), a = atan(p.y, p.x), ph = data.y * 6.283;
	float d = 1.0, inner = 0.0, halo = 0.0;
	bool solid = false;                 // forme opache: niente bagliore, ombra sotto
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
	} else if (k == 8) {                // posidonia: ciuffo di nastri
		solid = true;
		for (int i = 0; i < 5; i++) {
			float f = float(i) - 2.0;
			float top = 1.72 - 0.16 * abs(f) - 0.12 * fract(data.y * 7.0 + f * 0.37);
			float u = clamp((0.88 - p.y) / top, 0.0, 1.0);
			float cx = f * 0.07 + f * 0.26 * u * u + 0.07 * sin(TIME * 1.4 + ph + u * 3.0 + f) * u;
			float e = max(abs(p.x - cx) - 0.085 * sqrt(max(1.0 - u * u * 0.9, 0.0)), max(p.y - 0.9, 0.88 - top - p.y));
			if (e < d) { d = e; inner = 0.15 + 0.5 * u + 0.35 * smoothstep(0.03, 0.0, abs(p.x - cx)); }
		}
	} else if (k == 9) {                // laminaria: foglia ondulata con nervatura e vescica
		solid = true;
		float u = clamp((0.62 - p.y) / 1.52, 0.0, 1.0);
		float cx = 0.1 * sin(u * 3.0 + ph + TIME * 0.8) * u;
		float hw = 0.42 * pow(sin(clamp(u * 0.96 + 0.03, 0.0, 1.0) * 3.14159), 0.75) * (1.0 + 0.1 * sin(p.y * 24.0 + ph));
		d = max(abs(p.x - cx) - hw, max(p.y - 0.62, -0.9 - p.y));
		float ball = length(p - vec2(0.0, 0.66)) - 0.15;
		float stalk = max(abs(p.x) - 0.045, abs(p.y - 0.82) - 0.14);
		inner = 0.2 + 0.75 * smoothstep(0.05, 0.015, abs(p.x - cx)) + 0.25 * smoothstep(0.6, 1.0, sin((abs(p.x - cx) + p.y) * 26.0));
		if (min(ball, stalk) < d) { d = min(ball, stalk); inner = 0.75; }
	} else if (k == 10) {               // uva di mare: acini tondi lungo lo stelo
		solid = true;
		d = max(abs(p.x - 0.03 * sin(p.y * 6.0)) - 0.04, abs(p.y) - 0.86);
		inner = -0.1;
		for (int i = 0; i < 9; i++) {
			float f = float(i);
			vec2 o = vec2((mod(f, 2.0) * 2.0 - 1.0) * (0.29 - 0.018 * f), 0.62 - 0.165 * f);
			if (i == 8) o = vec2(0.0, -0.76);
			float rr = 0.225 - 0.009 * f;
			float e = length(p - o) - rr;
			if (e < d) { d = e; inner = 0.15 + 0.9 * smoothstep(rr * 0.75, 0.0, length(p - o + vec2(0.06, 0.07))); }
		}
	} else if (k == 11) {               // carne: bistecca con grasso e osso, oppure cosciotto
		solid = true;
		vec3 fat = vec3(1.0, 0.9, 0.78), bone = vec3(0.99, 0.96, 0.87);
		if (fract(data.y * 5.0) > 0.42) {
			d = r - 0.72 - 0.12 * cos(a * 2.0 + 0.6) - 0.07 * sin(a * 3.0 + ph) ;
			float marble = smoothstep(0.1, 0.0, abs(sin(p.x * 6.0 + 2.2 * sin(p.y * 4.0 + ph)) * 0.5)) * smoothstep(0.62, 0.3, r);
			c = mix(mix(c, c * 0.72, smoothstep(0.1, 0.6, r)), fat, max(marble * 0.6, smoothstep(-0.17, -0.12, d)));
			float b = length(p - vec2(-0.24, 0.08));
			c = mix(c, bone, smoothstep(0.23, 0.2, b));
			c = mix(c, vec3(0.78, 0.36, 0.3), smoothstep(0.12, 0.09, b));
			inner = 0.62;
		} else {
			vec2 q = rot(0.7) * p;
			float stick = seg(q, vec2(0.0, 0.1), vec2(0.0, 0.76)) - 0.1;
			float knob = min(length(q - vec2(0.1, 0.8)), length(q - vec2(-0.1, 0.8))) - 0.13;
			float leg = length(vec2(q.x, (q.y + 0.24) * (q.y > -0.24 ? 0.72 : 1.0)) ) - 0.56;
			d = min(min(stick, knob), leg);
			c = mix(bone, mix(c, c * 0.66, smoothstep(-0.3, 0.0, leg)), smoothstep(0.015, -0.015, leg));
			c = mix(c, fat, 0.55 * smoothstep(0.05, 0.0, abs(leg + 0.13)) * step(q.x, 0.0) * step(leg, 0.0));
			inner = 0.62;
		}
	} else if (k == 12) {               // gamberetto: corpo ad arco a segmenti, coda, antenne
		solid = true;
		vec2 q = p - vec2(0.0, 0.16);
		float ang = atan(-q.y, q.x);                      // 0 a destra, cresce in senso antiorario
		float along = clamp((ang + 0.35) / 3.5, 0.0, 1.0); // testa a destra, coda a sinistra
		float thick = mix(0.25, 0.1, along);
		d = max(abs(length(q) - 0.5) - thick, max(-0.35 - ang, ang - 3.0));
		d = min(d, length(q - vec2(0.47, 0.12)) - 0.2);
		vec2 tl = q - vec2(-0.5, -0.06);
		d = min(d, max(length(tl) - 0.4, abs(atan(tl.x, tl.y)) - 0.62));
		inner = 0.3 + 0.35 * smoothstep(0.25, 0.4, abs(fract(along * 6.0) - 0.5)) + 0.35 * step(length(q), 0.5);
		float ant = min(seg(q, vec2(0.52, 0.2), vec2(0.86, 0.62)), seg(q, vec2(0.46, 0.24), vec2(0.6, 0.78))) - 0.022;
		float legs = max(abs(fract(ang * 3.2) - 0.5) - 0.17, max(abs(length(q) - 0.2) - 0.12, max(0.1 - ang, ang - 2.4)));
		d = min(d, min(ant, legs));
		c = mix(c, vec3(0.08, 0.05, 0.08), smoothstep(0.08, 0.055, length(q - vec2(0.53, 0.07))));
	} else if (k == 13) {               // uova di pesce: grappolo di sfere trasparenti con l'embrione
		for (int i = 0; i < 7; i++) {
			float f = float(i);
			vec2 o = i == 6 ? vec2(0.0) : vec2(cos(f * 1.0472 + ph), sin(f * 1.0472 + ph)) * 0.5;
			float e = length(p - o) - 0.285;
			if (e < d) { d = e; inner = 0.25 + smoothstep(0.17, 0.02, length(p - o + 0.06)) * 1.1 + 0.4 * smoothstep(-0.07, 0.0, e); }
		}
		halo = 0.6;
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
	if (solid) {
		// Volume: luce dall'alto, contorno scuro e una leggera ombra sull'acqua.
		vec3 v = c * (0.6 + 0.55 * clamp(inner, -0.2, 1.3)) * (1.0 - 0.38 * smoothstep(-0.085, -0.01, d));
		COLOR = vec4(mix(vec3(0.0, 0.05, 0.08), v + spec * 0.5, body), max(body, 0.3 * smoothstep(0.17, 0.0, d)) * smoothstep(1.0, 0.94, max(abs(p.x), abs(p.y))) * tint.a);
	} else {
		COLOR = vec4(mix(c * 1.15 + 0.1, col + spec, body), max(body * 0.94, h) * tint.a);
	}
}
