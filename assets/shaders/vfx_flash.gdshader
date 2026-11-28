shader_type canvas_item;
render_mode blend_add;
// Bright radial burst with soft rays.
uniform float progress = 0.0;
uniform vec4 color : source_color = vec4(1.0);
uniform vec4 color2 : source_color = vec4(1.0, 0.6, 0.2, 1.0);
uniform float strength = 1.0;
uniform float spin = 0.0;
uniform float seed = 0.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x) + spin * progress;
	float grow = mix(0.35, 1.0, 1.0 - pow(1.0 - progress, 4.0));
	float core = exp(-pow(r / (0.22 * grow), 2.0));
	float rays = pow(max(0.0, sin(a * 7.0 + seed) * sin(a * 3.0 - seed * 1.7)), 6.0);
	rays *= smoothstep(grow, 0.0, r) * 0.9;
	float halo = exp(-pow(r / (0.6 * grow), 2.0)) * 0.35;
	float fade = pow(1.0 - progress, 2.0);
	vec3 tint = mix(color2.rgb, color.rgb, clamp(core * 1.4, 0.0, 1.0));
	COLOR = vec4(tint, clamp((core + rays + halo) * fade * strength * color.a, 0.0, 1.0));
}
