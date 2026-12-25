shader_type sky;
uniform vec3 toward_sun = vec3(-0.6, 0.35, 0.5);

float speck(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(speck(i), speck(i + vec2(1, 0)), f.x), mix(speck(i + vec2(0, 1)), speck(i + vec2(1, 1)), f.x), f.y);
}

void sky() {
	float h = clamp(EYEDIR.y, -0.1, 1.0);
	vec3 top = vec3(0.115, 0.17, 0.40);
	vec3 mid = vec3(0.66, 0.38, 0.42);
	vec3 low = vec3(1.0, 0.62, 0.34);
	vec3 c = mix(low, mid, smoothstep(0.0, 0.22, h));
	c = mix(c, top, smoothstep(0.14, 0.62, h));
	float sun = dot(EYEDIR, normalize(toward_sun));
	c += vec3(1.0, 0.56, 0.26) * pow(max(sun, 0.0), 14.0) * 0.42;
	c = mix(c, vec3(1.0, 0.95, 0.82), smoothstep(0.9977, 0.9984, sun));
	if (h > 0.015) {
		vec2 p = EYEDIR.xz / (h + 0.14);
		float n = noise(p * 1.1) * 0.55 + noise(p * 2.6 + 4.0) * 0.3 + noise(p * 6.0) * 0.15;
		float body = smoothstep(0.54, 0.60, n) * smoothstep(0.015, 0.10, h);
		float top_side = smoothstep(0.60, 0.70, n);
		c = mix(c, mix(vec3(0.98, 0.66, 0.50), vec3(0.50, 0.34, 0.50), top_side), body * 0.72);
	}
	COLOR = c;
}
