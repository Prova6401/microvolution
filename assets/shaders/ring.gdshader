shader_type canvas_item;
render_mode unshaded;
// Anello di luce nell'acqua: filo chiaro, alone morbido, riflessi che girano e un velo appena visibile dentro.
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float an = atan(p.y, p.x);
	float d = r - 0.72;
	float core = exp(-d * d * 3400.0);
	float glow = exp(-abs(d) * 11.0);
	float swirl = 0.62 + 0.38 * sin(an * 3.0 + TIME * 2.2) * sin(an * 5.0 - TIME * 1.3);
	float film = smoothstep(0.1, 0.72, r) * step(r, 0.72) * 0.09;
	float a = (core * (0.7 + 0.3 * swirl) + glow * swirl * 0.42 + film) * (1.0 - smoothstep(0.88, 1.0, r));
	COLOR = vec4(mix(COLOR.rgb, vec3(1.0), core * 0.75), clamp(a, 0.0, 1.0) * COLOR.a);
}
