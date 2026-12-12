shader_type spatial;
render_mode unshaded, fog_disabled;

varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float bank = 9.0 * sin(world_position.z * 0.014) + 4.0 * sin(world_position.z * 0.044);
	float river_distance = abs(world_position.x - bank);
	float water = 1.0 - smoothstep(2.75, 3.15, river_distance);
	float gravel = 1.0 - smoothstep(3.2, 4.25, river_distance);
	float large_patches = sin(world_position.x * 0.092 + sin(world_position.z * 0.096) * 2.4)
		* cos(world_position.z * 0.073) * 0.5 + 0.5;
	float grasses = sin(world_position.x * 0.43 + world_position.z * 0.57)
		* sin(world_position.z * 0.48 - world_position.x * 0.63) * 0.5 + 0.5;
	float waves = 0.5 + 0.5 * sin(world_position.z * 2.1 + sin(world_position.x * 2.3) - TIME * 1.6);
	vec3 meadow = mix(vec3(0.075, 0.19, 0.18), vec3(0.23, 0.37, 0.19), large_patches);
	meadow *= 0.89 + grasses * 0.16;
	vec3 stream = mix(vec3(0.09, 0.32, 0.42), vec3(0.32, 0.62, 0.64), waves * 0.58);
	vec3 shore = mix(meadow, vec3(0.39, 0.36, 0.22), gravel * 0.73);
	vec3 ground = mix(shore, stream, water);
	float mist = 1.0 - exp(-length(VERTEX) * 0.0032);
	ALBEDO = mix(ground, vec3(0.54, 0.51, 0.67), mist);
}
