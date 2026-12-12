shader_type sky;

float hash(vec2 point) {
	return fract(sin(dot(point, vec2(127.1, 311.7))) * 43758.5453);
}

float noise_field(vec2 point) {
	vec2 cell = floor(point);
	vec2 blend = smoothstep(vec2(0.0), vec2(1.0), fract(point));
	return mix(mix(hash(cell), hash(cell + vec2(1.0, 0.0)), blend.x),
		mix(hash(cell + vec2(0.0, 1.0)), hash(cell + vec2(1.0)), blend.x), blend.y);
}

void sky() {
	float height = EYEDIR.y;
	vec3 sun = normalize(vec3(-0.54, 0.18, -1.0));
	float facing = max(0.0, dot(EYEDIR, sun));
	vec3 zenith = vec3(0.16, 0.36, 0.66);
	vec3 horizon = mix(vec3(0.67, 0.52, 0.66), vec3(1.0, 0.67, 0.36), pow(facing, 6.0));
	vec3 sky_color = mix(horizon, zenith, smoothstep(-0.06, 0.54, height));
	sky_color += vec3(0.25, 0.12, 0.025) * pow(facing, 55.0);
	sky_color = mix(sky_color, vec3(1.0, 0.94, 0.72), smoothstep(0.99938, 0.99949, facing));
	vec2 cloud_uv = EYEDIR.xz / max(0.08, height + 0.18) * vec2(3.7, 12.0);
	float clouds = noise_field(cloud_uv) * 0.68 + noise_field(cloud_uv * 2.12) * 0.24
		+ noise_field(cloud_uv * 4.3) * 0.08;
	float cloud_mask = smoothstep(0.55, 0.72, clouds) * smoothstep(0.025, 0.145, height);
	COLOR = mix(sky_color, mix(vec3(0.68, 0.65, 0.82), vec3(1.0, 0.79, 0.57), pow(facing, 7.0)),
		cloud_mask * 0.87);
}
