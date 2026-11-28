shader_type canvas_item;
render_mode blend_add;
// Rotating command circle: two rings, ticks and a star.
uniform float progress = 0.0;
uniform vec4 color : source_color = vec4(1.0);
uniform vec4 color2 : source_color = vec4(1.0);
uniform float strength = 1.0;
uniform float spin = 1.0;
uniform float width = 0.5;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float appear = 1.0 - pow(1.0 - smoothstep(0.0, 0.3, progress), 3.0);
	float fade = 1.0 - smoothstep(0.6, 1.0, progress);
	float scale = mix(0.75, 1.0, appear);
	r /= scale;
	float a = atan(p.y, p.x);
	float turn = progress * spin * 2.2;
	float line = 0.016 + width * 0.02;
	float outer = exp(-pow((r - 0.9) / line, 2.0));
	float inner = exp(-pow((r - 0.66) / line, 2.0)) * 0.85;
	float ticks = step(0.86, fract((a + turn) * 24.0 / 6.2831853)) * smoothstep(0.74, 0.78, r) * smoothstep(0.86, 0.82, r);
	float sides = 5.0;
	float k = 6.2831853 / sides;
	float sa = mod(a - turn * 0.6 + k * 0.5, k) - k * 0.5;
	float star = exp(-pow((r * cos(sa) - 0.5) / line, 2.0)) * step(r, 0.68);
	float core = exp(-r * r * 10.0) * 0.35;
	float arc = step(0.5, fract((a - turn * 1.4) / 6.2831853 * 3.0)) * exp(-pow((r - 0.78) / (line * 0.7), 2.0)) * 0.7;
	float shape = outer + inner + ticks * 0.8 + star + core + arc;
	vec3 tint = mix(color2.rgb, color.rgb, clamp(outer + star, 0.0, 1.0));
	COLOR = vec4(tint, clamp(shape * appear * fade * strength * color.a, 0.0, 1.0));
}
