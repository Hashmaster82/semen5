shader_type canvas_item;
render_mode unshaded;

uniform vec2 katya;
uniform vec2 semen;
uniform vec2 route[12];
uniform int route_size;
uniform float wave_start;
uniform float wave_age = -1.0;

varying vec2 room_point;

void vertex() {
	room_point = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

float lantern(vec2 center, vec2 radius) {
	return 1.0 - smoothstep(0.38, 1.0, length((room_point - center) / radius));
}

void fragment() {
	float light = max(lantern(katya, vec2(122.0, 98.0)), lantern(semen, vec2(67.0, 63.0)));
	float glint = 0.0;
	if (wave_age >= 0.0 && room_point.x >= wave_start - 40.0) {
		float ahead = room_point.x - wave_start;
		float travel = wave_age * 560.0 - ahead;
		float wake = 1.0 - smoothstep(3.8, 6.2, travel / 560.0);
		if (travel > -28.0 && wake > 0.0) {
			float route_y = route[0].y;
			for (int i = 1; i < route_size; i++) {
				vec2 a = route[i - 1];
				vec2 b = route[i];
				route_y = mix(a.y, b.y, clamp((room_point.x - a.x) / (b.x - a.x), 0.0, 1.0));
				if (room_point.x <= b.x) {
					break;
				}
			}
			float spill = 1.0 - smoothstep(18.0, 104.0, abs(room_point.y - route_y));
			float start_falloff = smoothstep(-40.0, 0.0, ahead);
			float passage = smoothstep(-28.0, 16.0, travel);
			glint = (1.0 - smoothstep(0.0, 42.0, abs(travel))) * spill * start_falloff;
			light = max(light, spill * start_falloff * passage * wake * 0.91);
		}
	}
	vec3 shade = vec3(0.015, 0.021, 0.037);
	COLOR = vec4(mix(shade, vec3(0.53, 0.79, 0.91), glint), mix(0.99, 0.0, light) * (1.0 - glint * 0.54));
}
