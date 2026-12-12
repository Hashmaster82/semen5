shader_type canvas_item;
render_mode unshaded;

uniform float strength : hint_range(0.0, 1.0) = 0.0;
uniform float wind : hint_range(-0.20, 0.20) = 0.0;

float hash(vec2 point) {
	return fract(sin(dot(point, vec2(127.1, 311.7))) * 43758.5453);
}

float flakes(vec2 uv, vec2 grid, float fall, float drift, float radius, float cutoff) {
	vec2 flow = vec2((drift + wind) * TIME, fall * TIME);
	vec2 cells = (uv - flow) * grid;
	vec2 cell = floor(cells);
	float seed = hash(cell);
	vec2 flake = vec2(0.25 + 0.50 * seed, 0.23 + 0.54 * hash(cell + 23.15));
	flake.x += 0.13 * sin(TIME * (2.0 + seed) + 31.0 * seed);
	vec2 offset = fract(cells) - flake;
	offset.x += offset.y * 0.31;
	offset.y *= 0.59 + 0.17 * seed;
	float distance_to_flake = length(offset);
	float soft_edge = 1.0 - smoothstep(radius * 0.45, radius, distance_to_flake);
	return soft_edge * step(cutoff, seed);
}

void fragment() {
	float distant = flakes(UV, vec2(42.0, 24.0), 0.155, -0.053, 0.083, 0.32) * 0.43;
	float middle = flakes(UV + vec2(0.37, 0.21), vec2(24.0, 14.0), 0.31, -0.11, 0.092, 0.39) * 0.67;
	float near = flakes(UV + vec2(0.81, 0.55), vec2(11.0, 7.0), 0.61, -0.21, 0.092, 0.55) * 0.60;
	COLOR = vec4(0.91, 0.96, 1.0, min(0.89, distant + middle + near) * strength);
}
