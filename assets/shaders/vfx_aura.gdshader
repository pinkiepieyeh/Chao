shader_type canvas_item;
render_mode blend_add;
// Rising column of light; UV.y 1 is the ground.
uniform float progress = 0.0;
uniform vec4 color : source_color = vec4(1.0);
uniform vec4 color2 : source_color = vec4(1.0);
uniform float strength = 1.0;
uniform float width = 0.5;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	float x = abs(UV.x * 2.0 - 1.0);
	float h = 1.0 - UV.y;
	float column = smoothstep(1.0, mix(0.2, 0.7, width), x);
	float rise = noise(vec2(UV.x * 6.0, UV.y * 3.0 + progress * 6.0));
	float streaks = pow(noise(vec2(UV.x * 22.0, UV.y * 1.5 + progress * 9.0)), 3.0) * 1.6;
	float top = smoothstep(1.0, 0.25, h);
	float base = exp(-pow((UV.y - 0.92) / 0.06, 2.0)) * smoothstep(1.0, 0.0, x) * 0.9;
	float envelope = smoothstep(0.0, 0.18, progress) * (1.0 - smoothstep(0.55, 1.0, progress));
	vec3 tint = mix(color2.rgb, color.rgb, h);
	COLOR = vec4(tint, clamp((column * top * (0.25 + rise * 0.5 + streaks) + base) * envelope * strength * color.a, 0.0, 1.0));
}
