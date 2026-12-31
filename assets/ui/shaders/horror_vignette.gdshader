shader_type canvas_item;

uniform float vignette_strength : hint_range(0.0, 1.0) = 0.58;
uniform float danger_amount : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	// Ultra-lightweight radial horror vignette (zero noise loops for 60 FPS mobile!)
	vec2 d = (UV - vec2(0.5)) * vec2(1.16, 1.04);
	float dist = dot(d, d);
	float vig = smoothstep(0.16, 0.72, dist) * vignette_strength;
	vec3 edge_col = mix(vec3(0.012, 0.010, 0.014), vec3(0.32, 0.02, 0.02), danger_amount * 0.72);
	float alpha = clamp(vig + danger_amount * smoothstep(0.22, 0.85, dist) * 0.34, 0.0, 0.86);
	COLOR = vec4(edge_col, alpha);
}
