shader_type canvas_item;
render_mode unshaded;
// Un'unica passata per tutto il cibo: la forma dipende dal tipo in INSTANCE_CUSTOM.x.
uniform float glow = 1.0;
uniform float grow = 1.0;             // cresce con lo sguardo dei colossi: il cibo resta leggibile anche da lontano
varying flat vec4 data;
varying flat vec4 tint;
varying vec2 p;

float seg(vec2 q, vec2 a, vec2 b) { vec2 pa = q - a, ba = b - a; return length(pa - ba * clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0)); }
mat2 rot(float a) { float s = sin(a), c = cos(a); return mat2(vec2(c, s), vec2(-s, c)); }

float ell(vec2 q, vec2 s) { float k = length(q / s); return (k - 1.0) * min(s.x, s.y); }

// Cibi dal numero 14 in poi: batteri, diatomee, piccoli animali.
void creaturelle(int k, vec2 q, float t, float ph, inout vec3 c, inout float d, inout float inner, inout float halo, inout bool solid) {
	float r = length(q), a = atan(q.y, q.x);
	vec2 m = vec2(abs(q.x), q.y);       // metà speculare
	vec3 dark = vec3(0.07, 0.05, 0.09);
	if (k == 14) {                      // batteri: catenella di bastoncelli
		for (int i = 0; i < 4; i++) {
			float f = float(i);
			vec2 o = vec2(-0.45 + 0.32 * f, 0.26 * sin(f * 2.1 + ph));
			vec2 v = 0.17 * vec2(cos(f * 1.3 + ph), sin(f * 1.3 + ph));
			float e = seg(q, o - v, o + v) - 0.15;
			if (e < d) { d = e; inner = 0.35 + 0.7 * smoothstep(0.1, 0.0, length(q - o)); }
		}
		halo = 0.12;
	} else if (k == 15) {               // diatomea: navicella di vetro con le coste
		d = max(abs(q.y) - 0.32 * sqrt(max(1.0 - q.x * q.x / 0.79, 0.0)), abs(q.x) - 0.88);
		inner = 0.25 + 0.5 * smoothstep(0.2, 0.42, abs(fract(q.x * 6.0) - 0.5)) + 0.6 * smoothstep(0.05, 0.02, abs(q.y)) + 0.5 * smoothstep(0.14, 0.05, r);
		halo = 0.18;
	} else if (k == 16) {               // rotifero: calice con la corona di ciglia
		d = min(ell(q - vec2(0.0, 0.08), vec2(0.36, 0.5)), seg(q, vec2(0.0, 0.5), vec2(0.07 * sin(t * 2.0 + ph), 0.88)) - 0.055);
		float crown = length(m - vec2(0.22, -0.46));
		float cil = atan(m.y + 0.46, m.x - 0.22);
		d = min(d, crown - 0.2 - 0.07 * step(0.0, sin(cil * 9.0 - t * 9.0)));
		inner = 0.2 + 0.8 * smoothstep(0.18, 0.05, length(q - vec2(0.05, 0.12))) + 0.5 * smoothstep(0.05, 0.0, abs(crown - 0.13));
		c = mix(c, vec3(0.9, 0.25, 0.3), smoothstep(0.07, 0.04, length(q - vec2(0.0, -0.2))));
	} else if (k == 17) {               // nauplio: gocciolina con tre paia di zampe e un occhio solo
		float beat = 0.16 * sin(t * 8.0 + ph);
		d = ell(q - vec2(0.0, 0.05), vec2(0.34 - 0.16 * smoothstep(0.0, 0.6, q.y), 0.52));
		d = min(d, seg(m, vec2(0.2, -0.2), vec2(0.82, -0.52 + beat)) - 0.05);
		d = min(d, seg(m, vec2(0.25, 0.0), vec2(0.8, 0.12 - beat)) - 0.045);
		d = min(d, seg(m, vec2(0.18, 0.2), vec2(0.56, 0.56 + beat)) - 0.04);
		d = min(d, seg(m, vec2(0.05, 0.45), vec2(0.13, 0.86)) - 0.03);
		inner = 0.3 + 0.5 * smoothstep(0.3, 0.05, length(q - vec2(0.0, 0.12)));
		c = mix(c, vec3(0.85, 0.12, 0.18), smoothstep(0.1, 0.07, length(q - vec2(0.0, -0.27))));
	} else if (k == 18) {               // verme: anelli che ondeggiano
		solid = true;
		float cy = 0.24 * sin(q.x * 4.6 + t * 3.0 + ph);
		float w = 0.17 * sqrt(max(1.0 - pow(abs(q.x) / 0.9, 4.0), 0.0));
		d = max((abs(q.y - cy) - w) * 0.8, abs(q.x) - 0.88);
		inner = 0.3 + 0.35 * smoothstep(0.1, 0.4, abs(fract(q.x * 6.5) - 0.5)) + 0.35 * smoothstep(0.12, 0.0, abs(q.y - cy + 0.06));
		c = mix(c, c * vec3(1.0, 0.72, 0.7), smoothstep(0.06, 0.03, abs(q.x - 0.36)));
	} else if (k == 19) {               // chiocciola: guscio a spirale e piede
		solid = true;
		vec2 h = q - vec2(-0.08, -0.12);
		float hr = length(h);
		float foot = seg(q, vec2(-0.6, 0.52), vec2(0.56, 0.5)) - 0.15;
		foot = min(foot, seg(q, vec2(0.56, 0.44), vec2(0.7, 0.16)) - 0.11);
		foot = min(foot, min(seg(q, vec2(0.66, 0.14), vec2(0.62, -0.14)), seg(q, vec2(0.74, 0.14), vec2(0.86, -0.08))) - 0.03);
		float shell = hr - 0.54;
		float turns = fract(log(max(hr, 0.02)) * 1.25 - atan(h.y, h.x) / 6.2831);
		d = min(shell, foot);
		inner = 0.35 + 0.45 * smoothstep(0.0, 0.6, turns);
		vec3 skin = vec3(0.94, 0.86, 0.72);
		c = shell < 0.0 ? mix(c, c * 0.4, smoothstep(0.12, 0.0, min(turns, 1.0 - turns))) : skin;
	} else if (k == 20) {               // cozza: due valve blu socchiuse
		solid = true;
		float y = clamp((q.y + 0.82) / 1.64, 0.0, 1.0);
		float hw = 0.52 * pow(sin(pow(y, 0.72) * 3.14159), 0.62);
		d = max(abs(q.x) - hw, abs(q.y) - 0.82) * 0.85;
		float g = length(q - vec2(0.0, -0.86));
		inner = 0.3 + 0.4 * smoothstep(0.15, 0.45, abs(fract(g * 5.5) - 0.5)) + 0.5 * smoothstep(0.4, 0.0, length(q - vec2(-0.2, -0.05)));
		c = mix(c, vec3(1.0, 0.62, 0.3), smoothstep(0.055, 0.03, abs(q.x)) * smoothstep(-0.55, -0.1, q.y) * smoothstep(0.72, 0.6, q.y));
	} else if (k == 21) {               // granchio: corazza, chele, zampe
		solid = true;
		float sway = 0.05 * sin(t * 5.0 + ph);
		d = ell(q - vec2(0.0, 0.08), vec2(0.46, 0.33));
		inner = 0.35 + 0.4 * smoothstep(0.3, 0.0, length(q - vec2(-0.1, -0.06))) - 0.2 * smoothstep(0.05, 0.0, abs(length(m - vec2(0.14, 0.12)) - 0.1));
		float legs = min(min(seg(m, vec2(0.36, 0.12), vec2(0.8, 0.12 + sway)), seg(m, vec2(0.34, 0.2), vec2(0.76, 0.42 - sway))), seg(m, vec2(0.26, 0.28), vec2(0.6, 0.68 + sway))) - 0.045;
		float arm = seg(m, vec2(0.36, -0.06), vec2(0.6, -0.34)) - 0.065;
		vec2 h = m - vec2(0.55, -0.6);
		float claw = max(length(h) - 0.24, 0.13 - length(h - vec2(-0.06, -0.17)));
		float e = min(min(legs, arm), claw);
		if (e < d) { d = e; inner = 0.5; }
		float eye = length(m - vec2(0.15, -0.3)) - 0.075;
		if (eye < d) { d = eye; }
		c = mix(c, dark, smoothstep(0.01, -0.015, eye));
	} else if (k == 22) {               // stella marina: cinque braccia puntinate
		solid = true;
		float arm = pow(0.5 + 0.5 * cos(a * 5.0), 1.6);
		d = (r - 0.3 - 0.54 * arm) * 0.6;
		float mid = smoothstep(0.1, 0.03, abs(sin(a * 2.5)) * r);
		inner = 0.3 + 0.3 * mid + 0.55 * smoothstep(0.24, 0.38, abs(fract(r * 5.6) - 0.5)) * mid;
	} else if (k == 23) {               // polipo di corallo: corolla di tentacoli
		float s = cos(a * 9.0 + 0.6 * sin(t * 1.3 + ph));
		d = (r - 0.5 - 0.26 * smoothstep(-0.4, 0.9, s)) * 0.8;
		inner = 0.3 + 0.55 * smoothstep(0.55, 0.8, r) + 0.4 * smoothstep(0.1, 0.0, abs(r - 0.28)) - 0.5 * smoothstep(0.14, 0.06, r);
		halo = 0.16;
	} else if (k == 24) {               // riccio: aculei tutto intorno
		solid = true;
		float s = abs(fract(a * 15.0 / 6.2831 + 0.03 * sin(t + ph)) - 0.5) * 2.0;
		float len = 0.9 - 0.12 * step(0.5, fract(floor(a * 15.0 / 6.2831 + 0.03 * sin(t + ph)) * 0.5));
		d = min(r - 0.44, max((s - 0.12 - 0.85 * (1.0 - r / len)) * r * 0.2, r - len));
		inner = 0.3 + 0.6 * smoothstep(0.4, 0.0, r) + 0.9 * smoothstep(0.42, 0.7, r) + 0.35 * smoothstep(0.3, 0.45, abs(fract(a * 10.0 / 6.2831) - 0.5)) * step(r, 0.4);
	} else if (k == 25) {               // sargasso: rametto con foglie e vesciche d'aria
		solid = true;
		d = abs(q.y - 0.09 * sin(q.x * 4.0 + ph)) - 0.045;
		d = max(d, abs(q.x) - 0.86);
		inner = 0.15;
		for (int i = 0; i < 6; i++) {
			float f = float(i);
			float side = mod(f, 2.0) * 2.0 - 1.0;
			vec2 o = vec2(-0.68 + 0.27 * f, 0.09 * sin((-0.68 + 0.27 * f) * 4.0 + ph));
			vec2 l = rot(-side * (0.95 + 0.12 * sin(t * 1.2 + f + ph))) * (q - o) - vec2(0.27, 0.0);
			float e = max(abs(l.y) - 0.13 * (1.0 - l.x * l.x / 0.09) * (1.0 + 0.18 * sin(l.x * 40.0)), abs(l.x) - 0.3);
			if (e < d) { d = e; inner = 0.25 + 0.5 * smoothstep(0.035, 0.01, abs(l.y)); }
			float b = length(q - o - vec2(0.1, -side * 0.17)) - 0.1;
			if (b < d) { d = b; inner = 0.75 + 0.4 * smoothstep(0.07, 0.0, length(q - o - vec2(0.07, -side * 0.17 - 0.03))); }
		}
	} else if (k == 26) {               // medusina: campana che pulsa e tentacoli
		float pulse = 1.0 + 0.09 * sin(t * 2.6 + ph);
		vec2 b = (q - vec2(0.0, -0.12)) / vec2(pulse, 1.0);
		d = max(ell(b, vec2(0.56, 0.6)), b.y - 0.1 - 0.05 * cos(b.x * 17.0));
		inner = 0.1 + 0.7 * smoothstep(0.1, 0.0, abs(ell(b, vec2(0.56, 0.6)) + 0.06)) + 0.6 * smoothstep(0.12, 0.04, length(vec2(abs(b.x) - 0.17, b.y + 0.22)));
		float wave = 0.05 * sin(q.y * 11.0 - t * 3.0 + ph) * smoothstep(0.0, 0.5, q.y);
		float th = abs(fract((q.x + wave) * 4.2 + 0.5) - 0.5) / 4.2 - 0.022 * (1.2 - q.y);
		d = min(d, max(th, max(max(-0.05 - q.y, q.y - 0.86 + abs(q.x) * 0.5), abs(q.x) - 0.42)));
		halo = 0.4;
	} else if (k == 27) {               // krill: gamberetto sottile, occhio grande, zampette fitte
		float cy = 0.22 * q.x * q.x - 0.06;
		float w = mix(0.17, 0.05, smoothstep(0.35, -0.75, q.x));
		d = max(abs(q.y - cy) - w, abs(q.x) - 0.74);
		d = min(d, max(max(abs(fract(q.x * 7.0 + 0.2 * sin(t * 6.0 + ph)) - 0.5) / 7.0 - 0.02, abs(q.y - cy - 0.24) - 0.14), abs(q.x - 0.08) - 0.44));
		d = min(d, seg(q, vec2(-0.7, 0.05), vec2(-0.92, -0.12)) - 0.05);
		d = min(d, seg(q, vec2(-0.7, 0.05), vec2(-0.92, 0.2)) - 0.05);
		d = min(d, seg(q, vec2(0.68, 0.02), vec2(0.94, -0.26)) - 0.022);
		inner = 0.3 + 0.6 * smoothstep(0.15, 0.4, abs(fract(q.x * 5.0) - 0.5));
		c = mix(c, dark, smoothstep(0.11, 0.08, length(q - vec2(0.6, 0.0))));
		halo = 0.2;
	} else if (k == 28) {               // acciuga: pesciolino d'argento
		solid = true;
		float bend = 0.09 * sin(t * 7.0 + ph) * (0.6 - q.x);
		float y = q.y - bend * 0.7;
		d = ell(vec2(q.x - 0.12, y), vec2(0.72, 0.24));
		vec2 l = vec2(q.x + 0.56, y);
		d = min(d, max(max(abs(l.y) - 0.34 * smoothstep(0.08, -0.32, l.x) - 0.03, l.x - 0.06), max(-0.34 - l.x, -l.x - 0.2 - abs(l.y) * 0.5)));
		inner = 0.55 + 0.3 * smoothstep(0.0, 0.16, y);
		c = mix(c, vec3(0.16, 0.36, 0.52), smoothstep(-0.02, -0.12, y));
		c = mix(c, vec3(1.0, 0.86, 0.45), 0.8 * smoothstep(0.04, 0.015, abs(y + 0.03)) * step(q.x, 0.55));
		c = mix(c, dark, smoothstep(0.075, 0.05, length(vec2(q.x - 0.62, y + 0.05))));
	} else if (k == 29) {               // calamaro: mantello a punta, pinne, tentacoli
		solid = true;
		d = max(abs(q.y) - 0.24 * sqrt(clamp((0.92 - q.x) / 0.9, 0.0, 1.0)), max(q.x - 0.9, -0.12 - q.x));
		d = min(d, max(abs(q.y) - 0.44 * smoothstep(0.9, 0.56, q.x) * smoothstep(0.34, 0.5, q.x), 0.36 - q.x));
		d = min(d, ell(q - vec2(-0.2, 0.0), vec2(0.2, 0.19)));
		inner = 0.35 + 0.45 * smoothstep(0.2, 0.0, abs(q.y + 0.05));
		for (int i = 0; i < 5; i++) {
			float f = float(i) - 2.0;
			float y = f * (0.07 + 0.09 * smoothstep(-0.3, -0.9, q.x)) + 0.05 * sin(q.x * 9.0 + t * 4.0 + f + ph) * smoothstep(-0.3, -0.7, q.x);
			d = min(d, max(abs(q.y - y) - 0.035, max(q.x + 0.3, -0.9 + 0.12 * abs(f) - q.x)));
		}
		c = mix(c, c * 0.55, smoothstep(0.25, 0.4, sin(q.x * 23.0) * sin(q.y * 21.0 + ph)) * step(-0.1, q.x));
		c = mix(c, dark, smoothstep(0.08, 0.055, length(vec2(q.x + 0.22, abs(q.y) - 0.12))));
	} else if (k == 31) {               // stella d'oro
		float arm = pow(0.5 + 0.5 * cos(a * 5.0 + 1.5708), 1.4);
		d = (r - 0.34 - 0.36 * arm) * 0.72;
		inner = 0.5 + 0.7 * smoothstep(0.45, 0.0, r) + 0.35 * step(0.0, sin(a * 5.0 + 1.5708));
		c = mix(c, vec3(1.0, 0.96, 0.72), smoothstep(0.35, 0.0, r));
		halo = 0.9;
	} else {                            // perla: madreperla che cambia colore
		d = r - 0.5;
		inner = 0.55 + 0.7 * smoothstep(0.5, 0.0, length(q - vec2(-0.14, -0.16)));
		c = mix(c, 0.75 + 0.25 * cos(vec3(0.0, 2.1, 4.2) + a + r * 7.0 + t * 0.7 + ph), 0.45 * smoothstep(0.05, 0.5, r));
		halo = 0.7;
	}
}

