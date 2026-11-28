shader_type canvas_item;
render_mode blend_add;
// Beam along U from source (0) to target (1).
uniform float progress = 0.0;
uniform vec4 color : source_color = vec4(1.0);
uniform vec4 color2 : source_color = vec4(1.0, 0.5, 0.2, 1.0);
uniform float width = 0.35;
uniform float strength = 1.0;

float hash(float n) { return fract(sin(n) * 43758.5453); }

void fragment() {
	float v = abs(UV.y * 2.0 - 1.0);
	float t = progress;
	float reach = smoothstep(0.0, 0.25, t);
	float head = step(UV.x, reach);
	float flicker = 0.8 + 0.2 * hash(floor(TIME * 40.0) + floor(UV.x * 18.0));
	float core = exp(-pow(v / (max(width, 0.05) * 0.35), 2.0));
	float glow = exp(-pow(v / max(width, 0.05), 2.0)) * 0.55;
	float fade = 1.0 - smoothstep(0.55, 1.0, t);
	float ends = smoothstep(0.0, 0.03, UV.x) * smoothstep(1.0, 0.97, UV.x);
	vec3 tint = mix(color2.rgb, color.rgb, core);
	COLOR = vec4(tint, clamp((core + glow) * flicker * head * fade * ends * strength * color.a, 0.0, 1.0));
}
