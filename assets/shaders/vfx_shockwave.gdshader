shader_type canvas_item;
// Refraction ring that bends whatever is under it. Skipped at low quality.
uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap;
uniform float progress = 0.0;
uniform vec4 color : source_color = vec4(1.0);
uniform float width = 0.14;
uniform float strength = 1.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float radius = mix(0.05, 0.95, 1.0 - pow(1.0 - progress, 2.5));
	float band = exp(-pow((r - radius) / max(width, 0.03), 2.0));
	float fade = 1.0 - progress;
	vec2 dir = r > 0.0001 ? p / r : vec2(0.0);
	vec2 offset = dir * band * fade * strength * 0.012;
	vec4 under = textureLod(screen_texture, SCREEN_UV - offset, 0.0);
	float edge = smoothstep(1.0, 0.9, r);
	COLOR = vec4(under.rgb + color.rgb * band * fade * 0.1 * strength, edge * clamp(band * 1.6, 0.0, 1.0) * color.a);
}
