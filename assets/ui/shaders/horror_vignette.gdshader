shader_type canvas_item;

uniform float vignette_strength : hint_range(0.0, 1.0) = 0.62;
uniform float grain_strength : hint_range(0.0, 0.15) = 0.032;
uniform float danger_amount : hint_range(0.0, 1.0) = 0.0;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void fragment() {
	vec2 uv = UV;
	vec2 d = (uv - vec2(0.5)) * vec2(1.18, 1.05);
	float dist = dot(d, d);
	float vig = smoothstep(0.14, 0.72, dist) * vignette_strength;
	float grain = (hash12(uv * vec2(640.0, 360.0) + fract(TIME * 7.3) * 19.0) - 0.5) * grain_strength;
	vec3 edge_col = mix(vec3(0.012, 0.010, 0.014), vec3(0.32, 0.02, 0.02), danger_amount * 0.72);
	float alpha = clamp(vig + danger_amount * smoothstep(0.20, 0.85, dist) * 0.35 + abs(grain) * 0.45, 0.0, 0.88);
	COLOR = vec4(edge_col + vec3(grain), alpha);
}
