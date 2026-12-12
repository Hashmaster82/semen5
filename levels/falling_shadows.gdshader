shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

uniform vec3 ink : source_color = vec3(0.10, 0.065, 0.18);
uniform float lift = 0.0;
uniform float variation = 0.0;
uniform bool bench_shadow = false;

void vertex() {
	float height = 1.0 - UV.y;
	VERTEX.y += lift * (0.5 + height);
	VERTEX.z += sin(height * 6.0 + TIME * 2.1 + variation) * height * 0.28;
	VERTEX.x += sin(height * 5.0 - TIME * 1.7) * height * 0.14;
}

void fragment() {
	vec2 cell = floor(UV * vec2(56.0, 80.0));
	float grain = fract(sin(dot(cell, vec2(37.5, 19.1))) * 4687.6);
	float height = 1.0 - UV.y;
	float drift = sin(height * 5.0 + variation + TIME * 1.2) * height * 0.060;
	float x = UV.x + drift;
	float edge = min(x, 1.0 - x);
	float tip = 0.89 + 0.07 * sin(x * 13.0 + variation) + 0.04 * sin(x * 29.0);
	if (edge < grain * (0.016 + height * 0.06) || height > tip - grain * 0.08) {
		discard;
	}
	if (bench_shadow) {
		float slats = fract(height * 4.4 + 0.22 * sin(x * 4.0 + height * 2.0));
		float posts = min(abs(x - 0.16), abs(x - 0.84));
		if (posts > 0.033 && slats < 0.22 + 0.09 * grain) {
			discard;
		}
	}
	float rim = 1.0 - smoothstep(0.02, 0.13, edge - grain * 0.015);
	ALBEDO = mix(ink * (0.78 + height * 0.40), vec3(0.34, 0.27, 0.44), rim * 0.58 + grain * 0.04);
}
