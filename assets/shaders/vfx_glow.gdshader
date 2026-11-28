shader_type canvas_item;
render_mode blend_add;
// Outline glow around a card body. box = body size / quad size.
uniform float progress = 0.0;
uniform vec4 color : source_color = vec4(1.0);
uniform vec4 color2 : source_color = vec4(1.0);
uniform float strength = 1.0;
uniform vec2 box = vec2(0.8, 0.8);
uniform float corner = 0.06;
uniform float width = 0.5;

float rounded(vec2 p, vec2 b, float r) {
	vec2 q = abs(p) - b + r;
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

void fragment() {
	vec2 p = UV - 0.5;
	float d = rounded(p, box * 0.5, corner);
	float spread = mix(0.02, 0.09, width);
	float outside = exp(-max(d, 0.0) / spread * 2.2) * step(0.0, d);
	float rim = exp(-pow(d / 0.006, 2.0));
	float inside = smoothstep(0.0, -0.12, d) * 0.0 + step(d, 0.0) * exp(d / spread * 3.0) * 0.4;
	float pulse = sin(progress * 3.14159);
	float sweep = exp(-pow(fract(atan(p.y, p.x) / 6.2831853 - progress * 1.2) - 0.5, 2.0) * 60.0) * 0.6;
	vec3 tint = mix(color2.rgb, color.rgb, rim);
	COLOR = vec4(tint, clamp((outside + rim + inside + sweep * (outside + rim)) * pulse * strength * color.a, 0.0, 1.0));
}
