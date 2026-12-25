shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
varying flat float kind;
varying vec4 tint;
void vertex() { kind = INSTANCE_CUSTOM.x; tint = COLOR; }
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a;
	float add = 0.75;
	if (kind < 0.5) a = pow(max(1.0 - r, 0.0), 1.7);
	else if (kind < 1.5) { a = smoothstep(0.16, 0.0, abs(r - 0.78)) * 0.8 + smoothstep(0.25, 0.0, length(p + vec2(0.3, 0.32))) * 0.8 + smoothstep(0.86, 0.8, r) * 0.1; add = 0.35; }
	else { a = smoothstep(1.0, 0.3, r) * 0.65; add = 0.0; }
	a *= tint.a;
	COLOR = vec4(tint.rgb * a, a * (1.0 - add));
}
