shader_type canvas_item;
render_mode unshaded;
// Camera Evolutiva: membrana circolare con petali, doppia elica e avanzamento dell'attivazione.
uniform float progress = 0.0;
uniform float near = 0.0;
uniform vec4 accent : source_color = vec4(0.37, 0.95, 0.86, 1.0);

void fragment() {
	vec2 p = (UV * 2.0 - 1.0) * 1.25;
	float r = length(p), a = atan(p.y, p.x), t = TIME;
	float wob = 0.018 * sin(a * 7.0 + t * 1.1) + 0.012 * sin(a * 11.0 - t * 0.8);
	float edge = smoothstep(0.035, 0.0, abs(r - 0.94 - wob));
	float skin = smoothstep(0.96, 0.6, r + wob) * (0.09 + 0.05 * near) + smoothstep(0.22, 0.0, abs(r - 0.92 - wob)) * 0.24;
	float petals = smoothstep(0.05, 0.0, abs(r - 0.66 - 0.13 * cos(a * 6.0 + t * 0.35))) * 0.5 + smoothstep(0.03, 0.0, abs(r - 0.42 - 0.07 * cos(a * 6.0 - t * 0.5))) * 0.4;
	float w = sin(p.y * 13.0 + t * 1.8) * 0.13;
	float in_h = smoothstep(0.34, 0.28, abs(p.y));
	float helix = (smoothstep(0.022, 0.006, abs(p.x - w)) + smoothstep(0.022, 0.006, abs(p.x + w))) * in_h;
	helix += smoothstep(0.012, 0.0, abs(fract(p.y * 9.0) - 0.5) / 9.0) * step(abs(p.x), abs(w)) * in_h * 0.6;
	float cells = smoothstep(0.05, 0.02, length(vec2(r - 0.94, (fract(a / 6.2832 * 12.0 + t * 0.012) - 0.5) * 0.49 * r)));
	float bar = progress * 6.2832;
	float arc = smoothstep(0.03, 0.015, abs(r - 1.05)) * step(mod(a + 1.5708, 6.2832), bar);
	float halo = exp(-abs(r - 0.94) * 7.0) * 0.22;
	float v = edge * 0.85 + petals * (0.55 + 0.45 * near) + helix * 0.95 + cells;
	COLOR = vec4(accent.rgb * (0.75 + v * 0.45) + vec3(1.0) * (cells * 0.35 + helix * 0.2 + arc * 0.4), clamp(skin + v * 0.8 + halo + arc, 0.0, 1.0) * smoothstep(1.25, 1.12, r));
}
