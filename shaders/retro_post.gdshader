shader_type canvas_item;
// Applied to the low-res 3D view: ordered dithering + colour banding + vignette,
// plus a horizontal smear used for the fast "jump" between distant stations.

uniform float color_levels = 28.0;
uniform float dither_strength = 0.9;
uniform float vignette = 0.55;
uniform float blur_amount : hint_range(0.0, 1.0) = 0.0;
uniform float fade : hint_range(0.0, 1.0) = 0.0;   // 1 = black (cutscenes)

const float BAYER[16] = float[16](
	0.0, 8.0, 2.0, 10.0,
	12.0, 4.0, 14.0, 6.0,
	3.0, 11.0, 1.0, 9.0,
	15.0, 7.0, 13.0, 5.0
);

void fragment() {
	vec4 c;
	if (blur_amount > 0.001) {
		c = vec4(0.0);
		float total = 0.0;
		for (int i = -7; i <= 7; i++) {
			float w = 1.0 - abs(float(i)) / 8.0;
			c += texture(TEXTURE, UV + vec2(float(i) * blur_amount * 0.014, 0.0)) * w;
			total += w;
		}
		c /= total;
	} else {
		c = texture(TEXTURE, UV);
	}
	ivec2 p = ivec2(floor(UV / TEXTURE_PIXEL_SIZE)) % 4;
	float b = (BAYER[p.y * 4 + p.x] / 16.0 - 0.5) * dither_strength;
	vec3 col = floor(c.rgb * color_levels + b + 0.5) / color_levels;
	vec2 d = UV - 0.5;
	col *= 1.0 - dot(d, d) * vignette * 1.6;
	col *= 1.0 - fade;
	COLOR = vec4(col, 1.0);
}
