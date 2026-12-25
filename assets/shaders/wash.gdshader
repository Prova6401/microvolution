shader_type canvas_item;
render_mode unshaded;
// Transizione tra schermate: una massa d'acqua piena di bolle copre e scopre la scena.
uniform float amount = 0.0;
uniform vec2 view = vec2(1600.0, 900.0);
float h(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
void fragment() {
	vec2 p = UV * view / 130.0;
	float field = 0.0;
	for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
		vec2 i = floor(p) + vec2(float(x), float(y));
		vec2 c = i + vec2(h(i), h(i + 7.3));
		float grow = clamp(amount * 2.4 - h(i + 3.1) * 0.7 - (1.0 - UV.y) * 0.7, 0.0, 1.0);
		field = max(field, smoothstep(grow * 1.35, grow * 1.35 - 0.06, length(p - c)) * step(0.001, grow));
	}
	COLOR = vec4(mix(vec3(0.012, 0.07, 0.1), vec3(0.02, 0.14, 0.18), UV.y), max(field, smoothstep(0.9, 1.0, amount)));
}
