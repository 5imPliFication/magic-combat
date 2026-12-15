shader_type spatial;
// Natural meadow floor: grass, dry grass and dirt patches blended by world-space noise.

uniform vec3 grass_color : source_color = vec3(0.24, 0.34, 0.14);
uniform vec3 dry_color : source_color = vec3(0.45, 0.42, 0.24);
uniform vec3 dirt_color : source_color = vec3(0.36, 0.28, 0.2);

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash(i);
	float b = hash(i + vec2(1.0, 0.0));
	float c = hash(i + vec2(0.0, 1.0));
	float d = hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float amp = 0.5;
	for (int i = 0; i < 5; i++) {
		v += value_noise(p) * amp;
		p *= 2.03;
		amp *= 0.5;
	}
	return v;
}

void fragment() {
	vec2 p = world_pos.xz;
	float dist = length(world_pos - CAMERA_POSITION_WORLD);

	float dry = smoothstep(0.45, 0.7, fbm(p * 0.006));
	float dirt = smoothstep(0.58, 0.72, fbm(p * 0.015 + 37.0));
	vec3 col = mix(grass_color, dry_color, dry);
	col = mix(col, dirt_color, dirt);

	// Close-up mottling, faded out with distance to avoid shimmer.
	float detail = value_noise(p * 1.5) * 0.6 + value_noise(p * 6.0) * 0.4;
	col *= mix(1.0, 0.8 + detail * 0.35, 1.0 - smoothstep(30.0, 120.0, dist));

	ALBEDO = col;
	ROUGHNESS = 0.95;
}
