shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec4 tint : source_color = vec4(0.43, 0.98, 0.87, 1.0);
uniform float radius = 3.65;
uniform float margin = 1.2;
uniform float strength = 0.78;
uniform float phase = 0.0;

void fragment() {
	vec2 point = (UV - 0.5) * (2.0 * (radius + margin));
	float radial = length(point) - radius;
	float angle = atan(point.y, point.x);
	float time = TIME * 1.70 + phase;
	float beat = 0.52 + 0.48 * sin(time * TAU);

	float edge = exp(-abs(radial) * 12.0);
	float spill = exp(-abs(radial) * 4.25) * (0.29 + beat * 0.26);
	float pulse = fract(time);
	float pulse_radius = mix(0.06, margin * 0.85, pulse);
	float front = exp(-abs(radial - pulse_radius) * 17.0);
	front *= sin(PI * pulse) * (1.0 - pulse * 0.58);

	float filaments = pow(0.5 + 0.5 * sin(angle * 5.0 - time * 4.4), 7.0);
	filaments += pow(0.5 + 0.5 * sin(angle * 7.0 + time * 3.1), 11.0) * 0.55;
	float arcs = filaments * exp(-abs(radial + 0.14) * 21.0);
	float range = length(VERTEX);
	float visibility = smoothstep(0.9, 5.0, range) * (1.0 - 0.42 * smoothstep(75.0, 245.0, range));
	float outer_edge = 1.0 - smoothstep(margin * 0.84, margin, radial);

	ALBEDO = mix(tint.rgb, vec3(1.0), clamp(edge * 0.36 + arcs * 0.24, 0.0, 0.68));
	ALPHA = clamp((edge * (0.32 + beat * 0.32) + spill + front * 0.52 + arcs * 0.54)
		* strength * visibility * outer_edge, 0.0, 0.94);
}
