shader_type canvas_item;
render_mode unshaded;
// Campo visivo: si vede solo attorno alla creatura, il resto è nero. In più il velo scuro dei fondali.
uniform vec2 view = vec2(1600.0, 900.0);
uniform vec2 center = vec2(800.0, 450.0);
uniform float radius = 500.0;
uniform float dark = 0.0;
uniform float blind = 0.0;
uniform vec4 col : source_color = vec4(0.005, 0.015, 0.05, 1.0);
uniform float hurt = 0.0;
uniform vec4 hurt_col : source_color = vec4(1.0, 0.25, 0.3, 1.0);

void fragment() {
	vec2 p = UV * view;
	float d = distance(p, center);
	float a = max(dark * smoothstep(radius * 0.35, radius * 1.25, d), blind * smoothstep(radius * 0.74, radius * 1.08, d));
	vec2 e = abs(UV * 2.0 - 1.0);
	float edge = smoothstep(0.6, 1.25, length(e * e)) * hurt;
	COLOR = vec4(mix(col.rgb, hurt_col.rgb, edge / max(edge + a, 0.001)), clamp(a + edge * 0.55, 0.0, 0.985));
}
