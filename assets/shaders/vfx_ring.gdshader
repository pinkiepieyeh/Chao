shader_type canvas_item;
render_mode blend_add;
// Expanding soft ring. progress 0..1 over the layer's life.
uniform float progress = 0.0;
uniform vec4 color : source_color = vec4(1.0);
uniform vec4 color2 : source_color = vec4(1.0);
uniform float width = 0.12;
uniform float strength = 1.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float grow = 1.0 - pow(1.0 - progress, 3.0);
	float radius = mix(0.08, 0.92, grow);
	float w = max(width, 0.02) * mix(1.0, 0.45, progress);
	float ring = exp(-pow((r - radius) / w, 2.0));
	float inner = smoothstep(radius, 0.0, r) * 0.18 * (1.0 - progress);
	float fade = pow(1.0 - progress, 1.4);
	vec3 tint = mix(color2.rgb, color.rgb, ring);
	COLOR = vec4(tint, clamp((ring + inner) * fade * strength * color.a, 0.0, 1.0));
}
