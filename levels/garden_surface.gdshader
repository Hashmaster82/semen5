shader_type spatial;

uniform vec3 base_color : source_color = vec3(0.32, 0.22, 0.18);
uniform vec3 detail_color : source_color = vec3(0.46, 0.32, 0.23);
uniform vec3 grain_scale = vec3(8.0, 1.3, 8.0);
uniform float grain_strength = 1.0;
varying vec3 world_point;

float hash_cell(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.11, 0.37, 0.71));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float grain(vec3 p) {
	vec3 cell = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(hash_cell(cell), hash_cell(cell + vec3(1, 0, 0)), f.x),
			mix(hash_cell(cell + vec3(0, 1, 0)), hash_cell(cell + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash_cell(cell + vec3(0, 0, 1)), hash_cell(cell + vec3(1, 0, 1)), f.x),
			mix(hash_cell(cell + vec3(0, 1, 1)), hash_cell(cell + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	world_point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 p = world_point * grain_scale;
	float broad = grain(p * 0.37);
	float rough = grain(p + vec3(broad * 3.2));
	float detail = grain(p * 3.6);
	float value = clamp(broad * 0.38 + rough * 0.50 + detail * 0.27, 0.0, 1.0);
	ALBEDO = mix(base_color, detail_color, value * grain_strength);
	ROUGHNESS = 0.88;
}