// Dal numero 38: carne decomposta, fitoplancton, alghe basse, neve marina.
void sostanze(int k, vec2 q, float t, float ph, inout vec3 c, inout float d, inout float inner, inout float halo, inout bool solid) {
	float r = length(q), a = atan(q.y, q.x);
	if (k == 38) {                      // brandello con una costola, macchiato e coperto di puntini
		solid = true;
		d = r - 0.56 - 0.12 * sin(a * 3.0 + ph) - 0.07 * sin(a * 7.0 - ph) - 0.03 * sin(a * 13.0);
		inner = 0.35 + 0.35 * sin(q.x * 7.0 + ph) * sin(q.y * 8.0);
		c = mix(c, vec3(0.42, 0.5, 0.3), 0.6 * smoothstep(0.1, 0.5, sin(q.x * 5.0 + ph * 2.0) * sin(q.y * 4.6 - ph)));
		for (int i = 0; i < 3; i++) {
			float x = -0.28 + 0.28 * float(i);
			float rib = seg(q, vec2(x - 0.06, -0.4), vec2(x + 0.06, 0.4)) - 0.05;
			c = mix(c, vec3(0.93, 0.9, 0.78), smoothstep(0.03, -0.01, rib));
			inner = mix(inner, 0.7, smoothstep(0.03, -0.01, rib));
		}
		d = min(d, length(q - vec2(0.72 * cos(t * 0.6 + ph), 0.72 * sin(t * 0.6 + ph))) - 0.05);
	} else if (k == 39) {               // nuvoletta di cellule verdi, trasparenti
		for (int i = 0; i < 8; i++) {
			float f = float(i);
			vec2 o = 0.62 * sqrt((f + 0.5) / 8.0) * vec2(cos(f * 2.4 + ph), sin(f * 2.4 + ph)) + 0.05 * vec2(sin(t + f), cos(t * 0.9 + f * 2.0));
			float rr = 0.15 + 0.05 * mod(f, 3.0);
			float e = length(q - o) - rr;
			if (e < d) { d = e; inner = 0.2 + 0.9 * smoothstep(rr * 0.5, 0.0, length(q - o)) + 0.5 * smoothstep(0.04, 0.0, abs(e + 0.03)); }
		}
		halo = 0.45;
	} else if (k == 40) {               // tappeto di alghe basse: cuscinetto di fili corti
		solid = true;
		float base = max(abs(q.x) - 0.78, abs(q.y - 0.5) - 0.16);
		d = base;
		inner = 0.1;
		for (int i = 0; i < 9; i++) {
			float f = float(i) - 4.0;
			float top = 0.75 - 0.07 * abs(f) + 0.12 * fract(f * 0.37 + ph);
			float e = seg(q, vec2(f * 0.17, 0.45), vec2(f * 0.21 + 0.06 * sin(t * 1.3 + f + ph), 0.45 - top)) - 0.075;
			if (e < d) { d = e; inner = 0.25 + 0.6 * clamp((0.45 - q.y) / 0.9, 0.0, 1.0); }
		}
	} else {                            // neve marina: fiocco sfilacciato
		float arm = pow(0.5 + 0.5 * cos(a * 7.0 + 1.6 * sin(r * 6.0 + ph)), 2.0);
		d = r - 0.26 - 0.4 * arm - 0.05 * sin(a * 17.0 + ph);
		inner = 0.75 * smoothstep(0.4, 0.0, r) + 0.3 * sin(q.x * 15.0 + ph) * sin(q.y * 13.0);
		halo = 0.3;
	}
}

