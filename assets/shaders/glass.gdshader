shader_type canvas_item;
// Profili Alto/Ultra: rifrazione e sfocatura da un'unica copia dello schermo condivisa da tutti i vetri.
#include "glass_common.gdshaderinc"
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float blur = 2.6;
uniform float refraction = 14.0;

void vertex() { px = VERTEX; }

void fragment() {
	vec2 b = rect_size * 0.5;
	vec2 c = px - b;
	float d = box(c, b, radius);
	float aa = max(fwidth(d), 0.5) * 0.8;
	float lens = smoothstep(-18.0, 0.0, d);
	vec2 n = normal_at(c, b, radius);
	vec2 off = n * lens * lens * refraction * SCREEN_PIXEL_SIZE * (1.0 - press * 0.6);
	vec3 bg;
	bg.g = textureLod(screen_tex, SCREEN_UV - off, blur).g;
	bg.r = textureLod(screen_tex, SCREEN_UV - off * 1.18, blur).r;
	bg.b = textureLod(screen_tex, SCREEN_UV - off * 0.84, blur).b;
	COLOR = compose(c, b, d, aa, bg, 1.0) * vec4(1.0, 1.0, 1.0, COLOR.a);
}
