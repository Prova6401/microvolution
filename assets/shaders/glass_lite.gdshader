shader_type canvas_item;
// Profili Basso/Medio: stessa sagoma e stessi bordi, senza leggere lo schermo.
#include "glass_common.gdshaderinc"

void vertex() { px = VERTEX; }

void fragment() {
	vec2 b = rect_size * 0.5;
	vec2 c = px - b;
	float d = box(c, b, radius);
	float aa = max(fwidth(d), 0.5) * 0.8;
	COLOR = compose(c, b, d, aa, tint.rgb * 1.15, min(tint.a + 0.22, 0.96)) * vec4(1.0, 1.0, 1.0, COLOR.a);
}
