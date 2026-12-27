shader_type canvas_item;
// Ombra leggera ai bordi: rende leggibili punti e classifica senza riquadri. Con poca vita i bordi pulsano di rosso.
uniform float danger = 0.0;
uniform float calm = 0.0;

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float top = pow(1.0 - UV.y, 5.0) * 0.5;
	float corners = smoothstep(0.75, 1.5, length(q * vec2(0.95, 1.0))) * 0.34;
	float a = max(top, corners);
	vec3 c = vec3(0.0, 0.045, 0.075);
	float beat = mix(0.72 + 0.28 * sin(TIME * 5.2), 0.85, calm);
	float red = smoothstep(0.55, 1.35, length(q * vec2(0.92, 0.98))) * danger * beat;
	COLOR = vec4(mix(c, vec3(0.78, 0.09, 0.13), clamp(red / max(red + a * 0.6, 0.001), 0.0, 1.0)), max(a, red * 0.75));
}
