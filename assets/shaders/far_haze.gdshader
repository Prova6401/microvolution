shader_type canvas_item;
render_mode unshaded;
// Sagome lontanissime: tutto il gruppo sfocato e tinto dall'acqua, con i dettagli che si perdono verso il fondo.
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float blur = 2.6;
uniform vec4 water : source_color = vec4(0.09, 0.36, 0.46, 1.0);
uniform float haze = 0.62;        // quanto l'acqua copre i colori veri

void fragment() {
	vec4 c = textureLod(screen_texture, SCREEN_UV, blur);
	if (c.a > 0.0001) c.rgb /= c.a;
	float light = dot(c.rgb, vec3(0.3, 0.55, 0.15));
	COLOR = vec4(mix(c.rgb, water.rgb * (0.62 + light * 0.9), haze), c.a * COLOR.a);
}