// Dal numero 32: potenziamenti. Una bolla di vetro col suo simbolo, sempre dritta.
vec4 boost(int k, vec2 q, float t, float ph, vec3 c) {
	float r = length(q), a = atan(q.y, q.x), s = 1.0;
	vec2 m = vec2(abs(q.x), q.y);
	vec3 ink = vec3(1.0);
	if (k == 32) {                      // calamita: ferro di cavallo con le punte bianche
		s = min(max(abs(length(q - vec2(0.0, 0.05)) - 0.27) - 0.1, 0.05 - q.y), max(abs(m.x - 0.27) - 0.1, max(q.y - 0.05, -0.4 - q.y)));
		ink = mix(vec3(1.0, 0.34, 0.46), vec3(1.0), step(q.y, -0.2));
	} else if (k == 33) {               // punti doppi: x2
		s = min(seg(q, vec2(-0.45, 0.02), vec2(-0.17, 0.3)), seg(q, vec2(-0.45, 0.3), vec2(-0.17, 0.02))) - 0.05;
		s = min(s, min(seg(q, vec2(0.02, -0.16), vec2(0.1, -0.32)), seg(q, vec2(0.1, -0.32), vec2(0.3, -0.32))) - 0.06);
		s = min(s, min(seg(q, vec2(0.3, -0.32), vec2(0.4, -0.15)), seg(q, vec2(0.4, -0.15), vec2(0.03, 0.3))) - 0.06);
		s = min(s, seg(q, vec2(0.03, 0.3), vec2(0.42, 0.3)) - 0.06);
	} else if (k == 34) {               // turbo: doppia freccia
		vec2 v = vec2(q.x - 0.03 * sin(t * 6.0 + ph), abs(q.y));
		s = min(seg(v, vec2(0.02, 0.0), vec2(-0.26, 0.32)), seg(v, vec2(0.4, 0.0), vec2(0.12, 0.32))) - 0.075;
	} else if (k == 35) {               // scudo
		float hw = 0.34 * (q.y < 0.0 ? 1.0 : sqrt(max(1.0 - q.y * q.y / 0.2, 0.0)));
		s = max(abs(q.x) - hw, -0.36 - q.y);
		ink = mix(vec3(0.75, 0.92, 1.0), vec3(1.0), step(0.0, q.x));
	} else if (k == 36) {               // banchetto: un grappolo di bocconi
		s = min(length(m - vec2(0.22, 0.0)) - 0.16, min(length(q - vec2(0.0, -0.3)) - 0.16, length(m - vec2(0.12, 0.29)) - 0.16));
		ink = mix(vec3(0.7, 1.0, 0.75), vec3(1.0), step(q.y, -0.1));
	} else {                            // onda d'urto: cerchi che si allargano
		s = max(abs(fract(r * 4.2 - t * 0.8) - 0.5) / 4.2 - 0.045, r - 0.52);
	}
	float px = fwidth(r) * 1.3, pulse = 0.5 + 0.5 * sin(t * 3.0 + ph);
	float inside = smoothstep(px, -px, r - 0.72);
	float ring = smoothstep(0.07, 0.03, abs(r - 0.7));
	float mark = smoothstep(px, -px, s);
	float shine = smoothstep(0.05, 0.0, abs(r - 0.56)) * smoothstep(0.5, 0.95, cos(a + 2.2));
	vec3 col = mix(c * (0.22 + 0.25 * r), c * 1.1 + 0.12, ring);
	col = mix(col * (1.0 - 0.5 * smoothstep(0.09, 0.0, s) * inside), ink, mark);
	float halo = exp(-max(r - 0.72, 0.0) * 9.0) * (0.35 + 0.3 * pulse) * glow * smoothstep(1.0, 0.82, r);
	return vec4(mix(c * 1.2 + 0.1, col + shine * 0.5, inside), max(inside * 0.9, halo));
}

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
	else if (k == 17 || k == 27 || k == 28 || k == 29) turn = ph + 0.35 * sin(TIME * 0.8 + ph); // chi nuota guarda avanti
	else if (k == 26) turn = 0.35 * sin(TIME * 0.6 + ph);                                   // medusa: campana in alto
	else if (k >= 18 && k <= 25) turn = ph + 0.12 * sin(TIME * 0.5 + ph);                   // chi sta sul fondo quasi non si muove
	else if (k == 40) turn = (data.y - 0.5) * 0.7;                                          // alghe basse: attaccate al fondo
	else if (k == 38) turn = ph + 0.12 * sin(TIME * 0.4 + ph);                              // carne decomposta: pesa
	if (k >= 32 && k < 38) turn = 0.0;
	VERTEX = rot(turn) * VERTEX * (1.0 + (k >= 8 ? 0.02 : 0.06) * sin(TIME * 2.0 + ph));
	VERTEX *= data.z * grow;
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
	} else if (k >= 38) {
		sostanze(k, p, TIME, ph, c, d, inner, halo, solid);
	} else if (k >= 14) {
		creaturelle(k, p, TIME, ph, c, d, inner, halo, solid);
	} else {                            // elica di DNA
		float w = sin(p.x * 5.6 + TIME * 2.2 + ph);
		float x = smoothstep(0.86, 0.74, abs(p.x));
		float s1 = abs(p.y - w * 0.36), s2 = abs(p.y + w * 0.36);
		float rung = smoothstep(0.03, 0.01, abs(fract(p.x * 3.4) - 0.5) / 3.4) * step(abs(p.y), abs(w) * 0.36);
		d = min(min(s1, s2) - 0.085, mix(0.6, -0.07, rung)) + (1.0 - x);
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
	if (k >= 32 && k < 38) COLOR = boost(k, p, TIME, ph, tint.rgb);
}
